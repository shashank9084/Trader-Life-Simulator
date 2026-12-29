extends Node



func create_debug_sphere(point : Vector3 , radius : float = 0.1, time : float = 2):
	var mesh := MeshInstance3D.new()
	var shape := SphereMesh.new()
	mesh.mesh = shape
	shape.radius = radius
	shape.height = radius * 2
	get_tree().root.add_child(mesh)
	mesh.global_position = point
	await get_tree().create_timer(time).timeout
	mesh.queue_free()
	
	
	
	
func create_splash(position :Vector3 ,direction : Vector3):
	var ps := PaintSplash3D.new()
	get_tree().root.add_child(ps)
	ps.global_position = position
	ps.create_splash(direction,randi_range(0,99999999999))
	
	await get_tree().create_timer(20).timeout
	ps.queue_free()
