extends SceneTree

## CLI:
## godot --path client --script res://tools/diagnose_unit_mesh.gd
## Optional: ZZ_UNIT_MESH=res://assets/units/rider/rider.glb

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var path := OS.get_environment("ZZ_UNIT_MESH")
	if path == "":
		path = "res://assets/units/rider/rider.glb"
	var packed: PackedScene = load(path)
	if packed == null:
		push_error("Cannot load " + path)
		quit(1)
		return

	var model: Node3D = packed.instantiate()
	root.add_child(model)
	await process_frame

	print("mesh=", path)
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	print("mesh_instances=", meshes.size())
	for node in meshes:
		var mi := node as MeshInstance3D
		var mesh := mi.mesh
		if mesh == null:
			print(mi.name, " mesh=null")
			continue
		print(mi.name, " surfaces=", mesh.get_surface_count(), " blend_shapes=", mesh.get_blend_shape_count())
		for si in mesh.get_surface_count():
			var arrays: Array = mesh.surface_get_arrays(si)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var tris := idx.size() / 3 if idx.size() > 0 else verts.size() / 3
			print("  surface ", si, " verts=", verts.size(), " normals=", norms.size(), " tris=", tris)
			if norms.is_empty():
				print("  WARN: surface has no normals")
			elif norms.size() != verts.size():
				print("  WARN: normal count differs from vertex count")
			var mat := mi.get_active_material(si)
			if mat is BaseMaterial3D:
				var bm := mat as BaseMaterial3D
				print("  material normal_enabled=", bm.normal_enabled, " normal_scale=", bm.normal_scale, " cull=", bm.cull_mode)
				if bm.normal_texture != null:
					print("  normal_texture=", bm.normal_texture.resource_path)
			else:
				print("  material=", mat)

	var skel := _find_skeleton(model)
	if skel == null:
		print("WARN: no Skeleton3D")
	else:
		print("bones=", skel.get_bone_count())
	var anim := _find_anim(model)
	if anim == null:
		print("WARN: no AnimationPlayer")
	else:
		print("clips=", anim.get_animation_list().size())
	quit()


func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n as Skeleton3D
	for c in n.get_children():
		var found := _find_skeleton(c)
		if found != null:
			return found
	return null


func _find_anim(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n as AnimationPlayer
	for c in n.get_children():
		var found := _find_anim(c)
		if found != null:
			return found
	return null
