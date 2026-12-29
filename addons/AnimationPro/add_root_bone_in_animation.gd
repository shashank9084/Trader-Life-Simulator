@tool
extends RefCounted


func add_root_bone_in_animation(animation: Animation) -> void:
	if not is_instance_valid(animation):
		push_error("Invalid Animation resource.")
		return

	print("================================")
	print("Generate Root Bone")
	print("Received Animation: ", animation)
	print("Animation Length: ", animation.length)
	print("Track Count: ", animation.get_track_count())
	print("================================")

	# Find the Hips position track to read from
	var hips_track := _find_hips_track(animation)
	if hips_track == -1:
		push_error("No Hips position track found.")
		return

	var root_path := _sibling_path(animation.track_get_path(hips_track), "Root")

	# Remove an old Root track so we don't end up with duplicates
	var existing_root := animation.find_track(root_path, Animation.TYPE_POSITION_3D)
	if existing_root != -1:
		animation.remove_track(existing_root)
		hips_track = _find_hips_track(animation)

	# Create the Root position track, matching Hips' interpolation settings
	var root_track := animation.add_track(Animation.TYPE_POSITION_3D)
	animation.track_set_path(root_track, root_path)
	animation.track_set_interpolation_type(root_track, animation.track_get_interpolation_type(hips_track))
	animation.track_set_interpolation_loop_wrap(root_track, animation.track_get_interpolation_loop_wrap(hips_track))

	# Move X and Z from Hips to Root, keeping only Y on Hips
	for key in animation.track_get_key_count(hips_track):
		var time := animation.track_get_key_time(hips_track, key)
		var transition := animation.track_get_key_transition(hips_track, key)
		var pos: Vector3 = animation.track_get_key_value(hips_track, key)

		animation.track_insert_key(root_track, time, Vector3(pos.x, 0.0, pos.z), transition)
		animation.track_set_key_value(hips_track, key, Vector3(0.0, pos.y, 0.0))

	print("Root track added. Hips track: ", hips_track, " Root track: ", root_track)


func _find_hips_track(animation: Animation) -> int:
	for i in animation.get_track_count():
		if animation.track_get_type(i) == Animation.TYPE_POSITION_3D \
				and animation.track_get_path(i).get_concatenated_subnames() == "Hips":
			return i
	return -1


# Builds the same node path as Hips but pointing at another bone,
# e.g. "%GeneralSkeleton:Hips" -> "%GeneralSkeleton:Root"
func _sibling_path(hips_path: NodePath, bone_name: String) -> NodePath:
	var s := str(hips_path)
	var colon := s.rfind(":")
	var prefix := s.substr(0, colon + 1) if colon != -1 else ""
	return NodePath(prefix + bone_name)