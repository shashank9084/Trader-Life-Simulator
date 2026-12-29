extends Node
class_name MultiplayerHitCollisionManeger

@export var frame_time := 3.0
@export var mesh: MeshInstance3D
## Fraction of triangles kept for hit detection. Collision doesn't need full detail.
@export_range(0.05, 1.0) var collision_ratio := 0.005

var _timer := 0.0
var _baking := false

var collision_body: StaticBody3D
var collision_shape: CollisionShape3D


func _ready() -> void:
	collision_body = StaticBody3D.new()
	collision_body.name = "Host Hit Ray Sync"
	collision_body.collision_layer = 64
	collision_body.collision_mask = 64

	collision_shape = CollisionShape3D.new()
	collision_body.add_child(collision_shape)
	mesh.add_child(collision_body)
	
	return

	# Build the first shape in the background, not in _ready().
	_start_bake(mesh.mesh)


func _process(delta: float) -> void:
	_timer += delta
	if _timer < frame_time:
		return
	_timer = 0.0

	return

	# Skip if the previous bake hasn't finished yet.
	if _baking:
		return

	# Must run on the main thread: it reads the current skeleton pose.
	var posed: ArrayMesh = mesh.bake_mesh_from_current_skeleton_pose()
	if posed != null:
		_start_bake(posed)


func _start_bake(source: Mesh) -> void:
	if source == null or source.get_surface_count() == 0:
		return
	_baking = true
	# bake_async() runs the decimation on a worker thread, then calls back on the main thread.
	QEMSimplifier.bake_async(source as ArrayMesh, collision_ratio, _on_collision_mesh_ready)


func _on_collision_mesh_ready(lod: ArrayMesh) -> void:
	_baking = false
	if lod == null or not is_instance_valid(collision_shape):
		return
	# Low triangle count keeps this main-thread step cheap.
	collision_shape.shape = lod.create_trimesh_shape()
