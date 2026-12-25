extends Control
class_name ZZMapCanvas

signal cell_pressed(cell: Vector2i, button: int)
signal cell_hovered(cell: Vector2i)

const HEX := 16.0

var doc: ZZMapDocument
var hover := Vector2i(-1, -1)
var selected := Vector2i(-1, -1)
var los_from := Vector2i(-1, -1)
var show_cover := true
var show_los := true
var show_spawns := true
var preview_cells: Array[Vector2i] = []

var _zoom := 1.0
var _pan := Vector2(40, 40)
var _panning := false
var _pan_last := Vector2.ZERO
var _bg_tex: Texture2D
var _bg_path := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true


func set_document(next: ZZMapDocument) -> void:
	doc = next
	_sync_background()
	queue_redraw()


func refresh_background() -> void:
	_sync_background()
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_at(mb.position, 1.1)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_at(mb.position, 1.0 / 1.1)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT:
			_panning = mb.pressed
			_pan_last = mb.position
			accept_event()
		elif mb.pressed and (mb.button_index == MOUSE_BUTTON_LEFT):
			var cell := _pick(mb.position)
			if cell.x >= 0:
				cell_pressed.emit(cell, mb.button_index)
			accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _panning:
			_pan += mm.position - _pan_last
			_pan_last = mm.position
			queue_redraw()
			accept_event()
		else:
			var cell := _pick(mm.position)
			if cell != hover:
				hover = cell
				cell_hovered.emit(cell)
				queue_redraw()


func _zoom_at(screen: Vector2, factor: float) -> void:
	var before := (screen - _pan) / _zoom
	_zoom = clampf(_zoom * factor, 0.25, 3.5)
	_pan = screen - before * _zoom
	queue_redraw()


func _hex_center(col: int, row: int) -> Vector2:
	var x := HEX * 1.5 * float(col)
	var y := HEX * sqrt(3.0) * (float(row) + 0.5 * float(col & 1))
	return _pan + Vector2(x, y) * _zoom


func _pick(screen: Vector2) -> Vector2i:
	if doc == null:
		return Vector2i(-1, -1)
	var local := (screen - _pan) / _zoom
	var q := (2.0 / 3.0 * local.x) / HEX
	var r := (-1.0 / 3.0 * local.x + sqrt(3.0) / 3.0 * local.y) / HEX
	var axial := _axial_round(q, r)
	var off := ZZLos.axial_to_offset(axial.x, axial.y)
	var seed := Vector2i(
		clampi(off.x, 0, doc.width - 1),
		clampi(off.y, 0, doc.height - 1)
	)
	var best := seed
	var best_d := _hex_center(seed.x, seed.y).distance_squared_to(screen)
	var seen := {"%d,%d" % [seed.x, seed.y]: true}
	var ring: Array = [seed]
	for _depth in 2:
		var next_ring: Array = []
		for cell in ring:
			var c: Vector2i = cell
			for d in ZZLos.NEIGHBOR_DIRS[c.x & 1]:
				var n: Vector2i = c + d
				if not doc.in_bounds(n.x, n.y):
					continue
				var nk := "%d,%d" % [n.x, n.y]
				if seen.has(nk):
					continue
				seen[nk] = true
				next_ring.append(n)
				var dd := _hex_center(n.x, n.y).distance_squared_to(screen)
				if dd < best_d:
					best_d = dd
					best = n
		ring = next_ring
	if best_d > (HEX * _zoom * 1.05) * (HEX * _zoom * 1.05):
		return Vector2i(-1, -1)
	if doc.in_bounds(best.x, best.y):
		return best
	return Vector2i(-1, -1)


func _axial_round(q: float, r: float) -> Vector2i:
	return ZZLos._cube_round(q, -q - r, r)


func _sync_background() -> void:
	if doc == null:
		_bg_tex = null
		_bg_path = ""
		return
	var path := str(doc.background.get("texture", ""))
	if path == _bg_path:
		return
	_bg_path = path
	_bg_tex = null
	if path != "" and ResourceLoader.exists(path):
		_bg_tex = load(path) as Texture2D


func _draw() -> void:
	if doc == null:
		return
	_sync_background()
	var bg := Color.from_string(str(doc.background.get("color", "#3a342c")), Color(0.23, 0.20, 0.17))
	draw_rect(Rect2(Vector2.ZERO, size), bg, true)
	if _bg_tex != null:
		var bind := str(doc.background.get("bind", "grid"))
		if bind == "stretch":
			draw_texture_rect(_bg_tex, Rect2(Vector2.ZERO, size), false, Color(1, 1, 1, 0.55))
		else:
			var origin := _hex_center(0, 0) - Vector2(HEX, HEX * sqrt(3.0) * 0.5) * _zoom
			var far := _hex_center(doc.width - 1, doc.height - 1) + Vector2(HEX, HEX * sqrt(3.0) * 0.5) * _zoom
			draw_texture_rect(_bg_tex, Rect2(origin, far - origin), false, Color(1, 1, 1, 0.55))
	var walls := doc.walls_dict()
	for row in doc.height:
		for col in doc.width:
			var center := _hex_center(col, row)
			var fill := Color(0.28, 0.26, 0.22, 0.72)
			var key := "%d,%d" % [col, row]
			if walls.has(key) and show_cover:
				fill = _cover_color(str(walls[key]))
			elif _surface_at(col, row) == "road":
				fill = Color(0.35, 0.34, 0.32, 0.85)
			elif _surface_at(col, row) == "rubble":
				fill = Color(0.40, 0.30, 0.22, 0.85)
			elif _surface_at(col, row) == "concrete":
				fill = Color(0.45, 0.45, 0.46, 0.85)
			_draw_hex(center, fill, Color(0.12, 0.11, 0.10, 0.9))
	for cell in preview_cells:
		_draw_hex(_hex_center(cell.x, cell.y), Color(0.85, 0.75, 0.35, 0.45), Color(0.95, 0.85, 0.4))
	if show_spawns:
		for sp in doc.spawns:
			var c := _hex_center(int(sp.x), int(sp.y))
			draw_circle(c, 5.0 * _zoom, Color(0.3, 0.85, 0.45))
			draw_string(ThemeDB.fallback_font, c + Vector2(6, -6), str(sp.id), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	if hover.x >= 0:
		_draw_hex(_hex_center(hover.x, hover.y), Color(1, 1, 1, 0.12), Color(0.95, 0.9, 0.6))
	if selected.x >= 0:
		_draw_hex(_hex_center(selected.x, selected.y), Color(0.4, 0.7, 1, 0.18), Color(0.5, 0.8, 1))
	if show_los and los_from.x >= 0 and hover.x >= 0:
		_draw_los(los_from, hover, walls)


func _surface_at(x: int, y: int) -> String:
	for s in doc.surfaces:
		if int(s.x) == x and int(s.y) == y:
			return str(s.kind)
	return "dirt"


func _cover_color(kind: String) -> Color:
	match kind:
		"concrete_barrier", "car", "half", "block":
			return Color(0.72, 0.58, 0.28, 0.92)
		"window":
			return Color(0.55, 0.7, 0.78, 0.92)
		_:
			return Color(0.45, 0.22, 0.18, 0.92)


func _draw_hex(center: Vector2, fill: Color, line: Color) -> void:
	var pts := PackedVector2Array()
	for i in 6:
		var a := deg_to_rad(60.0 * float(i))
		pts.append(center + Vector2(cos(a), sin(a)) * HEX * _zoom)
	draw_colored_polygon(pts, fill)
	pts.append(pts[0])
	draw_polyline(pts, line, 1.0)


func _draw_los(a: Vector2i, b: Vector2i, walls: Dictionary) -> void:
	var line := ZZLos.hex_line(a.x, a.y, b.x, b.y)
	var blocked := false
	for i in line.size():
		var c: Vector2i = line[i]
		if i > 0 and i < line.size() - 1 and walls.has("%d,%d" % [c.x, c.y]):
			var kind := str(walls["%d,%d" % [c.x, c.y]])
			if kind in ["concrete_barrier_wall", "shop_office", "full", "block_wall"]:
				blocked = true
		var col := Color(0.9, 0.25, 0.2) if blocked else Color(0.35, 0.9, 0.45)
		draw_circle(_hex_center(c.x, c.y), 3.0 * _zoom, col)
