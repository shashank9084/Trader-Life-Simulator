extends Node3D

@export var player : Node3D
@export var fire_point : Node3D


@export var camera : Camera3D
@export var bullet_range := 60.0
@export_flags_3d_physics var collision_mask := 64
@export var bullet_size := 0.1





func _input(event: InputEvent) -> void:
	if event is InputEventAction:
		if event.is_action_pressed("shoot"):
			shoot()

func shoot():
	var origin := camera.global_position
	var direction := camera.global_basis * Vector3.FORWARD
	var result := cast_ray(origin,direction)
	if result:
		cast_bullet(fire_point.global_position,result["position"])
		DebugManager.create_debug_sphere(result["position"])
		GameManager.cast_bullet(origin,direction)
	
func cast_ray(origin : Vector3, direction : Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * bullet_range)
	query.collision_mask = collision_mask
	query.collide_with_areas = false
	query.collide_with_bodies = true
	return camera.get_world_3d().direct_space_state.intersect_ray(query)


func cast_bullet(st_pos : Vector3 , end_pos: Vector3):
	var mesh_i := MeshInstance3D.new()
	var sphere_m := SphereMesh.new()
	var trail := Trail3D.new()
	mesh_i.mesh = sphere_m
	sphere_m.radius = bullet_size
	sphere_m.height = bullet_size * 2
	mesh_i.top_level = true
	
	trail.width = 0.1
	var wc := Curve.new()
	wc.add_point(Vector2(0,1))
	wc.add_point(Vector2(0.95,1))
	wc.add_point(Vector2(1,0))
	
	#trail.width_curve = wc
	
	trail.color = Color(0.298, 0.227, 1.0)

	
	mesh_i.add_child(trail)
	player.add_child(mesh_i)
	
	mesh_i.global_position = st_pos
	await get_tree().process_frame
	await get_tree().process_frame
	mesh_i.global_position = end_pos
	
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	mesh_i.queue_free()
	
	
	
	
