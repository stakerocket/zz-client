extends RefCounted
class_name ZZMapDocument

const VERSION := 1
const LAYOUT := "flat_top_odd_q"
const MIN_SIZE := 4
const MAX_SIZE := 160

var id := "untitled"
var map_name := "Untitled"
var width := 72
var height := 62
var background := {
	"preset": "gas_station",
	"texture": "res://assets/maps/backgrounds/gas_station.jpg",
	"color": "#3a342c",
	"bind": "grid",
}
var surfaces: Array = []
var spawns: Array = []
var objects: Array = []
var unknown: Array = []

var _undo: Array = []
var _redo: Array = []


func snapshot() -> Dictionary:
	return to_dict().duplicate(true)


func push_undo() -> void:
	_undo.append(snapshot())
	if _undo.size() > 80:
		_undo.pop_front()
	_redo.clear()


func undo() -> bool:
	if _undo.is_empty():
		return false
	_redo.append(snapshot())
	from_dict(_undo.pop_back())
	return true


func abort_edit() -> void:
	if _undo.is_empty():
		return
	from_dict(_undo.pop_back())


func redo() -> bool:
	if _redo.is_empty():
		return false
	_undo.append(snapshot())
	from_dict(_redo.pop_back())
	return true


func resize(new_w: int, new_h: int) -> Array:
	new_w = clampi(new_w, MIN_SIZE, MAX_SIZE)
	new_h = clampi(new_h, MIN_SIZE, MAX_SIZE)
	var notes: Array = []
	var kept_obj: Array = []
	for obj in objects:
		var keep := true
		for c in obj.get("cells", []):
			if not in_bounds(int(c.x), int(c.y), new_w, new_h):
				keep = false
				break
		if keep:
			kept_obj.append(obj)
		else:
			notes.append("Объект %s обрезан краем" % str(obj.get("kind", "")))
	var kept_spawn: Array = []
	for sp in spawns:
		if in_bounds(int(sp.x), int(sp.y), new_w, new_h):
			kept_spawn.append(sp)
		else:
			notes.append("Спавн %s обрезан краем" % str(sp.get("id", "")))
	var kept_surf: Array = []
	for s in surfaces:
		if in_bounds(int(s.x), int(s.y), new_w, new_h):
			kept_surf.append(s)
	width = new_w
	height = new_h
	objects = kept_obj
	spawns = kept_spawn
	surfaces = kept_surf
	return notes


func in_bounds(x: int, y: int, w: int = -1, h: int = -1) -> bool:
	if w < 0:
		w = width
	if h < 0:
		h = height
	return x >= 0 and y >= 0 and x < w and y < h


func cell_object_index(x: int, y: int) -> int:
	for i in objects.size():
		for c in objects[i].get("cells", []):
			if int(c.x) == x and int(c.y) == y:
				return i
	return -1


func erase_at(x: int, y: int) -> bool:
	var idx := cell_object_index(x, y)
	if idx >= 0:
		objects.remove_at(idx)
		return true
	for i in spawns.size():
		if int(spawns[i].x) == x and int(spawns[i].y) == y:
			spawns.remove_at(i)
			return true
	for i in surfaces.size():
		if int(surfaces[i].x) == x and int(surfaces[i].y) == y:
			surfaces.remove_at(i)
			return true
	return false


func place_spawn(spawn_id: String, x: int, y: int) -> String:
	if not in_bounds(x, y):
		return "Спавн вне карты"
	if cell_object_index(x, y) >= 0:
		return "Спавн на объекте"
	for i in spawns.size():
		if str(spawns[i].id) == spawn_id:
			spawns[i] = {"id": spawn_id, "x": x, "y": y}
			return ""
		if int(spawns[i].x) == x and int(spawns[i].y) == y:
			return "Клетка спавна занята"
	spawns.append({"id": spawn_id, "x": x, "y": y})
	return ""


func place_surface(kind: String, x: int, y: int) -> void:
	if not in_bounds(x, y):
		return
	for i in surfaces.size():
		if int(surfaces[i].x) == x and int(surfaces[i].y) == y:
			if kind == "dirt":
				surfaces.remove_at(i)
			else:
				surfaces[i] = {"x": x, "y": y, "kind": kind}
			return
	if kind != "dirt":
		surfaces.append({"x": x, "y": y, "kind": kind})


func place_object(kind: String, start: Vector2i, rot: int) -> String:
	var cells := footprint_cells(kind, start, rot)
	if cells.is_empty():
		return "Объект не помещается"
	for c in cells:
		if cell_object_index(c.x, c.y) >= 0:
			return "Клетка занята"
		for sp in spawns:
			if int(sp.x) == c.x and int(sp.y) == c.y:
				return "Клетка занята спавном"
	var packed: Array = []
	for c in cells:
		packed.append({"x": c.x, "y": c.y})
	packed.sort_custom(func(a, b):
		if int(a.x) != int(b.x):
			return int(a.x) < int(b.x)
		return int(a.y) < int(b.y)
	)
	objects.append({"kind": kind, "rot": posmod(rot, 6), "cells": packed})
	return ""


func footprint_size(kind: String) -> int:
	match kind:
		"car":
			return 10
		"shop_office":
			return 60
		"window":
			return 1
		_:
			return 2


func footprint_cells(kind: String, start: Vector2i, rot: int) -> Array[Vector2i]:
	var length := 2
	var width_n := 1
	match kind:
		"car":
			length = 5
			width_n = 2
		"shop_office":
			length = 10
			width_n = 6
		"window":
			length = 1
			width_n = 1
	var steps := [[1, 0], [1, -1], [0, -1], [-1, 0], [-1, 1], [0, 1]]
	var dir := posmod(rot, 6)
	var step_l: Array = steps[dir]
	var step_w: Array = steps[(dir + 1) % 6]
	var axial := ZZLos.offset_to_axial(start.x, start.y)
	var out: Array[Vector2i] = []
	var seen := {}
	for i in length:
		for j in width_n:
			var q := axial.x + int(step_l[0]) * i + int(step_w[0]) * j
			var r := axial.y + int(step_l[1]) * i + int(step_w[1]) * j
			var off := ZZLos.axial_to_offset(q, r)
			if not in_bounds(off.x, off.y):
				return []
			var key := "%d,%d" % [off.x, off.y]
			if seen.has(key):
				return []
			seen[key] = true
			out.append(off)
	return out


func walls_dict() -> Dictionary:
	var walls := {}
	for obj in objects:
		for c in obj.get("cells", []):
			walls[ZZLos.wall_key(int(c.x), int(c.y))] = str(obj.get("kind", ""))
	return walls


func to_dict() -> Dictionary:
	var objs: Array = objects.duplicate(true)
	var sps: Array = spawns.duplicate(true)
	var surfs: Array = surfaces.duplicate(true)
	for obj in objs:
		var cells: Array = obj.get("cells", [])
		cells.sort_custom(func(a, b):
			if int(a.x) != int(b.x):
				return int(a.x) < int(b.x)
			return int(a.y) < int(b.y)
		)
		obj["cells"] = cells
	objs.sort_custom(func(a, b):
		if str(a.kind) != str(b.kind):
			return str(a.kind) < str(b.kind)
		var ac: Dictionary = a.cells[0] if a.cells.size() > 0 else {"x": 0, "y": 0}
		var bc: Dictionary = b.cells[0] if b.cells.size() > 0 else {"x": 0, "y": 0}
		if int(ac.x) != int(bc.x):
			return int(ac.x) < int(bc.x)
		if int(ac.y) != int(bc.y):
			return int(ac.y) < int(bc.y)
		return int(a.get("rot", 0)) < int(b.get("rot", 0))
	)
	sps.sort_custom(func(a, b): return str(a.id) < str(b.id))
	surfs.sort_custom(func(a, b):
		if int(a.y) != int(b.y):
			return int(a.y) < int(b.y)
		return int(a.x) < int(b.x)
	)
	var out := {
		"version": VERSION,
		"id": id,
		"name": map_name,
		"grid": {"width": width, "height": height, "layout": LAYOUT},
		"background": background.duplicate(true),
		"spawns": sps,
		"objects": objs,
	}
	if not surfs.is_empty():
		out["surfaces"] = surfs
	return out


func to_json() -> String:
	return JSON.stringify(to_dict(), "  ")


func from_dict(data: Dictionary) -> Array:
	unknown.clear()
	var notes: Array = []
	if data.has("walls") and not data.has("objects"):
		notes.append("Снимок walls преобразован в объекты")
		data = _migrate_walls(data)
	id = str(data.get("id", "untitled"))
	map_name = str(data.get("name", "Untitled"))
	var grid: Dictionary = data.get("grid", {})
	width = clampi(int(grid.get("width", data.get("grid_w", 72))), MIN_SIZE, MAX_SIZE)
	height = clampi(int(grid.get("height", data.get("grid_h", 62))), MIN_SIZE, MAX_SIZE)
	var bg: Dictionary = data.get("background", {})
	background = {
		"preset": str(bg.get("preset", "gas_station")),
		"texture": str(bg.get("texture", "res://assets/maps/backgrounds/gas_station.jpg")),
		"color": str(bg.get("color", "#3a342c")),
		"bind": str(bg.get("bind", "grid")),
	}
	surfaces = []
	for s in data.get("surfaces", []):
		surfaces.append({"x": int(s.x), "y": int(s.y), "kind": str(s.kind)})
	spawns = []
	for sp in data.get("spawns", []):
		spawns.append({"id": str(sp.id), "x": int(sp.x), "y": int(sp.y)})
	objects = []
	for obj in data.get("objects", []):
		var kind := str(obj.get("kind", ""))
		var canon := canonical_kind(kind)
		if canon == "":
			unknown.append(kind)
			notes.append("Неизвестный объект: %s" % kind)
		var cells: Array = []
		for c in obj.get("cells", []):
			cells.append({"x": int(c.x), "y": int(c.y)})
		objects.append({"kind": canon if canon != "" else kind, "rot": int(obj.get("rot", 0)), "cells": cells})
	return notes


func canonical_kind(kind: String) -> String:
	match kind:
		"concrete_barrier", "half", "block":
			return "concrete_barrier"
		"concrete_barrier_wall", "full", "block_wall":
			return "concrete_barrier_wall"
		"car", "shop_office", "window":
			return kind
		_:
			return ""


func _migrate_walls(data: Dictionary) -> Dictionary:
	var objs: Array = []
	for w in data.get("walls", []):
		objs.append({"kind": str(w.get("kind", "")), "rot": 0, "cells": [{"x": int(w.x), "y": int(w.y)}]})
	return {
		"version": 1,
		"id": str(data.get("id", "migrated")),
		"name": str(data.get("name", "Migrated")),
		"grid": {
			"width": int(data.get("grid_w", data.get("grid", 72))),
			"height": int(data.get("grid_h", 62)),
			"layout": LAYOUT,
		},
		"background": background,
		"spawns": data.get("spawns", []),
		"objects": objs,
	}


func local_report() -> Dictionary:
	var errors: Array = []
	var occupied := {}
	for obj in objects:
		var kind := str(obj.kind)
		if canonical_kind(kind) == "":
			errors.append("Неизвестный объект %s" % kind)
		else:
			var want := footprint_size(canonical_kind(kind))
			if obj.cells.size() != want:
				errors.append("%s занимает %d клеток, нужно %d" % [kind, obj.cells.size(), want])
		for c in obj.cells:
			var key := "%d,%d" % [int(c.x), int(c.y)]
			if not in_bounds(int(c.x), int(c.y)):
				errors.append("Клетка %s вне карты" % key)
			elif occupied.has(key):
				errors.append("Коллизия на %s" % key)
			occupied[key] = kind
	for sp in spawns:
		var key := "%d,%d" % [int(sp.x), int(sp.y)]
		if not in_bounds(int(sp.x), int(sp.y)):
			errors.append("Спавн %s вне карты" % str(sp.id))
		elif occupied.has(key):
			errors.append("Спавн %s на объекте" % str(sp.id))
	return {"ok": errors.is_empty() and unknown.is_empty(), "errors": errors, "unknown": unknown.duplicate()}
