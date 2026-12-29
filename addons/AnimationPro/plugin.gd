@tool
extends EditorPlugin

const SKELETON_ROOT_BONE_ID := 9987
const SKELETON_ROOT_BONE_TITLE := "Generate Root Bone"
const ANIM_ROOT_BONE_ID := 9988
const ANIM_ROOT_BONE_TITLE := "Add Root Bone"
const ANIM_TRANSFORM_TRACK_ID := 9989
const ANIM_TRANSFORM_TRACK_TITLE := "Transform Track"

const AddRootBoneInSkeleton := preload("add_root_bone_in_skeleton.gd")
const AddRootBoneInAnimation := preload("add_root_bone_in_animation.gd")
const TransformTrackInAnimation := preload("transform_track_in_animtion.gd")

var _skeleton_popup: PopupMenu
var _edit_popup: PopupMenu
var _selected_skeleton: Skeleton3D


func _enter_tree() -> void:
	call_deferred("_hook_menus")


func _exit_tree() -> void:
	if is_instance_valid(_skeleton_popup):
		_disconnect_signal(_skeleton_popup.id_pressed, _on_skeleton_item_pressed)
		_disconnect_signal(_skeleton_popup.about_to_popup, _on_skeleton_about_to_popup)
	if is_instance_valid(_edit_popup):
		_disconnect_signal(_edit_popup.id_pressed, _on_animation_item_pressed)
		_disconnect_signal(_edit_popup.about_to_popup, _on_animation_about_to_popup)

	_skeleton_popup = null
	_edit_popup = null
	_selected_skeleton = null


func _handles(object: Object) -> bool:
	return object is Skeleton3D


func _edit(object: Object) -> void:
	_selected_skeleton = object as Skeleton3D
	call_deferred("_hook_menus")


# ---------- Menu discovery (runs until each menu is found, then is cached) ----------

func _hook_menus() -> void:
	_hook_skeleton_menu()
	_hook_animation_menu()


func _hook_skeleton_menu() -> void:
	if is_instance_valid(_skeleton_popup):
		return

	var button := _find_menu_button(get_editor_interface().get_base_control(), _is_skeleton_menu)
	if not button:
		return

	_skeleton_popup = button.get_popup()
	_connect_once(_skeleton_popup.id_pressed, _on_skeleton_item_pressed)
	_connect_once(_skeleton_popup.about_to_popup, _on_skeleton_about_to_popup)


func _hook_animation_menu() -> void:
	if is_instance_valid(_edit_popup):
		return

	var button := _find_menu_button(get_editor_interface().get_base_control(), _is_animation_edit_menu)
	if not button:
		return

	_edit_popup = button.get_popup()
	_connect_once(_edit_popup.id_pressed, _on_animation_item_pressed)
	_connect_once(_edit_popup.about_to_popup, _on_animation_about_to_popup)


func _find_menu_button(node: Node, matches: Callable, depth := 0) -> MenuButton:
	if depth > 25:
		return null

	if node is MenuButton and matches.call(node):
		return node

	for child in node.get_children():
		var found := _find_menu_button(child, matches, depth + 1)
		if found:
			return found

	return null


func _is_skeleton_menu(button: MenuButton) -> bool:
	if button.text == "Skeleton3D":
		return true
	var popup := button.get_popup()
	return popup != null and _popup_has_item_text(popup, "Create Physical Skeleton")


func _is_animation_edit_menu(button: MenuButton) -> bool:
	return button.text == "Edit"


# ---------- Skeleton menu ----------

func _on_skeleton_about_to_popup() -> void:
	if _has_item_id(_skeleton_popup, SKELETON_ROOT_BONE_ID):
		return
	_skeleton_popup.add_separator()
	_skeleton_popup.add_item(SKELETON_ROOT_BONE_TITLE, SKELETON_ROOT_BONE_ID)


func _on_skeleton_item_pressed(id: int) -> void:
	if id != SKELETON_ROOT_BONE_ID:
		return

	var skeleton := _resolve_skeleton()
	if not skeleton:
		push_error("No Skeleton3D selected.")
		return

	AddRootBoneInSkeleton.new().add_root_bone(skeleton)


func _resolve_skeleton() -> Skeleton3D:
	if is_instance_valid(_selected_skeleton):
		return _selected_skeleton
	for node in get_editor_interface().get_selection().get_selected_nodes():
		if node is Skeleton3D:
			return node
	return null


# ---------- Animation Edit menu ----------

func _on_animation_about_to_popup() -> void:
	if _has_item_id(_edit_popup, ANIM_ROOT_BONE_ID):
		return
	_edit_popup.add_separator()
	_edit_popup.add_item(ANIM_ROOT_BONE_TITLE, ANIM_ROOT_BONE_ID)
	_edit_popup.add_item(ANIM_TRANSFORM_TRACK_TITLE, ANIM_TRANSFORM_TRACK_ID)


func _on_animation_item_pressed(id: int) -> void:
	match id:
		ANIM_ROOT_BONE_ID:
			var animation := _get_current_animation()
			if not animation:
				push_error("Add Root Bone: No current animation found.")
				return
			AddRootBoneInAnimation.new().add_root_bone_in_animation(animation)

		ANIM_TRANSFORM_TRACK_ID:
			var animation := _get_current_animation()
			if not animation:
				push_error("Transform Track: No current animation found.")
				return
			TransformTrackInAnimation.new().open_animation(animation)


func _get_current_animation() -> Animation:
	var root := get_editor_interface().get_edited_scene_root()
	if not root:
		return null

	# Selected AnimationPlayers take priority, then every player in the scene.
	var players: Array[AnimationPlayer] = []
	for node in get_editor_interface().get_selection().get_selected_nodes():
		if node is AnimationPlayer:
			players.append(node)
	_collect_animation_players(root, players)

	for player in players:
		var animation := _get_player_animation(player)
		if animation:
			return animation
	return null


func _collect_animation_players(node: Node, out: Array[AnimationPlayer]) -> void:
	if node is AnimationPlayer:
		out.append(node)
	for child in node.get_children():
		_collect_animation_players(child, out)


func _get_player_animation(player: AnimationPlayer) -> Animation:
	var anim_name: String = player.assigned_animation
	if anim_name.is_empty():
		anim_name = player.current_animation
	if anim_name.is_empty() or not player.has_animation(anim_name):
		return null
	return player.get_animation(anim_name)


# ---------- Helpers ----------

func _connect_once(sig: Signal, callable: Callable) -> void:
	if not sig.is_connected(callable):
		sig.connect(callable)


func _disconnect_signal(sig: Signal, callable: Callable) -> void:
	if sig.is_connected(callable):
		sig.disconnect(callable)


func _has_item_id(popup: PopupMenu, id: int) -> bool:
	for i in popup.item_count:
		if popup.get_item_id(i) == id:
			return true
	return false


func _popup_has_item_text(popup: PopupMenu, text: String) -> bool:
	for i in popup.item_count:
		if popup.get_item_text(i) == text:
			return true
	return false
