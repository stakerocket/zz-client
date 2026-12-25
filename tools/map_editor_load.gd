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
	var canvas = inst.get_node_or_null("Root/Canvas")
	var status = inst.get_node_or_null("Root/SideScroll/Side/Status")
	if canvas == null or status == null:
		push_error("editor nodes missing")
		quit(1)
		return
	if canvas.doc == null or canvas.doc.objects.size() < 1 or canvas.doc.spawns.size() != 2:
		push_error("default map not loaded")
		quit(1)
		return
	print("map editor load ok status=", status.text, " objects=", canvas.doc.objects.size())
	quit(0)
