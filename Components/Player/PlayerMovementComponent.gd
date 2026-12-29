extends Node
class_name PlayerMovementComponent


const ACT_LEFT := &"ui_left"
const ACT_RIGHT := &"ui_right"
const ACT_UP := &"ui_up"
const ACT_DOWN := &"ui_down"
const ACT_JUMP := &"jump"

@export_group("References")
@export var player: CharacterBody3D
@export var armature: Node3D
@export var animation_pose_manager: AnimationManager
@export var camera_conteoller: PlayerThirdPersonCameraMovementComponent

@export_group("Climbing Rays")
@export var wall_ray : ShapeCast3D
@export var celling_ray : ShapeCast3D

@export_group("Movement")
@export var move_speed : float = 8

@export_group("Jump")
@export var jump_velocity: float = 16

var frozen := false

var _gravity: Vector3
var _is_jumping := false
var on_wall := false
var on_celling := false
var on_floor := false
var input_dir := Vector2.ZERO

func _ready() -> void:
	if not player:
		player = get_parent() as CharacterBody3D
	assert(player != null, "PlayerMovementComponent requires a CharacterBody3D.")
	_gravity = player.get_gravity()
	wall_ray.add_exception(player)
	celling_ray.add_exception(player)
	

func _physics_process(delta: float) -> void:
	if frozen:
		return

	input_dir = Input.get_vector(ACT_LEFT, ACT_RIGHT, ACT_UP, ACT_DOWN)
	on_floor = player_is_on_floor()
	on_wall = wall_ray.is_colliding()
	on_celling = celling_ray.is_colliding()
	var v := player.velocity

	# Direction relative to the armature if assigned, otherwise world space
	var dir := Vector3(-input_dir.x, 0.0, -input_dir.y)
	
	if armature:
		dir = armature.global_basis * dir
	if on_wall:
		if input_dir.x:
			dir = armature.global_basis * Vector3(-input_dir.x, 0.0, 1)
		v.x = dir.x * move_speed
		v.z = dir.z * move_speed
		v.y = -input_dir.y * move_speed
	elif on_floor:
		v.x = dir.x * move_speed
		v.z = dir.z * move_speed
	elif on_celling:
		v.x = dir.x * move_speed
		v.z = dir.z * move_speed
		v.y = 5
	

	# Vertical: gravity in the air, jump from the floor
	
	if on_wall:
		_is_jumping = false
		if Input.is_action_just_pressed(ACT_JUMP):
			dir = armature.global_basis * Vector3(-input_dir.x, 0.0, 1)
			v.x = 0
			v.z = 0
			v.x = -dir.x * move_speed * 1.5
			v.z = -dir.z * move_speed * 1.5
			_is_jumping = true
	elif on_floor:
		_is_jumping = false
		if Input.is_action_just_pressed(ACT_JUMP):
			v.y = jump_velocity
			_is_jumping = true
	elif on_celling:
		_is_jumping = false
		if Input.is_action_just_pressed(ACT_JUMP):
			v.y = -jump_velocity
			_is_jumping = true
	else:
		v += _gravity * delta * 5

	player.velocity = v
	player.move_and_slide()
	
	
	_updata_cam_mode()
	



func _updata_cam_mode():
	var idle := camera_conteoller.MODES.IDLE
	var movement := camera_conteoller.MODES.MOVEMENT
	if input_dir:
		camera_conteoller.mode = movement
	else:
		camera_conteoller.mode = idle

func player_is_on_floor() -> bool:
	return player.is_on_floor()

func get_input_dir() -> Vector2:
	return input_dir
