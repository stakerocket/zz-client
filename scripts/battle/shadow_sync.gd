extends RefCounted
class_name ZZShadowSync

## Shared cast shadow. Tune density here: DROP_SHADOW_COLOR.a

const DROP_SHADOW_LENGTH := 0.46
const DROP_SHADOW_SKEW := 0.42
const DROP_SHADOW_Y_SQUASH := 1.0 / sqrt(3.0)
const DROP_SHADOW_COLOR := Color(0.03, 0.03, 0.04, 0.40)


static func make_drop_shadow() -> Sprite2D:
	var spr := Sprite2D.new()
	spr.name = "DropShadow"
	spr.centered = true
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	spr.show_behind_parent = true
	spr.z_as_relative = true
	spr.z_index = 0
	spr.position = Vector2.ZERO
	spr.rotation = 0.0
	spr.clip_children = CanvasItem.CLIP_CHILDREN_DISABLED
	spr.modulate = DROP_SHADOW_COLOR
	return spr


static func sync_cast(shadow: Sprite2D, src: Sprite2D, length_mul: float = 1.0) -> void:
	if shadow == null or src == null or src.texture == null:
		return
	if shadow.texture != src.texture:
		shadow.texture = src.texture
	if shadow.flip_h != src.flip_h:
		shadow.flip_h = src.flip_h
	shadow.centered = true
	## Bake the source contact (parent origin) into the shadow offset.
	var shift := Vector2.ZERO
	if absf(src.scale.x) > 0.0001:
		shift.x = src.position.x / src.scale.x
	if absf(src.scale.y) > 0.0001:
		shift.y = src.position.y / src.scale.y
	var next_ofs := src.offset + shift
	if shadow.offset != next_ofs:
		shadow.offset = next_ofs
	var sx := absf(src.scale.x)
	var sy := absf(src.scale.y)
	var next_scale := Vector2(sx, -sy * DROP_SHADOW_LENGTH * DROP_SHADOW_Y_SQUASH * length_mul)
	if shadow.scale != next_scale:
		shadow.scale = next_scale
	if not is_equal_approx(shadow.skew, DROP_SHADOW_SKEW):
		shadow.skew = DROP_SHADOW_SKEW
	if shadow.modulate != DROP_SHADOW_COLOR:
		shadow.modulate = DROP_SHADOW_COLOR
	if shadow.position != Vector2.ZERO:
		shadow.position = Vector2.ZERO
	if shadow.rotation != 0.0:
		shadow.rotation = 0.0
	shadow.show_behind_parent = true
	shadow.z_index = 0
