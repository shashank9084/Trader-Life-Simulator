extends Node
class_name AnimationManager


const MODE_TRANSITION := &"parameters/Transition/transition_request"
const WALK_BLEND_SPACE := &"parameters/WalkBlendSpace2D/blend_position"

const ANIMATION_ONE_SHOT_REQUEST := &"parameters/AnimationOneShot/request"

const POSE_STATE_MACHINE_CONDITION := &"parameters/AnimationStateMachine/conditions/Pose"
const EMOTE_STATE_MACHINE_CONDITION := &"parameters/AnimationStateMachine/conditions/Emote"

@export var animation_player: AnimationPlayer
@export var animation_tree: AnimationTree
@export var player_movement_contoller : PlayerMovementComponent
@export var player : Node3D
@export var animations : Array[AnimationManagerAnimation]

var pose_animations : Dictionary[String,AnimationManagerAnimation] = {}
var emote_animations : Dictionary[String,AnimationManagerAnimation] = {}

var animation_library := AnimationLibrary.new()
var state_machine : AnimationNodeStateMachine


var _is_jumping := false
var _last_transition := ""
var _last_walk_blend := Vector2.ZERO
var _input_dir : = Vector2.ZERO
var on_wall := false
var on_floor := false

func _ready() -> void:
	state_machine = animation_tree.tree_root.get_node("AnimationStateMachine")
	animation_player.add_animation_library("internal_game_animations",animation_library)
	animation_tree.active = true
	for ama : AnimationManagerAnimation in animations:
		if ama.is_pose:
			pose_animations[ama.animation_name] = ama
		else:
			emote_animations[ama.animation_name] = ama
		
	
	
	
	
func _process(delta: float) -> void:
	if !player.is_multiplayer_authority():
		return
	_update_player_input()
	
func _update_player_input():
	on_floor = player_movement_contoller.on_floor
	on_wall = player_movement_contoller.on_wall
	_input_dir = player_movement_contoller.get_input_dir()
	_update_animation(_input_dir)

func get_poses_animation_list() -> Array[String]:
	if pose_animations.is_empty() : await get_tree().process_frame
	return pose_animations.keys()

func get_emote_animation_list() -> Array[String]:
	if emote_animations.is_empty() : await get_tree().process_frame
	return emote_animations.keys()

func cancel_animation():
	_rpc_cancel_animation.rpc()
	
func _rpc_cancel_animation():
	animation_one_shot(false)

func change_animation(animation_name : String) -> void:
	if !player.is_multiplayer_authority():
		return
	var animation_index : int = 0
	if pose_animations.has(animation_name):
		animation_index = pose_animations.keys().find(animation_name)
		_rpc_change_pose_animation.rpc(animation_index)
	if emote_animations.has(animation_name):
		animation_index = emote_animations.keys().find(animation_name)
		_rpc_change_emote_animation.rpc(animation_index)
	
@rpc("any_peer","call_local","reliable")
func _rpc_change_pose_animation(animation_index : int) -> void:
	var ama : AnimationManagerAnimation = pose_animations.get(pose_animations.keys().get(animation_index))
	animation_library.add_animation(ama.animation_name,ama.animation)
	state_machine.get_node("PoseAnimation").animation = "internal_game_animations/" + ama.animation_name
	animation_tree.set(EMOTE_STATE_MACHINE_CONDITION,false)
	animation_tree.set(POSE_STATE_MACHINE_CONDITION,true)
	animation_one_shot(true)

	
@rpc("any_peer","call_local","reliable")
func _rpc_change_emote_animation(animation_index : int) -> void:
	var ama : AnimationManagerAnimation = emote_animations.get(emote_animations.keys().get(animation_index))
	animation_library.add_animation(ama.animation_name,ama.animation)
	state_machine.get_node("EmoteAnimation").animation = "internal_game_animations/" + ama.animation_name
	animation_one_shot(true)
	animation_tree.set(POSE_STATE_MACHINE_CONDITION,false)
	animation_tree.set(EMOTE_STATE_MACHINE_CONDITION,true)
	
	
	
func animation_one_shot(value : bool):
	if ! animation_tree.get(&"parameters/PoseOneShot/active"):
		if value:
			animation_tree.set(ANIMATION_ONE_SHOT_REQUEST,AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	elif ! value:
		animation_tree.set(ANIMATION_ONE_SHOT_REQUEST,AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
			

func _update_animation(input: Vector2) -> void:

	if input.length() > 0.0:
		if animation_tree:
			var blend := Vector2(input.x, input.y).limit_length(1.0)
			if blend != _last_walk_blend:
				_rpc_input_dir.rpc(blend)
			_last_walk_blend = blend
				
		_set_transition("Walk")
	else:
		_set_transition("Idle")
		
	if ! on_floor or on_wall:
		_set_transition("Idle")
		

func _set_transition(state: String) -> void:
	if not animation_tree or state == _last_transition:
		return
	_last_transition = state
	_rpc_set_transition.rpc(state)

@rpc("any_peer","call_local","reliable")
func _rpc_set_transition(state : String):
	animation_tree.set(MODE_TRANSITION, state)
	
	
@rpc("any_peer","call_local","unreliable")
func _rpc_input_dir(blend):
	animation_tree.set(WALK_BLEND_SPACE, blend)
	
