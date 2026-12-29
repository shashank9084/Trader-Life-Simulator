extends Control

var normal_texture := preload("res://assets/Textures/SVGs/emote_wheel.svg")
var pressed_texture := preload("res://assets/Textures/SVGs/emote_wheel_pressed.svg")
var bitmap := preload("res://assets/Textures/SVGs/emote_wheel_bitmap.svg")

@export var ui_changer : UiChanger
@export var animation_manager : AnimationManager
@export var next_btn : Button
@export var previous_btn : Button

var pose_animation_list := []
var emote_animation_list := []


var wheels : Array[Control]
var current_wheel_count := 1

var pose_wheel : Control
var emote_wheel : Control

func _ready() -> void:
	pose_animation_list = await animation_manager.get_poses_animation_list()
	emote_animation_list = await animation_manager.get_emote_animation_list()
	pose_wheel = _make_wheel(pose_animation_list)
	emote_wheel = _make_wheel(emote_animation_list)
	next_btn.pressed.connect(_next_wheel)
	previous_btn.pressed.connect(_previous_wheel)
	_update_buttons_disable()
	_setup_wheels_tabs()
	
func _setup_wheels_tabs():
	var v_container := VBoxContainer.new()
	var h_container := HBoxContainer.new()
	var pose_btn := Button.new()
	var emote_btn := Button.new()
	pose_btn.text = "Poses"
	emote_btn.text = "Emotes"
	pose_wheel.name = "Poses"
	emote_wheel.name = "Emotes"
	emote_wheel.hide()
	h_container.alignment = BoxContainer.ALIGNMENT_CENTER
	emote_btn.pressed.connect(
		func():
			emote_wheel.visible = true
			pose_wheel.visible = false
			)
	pose_btn.pressed.connect(
		func():
			pose_wheel.visible = true
			emote_wheel.visible = false
			)
	h_container.add_child(pose_btn)
	h_container.add_child(emote_btn)
	v_container.add_child(pose_wheel)
	v_container.add_child(emote_wheel)
	v_container.add_child(h_container)
	add_child(v_container)

func _next_wheel():
	var count : int = clampi(current_wheel_count + 1,1,wheels.size())
	_change_wheel(count - 1)
	_update_buttons_disable()
	
func _previous_wheel():
	var count : int = clampi(current_wheel_count - 1,1,wheels.size())
	_change_wheel(count - 1)
	_update_buttons_disable()
	
func _update_buttons_disable():
	previous_btn.disabled = current_wheel_count <= 1
	next_btn.disabled = current_wheel_count >= wheels.size()
	
func _change_wheel(index : int):
	if current_wheel_count == index + 1:
		return
	wheels.get(current_wheel_count - 1).hide()
	wheels.get(index).show()
	current_wheel_count = index + 1

func _make_wheel(animation_list : Array[String]) -> Control:
	var count := animation_list.size()
	var wheels_count := int(count / 8.0) + 1
	var pose_count := 0
	var wheel := Control.new()
	for c in range(wheels_count):
		var base := Control.new()
		base.size = Vector2(256,256)
		base.pivot_offset_ratio = Vector2(0.5,0.5)
		base.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wheel.size = Vector2(256,256)
		wheel.custom_minimum_size = Vector2(256,256)
		wheel.pivot_offset_ratio = Vector2(0.5,0.5)
		wheel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wheels.append(wheel)
		for i in range(8):
			pose_count += 1
			var text_label := Label.new()
			var btn_base := Control.new()
			var btn := TouchScreenButton.new()
			btn_base.size = Vector2(256,256)
			btn_base.pivot_offset_ratio = Vector2(0.5,0.5)
			btn_base.add_child(btn)
			text_label.text = "NuN"
			if animation_list.size() >= pose_count:
				var animation_name = animation_list.get(pose_count - 1)
				text_label.text = str(pose_count)
				btn.pressed.connect(Callable(animation_manager,
				"change_animation").bind(animation_name))
			btn.pressed.connect(Callable(ui_changer,"change_ui").bind("ControllerUi"))
			text_label.pivot_offset_ratio = Vector2(0.5,0.5)
			text_label.position = Vector2(108,20)
			text_label.rotation = deg_to_rad(i * -45)
			btn_base.add_child(text_label)
			btn_base.rotation = deg_to_rad(i * 45)
			btn_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
			btn.texture_normal = normal_texture
			btn.texture_pressed = pressed_texture
			btn.bitmask = bitmap
			base.add_child(btn_base)
		wheel.add_child(base)
	return wheel
