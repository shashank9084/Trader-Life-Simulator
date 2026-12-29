@tool
extends EditorScript

# Replaces UV1 (ARRAY_TEX_UV) with UV2 (ARRAY_TEX_UV2) on every surface of
# the selected MeshInstance3D nodes. UV2 is cleared afterward.

func _run() -> void:
	var converted := 0
	for node in EditorInterface.get_selection().get_selected_nodes():
		if node is MeshInstance3D and _swap_uv(node):
			converted += 1
	print("UV1 <- UV2 applied to %d MeshInstance3D node(s)." % converted)


func _swap_uv(mi: MeshInstance3D) -> bool:
	var src: Mesh = mi.mesh
	if src == null:
		push_warning("%s has no mesh." % mi.name)
		return false

	var new_mesh := ArrayMesh.new()
	var changed := false

	for s in src.get_surface_count():
		var arrays: Array = src.surface_get_arrays(s)

		if arrays[Mesh.ARRAY_TEX_UV2] == null:
			push_warning("%s surface %d has no UV2; leaving it unchanged." % [mi.name, s])
		else:
			arrays[Mesh.ARRAY_TEX_UV] = arrays[Mesh.ARRAY_TEX_UV2]
			arrays[Mesh.ARRAY_TEX_UV2] = null
			changed = true

		new_mesh.add_surface_from_arrays(src.surface_get_primitive_type(s), arrays)
		new_mesh.surface_set_material(s, src.surface_get_material(s))

	if not changed:
		push_warning("%s: no surfaces had UV2." % mi.name)
		return false

	# Assigning a new mesh avoids modifying a shared mesh resource in place.
	mi.mesh = new_mesh
	return true
