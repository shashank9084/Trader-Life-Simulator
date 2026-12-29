extends Node
class_name VertexPainter

signal paint_completed

signal colors_applied(colors : PackedColorArray)

@export_group("Target")
@export var target_mesh: MeshInstance3D
@export var surface_index: int = 0
@export var color_dial: ColorDial
@export var player : Node3D

@export_group("Sphere Detector")
@export var sphere_radius: float = 0.15
@export var detection_step: float = 0.05

@export_group("Painting")
@export var strength: float = 1.0

var paint_color: Color = Color.WHITE

# Colors are indexed by the ORIGINAL mesh's vertex order.
# Baked posed vertices share that order, so an index means the same vertex in both.
var colors: PackedColorArray
var posed_vertices: PackedVector3Array   # where vertices currently sit (used for detection)

# Cached once so uploads never re-read the source mesh
var surface_arrays_cache: Array = []
var surface_primitives: Array = []
var surface_materials: Array = []
var blend_shape_names: PackedStringArray = []
var mesh_name: String = ""

# Spatial hash built from POSED vertices: Vector3i cell -> Array of vertex indices
var grid: Dictionary = {}
var grid_cell: float = 0.15

var dirty := false
var ready_to_paint := false
var stroke_active := false

var skinned_mesh := false
var upload_interval := 1.0 / 30.0
var upload_timer := 0.0
const PAINT_IDLE_MS := 120

var last_paint_msec := 0





func _ready() -> void:
	if color_dial:
		color_dial.color_changed.connect(set_paint_color)
		color_dial.brush_size_changed.connect(set_brush_radius)
		set_paint_color(color_dial.get_color())
		set_brush_radius(color_dial.get_brush_size())
	await get_tree().process_frame
	setup_mesh()
	


func _process(delta: float) -> void:
	if dirty:
		upload_timer += delta
		if upload_timer >= upload_interval:
			upload_timer = 0.0
			_upload()
	



func setup_mesh():
	_initialize()


func _initialize() -> void:
	if not is_instance_valid(target_mesh):
		push_error("VertexPainter: Target mesh missing.")
		return

	var src := target_mesh.mesh as ArrayMesh
	if src == null:
		push_error("VertexPainter: Target must use ArrayMesh.")
		return
	if surface_index < 0 or surface_index >= src.get_surface_count():
		push_error("Invalid surface index.")
		return

	surface_arrays_cache.clear()
	surface_primitives.clear()
	surface_materials.clear()

	for i in range(src.get_surface_count()):
		surface_arrays_cache.append(src.surface_get_arrays(i))
		surface_primitives.append(src.surface_get_primitive_type(i))
		surface_materials.append(src.surface_get_material(i))

	blend_shape_names = PackedStringArray()
	for i in range(src.get_blend_shape_count()):
		blend_shape_names.append(src.get_blend_shape_name(i))
	mesh_name = src.resource_name

	var arrays: Array = surface_arrays_cache[surface_index]
	var rest_vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if rest_vertices.is_empty():
		push_error("Mesh has no vertices.")
		return

	var existing = arrays[Mesh.ARRAY_COLOR]
	if existing is PackedColorArray and existing.size() == rest_vertices.size():
		colors = existing.duplicate()
	else:
		colors = PackedColorArray()
		colors.resize(rest_vertices.size())
		colors.fill(Color.WHITE)

	skinned_mesh = _is_skinned()
	if skinned_mesh:
		for surface_arrays in surface_arrays_cache:
			_fill_skin_arrays(surface_arrays)

	# Set up the material once, then apply colors to the existing mesh.
	var mat := target_mesh.get_active_material(surface_index)
	if mat is StandardMaterial3D:
		var new_mat := mat.duplicate() as StandardMaterial3D
		new_mat.vertex_color_use_as_albedo = true
		target_mesh.set_surface_override_material(surface_index, new_mat)

	_refresh_posed_grid()
	colors_applied.emit(colors)
	_apply_to_mesh()

	ready_to_paint = true


# ---------- Pose sync ----------

# Call at the start of each stroke so detection matches what the player sees.
func begin_stroke() -> void:
	_refresh_posed_grid()
	stroke_active = true


func _refresh_posed_grid() -> void:
	var baked := target_mesh.bake_mesh_from_current_skeleton_pose() as ArrayMesh
	if baked == null or baked.get_surface_count() <= surface_index:
		push_error("VertexPainter: bake_mesh_from_skeleton_pose() returned no usable mesh.")
		return

	var baked_arrays := baked.surface_get_arrays(surface_index)
	var verts: PackedVector3Array = baked_arrays[Mesh.ARRAY_VERTEX]
	if verts.size() != colors.size():
		push_error("VertexPainter: baked vertex count (%d) differs from source (%d). Index mapping is invalid." % [verts.size(), colors.size()])
		return

	posed_vertices = verts
	_build_grid()


# ---------- Spatial hash ----------

func _cell_of(p: Vector3) -> Vector3i:
	return Vector3i(
		floori(p.x / grid_cell),
		floori(p.y / grid_cell),
		floori(p.z / grid_cell)
	)


func _build_grid() -> void:
	grid.clear()
	grid_cell = maxf(sphere_radius, 0.001)
	for i in range(posed_vertices.size()):
		var key := _cell_of(posed_vertices[i])
		var bucket = grid.get(key)
		if bucket == null:
			bucket = []
			grid[key] = bucket
		bucket.append(i)


# ---------- Painting ----------

func paint_dot(pos: Vector3) -> void:
	if !player.is_multiplayer_authority(): return
	if not ready_to_paint:
		return
	if not stroke_active:
		begin_stroke()
	_paint_sphere(pos)


func paint_drag(st_pos: Vector3, ed_pos: Vector3) -> void:
	if !player.is_multiplayer_authority(): return
	if not ready_to_paint:
		return
	if not stroke_active:
		begin_stroke()

	var distance := st_pos.distance_to(ed_pos)
	var step := maxf(detection_step, 0.001)
	var count := maxi(1, int(ceil(distance / step)))

	for i in range(count + 1):
		var t := float(i) / float(count)
		_paint_sphere(st_pos.lerp(ed_pos, t))



func _paint_sphere(world_pos: Vector3) -> void:
	if !player.is_multiplayer_authority(): return
	if not is_equal_approx(grid_cell, maxf(sphere_radius, 0.001)):
		_build_grid()

	var local_pos := target_mesh.to_local(world_pos)
	var r_sq := sphere_radius * sphere_radius
	var extent := Vector3(sphere_radius, sphere_radius, sphere_radius)
	var lo := _cell_of(local_pos - extent)
	var hi := _cell_of(local_pos + extent)

	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				var bucket = grid.get(Vector3i(x, y, z))
				if bucket == null:
					continue
				for idx in bucket:
					if posed_vertices[idx].distance_squared_to(local_pos) <= r_sq:
						colors[idx] = paint_color

	dirty = true


# ---------- Upload (in place, no new mesh assigned) ----------

func _upload() -> void:
	if not dirty:
		return
	_apply_to_mesh()
	dirty = false
	paint_completed.emit()

func _apply_to_mesh() -> void:
	
	surface_arrays_cache[surface_index][Mesh.ARRAY_COLOR] = colors

	var mesh := target_mesh.mesh as ArrayMesh
	if mesh == null:
		push_error("VertexPainter: target mesh is not an ArrayMesh.")
		return

	mesh.clear_surfaces()
	for i in range(surface_arrays_cache.size()):
		mesh.add_surface_from_arrays(surface_primitives[i], surface_arrays_cache[i])
		if surface_materials[i]:
			mesh.surface_set_material(i, surface_materials[i])
			
	colors_applied.emit(colors)


func _over_apply_to_mesh(_colors : Dictionary[int,Color]):
	for index in _colors.keys():
		colors.set(index,_colors[index])
	dirty = true

func _is_skinned() -> bool:
	for arrays in surface_arrays_cache:
		if arrays[Mesh.ARRAY_BONES] != null:
			return true
	return false


func _fill_skin_arrays(arrays: Array) -> void:
	var vertex_count: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()

	if arrays[Mesh.ARRAY_BONES] == null:
		var bones := PackedInt32Array()
		bones.resize(vertex_count * 4)
		bones.fill(0)
		arrays[Mesh.ARRAY_BONES] = bones

	if arrays[Mesh.ARRAY_WEIGHTS] == null:
		var weights := PackedFloat32Array()
		weights.resize(vertex_count * 4)
		weights.fill(0.0)
		for v in vertex_count:
			weights[v * 4] = 1.0
		arrays[Mesh.ARRAY_WEIGHTS] = weights


# Call on mouse release.
func stop_painting() -> void:
	stroke_active = false
	if dirty:
		_upload()


# ---------- Public helpers ----------

func set_paint_color(color: Color) -> void:
	paint_color = color


func set_brush_radius(value: float) -> void:
	sphere_radius = maxf(value / 2, 0.001)


func clear_paint() -> void:
	if not ready_to_paint:
		return
	colors.fill(Color.WHITE)
	dirty = true
