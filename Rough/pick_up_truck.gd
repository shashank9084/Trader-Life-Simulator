extends VehicleBody3D

@export var mesh : MeshInstance3D


# Called when the node enters the scene tree for the first time.
func _input(event: InputEvent) -> void:
	if event is InputEventAction and event.is_action("jump")and event.is_pressed():
		var start_time = Time.get_ticks_usec()
		
		print(Maths.get_prime_count(999999))
		
		
		var end_time = Time.get_ticks_usec()
		var elapsed = end_time - start_time
		
		print("Execution time: ", elapsed, " microseconds")
		print("Execution time: ", elapsed / 1000.0, " ms")
		$"../Player/Ui/Label".text = "Execution time: " + str(elapsed / 1000.0) + " ms"
