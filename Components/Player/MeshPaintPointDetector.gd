extends Node
class_name PaintCollisionDetector

signal painting_state_changed(state: bool)

@export_group("References")
@export var camera: Camera3D
@export var touch_ui: Control
@export var mesh_painter: VertexPainter
@export var target_mesh: MeshInstance3D

@export_group("Settings")
@export_range(1.0, 100.0, 1.0) var minimum_drag_distance := 3.0
@export var ray_length := 1000.0
@export_flags_3d_physics var collision_mask := 64


@export_group("Debug")
@export var debug_enabled := false

var painting_body : StaticBody3D
var painting := false
var old_screen_drag_point := Vector2.ZERO
var old_world_ray_hit_point := Vector3.ZERO
var has_old_point := false


func _ready() -> void:
	if camera == null:
		push_error("MeshPaintPointDetector: Camera is missing.")
		return
	if touch_ui == null:
		push_error("MeshPaintPointDetector: Touch UI is missing.")
		return
	if mesh_painter == null:
		push_error("MeshPaintPointDetector: Mesh painter is missing.")
		return
	if target_mesh == null:
		target_mesh = mesh_painter.target_mesh
	touch_ui.gui_input.connect(touch_input)
	if debug_enabled:
		print("MeshPaintPointDetector initialized")

func setup_collision():
	var array := target_mesh.bake_mesh_from_current_skeleton_pose()
	var static_body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	array = QEMSimplifier.simplify(array,0.001)
	collision.shape = array.create_trimesh_shape()
	static_body.add_child(collision)
	static_body.collision_layer = 64
	static_body.collision_mask = 64
	static_body.name = "PaintingBody"
	target_mesh.add_child(static_body)
	painting_body = static_body
	
	
func clear_collision():
	painting_body.queue_free()
	
func touch_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_begin_paint(event.position)
		else:
			_end_paint()
	elif event is InputEventScreenDrag and painting:
		_continue_paint(event.position)


func _begin_paint(screen_position: Vector2) -> void:
	reset_drag()
	var hit := cast_ray(screen_position)
	if hit.is_empty():
		return
	painting = true
	painting_state_changed.emit(true)
	var position: Vector3 = hit["position"]
	mesh_painter.paint_dot(position)
	old_screen_drag_point = screen_position
	old_world_ray_hit_point = position
	has_old_point = true
	if debug_enabled:
		print("Paint begin: ", position)


func _continue_paint(screen_position: Vector2) -> void:
	if not has_old_point:
		var first_hit := cast_ray(screen_position)
		if first_hit.is_empty():
			return
		var first_position: Vector3 = first_hit["position"]
		mesh_painter.paint_dot(first_position)
		old_screen_drag_point = screen_position
		old_world_ray_hit_point = first_position
		has_old_point = true
		return

	if old_screen_drag_point.distance_to(screen_position) < minimum_drag_distance:
		return

	var hit := cast_ray(screen_position)
	if hit.is_empty():
		# Break continuity: never draw a chord across a missed raycast.
		has_old_point = false
		if debug_enabled:
			print("Ray missed; stroke continuity reset")
		return

	var position: Vector3 = hit["position"]
	mesh_painter.paint_drag(old_world_ray_hit_point, position)
	old_screen_drag_point = screen_position
	old_world_ray_hit_point = position
	if debug_enabled:
		print("Drag segment submitted; pending GPU strokes: ", mesh_painter.get_pending_stamps())


func _end_paint() -> void:
	if painting:
		painting = false
		painting_state_changed.emit(false)
	reset_drag()


func cast_ray(screen_position: Vector2) -> Dictionary:
	var origin := camera.project_ray_origin(screen_position)
	var direction := camera.project_ray_normal(screen_position)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * ray_length)
	query.collision_mask = collision_mask
	query.collide_with_areas = false
	query.collide_with_bodies = true
	return camera.get_world_3d().direct_space_state.intersect_ray(query)


func reset_drag() -> void:
	has_old_point = false
	old_screen_drag_point = Vector2.ZERO
	old_world_ray_hit_point = Vector3.ZERO
