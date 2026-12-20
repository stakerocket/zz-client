extends RefCounted
class_name ZZShadowSync

## Dimetric contact oval. Tracks ground feet / cover base, not hop/bob.

const TEX_PATH := "res://assets/battle/shadow_oval_52x26.png"
const UNIT_SIZE := Vector2(52.0, 26.0)
const UNIT_ALPHA := 0.4


static func oval_texture() -> Texture2D:
	return load(TEX_PATH) as Texture2D


static func make_oval(size: Vector2 = UNIT_SIZE, alpha: float = UNIT_ALPHA) -> Sprite2D:
	var spr := Sprite2D.new()
	spr.centered = true
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spr.texture = oval_texture()
	spr.modulate = Color(1, 1, 1, alpha)
	if spr.texture != null:
		var tw := float(spr.texture.get_width())
		var th := float(spr.texture.get_height())
		if tw < 1.0:
			tw = 1.0
		if th < 1.0:
			th = 1.0
		spr.scale = Vector2(size.x / tw, size.y / th)
	return spr


static func attach_unit(unit: Node2D, shadows: Node2D) -> Sprite2D:
	if unit == null or shadows == null:
		return null
	var spr := make_oval()
	spr.name = "UnitShadow_%s" % unit.get_instance_id()
	spr.set_meta("zz_unit_shadow", true)
	shadows.add_child(spr)
	sync_unit(unit, spr)
	return spr


static func attach_cover(shadows: Node2D, world_pos: Vector2, size: Vector2) -> Sprite2D:
	if shadows == null:
		return null
	var spr := make_oval(size, 0.32)
	spr.name = "CoverShadow"
	spr.set_meta("zz_cover_shadow", true)
	shadows.add_child(spr)
	spr.position = world_pos
	return spr


static func sync_unit(unit: Node2D, shadow: Sprite2D) -> void:
	if unit == null or shadow == null or not is_instance_valid(shadow):
		return
	## Feet origin — ignore Hip bob / flinch / hop on ModelRoot.
	shadow.global_position = unit.global_position
	shadow.visible = unit.visible and unit.is_visible_in_tree()
