@tool
extends RefCounted

const ROOT_NAME := "Root"
const HIPS_NAME := "Hips"

var _skeleton: Skeleton3D
var _dialog: ConfirmationDialog
var _picker: OptionButton


func add_root_bone(skeleton: Skeleton3D) -> void:
	if not is_instance_valid(skeleton):
		push_error("Invalid Skeleton3D!")
		return

	if skeleton.find_bone(ROOT_NAME) != -1:
		push_warning("Skeleton already has a '%s' bone." % ROOT_NAME)
		return

	_skeleton = skeleton
	_show_picker()


func _show_picker() -> void:
	_dialog = ConfirmationDialog.new()
	_dialog.title = "Choose the bone to parent to Root"
	_dialog.min_size = Vector2i(360, 200)
	_dialog.confirmed.connect(func(): _on_confirmed())
	_dialog.canceled.connect(func(): _on_canceled())
	var box := VBoxContainer.new()
	var label := Label.new()
	box.custom_maximum_size = Vector2i(-1,0)
	box.propagate_maximum_size = false
	label.text = "Select the bone that should be a child of the new Root bone:"
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(label)

	_picker = OptionButton.new()
	for i in _skeleton.get_bone_count():
		_picker.add_item(_skeleton.get_bone_name(i), i)

	var hips := _skeleton.find_bone(HIPS_NAME)
	if hips != -1:
		_picker.select(hips)
	box.add_child(_picker)

	_dialog.add_child(box)
	print("only start")

	EditorInterface.get_base_control().add_child(_dialog)
	_dialog.popup_centered()


func _on_confirmed() -> void:
	print("ok lund lele")
	var child_bone := _picker.get_selected_id()
	_add_root_and_parent(child_bone)
	_cleanup()


func _on_canceled() -> void:
	print("cance")
	_cleanup()


func _add_root_and_parent(child_bone: int) -> void:
	if not is_instance_valid(_skeleton):
		push_error("Skeleton is no longer valid.")
		return

	if child_bone < 0 or child_bone >= _skeleton.get_bone_count():
		push_error("Bone index %d is out of range." % child_bone)
		return

	# add_bone appends, so existing bone indices stay the same.
	var root := _skeleton.add_bone(ROOT_NAME)
	_skeleton.set_bone_parent(root, -1)
	_skeleton.set_bone_rest(root, Transform3D.IDENTITY)
	_skeleton.set_bone_pose_position(root, Vector3.ZERO)
	_skeleton.set_bone_pose_rotation(root, Quaternion.IDENTITY)
	_skeleton.set_bone_pose_scale(root, Vector3.ONE)

	# Root is identity at the origin, so the child bone stays where it was.
	_skeleton.set_bone_parent(child_bone, root)

	EditorInterface.mark_scene_as_unsaved()
	print("Added '%s' as parent of '%s'." % [ROOT_NAME, _skeleton.get_bone_name(child_bone)])


func _cleanup() -> void:
	if is_instance_valid(_dialog):
		_dialog.queue_free()
	_dialog = null
	_picker = null
	_skeleton = null
