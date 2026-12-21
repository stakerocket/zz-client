extends Node2D
class_name ZZGridView

## Rectangular hex map: offset col/row (x/y), flat-top odd-q — same as server (Fallout-style).
## GRID_* filled only from server `grid_w`/`grid_h` via set_map_size (0 = not ready).
## World plane is XY (Y down).
static var GRID_COLS := 0
static var GRID_ROWS := 0
const HEX_SIZE := 40.0 ## center → vertex, pixels (pre-squash)
## Dimetric 2:1: hex bbox width = 2 × height (Fallout-style ground).
const DIMETRIC_Y_SCALE := 0.57735026919 ## 1/√3 — same as ZZBattleCameraRig
const HEX_TILE_W := HEX_SIZE * 2.0
const HEX_TILE_H := HEX_TILE_W / 2.0
const GROUND_TEX_PATH := "res://assets/maps/bg.jpg"
const HEX_TEX_PATH := "res://assets/battle/hex_80x40.png"
const COVER_LOW_TEX_PATH := "res://assets/battle/cover_low_80x50.png"
const COVER_HIGH_TEX_PATH := "res://assets/battle/cover_high_80x110.png"
const CONCRETE_BARRIER_SCENE := preload("res://scenes/props/concrete_barrier.tscn")
## Editor / runtime snap guidance: half of the 80×40 dimetric tile.
const SNAP_PX := Vector2(40.0, 20.0)

signal tile_clicked(grid_pos: Vector2i)
signal tile_hovered(grid_pos: Vector2i)

var _highlight: Vector2i = Vector2i(-1, -1)
var _walls: Dictionary = {} # "x,y" -> kind string
var _path_cells: Array = [] # Vector2i including start
var _path_ap: int = 0
var _path_affordable_ap: int = 0
var _path_affordable_steps: int = 0
var _reach_cells: Array = [] # Vector2i affordable move targets
var _range_cells: Array = [] # Vector2i weapon range wash
var _hover_cell: Vector2i = Vector2i(-1, -1)
var _last_hover_emit: Vector2i = Vector2i(-999, -999)

var _overlay_root: Node2D
var _props_root: Node2D
var _ground: Sprite2D
var _path_label: Label
var _ground_layer: Node2D
var _hex_overlay: Node2D
var _entities: Node2D
var _fx_layer: Node2D
var _hex_floor: Node2D
var _void_mask: Node2D
var _mask_top: Polygon2D
var _mask_bottom: Polygon2D
var _mask_left: Polygon2D
var _mask_right: Polygon2D
var _col_path := Color(0.55, 0.78, 0.42, 0.28)
var _col_range := Color(0.85, 0.45, 0.38, 0.16)
var _col_hl := Color(0.55, 0.78, 0.40, 0.34)
var _col_block := Color(0.06, 0.05, 0.05, 0.62)
var _col_own_outline := Color(0.35, 0.78, 1.0, 1.0)
var _col_enemy_outline := Color(0.95, 0.28, 0.22, 1.0)
var _hex_wash_pts: PackedVector2Array
var _hex_outline_outer: PackedVector2Array
var _hex_outline_inner: PackedVector2Array
var _built := false
var _obstacle_clear_on := false ## Space: hide props, dark wash on wall cells
var _own_cell: Vector2i = Vector2i(-1, -1)
var _enemy_cells: Array = [] # Vector2i
var _outlines_root: Node2D
## Optional: screen → unit hex (so aim works on torso/head, not only feet).
var unit_cell_pick: Callable

const PROP_FIT := 0.64
const PROP_FIT_CAR := 0.85


func _ready() -> void:
	const HEX_OVERLAY_R := HEX_SIZE * 0.95
	const HEX_OUTLINE_R := HEX_SIZE * 0.94
	_hex_wash_pts = _hex_ring(HEX_OVERLAY_R)
	_hex_outline_outer = _hex_ring(HEX_OUTLINE_R)
	_hex_outline_inner = _hex_ring(HEX_OUTLINE_R * 0.88)
	_ensure_arena_layers()
	_ensure_void_mask()
	_ground = Sprite2D.new()
	_ground.name = "DirtBed"
	_ground.centered = true
	_ground.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ground_layer.add_child(_ground)
	_hex_floor = Node2D.new()
	_hex_floor.name = "HexFloor"
	_ground_layer.add_child(_hex_floor)
	_overlay_root = Node2D.new()
	_overlay_root.name = "Overlay"
	_hex_overlay.add_child(_overlay_root)
	_outlines_root = Node2D.new()
	_outlines_root.name = "UnitOutlines"
	_hex_overlay.add_child(_outlines_root)
	## Direct children of EntitiesYSort so units and standing cover share one Y-sort.
	_props_root = _entities
	_path_label = Label.new()
	_path_label.add_theme_font_size_override("font_size", 16)
	_path_label.add_theme_color_override("font_outline_color", Color(0.05, 0.08, 0.04, 0.9))
	_path_label.add_theme_constant_override("outline_size", 4)
	_path_label.visible = false
	_path_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_layer.add_child(_path_label)
	_rebuild_floor()
	_built = true


func _ensure_arena_layers() -> void:
	add_to_group("combat_arena")
	y_sort_enabled = false
	_ground_layer = _ensure_layer("GroundLayer", false)
	_drop_legacy_shadows_layer()
	_hex_overlay = _ensure_layer("HexOverlay", false)
	_entities = _ensure_layer("EntitiesYSort", true)
	_fx_layer = _ensure_layer("FXLayer", false)
	move_child(_ground_layer, 0)
	move_child(_hex_overlay, 1)
	move_child(_entities, 2)
	move_child(_fx_layer, 3)
	var units_node := get_node_or_null("Units") as Node2D
	if units_node == null:
		units_node = get_node_or_null("EntitiesYSort/Units") as Node2D
	if units_node != null and units_node.get_parent() != _entities:
		units_node.reparent(_entities)
	var props_node := get_node_or_null("Props") as Node2D
	if props_node != null and props_node.get_parent() != _entities:
		props_node.reparent(_entities)


func _ensure_layer(layer_name: String, ysort: bool) -> Node2D:
	var layer := get_node_or_null(layer_name) as Node2D
	if layer == null:
		layer = Node2D.new()
		layer.name = layer_name
		add_child(layer)
	layer.y_sort_enabled = ysort
	return layer


func _ensure_void_mask() -> void:
	if _ground_layer == null:
		return
	_void_mask = _ground_layer.get_node_or_null("TopVoidMask") as Node2D
	if _void_mask == null:
		_void_mask = Node2D.new()
		_void_mask.name = "TopVoidMask"
		_ground_layer.add_child(_void_mask)
	_ground_layer.move_child(_void_mask, 0)
	_mask_top = _make_mask_poly("Top")
	_mask_bottom = _make_mask_poly("Bottom")
	_mask_left = _make_mask_poly("Left")
	_mask_right = _make_mask_poly("Right")


func _make_mask_poly(poly_name: String) -> Polygon2D:
	var existing := _void_mask.get_node_or_null(poly_name) as Polygon2D
	if existing != null:
		return existing
	var poly := Polygon2D.new()
	poly.name = poly_name
	poly.color = Color(0, 0, 0, 1)
	_void_mask.add_child(poly)
	return poly


func _set_mask_rect(poly: Polygon2D, rect: Rect2) -> void:
	if poly == null:
		return
	if rect.size.x <= 0.5 or rect.size.y <= 0.5:
		poly.visible = false
		return
	poly.visible = true
	poly.polygon = PackedVector2Array([
		rect.position,
		Vector2(rect.end.x, rect.position.y),
		rect.end,
		Vector2(rect.position.x, rect.end.y),
	])


func sync_void_mask(view: Rect2) -> void:
	## Black void around GroundLayer. Sits under dirt/units so crowns and clicks stay visible.
	if _void_mask == null:
		return
	var ground := ground_world_rect()
	if ground.size.x < 1.0 or view.size.x < 1.0:
		_void_mask.visible = false
		return
	_void_mask.visible = true
	var view_top := view.position.y
	var view_bottom := view.end.y
	var view_left := view.position.x
	var view_right := view.end.x
	_set_mask_rect(_mask_top, Rect2(
		Vector2(view_left, view_top),
		Vector2(view.size.x, maxf(0.0, ground.position.y - view_top))
	))
	_set_mask_rect(_mask_bottom, Rect2(
		Vector2(view_left, ground.end.y),
		Vector2(view.size.x, maxf(0.0, view_bottom - ground.end.y))
	))
	var mid_top := maxf(view_top, ground.position.y)
	var mid_bottom := minf(view_bottom, ground.end.y)
	var mid_h := maxf(0.0, mid_bottom - mid_top)
	_set_mask_rect(_mask_left, Rect2(
		Vector2(view_left, mid_top),
		Vector2(maxf(0.0, ground.position.x - view_left), mid_h)
	))
	_set_mask_rect(_mask_right, Rect2(
		Vector2(ground.end.x, mid_top),
		Vector2(maxf(0.0, view_right - ground.end.x), mid_h)
	))


func fx_layer() -> Node2D:
	return _fx_layer


func props_layer() -> Node2D:
	return _props_root


func entities_layer() -> Node2D:
	return _entities


func _props_parent() -> Node2D:
	return _props_root if _props_root != null else self


func grid_to_world(col: int, row: int) -> Vector2:
	## Flat-top odd-q, then dimetric Y squash (2:1 bbox).
	var x := HEX_SIZE * 1.5 * float(col)
	var y := HEX_SIZE * sqrt(3.0) * (float(row) + 0.5 * float(col & 1))
	return Vector2(x, y * DIMETRIC_Y_SCALE)


func world_to_grid(world: Vector2) -> Vector2i:
	if GRID_COLS < 1 or GRID_ROWS < 1:
		return Vector2i(-1, -1)
	## Unsquash Y, then flat-top inverse (redblobgames).
	var uy := world.y / DIMETRIC_Y_SCALE
	var q := (2.0 / 3.0 * world.x) / HEX_SIZE
	var r := (-1.0 / 3.0 * world.x + sqrt(3.0) / 3.0 * uy) / HEX_SIZE
	var axial := _axial_round(q, r)
	var approx := _axial_to_offset(axial.x, axial.y)
	var seed := Vector2i(
		clampi(approx.x, 0, GRID_COLS - 1),
		clampi(approx.y, 0, GRID_ROWS - 1)
	)
	var best := seed
	var best_d := _flat_dist_sq(grid_to_world(seed.x, seed.y), world)
	var seen: Dictionary = {ZZLos.wall_key(seed.x, seed.y): true}
	var ring: Array = [seed]
	for _depth in 2:
		var next_ring: Array = []
		for cell in ring:
			var c: Vector2i = cell
			for d in ZZLos.NEIGHBOR_DIRS[c.x & 1]:
				var n: Vector2i = c + d
				if not in_bounds(n):
					continue
				var nk := ZZLos.wall_key(n.x, n.y)
				if seen.has(nk):
					continue
				seen[nk] = true
				next_ring.append(n)
				var dd := _flat_dist_sq(grid_to_world(n.x, n.y), world)
				if dd < best_d:
					best_d = dd
					best = n
		ring = next_ring
	return best


func map_xz_bounds() -> Rect2:
	## Inclusive XY bounds covering border hex vertices (for camera + picking).
	if GRID_COLS < 1 or GRID_ROWS < 1:
		return Rect2()
	var min_x := INF
	var max_x := -INF
	var min_y := INF
	var max_y := -INF
	for c in [
		grid_to_world(0, 0),
		grid_to_world(GRID_COLS - 1, 0),
		grid_to_world(0, GRID_ROWS - 1),
		grid_to_world(GRID_COLS - 1, GRID_ROWS - 1),
		grid_to_world(0, 1),
		grid_to_world(GRID_COLS - 1, 1),
	]:
		min_x = minf(min_x, c.x)
		max_x = maxf(max_x, c.x)
		min_y = minf(min_y, c.y)
		max_y = maxf(max_y, c.y)
	var pad := HEX_TILE_W * 0.5
	return Rect2(
		Vector2(min_x - pad, min_y - pad),
		Vector2((max_x - min_x) + pad * 2.0, (max_y - min_y) + pad * 2.0)
	)


static func in_bounds(c: Vector2i) -> bool:
	return GRID_COLS > 0 and GRID_ROWS > 0 and c.x >= 0 and c.y >= 0 and c.x < GRID_COLS and c.y < GRID_ROWS


func set_map_size(cols: int, rows: int) -> void:
	## Only call with server `grid_w` / `grid_h` (or legacy `grid`).
	if cols < 1 or rows < 1:
		return
	if cols == GRID_COLS and rows == GRID_ROWS and _ground != null and _ground.texture != null:
		return
	GRID_COLS = cols
	GRID_ROWS = rows
	_rebuild_ground_bed()


func map_center() -> Vector2:
	if GRID_COLS < 1 or GRID_ROWS < 1:
		return Vector2.ZERO
	var a := grid_to_world(0, 0)
	var b := grid_to_world(GRID_COLS - 1, GRID_ROWS - 1)
	return (a + b) * 0.5


func map_extents() -> Vector2:
	## Half-size of map AABB.
	var half := Vector2.ZERO
	if GRID_COLS < 1 or GRID_ROWS < 1:
		return half
	var min_x := INF
	var max_x := -INF
	var min_y := INF
	var max_y := -INF
	for c in [
		grid_to_world(0, 0),
		grid_to_world(GRID_COLS - 1, 0),
		grid_to_world(0, GRID_ROWS - 1),
		grid_to_world(GRID_COLS - 1, GRID_ROWS - 1),
	]:
		min_x = minf(min_x, c.x)
		max_x = maxf(max_x, c.x)
		min_y = minf(min_y, c.y)
		max_y = maxf(max_y, c.y)
	half.x = (max_x - min_x) * 0.5 + HEX_TILE_W * 0.75
	half.y = (max_y - min_y) * 0.5 + HEX_TILE_H * 0.75
	return half


func map_pixel_size() -> Vector2:
	var e := map_extents()
	return Vector2(e.x * 2.0, e.y * 2.0)


func ground_plane_size() -> Vector2:
	var e := map_extents()
	return Vector2(e.x * 2.0, e.y * 2.0)


func ground_world_rect() -> Rect2:
	## GroundLayer DirtBed AABB in world space.
	var size := ground_plane_size()
	if size.x < 1.0 or size.y < 1.0:
		return Rect2()
	var center := map_center()
	return Rect2(center - size * 0.5, size)


func ground_texel_size() -> Vector2i:
	if _ground != null and _ground.texture != null:
		var t := _ground.texture
		return Vector2i(t.get_width(), t.get_height())
	return Vector2i(4096, 4096)


func is_hex_neighbor(a: Vector2i, b: Vector2i) -> bool:
	return ZZLos.is_hex_neighbor(a.x, a.y, b.x, b.y)


func set_highlight(pos: Vector2i) -> void:
	_highlight = pos
	_rebuild_overlay()


func set_unit_outlines(own: Vector2i, enemies: Array) -> void:
	_own_cell = own
	_enemy_cells = enemies.duplicate()
	_rebuild_unit_outlines()


func clear_unit_outlines() -> void:
	_own_cell = Vector2i(-1, -1)
	_enemy_cells.clear()
	_rebuild_unit_outlines()


func set_path_preview(cells: Array, ap_cost: int, affordable_steps: int = -1, affordable_ap: int = -1) -> void:
	_path_cells = cells.duplicate()
	_path_ap = ap_cost
	if affordable_steps < 0:
		_path_affordable_steps = maxi(0, _path_cells.size() - 1)
	else:
		_path_affordable_steps = clampi(affordable_steps, 0, maxi(0, _path_cells.size() - 1))
	if affordable_ap < 0:
		_path_affordable_ap = ap_cost
	else:
		_path_affordable_ap = affordable_ap
	_rebuild_overlay()
	_update_path_label()


func clear_path_preview() -> void:
	if _path_cells.is_empty() and _path_ap == 0:
		return
	_path_cells.clear()
	_path_ap = 0
	_path_affordable_ap = 0
	_path_affordable_steps = 0
	_rebuild_overlay()
	_update_path_label()


func set_reach_preview(_cells: Array) -> void:
	## Reach wash disabled — keep path / highlight / Ctrl range only.
	if not _reach_cells.is_empty():
		_reach_cells.clear()
		_rebuild_overlay()


func clear_reach_preview() -> void:
	if _reach_cells.is_empty():
		return
	_reach_cells.clear()
	_rebuild_overlay()


func set_range_preview(cells: Array) -> void:
	_range_cells = cells.duplicate()
	_rebuild_overlay()


func clear_range_preview() -> void:
	if _range_cells.is_empty():
		return
	_range_cells.clear()
	_rebuild_overlay()


func set_obstacle_clear(on: bool) -> void:
	## Hold Space: hide cover props; dark wash on every blocked hex. Units stay visible.
	if on == _obstacle_clear_on:
		return
	_obstacle_clear_on = on
	if _props_root != null:
		for child in _props_root.get_children():
			if child.has_meta("zz_prop"):
				child.visible = not on
	_rebuild_overlay()


func clear_obstacle_clear() -> void:
	set_obstacle_clear(false)


func update_occlusion_fade(_cam = null, _unit_feet: Array = []) -> void:
	## 2D uses y-sort; kept so old callers stay valid.
	pass


func set_walls(list: Array) -> void:
	_walls.clear()
	for w in list:
		if typeof(w) != TYPE_DICTIONARY:
			continue
		var wd: Dictionary = w
		var kind := str(wd.get("kind", "block_wall"))
		if kind == "":
			kind = "block_wall"
		_walls[ZZLos.wall_key(int(wd.get("x", 0)), int(wd.get("y", 0)))] = kind
	_rebuild_walls()
	if _obstacle_clear_on:
		_rebuild_overlay()


func clear_walls() -> void:
	_walls.clear()
	_rebuild_walls()
	if _obstacle_clear_on:
		_rebuild_overlay()


func has_wall(x: int, y: int) -> bool:
	return _walls.has(ZZLos.wall_key(x, y))


func wall_kind(x: int, y: int) -> String:
	return str(_walls.get(ZZLos.wall_key(x, y), ""))


func walls_dict() -> Dictionary:
	return _walls


func screen_to_ground(screen_pos: Vector2) -> Vector2:
	var vp := get_viewport()
	if vp == null:
		return Vector2.ZERO
	return vp.get_canvas_transform().affine_inverse() * screen_pos


func _flat_dist_sq(a: Vector2, b: Vector2) -> float:
	return a.distance_squared_to(b)


func _axial_to_offset(q: int, r: int) -> Vector2i:
	return ZZLos.axial_to_offset(q, r)


func _axial_round(fq: float, fr: float) -> Vector2i:
	var fx := fq
	var fz := fr
	var fy := -fx - fz
	var rx := int(round(fx))
	var ry := int(round(fy))
	var rz := int(round(fz))
	var x_diff := absf(float(rx) - fx)
	var y_diff := absf(float(ry) - fy)
	var z_diff := absf(float(rz) - fz)
	if x_diff > y_diff and x_diff > z_diff:
		rx = -ry - rz
	elif y_diff > z_diff:
		ry = -rx - rz
	else:
		rz = -rx - ry
	return Vector2i(rx, rz)


func _hex_ring(size: float) -> PackedVector2Array:
	## Flat-top hex, Y squashed to dimetric 2:1.
	var pts := PackedVector2Array()
	for i in 6:
		var angle := deg_to_rad(60.0 * float(i))
		pts.append(Vector2(cos(angle) * size, sin(angle) * size * DIMETRIC_Y_SCALE))
	return pts


func _rebuild_unit_outlines() -> void:
	if _outlines_root == null:
		return
	for c in _outlines_root.get_children():
		_outlines_root.remove_child(c)
		c.free()
	if _own_cell.x >= 0:
		_spawn_unit_pad(_own_cell, _col_own_outline)
	for e in _enemy_cells:
		if typeof(e) != TYPE_VECTOR2I:
			continue
		var cell: Vector2i = e
		if cell.x < 0:
			continue
		if cell == _own_cell:
			continue
		_spawn_unit_pad(cell, _col_enemy_outline)


func _spawn_unit_pad(pc: Vector2i, outline_col: Color) -> void:
	var ring := Polygon2D.new()
	ring.polygon = _hex_outline_outer
	ring.color = outline_col
	var hole := Polygon2D.new()
	hole.polygon = _hex_outline_inner
	hole.color = Color(0, 0, 0, 0)
	## Punch visually: draw a slightly smaller hex in a dark-clear isn't possible on Polygon2D.
	## Use Line2D ring instead for a readable outline.
	ring.free()
	hole.free()
	var line := Line2D.new()
	line.width = 2.4
	line.default_color = outline_col
	line.closed = true
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.points = _hex_outline_outer
	line.position = grid_to_world(pc.x, pc.y)
	_outlines_root.add_child(line)


func _rebuild_ground_bed() -> void:
	if _ground == null:
		return
	var center := map_center()
	var size := ground_plane_size()
	var tex: Texture2D = load(GROUND_TEX_PATH) as Texture2D
	if tex != null:
		_ground.texture = tex
		_ground.modulate = Color.WHITE
		var tw := float(tex.get_width())
		var th := float(tex.get_height())
		if tw < 1.0:
			tw = 1.0
		if th < 1.0:
			th = 1.0
		_ground.scale = Vector2(size.x / tw, size.y / th)
	else:
		_ground.texture = null
		_ground.modulate = Color(0.18, 0.16, 0.14, 1.0)
		_ground.scale = Vector2.ONE
	_ground.position = center
	_rebuild_hex_floor()


func _rebuild_hex_floor() -> void:
	if _hex_floor == null:
		return
	for c in _hex_floor.get_children():
		_hex_floor.remove_child(c)
		c.free()
	if GRID_COLS < 1 or GRID_ROWS < 1:
		return
	var tex: Texture2D = load(HEX_TEX_PATH) as Texture2D
	if tex == null:
		return
	for row in GRID_ROWS:
		for col in GRID_COLS:
			var spr := Sprite2D.new()
			spr.texture = tex
			spr.centered = true
			spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			spr.position = grid_to_world(col, row)
			_hex_floor.add_child(spr)


func _rebuild_floor() -> void:
	_rebuild_ground_bed()


func _rebuild_overlay() -> void:
	if _overlay_root == null:
		return
	for c in _overlay_root.get_children():
		_overlay_root.remove_child(c)
		c.free()
	var path_keys: Dictionary = {}
	for i in range(_path_cells.size()):
		if i > 0 and i > _path_affordable_steps:
			break
		var pc: Vector2i = _path_cells[i]
		path_keys[ZZLos.wall_key(pc.x, pc.y)] = true
	if _obstacle_clear_on:
		for key in _walls.keys():
			var parts: PackedStringArray = str(key).split(",")
			if parts.size() < 2:
				continue
			_spawn_overlay_hex(Vector2i(int(parts[0]), int(parts[1])), _col_block)
	if not _range_cells.is_empty():
		for fc in _range_cells:
			if typeof(fc) != TYPE_VECTOR2I:
				continue
			var fcell: Vector2i = fc
			if path_keys.has(ZZLos.wall_key(fcell.x, fcell.y)):
				continue
			_spawn_overlay_hex(fcell, _col_range)
	for i in range(_path_cells.size()):
		if i == 0:
			continue
		if i > _path_affordable_steps:
			break
		var pc2: Vector2i = _path_cells[i]
		_spawn_overlay_hex(pc2, _col_path)
	if _highlight.x >= 0 and not path_keys.has(ZZLos.wall_key(_highlight.x, _highlight.y)):
		_spawn_overlay_hex(_highlight, _col_hl)


func _spawn_overlay_hex(pc: Vector2i, col: Color) -> void:
	var poly := Polygon2D.new()
	poly.polygon = _hex_wash_pts
	poly.color = col
	poly.position = grid_to_world(pc.x, pc.y)
	_overlay_root.add_child(poly)


func _update_path_label() -> void:
	if _path_label == null:
		return
	var show_ap := _path_affordable_ap if _path_affordable_ap > 0 else 0
	if _path_cells.is_empty() or show_ap <= 0 or _path_affordable_steps <= 0:
		_path_label.visible = false
		return
	var end_i := clampi(_path_affordable_steps, 0, _path_cells.size() - 1)
	var end: Vector2i = _path_cells[end_i]
	var c := grid_to_world(end.x, end.y)
	_path_label.position = c + Vector2(-22, -HEX_TILE_H * 0.85)
	_path_label.text = "%d ОД" % show_ap
	_path_label.modulate = Color(0.45, 0.95, 0.55)
	_path_label.visible = true


func _drop_legacy_shadows_layer() -> void:
	var legacy := get_node_or_null("ShadowsLayer")
	if legacy != null:
		legacy.queue_free()


func _attach_cover_drop_shadow(parent: Node2D) -> void:
	if parent == null:
		return
	var src := parent.get_node_or_null("CoverSprite") as Sprite2D
	if src == null:
		return
	var shadow := parent.get_node_or_null("DropShadow") as Sprite2D
	if shadow == null:
		shadow = ZZShadowSync.make_drop_shadow()
		parent.add_child(shadow)
		parent.move_child(shadow, 0)
	ZZShadowSync.sync_cast(shadow, src)


func _prop_concrete_barrier(prop: Node2D) -> ConcreteBarrier:
	if prop == null:
		return null
	var pivot := prop.get_node_or_null("CoverPivot")
	if pivot == null:
		return null
	for child in pivot.get_children():
		if child is ConcreteBarrier:
			return child as ConcreteBarrier
	return null


func _rebuild_walls() -> void:
	var parent := _props_parent()
	if parent == null:
		return
	var to_free: Array = []
	for child in parent.get_children():
		if child.has_meta("zz_prop"):
			to_free.append(child)
	for old in to_free:
		parent.remove_child(old)
		old.free()
	parent.visible = true
	var prop_cells: Dictionary = {} # kind -> Array[Vector2i]
	for key in _walls.keys():
		var parts: PackedStringArray = str(key).split(",")
		if parts.size() < 2:
			continue
		var x := int(parts[0])
		var y := int(parts[1])
		var kind := str(_walls[key])
		var bucket := "block_wall" if kind == "full" else kind
		if bucket == "block" or bucket == "car" or bucket == "half" or bucket == "block_wall":
			if not prop_cells.has(bucket):
				prop_cells[bucket] = []
			(prop_cells[bucket] as Array).append(Vector2i(x, y))
			continue
		var node := _make_wall_node(kind, x, y)
		node.position = grid_to_world(x, y)
		node.visible = not _obstacle_clear_on
		node.set_meta("zz_prop", true)
		parent.add_child(node)
		_attach_cover_drop_shadow(node)
	for kind in prop_cells.keys():
		var k := str(kind)
		var want := _prop_kind_footprint(k)
		var cells: Array = prop_cells[kind]
		for cluster in _cluster_prop_cells(cells):
			var covered: Dictionary = {}
			for rect in _extract_kind_rects(cluster, want.x, want.y):
				for rc in rect:
					var rcell: Vector2i = rc
					covered[ZZLos.wall_key(rcell.x, rcell.y)] = true
				var prop := _spawn_prop_cluster(k, rect)
				if prop != null:
					prop.visible = not _obstacle_clear_on
					prop.set_meta("zz_prop", true)
					parent.add_child(prop)
					var barrier := _prop_concrete_barrier(prop)
					if barrier != null:
						barrier.prepare_for_battle()
						if barrier.has_meta("zz_fit_len"):
							barrier.apply_fit_length(float(barrier.get_meta("zz_fit_len")))
					else:
						var pivot := prop.get_node_or_null("CoverPivot") as Node2D
						_attach_cover_drop_shadow(pivot if pivot != null else prop)
			for raw in cluster:
				var cell: Vector2i = raw
				if covered.has(ZZLos.wall_key(cell.x, cell.y)):
					continue
				var pad := _spawn_blocker_pad(cell)
				pad.visible = not _obstacle_clear_on
				pad.set_meta("zz_prop", true)
				parent.add_child(pad)


func _make_wall_node(_kind: String, _col: int = 0, _row: int = 0) -> Node2D:
	## Window / leftover kind: high cover sprite, base at origin.
	var root := Node2D.new()
	_add_cover_sprite(root, COVER_HIGH_TEX_PATH, Vector2(HEX_TILE_W, 110.0))
	return root


func _add_cover_sprite(parent: Node2D, tex_path: String, fit: Vector2) -> void:
	var tex: Texture2D = load(tex_path) as Texture2D
	if tex == null:
		_add_rect(parent, fit, Color(0.50, 0.49, 0.46, 1.0), Vector2(0, -fit.y * 0.5))
		return
	var spr := Sprite2D.new()
	spr.name = "CoverSprite"
	spr.texture = tex
	spr.centered = true
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	if tw < 1.0:
		tw = 1.0
	if th < 1.0:
		th = 1.0
	spr.scale = Vector2(fit.x / tw, fit.y / th)
	## Base center at parent origin; sprite hangs upward.
	spr.position = Vector2(0.0, -fit.y * 0.5)
	parent.add_child(spr)


func _add_rect(parent: Node2D, size: Vector2, col: Color, pos: Vector2) -> void:
	var poly := Polygon2D.new()
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	poly.polygon = PackedVector2Array([
		Vector2(-hx, -hy), Vector2(hx, -hy), Vector2(hx, hy), Vector2(-hx, hy)
	])
	poly.color = col
	poly.position = pos
	parent.add_child(poly)


func _spawn_blocker_pad(pc: Vector2i) -> Polygon2D:
	var poly := Polygon2D.new()
	poly.polygon = _hex_wash_pts
	poly.color = Color(0.06, 0.05, 0.05, 0.75)
	poly.position = grid_to_world(pc.x, pc.y)
	return poly


func _cluster_prop_cells(cells: Array) -> Array:
	var pending: Dictionary = {}
	for c in cells:
		if typeof(c) != TYPE_VECTOR2I:
			continue
		pending[ZZLos.wall_key(c.x, c.y)] = c
	var clusters: Array = []
	while not pending.is_empty():
		var start_key: String = pending.keys()[0]
		var start: Vector2i = pending[start_key]
		pending.erase(start_key)
		var cluster: Array = [start]
		var qi := 0
		while qi < cluster.size():
			var cur: Vector2i = cluster[qi]
			qi += 1
			for n in ZZLos.hex_neighbors(cur.x, cur.y):
				var nk := ZZLos.wall_key(n.x, n.y)
				if not pending.has(nk):
					continue
				pending.erase(nk)
				cluster.append(n)
		clusters.append(cluster)
	return clusters


const _AXIAL_STEPS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1),
	Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1),
]


func _prop_kind_footprint(kind: String) -> Vector2i:
	if kind == "car":
		return Vector2i(5, 2)
	return Vector2i(2, 1)


func _axial_to_ij(ax: Vector2i, origin: Vector2i, sl: Vector2i, sw: Vector2i) -> Vector2i:
	var dq := ax.x - origin.x
	var dr := ax.y - origin.y
	var det := sl.x * sw.y - sw.x * sl.y
	if det == 0:
		return Vector2i(-99999, -99999)
	var i := (dq * sw.y - sw.x * dr) / det
	var j := (sl.x * dr - dq * sl.y) / det
	if origin.x + i * sl.x + j * sw.x != ax.x or origin.y + i * sl.y + j * sw.y != ax.y:
		return Vector2i(-99999, -99999)
	return Vector2i(i, j)


func _fits_axial_rect(axials: Array[Vector2i], sl: Vector2i, sw: Vector2i, length: int, width: int) -> bool:
	if axials.is_empty() or axials.size() != length * width:
		return false
	var origin: Vector2i = axials[0]
	var min_i := 1 << 30
	var min_j := 1 << 30
	var coords: Array[Vector2i] = []
	for ax in axials:
		var ij := _axial_to_ij(ax, origin, sl, sw)
		if ij.x <= -90000:
			return false
		coords.append(ij)
		min_i = mini(min_i, ij.x)
		min_j = mini(min_j, ij.y)
	var filled: Dictionary = {}
	for ij2 in coords:
		var i := ij2.x - min_i
		var j := ij2.y - min_j
		if i < 0 or j < 0 or i >= length or j >= width:
			return false
		filled[Vector2i(i, j)] = true
	return filled.size() == length * width


func _prop_long_step(axials: Array[Vector2i], want_len: int, want_wid: int) -> Vector2i:
	for i in _AXIAL_STEPS.size():
		var sl: Vector2i = _AXIAL_STEPS[i]
		var sw: Vector2i = _AXIAL_STEPS[(i + 1) % _AXIAL_STEPS.size()]
		if _fits_axial_rect(axials, sl, sw, want_len, want_wid):
			return sl
	for i2 in _AXIAL_STEPS.size():
		var sl2: Vector2i = _AXIAL_STEPS[i2]
		var sw2: Vector2i = _AXIAL_STEPS[(i2 + 1) % _AXIAL_STEPS.size()]
		if _fits_axial_rect(axials, sl2, sw2, want_wid, want_len):
			return sw2
	return _AXIAL_STEPS[0]


func _rect_cells_from(start_ax: Vector2i, sl: Vector2i, sw: Vector2i, length: int, width: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i in length:
		for j in width:
			var aq := start_ax.x + sl.x * i + sw.x * j
			var ar := start_ax.y + sl.y * i + sw.y * j
			out.append(ZZLos.axial_to_offset(aq, ar))
	return out


func _extract_kind_rects(cluster: Array, want_len: int, want_wid: int) -> Array:
	var pending: Dictionary = {}
	for c in cluster:
		if typeof(c) != TYPE_VECTOR2I:
			continue
		pending[ZZLos.wall_key(c.x, c.y)] = c
	var rects: Array = []
	var guard := 0
	while not pending.is_empty() and guard < 256:
		guard += 1
		var found := false
		var starts: Array = pending.values()
		for start_v in starts:
			var start: Vector2i = start_v
			var start_ax := ZZLos.offset_to_axial(start.x, start.y)
			for di in _AXIAL_STEPS.size():
				var sl: Vector2i = _AXIAL_STEPS[di]
				var sw: Vector2i = _AXIAL_STEPS[(di + 1) % _AXIAL_STEPS.size()]
				var cand := _rect_cells_from(start_ax, sl, sw, want_len, want_wid)
				var ok := true
				for cell in cand:
					if not pending.has(ZZLos.wall_key(cell.x, cell.y)):
						ok = false
						break
				if not ok:
					continue
				var rect: Array = []
				for cell2 in cand:
					var ck := ZZLos.wall_key(cell2.x, cell2.y)
					rect.append(pending[ck])
					pending.erase(ck)
				rects.append(rect)
				found = true
				break
			if found:
				break
		if not found:
			break
	return rects


func _spawn_prop_cluster(kind: String, cluster: Array) -> Node2D:
	if cluster.is_empty():
		return null
	var use_car := kind == "car"
	var is_wall := kind == "block_wall"
	if not use_car and not is_wall and kind != "block" and kind != "half":
		return null
	var fp := _prop_kind_footprint(kind)
	var want_len := fp.x
	var want_wid := fp.y
	if cluster.size() != want_len * want_wid:
		return null
	var mid := Vector2.ZERO
	var axials: Array[Vector2i] = []
	var max_y := -INF
	for c in cluster:
		var cell: Vector2i = c
		var wpos := grid_to_world(cell.x, cell.y)
		mid += wpos
		max_y = maxf(max_y, wpos.y)
		axials.append(ZZLos.offset_to_axial(cell.x, cell.y))
	mid /= float(cluster.size())
	var step_l := _prop_long_step(axials, want_len, want_wid)
	var fit := PROP_FIT_CAR if use_car else PROP_FIT
	var hex_span := HEX_TILE_H * fit
	var len_span := float(want_len) * hex_span
	var wid_span := float(want_wid) * hex_span
	var o0 := ZZLos.axial_to_offset(0, 0)
	var o1 := ZZLos.axial_to_offset(step_l.x, step_l.y)
	var dir := grid_to_world(o1.x, o1.y) - grid_to_world(o0.x, o0.y)
	if dir.length_squared() < 0.0001:
		dir = Vector2(1, 0)
	else:
		dir = dir.normalized()
	var root := Node2D.new()
	## Y-sort by the south edge; visual/shadow pivot stays at footprint base center.
	root.position = Vector2(mid.x, max_y)
	root.set_meta("zz_cover_base", mid)
	var pivot := Node2D.new()
	pivot.name = "CoverPivot"
	pivot.position = Vector2(0.0, mid.y - max_y)
	root.add_child(pivot)
	if kind == "block" or kind == "block_wall":
		var barrier := CONCRETE_BARRIER_SCENE.instantiate() as ConcreteBarrier
		if barrier != null:
			barrier.set_facing(_barrier_facing_from_dir(dir))
			barrier.show_footprint = false
			pivot.add_child(barrier)
			var cell_a: Vector2i = cluster[0]
			var cell_b: Vector2i = cluster[mini(1, cluster.size() - 1)]
			var world_len := grid_to_world(cell_a.x, cell_a.y).distance_to(grid_to_world(cell_b.x, cell_b.y)) + HEX_TILE_W * 0.85
			barrier.set_meta("zz_fit_len", world_len)
			return root
	var low := kind == "half"
	var tex_path := COVER_LOW_TEX_PATH if low else COVER_HIGH_TEX_PATH
	var fit_h := 50.0 if low else 110.0
	var sprite_fit := Vector2(maxf(len_span, HEX_TILE_W * 0.7), fit_h if not use_car else maxf(fit_h, wid_span + 40.0))
	if use_car:
		sprite_fit = Vector2(maxf(len_span, HEX_TILE_W), maxf(110.0, wid_span + 36.0))
	## Sprite is authored with base at canvas bottom; offset so base sits on `mid`
	## while the node Y used for sort remains the south edge.
	_add_cover_sprite(pivot, tex_path, sprite_fit)
	return root


func _barrier_facing_from_dir(dir: Vector2) -> ConcreteBarrier.Facing:
	var ax := absf(dir.x)
	var ay := absf(dir.y)
	## After 2:1 squash a hex diagonal is |dy|/|dx| = 1/3. Keep that off the flat sprite.
	if ay <= ax * 0.18:
		return ConcreteBarrier.Facing.HORIZONTAL
	if ax <= ay * 0.35:
		## North-south has no separate sprite yet; keep the previous diagonal fallback.
		return ConcreteBarrier.Facing.DIAG_NW_SE
	if dir.x * dir.y < 0.0:
		return ConcreteBarrier.Facing.DIAG_SW_NE
	return ConcreteBarrier.Facing.DIAG_NW_SE


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventMouseMotion:
		var g := _grid_at_screen((event as InputEventMouseMotion).position)
		if g != _last_hover_emit:
			_last_hover_emit = g
			_hover_cell = g
			tile_hovered.emit(g)
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var g := _grid_at_screen((event as InputEventMouseButton).position)
		if in_bounds(g):
			tile_clicked.emit(g)
			get_viewport().set_input_as_handled()


func _grid_at_screen(screen_pos: Vector2) -> Vector2i:
	if unit_cell_pick.is_valid():
		var ucell: Variant = unit_cell_pick.call(screen_pos)
		if typeof(ucell) == TYPE_VECTOR2I:
			var u: Vector2i = ucell
			if in_bounds(u):
				return u
	var ground := screen_to_ground(screen_pos)
	var g := world_to_grid(ground)
	if not in_bounds(g):
		return Vector2i(-1, -1)
	var c := grid_to_world(g.x, g.y)
	var max_d := HEX_TILE_W * 0.9
	if _flat_dist_sq(c, ground) > max_d * max_d:
		return Vector2i(-1, -1)
	return g
