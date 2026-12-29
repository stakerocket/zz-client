extends SceneTree

## Headless load of the map editor scene.


func _init() -> void:
	var packed: PackedScene = load("res://scenes/map_editor.tscn")
	if packed == null:
		push_error("map_editor.tscn failed to load")
		quit(1)
		return
	var inst := packed.instantiate()
	if inst == null:
		push_error("map_editor instantiate failed")
		quit(1)
		return
	root.add_child(inst)
	await process_frame
	await process_frame
	var view = inst.get_node_or_null("View")
	var status = inst.get_node_or_null("SideScroll/Side/Status")
	var grid = inst.get_node_or_null("World/Grid")
	var cam = inst.get_node_or_null("Camera3D")
	if view == null or status == null or grid == null or cam == null:
		push_error("editor nodes missing")
		quit(1)
		return
	if view.get("doc") == null or view.doc.objects.size() < 1:
		push_error("default map not loaded")
		quit(1)
		return
	if absf(float(cam.size) - 17.0) > 0.01:
		push_error("camera size mismatch")
		quit(1)
		return
	var placed: String = view.doc.place_object("concrete_barrier", Vector2i(6, 6), 0)
	if placed != "":
		push_error("adjacent barrier place failed: %s" % placed)
		quit(1)
		return
	view.rebuild()
	var left_prop = grid.wall_prop_at(5, 6)
	var right_prop = grid.wall_prop_at(6, 6)
	if left_prop == null or right_prop == null or left_prop == right_prop:
		push_error("adjacent barriers share one mesh")
		quit(1)
		return
	if grid.wall_prop_at(4, 6) != left_prop:
		push_error("barrier footprint split across meshes")
		quit(1)
		return
	var from_cell := Vector2i(4, 6)
	var idx: int = view.doc.cell_object_index(from_cell.x, from_cell.y)
	if idx < 0:
		push_error("default barrier missing")
		quit(1)
		return
	var moved: String = view.doc.shift_object(idx, from_cell, Vector2i(6, 8))
	if moved != "":
		push_error("shift failed: %s" % moved)
		quit(1)
		return
	if view.doc.cell_object_index(6, 8) != idx or view.doc.cell_object_index(4, 6) >= 0:
		push_error("shift cells mismatch")
		quit(1)
		return
	var before_rot := int(view.doc.objects[idx].get("rot", 0))
	var rotated: String = view.doc.rotate_object(idx)
	if rotated != "":
		push_error("rotate failed: %s" % rotated)
		quit(1)
		return
	if int(view.doc.objects[idx].get("rot", 0)) == before_rot:
		push_error("rotate did not change rot")
		quit(1)
		return
	var before: int = view.doc.objects.size()
	inst._on_cell_pressed(Vector2i(10, 10))
	if view.doc.objects.size() != before:
		push_error("placed without left ctrl")
		quit(1)
		return
	view._left_ctrl = true
	inst._on_cell_hovered(Vector2i(12, 12))
	if str(view.preview_kind) != "concrete_barrier" or view.preview_cells.is_empty():
		push_error("left ctrl preview missing")
		quit(1)
		return
	var first_preview: Vector2i = view.preview_start
	view.hover = Vector2i(14, 14)
	inst._on_cell_hovered(Vector2i(14, 14))
	if view.preview_start != Vector2i(14, 14) or view.preview_start == first_preview:
		push_error("preview did not follow cursor")
		quit(1)
		return
	if view.doc.objects.size() != before:
		push_error("preview placed object")
		quit(1)
		return
	view.set_selected_object(-1)
	var occupied := Vector2i(-1, -1)
	if not view.doc.objects.is_empty():
		var cells: Array = view.doc.objects[0].get("cells", [])
		if not cells.is_empty():
			occupied = Vector2i(int(cells[0].x), int(cells[0].y))
	if occupied.x >= 0:
		inst._on_cell_pressed(occupied)
		if view.selected_object >= 0:
			push_error("ctrl click selected object")
			quit(1)
			return
	inst._on_cell_pressed(Vector2i(10, 10))
	if view.doc.objects.size() != before + 1:
		push_error("left ctrl place failed")
		quit(1)
		return
	if view.selected_object >= 0:
		push_error("place selected object")
		quit(1)
		return
	print("map editor load ok status=", status.text, " objects=", view.doc.objects.size(), " cam=", cam.size)
	quit(0)
