
extends Node
class_name PlayerThirdPersonCameraMovementComponent

enum MODES { IDLE, MOVEMENT}

enum CAM_PERSPECTIVES { THIRD_PERSON , FIRST_PERSON }

@export var player: CharacterBody3D
@export var controller_drag_area: Control
@export var painting_drag_area: Control
@export var third_person_camera: Camera3D
@export var first_person_camera: Camera3D
@export var camera_pivot: Node3D
@export var head: Node3D
@export var spring_arm: SpringArm3D
@export var armature: Node3D
@export var paint_collision_detector: PaintCollisionDetector
@export var cam_perspective_change_btn : Button
@export var mesh : MeshInstance3D

@export var camera_distance: float = 5
@export var mouse_sensitivity: float = 0.004
@export var tilt_limit: float = deg_to_rad(75.0)
@export var rotation_speed: float = 10.0

@export_group("Zoom")
@export var zoom_sensitivity: float = 2.0
@export var min_zoom: float = 1.5
@export var max_zoom: float = 10.0

var painting := false
var mode := MODES.IDLE
var cam_perspective  := CAM_PERSPECTIVES.THIRD_PERSON
var active_fingers: Dictionary = {}


func _ready() -> void:
	controller_drag_area.gui_input.connect(_controller_screen_input)
	painting_drag_area.gui_input.connect(_painting_screen_input)

	spring_arm.spring_length = camera_distance
	spring_arm.add_excluded_object(player.get_rid())
	paint_collision_detector.painting_state_changed.connect(_painting_state_changed)
	cam_perspective_change_btn.pressed.connect(change_perspective)


func _painting_state_changed(state: bool) -> void:
	painting = state


func _process(delta: float) -> void:
	_handle_controller_camera(delta)


func _handle_controller_camera(delta: float) -> void:
	if mode == MODES.MOVEMENT and not cam_perspective == CAM_PERSPECTIVES.FIRST_PERSON:
		armature.rotation.y = lerp_angle(
			armature.rotation.y,
			camera_pivot.rotation.y + PI,
			rotation_speed * delta
		)


func _controller_screen_input(event: InputEvent) -> void:

	if event is InputEventScreenTouch:
		if event.pressed:
			active_fingers[event.index] = event.position
		else:
			active_fingers.erase(event.index)
		return

	if painting:
		return

	# One-finger camera rotation
	if event is InputEventMouseMotion:
		if active_fingers.size() != 1:
			return
			
		if cam_perspective == CAM_PERSPECTIVES.THIRD_PERSON:
			camera_pivot.rotation.x -= event.relative.y * mouse_sensitivity
			camera_pivot.rotation.x = clampf(
				camera_pivot.rotation.x,
				-tilt_limit,
				tilt_limit
			)
			camera_pivot.rotation.y -= event.relative.x * mouse_sensitivity
		elif cam_perspective == CAM_PERSPECTIVES.FIRST_PERSON:
			head.rotation.x += event.relative.y * mouse_sensitivity * 2
			head.rotation.x = clampf(
				head.rotation.x,
				-tilt_limit,
				tilt_limit
			)
			armature.rotation.y -= event.relative.x * mouse_sensitivity * 2
		return
		
	if cam_perspective == CAM_PERSPECTIVES.FIRST_PERSON:
		return

	# Native pinch-to-zoom
	if event is InputEventMagnifyGesture:
		var factor: float = event.factor

		if factor <= 0.0:
			return

		var zoom_amount := pow(factor, zoom_sensitivity)

		spring_arm.spring_length /= zoom_amount

		spring_arm.spring_length = clampf(
			spring_arm.spring_length,
			min_zoom,
			max_zoom
		)


func _painting_screen_input(event: InputEvent) -> void:

	if event is InputEventScreenTouch:
		if event.pressed:
			active_fingers[event.index] = event.position
		else:
			active_fingers.erase(event.index)
		return

	if painting:
		return

	# One-finger camera rotation
	if event is InputEventMouseMotion:
		if active_fingers.size() != 1:
			return

		camera_pivot.rotation.x -= event.relative.y * mouse_sensitivity
		camera_pivot.rotation.x = clampf(
			camera_pivot.rotation.x,
			-tilt_limit,
			tilt_limit
		)
		camera_pivot.rotation.y -= event.relative.x * mouse_sensitivity
		return

	# Native pinch-to-zoom
	if event is InputEventMagnifyGesture:
		var factor: float = event.factor

		if factor <= 0.0:
			return

		var zoom_amount := pow(factor, zoom_sensitivity)

		spring_arm.spring_length /= zoom_amount

		spring_arm.spring_length = clampf(
			spring_arm.spring_length,
			min_zoom,
			max_zoom
		)



func change_perspective():
	match cam_perspective:
		CAM_PERSPECTIVES.FIRST_PERSON:
			cam_perspective = CAM_PERSPECTIVES.THIRD_PERSON
			third_person_camera.current = true
			first_person_camera.current = false
			mesh.show()
		CAM_PERSPECTIVES.THIRD_PERSON:
			cam_perspective = CAM_PERSPECTIVES.FIRST_PERSON
			third_person_camera.current = false
			first_person_camera.current = true
			mesh.hide()
