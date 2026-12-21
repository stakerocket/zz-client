@tool
class_name ConcreteBarrier
extends Node2D

## Standing 2-hex concrete jersey. Origin is the base contact with the ground.

enum Facing { HORIZONTAL, DIAG_SW_NE, DIAG_NW_SE }

const TEX_HORIZONTAL := "res://assets/barriers/barrier_horizontal.png"
const TEX_SW_NE := "res://assets/barriers/barrier_sw_ne.png"
const TEX_NW_SE := "res://assets/barriers/barrier_nw_se.png"
const HEX_TILE_W := 80.0
const HEX_TILE_H := 40.0
const DIMETRIC_Y_SCALE := 0.57735026919

@export var facing: Facing = Facing.HORIZONTAL:
	set(value):
		facing = value
		if is_node_ready():
			_apply_facing()

@export var show_footprint: bool = true:
	set(value):
		show_footprint = value
		queue_redraw()

var _sprite: Sprite2D
var _shadow: Sprite2D
var _opaque_span := 1.0


func _ready() -> void:
	_sprite = get_node_or_null("Sprite2D") as Sprite2D
	_shadow = get_node_or_null("DropShadow") as Sprite2D
	_apply_facing()


func set_facing(value: Facing) -> void:
	facing = value


func prepare_for_battle() -> void:
	show_footprint = false
	_sync_drop_shadow()


func apply_fit_length(world_len: float) -> void:
	if _sprite == null:
		_sprite = get_node_or_null("Sprite2D") as Sprite2D
	if _sprite != null:
		_opaque_span = _measure_opaque_span(_sprite.texture)
	var span := maxf(_opaque_span, 1.0)
	var s := maxf(world_len, 1.0) / span
	scale = Vector2(s, s)


func footprint_cells() -> Array[Vector2i]:
	## Relative offset-cell stub for a 2-hex cluster. Occupancy stays on the server.
	match facing:
		Facing.DIAG_SW_NE:
			return [Vector2i(0, 0), Vector2i(0, -1)]
		Facing.DIAG_NW_SE:
			return [Vector2i(0, 0), Vector2i(1, -1)]
		_:
			return [Vector2i(0, 0), Vector2i(1, 0)]


func _apply_facing() -> void:
	if _sprite == null:
		_sprite = get_node_or_null("Sprite2D") as Sprite2D
	if _shadow == null:
		_shadow = get_node_or_null("DropShadow") as Sprite2D
	if _sprite == null:
		return
	var tex_path := TEX_HORIZONTAL
	match facing:
		Facing.DIAG_SW_NE:
			tex_path = TEX_SW_NE
		Facing.DIAG_NW_SE:
			tex_path = TEX_NW_SE
	_sprite.texture = load(tex_path) as Texture2D
	_sprite.centered = true
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_sprite.position = Vector2.ZERO
	_align_sprite_to_base(_sprite)
	_opaque_span = _measure_opaque_span(_sprite.texture)
	_sync_drop_shadow()
	queue_redraw()


func _sync_drop_shadow() -> void:
	if _shadow == null:
		_shadow = get_node_or_null("DropShadow") as Sprite2D
	if _shadow == null or _sprite == null:
		return
	ZZShadowSync.sync_cast(_shadow, _sprite)
	_shadow.visible = true


func _align_sprite_to_base(spr: Sprite2D) -> void:
	var tex := spr.texture
	if tex == null:
		spr.offset = Vector2.ZERO
		return
	var img := tex.get_image()
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	var base := Vector2(tw * 0.5, th)
	if img != null:
		img.convert(Image.FORMAT_RGBA8)
		base = _base_contact(img)
	var center := Vector2(tw * 0.5, th * 0.5)
	spr.offset = center - base


func _base_contact(img: Image) -> Vector2:
	## Center of the ground-contact silhouette, not the lowest tip of a diagonal.
	var w := img.get_width()
	var h := img.get_height()
	var sum := Vector2.ZERO
	var n := 0
	for x in w:
		var lowest := -1
		for y in range(h - 1, -1, -1):
			if img.get_pixel(x, y).a < 0.12:
				continue
			lowest = y
			break
		if lowest < 0:
			continue
		sum += Vector2(float(x) + 0.5, float(lowest) + 0.5)
		n += 1
	if n <= 0:
		return Vector2(float(w) * 0.5, float(h))
	return sum / float(n)


func _measure_opaque_span(tex: Texture2D) -> float:
	if tex == null:
		return 1.0
	var img := tex.get_image()
	if img == null:
		return float(tex.get_width())
	img.convert(Image.FORMAT_RGBA8)
	var min_x := img.get_width()
	var max_x := 0
	var min_y := img.get_height()
	var max_y := 0
	var found := false
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).a < 0.12:
				continue
			found = true
			min_x = mini(min_x, x)
			max_x = maxi(max_x, x)
			min_y = mini(min_y, y)
			max_y = maxi(max_y, y)
	if not found:
		return float(tex.get_width())
	return float(max_x - min_x + 1)


func _draw() -> void:
	if not show_footprint or not Engine.is_editor_hint():
		return
	var cells := footprint_cells()
	for cell in cells:
		var origin := _offset_to_preview(cell)
		_draw_hex(origin, Color(0.95, 0.82, 0.35, 0.9))


func _offset_to_preview(cell: Vector2i) -> Vector2:
	## Same dimetric step as the battle grid, origin at this node's base.
	var x := HEX_TILE_W * 0.75 * float(cell.x)
	var y := HEX_TILE_W * 0.5 * sqrt(3.0) * (float(cell.y) + 0.5 * float(cell.x & 1))
	return Vector2(x, y * DIMETRIC_Y_SCALE)


func _draw_hex(center: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	var size := HEX_TILE_W * 0.5
	for i in 6:
		var angle := deg_to_rad(60.0 * float(i))
		pts.append(center + Vector2(cos(angle) * size, sin(angle) * size * DIMETRIC_Y_SCALE))
	pts.append(pts[0])
	draw_polyline(pts, col, 1.5, true)
