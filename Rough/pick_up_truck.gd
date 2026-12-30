extends VehicleBody3D

@export var mesh : MeshInstance3D


# Called when the node enters the scene tree for the first time.
func _input(event: InputEvent) -> void:
	return
	if event is InputEventAction and event.is_action("jump")and event.is_pressed():
		var num := 999999
		var start_time = Time.get_ticks_usec()
		print(RustMaths.get_prime_count(num))
		var end_time = Time.get_ticks_usec()
		var elapsed = end_time - start_time
		
		$"../Player/Ui/Label".text = "Rust: " + str(elapsed / 1000.0)
		
		var _start_time = Time.get_ticks_usec()
		print(Maths.get_prime_count(num))
		var _end_time = Time.get_ticks_usec()
		var _elapsed = _end_time - _start_time
		
		$"../Player/Ui/Label".text = $"../Player/Ui/Label".text + "
		" + "GDScript: " + str(_elapsed / 1000.0) + " ms"
