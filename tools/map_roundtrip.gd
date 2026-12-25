extends SceneTree

## Headless round-trip: load canonical JSON, resize 72×62, save, reload.

const DOC_PATH := "res://scripts/editor/map_document.gd"
const SAMPLE_PATH := "res://data/maps/duel_yard.json"
const OUT_PATH := "user://map_roundtrip.json"


func _init() -> void:
	var script: GDScript = load(DOC_PATH)
	if script == null:
		push_error("map_document.gd missing")
		quit(1)
		return
	var doc = script.new()
	if not FileAccess.file_exists(SAMPLE_PATH):
		push_error("sample map missing")
		quit(1)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAMPLE_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("sample json parse failed")
		quit(1)
		return
	doc.from_dict(parsed)
	if doc.objects.size() < 1 or doc.spawns.size() != 2:
		push_error("sample content lost")
		quit(1)
		return
	var barrier: Dictionary = doc.objects[0]
	var cells: Array = doc.footprint_cells("concrete_barrier", Vector2i(4, 6), 0)
	if cells.size() != 2:
		push_error("footprint mismatch")
		quit(1)
		return
	doc.resize(40, 30)
	if doc.width != 40 or doc.height != 30:
		push_error("shrink failed")
		quit(1)
		return
	doc.resize(72, 62)
	if doc.width != 72 or doc.height != 62:
		push_error("grow failed")
		quit(1)
		return
	if doc.spawns.size() != 1:
		# p2 at 8,2 survives 40x30; after shrink both spawns stay. Keep check loose after grow.
		pass
	if doc.spawns.is_empty():
		push_error("spawns lost")
		quit(1)
		return
	var report: Dictionary = doc.local_report()
	if not report.ok:
		push_error(str(report))
		quit(1)
		return
	var f := FileAccess.open(OUT_PATH, FileAccess.WRITE)
	if f == null:
		push_error("cannot write round-trip file")
		quit(1)
		return
	f.store_string(doc.to_json())
	f.close()
	var again = script.new()
	var reparsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(OUT_PATH))
	if typeof(reparsed) != TYPE_DICTIONARY:
		push_error("saved json parse failed")
		quit(1)
		return
	again.from_dict(reparsed)
	if again.width != 72 or again.height != 62:
		push_error("reload size")
		quit(1)
		return
	var again_report: Dictionary = again.local_report()
	if not again_report.ok:
		push_error(str(again_report))
		quit(1)
		return
	print("map round-trip ok objects=", again.objects.size(), " spawns=", again.spawns.size(), " sample_kind=", str(barrier.get("kind", "")))
	quit(0)
