@tool
class_name AnimTransformer
extends RefCounted

signal applied(changed_keys: int)

const TYPE_VALUES := [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]
const TYPE_NAMES := ["Position", "Rotation (Euler degrees)", "Scale"]

var _anim: Animation
var _track_ids: Array[int] = []
var _dialog: AcceptDialog
var _type_select: OptionButton
var _track_select: OptionButton
var _spins: Array[SpinBox] = []
var _save_check: CheckBox


func open(anim_player: AnimationPlayer, anim_name: StringName) -> void:
	if not anim_player.has_animation(anim_name):
		push_error("AnimTransformer: animation not found: " + str(anim_name))
		return
	open_animation(anim_player.get_animation(anim_name))


func open_animation(anim: Animation) -> void:
	if not Engine.is_editor_hint():
		return
	_anim = anim
	if is_instance_valid(_dialog):
		_dialog.queue_free()
	_build_dialog()
	_refresh_tracks()
	var label := anim.resource_path if anim.resource_path != "" else "animation"
	_dialog.title = "Transform: " + label
	_dialog.popup_centered(Vector2i(640, 420))


# Call from the plugin's _exit_tree so no dialog is left in the editor.
func cleanup() -> void:
	if is_instance_valid(_dialog):
		_dialog.queue_free()
	_dialog = null
	_anim = null


func _build_dialog() -> void:
	_dialog = AcceptDialog.new()
	_dialog.ok_button_text = "Apply"
	_dialog.min_size = Vector2i(640, 0)
	EditorInterface.get_base_control().add_child(_dialog)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	_dialog.add_child(root)

	root.add_child(_label("Transform"))
	_type_select = OptionButton.new()
	for i in TYPE_NAMES.size():
		_type_select.add_item(TYPE_NAMES[i], i)
	_type_select.item_selected.connect(func(_i: int): _refresh_tracks())
	root.add_child(_type_select)

	root.add_child(_label("Track"))
	_track_select = OptionButton.new()
	root.add_child(_track_select)

	root.add_child(_label("Offset added to every key"))
	var row := HBoxContainer.new()
	_spins.clear()
	for axis in ["X", "Y", "Z"]:
		var s := SpinBox.new()
		s.prefix = axis + ": "
		s.step = 0.01
		s.min_value = -100000
		s.max_value = 100000
		s.allow_greater = true
		s.allow_lesser = true
		s.custom_minimum_size.x = 180
		row.add_child(s)
		_spins.append(s)
	root.add_child(row)

	_save_check = CheckBox.new()
	_save_check.text = "Also save to the .anim file"
	root.add_child(_save_check)

	_dialog.confirmed.connect(_on_apply)


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l


func _refresh_tracks() -> void:
	_track_select.clear()
	_track_ids.clear()
	if _anim == null:
		return
	var want: int = TYPE_VALUES[_type_select.selected]
	for t in _anim.get_track_count():
		if _anim.track_get_type(t) == want:
			_track_select.add_item(str(_anim.track_get_path(t)))
			_track_ids.append(t)


func _on_apply() -> void:
	if _anim == null or _track_select.selected < 0 or _track_ids.is_empty():
		push_error("AnimTransformer: choose a track first.")
		return

	var t: int = _track_ids[_track_select.selected]
	var ttype := _anim.track_get_type(t)
	var offset := Vector3(_spins[0].value, _spins[1].value, _spins[2].value)
	var count := _anim.track_get_key_count(t)

	for k in count:
		if ttype == Animation.TYPE_ROTATION_3D:
			var rot: Quaternion = _anim.track_get_key_value(t, k)
			_anim.track_set_key_value(t, k, rot * Quaternion.from_euler(offset * (PI / 180.0)))
		else:
			var vec: Vector3 = _anim.track_get_key_value(t, k) + offset
			_anim.track_set_key_value(t, k, Vector3(
				snappedf(vec.x, 0.01), snappedf(vec.y, 0.01), snappedf(vec.z, 0.01)))

	if _save_check.button_pressed:
		if _anim.resource_path == "":
			push_warning("AnimTransformer: this animation has no file path, so it wasn't saved to disk.")
		else:
			var err := ResourceSaver.save(_anim, _anim.resource_path)
			if err != OK:
				push_error("AnimTransformer: save failed, error code %d" % err)
			else:
				EditorInterface.get_resource_filesystem().scan()

	print("AnimTransformer: changed %d keys on %s" % [count, _track_select.get_item_text(_track_select.selected)])
	applied.emit(count)
