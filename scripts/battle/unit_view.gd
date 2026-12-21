extends Node2D
class_name ZZUnitView

const MOVE_DURATION := 0.34
const MOVE_DURATION_RUN := MOVE_DURATION * 0.5
## Native stub height in pixels. Scale is UNIT_SCALE * (this / texture height).
const UNIT_NATIVE_H := 876.0
## Base Sprite2D scale. Tune here for 2K / current battle zoom; feet stay on origin.
const UNIT_SCALE := (78.0 * 1.5) / UNIT_NATIVE_H
## On-screen body height at default UNIT_SCALE (UI, muzzle, pick).
const CAPSULE_HEIGHT := UNIT_SCALE * UNIT_NATIVE_H
const CAPSULE_RADIUS := 16.0
const TEX_STUB := preload("res://assets/characters/stub_soldier.png")
## Midpoint between both boot soles on stub_soldier.png (texture px).
const STUB_FEET_PX := Vector2(411.9539, 837.3109)
const FEET_ALPHA := 0.2
static var _feet_ofs_cache: Dictionary = {}
## Fixed head marker; nick offset does not follow sprite scale.
const HEAD_HEIGHT := 128.0
const NICK_PAD := Vector2(-48, -18)
const NICK_H := 16.0
## HP sits just under the nick, not down by the head.
const HP_BELOW_NICK := 2.0
const TEX_DUMMY_PATH := "res://assets/battle/dummy_unit_70x95.png"
const ANIM_IDLE := "idle"
const ANIM_WALK := "walk"
const ANIM_RUN := "run"
const ANIM_CROUCH_IDLE := "crouching_idle"
const ANIM_CROUCH_RUN := "crouching_run"
const ANIM_HIDE := "hiding"
const ANIM_FIRE := "fire"
const ANIM_DEATH := "death"
const HP_BAR_W := 36.0
const HP_BAR_H := 4.0
const FONT_NICK := 12
const FONT_FLOAT := 16
const FONT_AIM := FONT_FLOAT

const WHITE_CUTOUT_SHADER := """
shader_type canvas_item;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (c.r > 0.92 && c.g > 0.92 && c.b > 0.92) {
		c.a = 0.0;
	}
	COLOR = c * COLOR;
}
"""

var player_id: String = ""
var nick: String = ""
var level: int = 0
var hp: int = 100
var max_hp: int = 100
var color: Color = Color(0.3, 0.65, 0.95)
var is_dead: bool = false
var is_dying: bool = false
var is_moving: bool = false
var _run_foot_hex: int = 0

var _model_root: Node2D
var _skeleton: Skeleton2D
var _hip: Bone2D
var _torso: Bone2D
var _head: Bone2D
var _arm_l: Bone2D
var _arm_r: Bone2D
var _leg_l: Bone2D
var _leg_r: Bone2D
var _sprite: Sprite2D
var _anim: AnimationPlayer
var _anim_idle: String = ANIM_IDLE
var _anim_walk: String = ANIM_WALK
var _anim_run: String = ANIM_RUN
var _anim_crouch_idle: String = ANIM_CROUCH_IDLE
var _anim_crouch_run: String = ANIM_CROUCH_RUN
var _anim_hide: String = ANIM_HIDE
var _anim_fire: String = ANIM_FIRE
var _anim_death_rifle: String = ANIM_DEATH
var _anim_death_plain: String = ANIM_DEATH
var _ui_root: Node2D
var _head_marker: Node2D
var _label: Label
var _aim_label: Label
var _hp_root: Node2D
var _hp_bg: ColorRect
var _hp_fill: ColorRect
var _alive_color: Color = Color(0.3, 0.65, 0.95)
var _max_initialized: bool = false
var _move_tween: Tween
var posture: String = "stand"
var _aim_chance: Variant = null
var _face_dir := Vector2(0, 1)
var _cutout_mat: ShaderMaterial
var _drop_shadow: Sprite2D
var _use_dummy_sprite := false
var _feet_ofs := Vector2.ZERO
var _feet_ofs_tex: Texture2D
## Instance override of UNIT_SCALE; leave at default unless tuning a preview.
@export var unit_scale: float = UNIT_SCALE:
	set(value):
		unit_scale = maxf(value, 0.001)
		if _sprite != null:
			_fit_sprite()
			_layout_unit_ui()


func _ready() -> void:
	y_sort_enabled = true
	_cutout_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = WHITE_CUTOUT_SHADER
	_cutout_mat.shader = sh

	_build_drop_shadow()
	_model_root = Node2D.new()
	_model_root.name = "ModelRoot"
	add_child(_model_root)
	_build_skeleton()
	_build_anims()
	_sync_drop_shadow()

	_ui_root = Node2D.new()
	_ui_root.name = "UnitUI"
	_layout_unit_ui()
	_ui_root.z_index = 8
	add_child(_ui_root)

	_head_marker = Node2D.new()
	_head_marker.name = "HeadMarker"
	_head_marker.position = Vector2(0, -HEAD_HEIGHT)
	_head_marker.z_index = 9
	add_child(_head_marker)

	_label = Label.new()
	_label.name = "NickLabel"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", FONT_NICK)
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_label.add_theme_constant_override("outline_size", 4)
	_label.position = NICK_PAD
	_label.size = Vector2(96, NICK_H)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.z_index = 9
	_head_marker.add_child(_label)

	_build_hp_bar()

	_aim_label = Label.new()
	_aim_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aim_label.add_theme_font_size_override("font_size", FONT_AIM)
	_aim_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_aim_label.add_theme_constant_override("outline_size", 5)
	_aim_label.position = Vector2(-28, -_body_px() - 36.0)
	_aim_label.size = Vector2(56, 20)
	_aim_label.visible = false
	_aim_label.z_index = 10
	_aim_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_aim_label)

	_refresh_label()
	_refresh_hp_bar()
	_apply_posture_visual()
	_apply_facing_sprite()
	_play_idle()
	_attach_battle_shadow()


func _process(_delta: float) -> void:
	_sync_drop_shadow()
	_sync_nick_marker()


func _exit_tree() -> void:
	if _label != null and is_instance_valid(_label) and _label.get_parent() != _head_marker:
		_label.queue_free()
		_label = null


func _arena() -> Node:
	var n: Node = self
	while n != null:
		if n.is_in_group("combat_arena"):
			return n
		n = n.get_parent()
	return null


func _build_drop_shadow() -> void:
	_drop_shadow = ZZShadowSync.make_drop_shadow()
	add_child(_drop_shadow)
	move_child(_drop_shadow, 0)


func _sync_drop_shadow() -> void:
	if _drop_shadow == null or _sprite == null or _sprite.texture == null:
		return
	var show := visible and not is_dead and not is_dying
	var crouch := 1.0
	if _model_root != null:
		crouch = absf(_model_root.scale.y)
	## Feet stay on origin: shared cast, crouch shortens the silhouette.
	ZZShadowSync.sync_cast(_drop_shadow, _sprite, crouch)
	if _drop_shadow.visible != show:
		_drop_shadow.visible = show


func _attach_battle_shadow() -> void:
	set_process(true)
	_sync_drop_shadow()
	_lift_nick_to_fx()
	_sync_nick_marker()


func _fx_layer() -> Node2D:
	var arena := _arena()
	if arena != null and arena.has_method("fx_layer"):
		return arena.call("fx_layer") as Node2D
	return null


func _unit_tex(primary: Texture2D) -> Texture2D:
	if primary != null and primary.get_width() > 0:
		return primary
	_use_dummy_sprite = true
	return load(TEX_DUMMY_PATH) as Texture2D


func _build_skeleton() -> void:
	_skeleton = Skeleton2D.new()
	_skeleton.name = "Skeleton2D"
	_model_root.add_child(_skeleton)

	_hip = _make_bone("Hip", Vector2(0, -CAPSULE_HEIGHT * 0.42), 18.0, -PI * 0.5)
	_skeleton.add_child(_hip)
	_torso = _make_bone("Torso", Vector2(0, -16), 16.0, -PI * 0.5)
	_hip.add_child(_torso)
	_head = _make_bone("Head", Vector2(0, -18), 10.0, -PI * 0.5)
	_torso.add_child(_head)
	_arm_l = _make_bone("ArmL", Vector2(-10, -12), 14.0, PI)
	_torso.add_child(_arm_l)
	_arm_r = _make_bone("ArmR", Vector2(10, -12), 14.0, 0.0)
	_torso.add_child(_arm_r)
	_leg_l = _make_bone("LegL", Vector2(-6, 2), 18.0, PI * 0.5)
	_hip.add_child(_leg_l)
	_leg_r = _make_bone("LegR", Vector2(6, 2), 18.0, PI * 0.5)
	_hip.add_child(_leg_r)

	_sprite = Sprite2D.new()
	_sprite.name = "Placeholder"
	_sprite.centered = true
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_sprite.material = null
	_sprite.texture = _unit_tex(TEX_STUB)
	_fit_sprite()
	## Root (0, 0) is the midpoint between the boots. Keep the sprite off Hip: that bone is rotated -90°.
	_sprite.position = Vector2.ZERO
	_model_root.add_child(_sprite)


func _make_bone(bone_name: String, pos: Vector2, length: float, angle: float) -> Bone2D:
	var b := Bone2D.new()
	b.name = bone_name
	b.position = pos
	b.rotation = angle
	b.set_autocalculate_length_and_angle(false)
	b.set_length(length)
	b.rest = Transform2D(angle, pos)
	return b


func _body_px() -> float:
	if _sprite != null and _sprite.texture != null:
		return float(_sprite.texture.get_height()) * absf(_sprite.scale.y)
	return CAPSULE_HEIGHT


func _layout_unit_ui() -> void:
	## HP stays on the fixed head marker, tucked under the nick; sprite scale does not move it.
	if _ui_root != null:
		_ui_root.position = Vector2(0, -HEAD_HEIGHT + NICK_PAD.y + NICK_H + HP_BELOW_NICK)
	if _head_marker != null:
		_head_marker.position = Vector2(0, -HEAD_HEIGHT)
	if _aim_label != null:
		_aim_label.position = Vector2(-28, -HEAD_HEIGHT - 20.0)
	_sync_nick_marker()


func _lift_nick_to_fx() -> void:
	if _label == null:
		return
	var fx := _fx_layer()
	if fx == null or _label.get_parent() == fx:
		return
	_label.reparent(fx)
	_label.z_as_relative = false
	_label.z_index = 20


func _sync_nick_marker() -> void:
	if _label == null or _head_marker == null:
		return
	var show := visible and not is_dead and not is_dying
	if _head_marker != null:
		show = show and _head_marker.visible
	if _ui_root != null and not _ui_root.visible:
		show = false
	_label.visible = show
	if _label.get_parent() == _head_marker:
		_label.position = NICK_PAD
		return
	## FXLayer nick: world position from the head marker, size independent of unit/sprite scale.
	var origin := _head_marker.global_position
	_label.global_position = origin + NICK_PAD
	_label.scale = Vector2.ONE
	_label.rotation = 0.0


func _fit_sprite() -> void:
	if _sprite == null or _sprite.texture == null:
		return
	var th := float(_sprite.texture.get_height())
	if th < 1.0:
		return
	var s := unit_scale * (UNIT_NATIVE_H / th)
	_sprite.scale = Vector2(s, s)
	if _feet_ofs_tex != _sprite.texture:
		_feet_ofs = _feet_pivot_offset(_sprite.texture)
		_feet_ofs_tex = _sprite.texture
	_sprite.offset = _feet_ofs
	if _sprite.flip_h:
		_sprite.offset.x = -_sprite.offset.x
	_sync_drop_shadow()


func _feet_pivot_offset(tex: Texture2D) -> Vector2:
	## Sprite2D offset so the midpoint between boot soles sits on the node origin.
	if tex == null:
		return Vector2.ZERO
	var cache_key := tex.resource_path
	if cache_key != "" and _feet_ofs_cache.has(cache_key):
		return _feet_ofs_cache[cache_key]
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	var feet := Vector2(tw * 0.5, th)
	if tex == TEX_STUB or (int(tw) == 632 and int(th) == 876):
		feet = STUB_FEET_PX
	var img := tex.get_image()
	if img != null:
		img.convert(Image.FORMAT_RGBA8)
		feet = _feet_midpoint(img)
	var ofs := Vector2(tw * 0.5, th * 0.5) - feet
	if cache_key != "":
		_feet_ofs_cache[cache_key] = ofs
	return ofs


func _feet_midpoint(img: Image) -> Vector2:
	var w := img.get_width()
	var h := img.get_height()
	var min_y := h
	var max_y := 0
	var found := false
	for y in h:
		for x in w:
			if img.get_pixel(x, y).a < FEET_ALPHA:
				continue
			found = true
			min_y = mini(min_y, y)
			max_y = maxi(max_y, y)
	if not found:
		return Vector2(float(w) * 0.5, float(h))
	var band := maxi(max_y - int(round(float(max_y - min_y) * 0.16)), 0)
	var cols: Array[int] = []
	for x in w:
		for y in range(band, max_y + 1):
			if img.get_pixel(x, y).a >= FEET_ALPHA:
				cols.append(x)
				break
	var spans: Array[Vector2i] = []
	if not cols.is_empty():
		var a := cols[0]
		var b := cols[0]
		for i in range(1, cols.size()):
			if cols[i] <= b + 3:
				b = cols[i]
			else:
				spans.append(Vector2i(a, b))
				a = cols[i]
				b = cols[i]
		spans.append(Vector2i(a, b))
	var soles: Array[Vector2] = []
	for span in spans:
		if span.y - span.x < 12:
			continue
		var sole := _boot_sole(img, span.x, span.y, band, max_y)
		if sole.x >= 0.0:
			soles.append(sole)
	if soles.is_empty():
		return Vector2(float(w) * 0.5, float(max_y) + 0.5)
	if soles.size() == 1:
		return soles[0]
	return (soles[0] + soles[soles.size() - 1]) * 0.5


func _boot_sole(img: Image, x0: int, x1: int, band: int, max_y: int) -> Vector2:
	var sole_y := -1
	for y in range(band, max_y + 1):
		for x in range(x0, x1 + 1):
			if img.get_pixel(x, y).a >= FEET_ALPHA:
				sole_y = maxi(sole_y, y)
	if sole_y < 0:
		return Vector2(-1, -1)
	var sole_band := maxi(sole_y - 6, band)
	var sum := Vector2.ZERO
	var n := 0
	for y in range(sole_band, sole_y + 1):
		for x in range(x0, x1 + 1):
			if img.get_pixel(x, y).a < FEET_ALPHA:
				continue
			sum += Vector2(float(x) + 0.5, float(y) + 0.5)
			n += 1
	if n <= 0:
		return Vector2(-1, -1)
	return sum / float(n)


func _build_anims() -> void:
	_anim = AnimationPlayer.new()
	_anim.name = "AnimationPlayer"
	add_child(_anim)
	var lib := AnimationLibrary.new()
	lib.add_animation(ANIM_IDLE, _make_bob_anim(1.1, 1.6, 0.04))
	lib.add_animation(ANIM_WALK, _make_walk_anim(0.34, 0.18, 3.2))
	lib.add_animation(ANIM_RUN, _make_walk_anim(0.20, 0.28, 5.0))
	lib.add_animation(ANIM_CROUCH_IDLE, _make_crouch_anim(1.2, 0.62))
	lib.add_animation(ANIM_CROUCH_RUN, _make_crouch_move_anim(0.30))
	lib.add_animation(ANIM_HIDE, _make_crouch_anim(1.3, 0.50))
	lib.add_animation(ANIM_FIRE, _make_fire_anim())
	lib.add_animation(ANIM_DEATH, _make_death_anim())
	_anim.add_animation_library("", lib)


func _bone_path(bone: Bone2D) -> NodePath:
	return get_path_to(bone)


func _make_bob_anim(length: float, amp: float, rot: float) -> Animation:
	var a := Animation.new()
	a.length = length
	a.loop_mode = Animation.LOOP_LINEAR
	var hip := _hip
	_add_pos_keys(a, hip, [
		[0.0, hip.position],
		[length * 0.5, hip.position + Vector2(0, -amp)],
		[length, hip.position],
	])
	_add_rot_keys(a, _torso, [[0.0,  -PI * 0.5], [length * 0.5, -PI * 0.5 + rot], [length, -PI * 0.5]])
	return a


func _make_walk_anim(length: float, swing: float, bob: float) -> Animation:
	var a := Animation.new()
	a.length = length
	a.loop_mode = Animation.LOOP_LINEAR
	_add_pos_keys(a, _hip, [
		[0.0, _hip.position],
		[length * 0.25, _hip.position + Vector2(0, -bob)],
		[length * 0.5, _hip.position],
		[length * 0.75, _hip.position + Vector2(0, -bob)],
		[length, _hip.position],
	])
	_add_rot_keys(a, _leg_l, [
		[0.0, PI * 0.5], [length * 0.5, PI * 0.5 + swing], [length, PI * 0.5]
	])
	_add_rot_keys(a, _leg_r, [
		[0.0, PI * 0.5], [length * 0.5, PI * 0.5 - swing], [length, PI * 0.5]
	])
	_add_rot_keys(a, _arm_l, [
		[0.0, PI], [length * 0.5, PI - swing], [length, PI]
	])
	_add_rot_keys(a, _arm_r, [
		[0.0, 0.0], [length * 0.5, swing], [length, 0.0]
	])
	return a


func _make_crouch_anim(length: float, squash: float) -> Animation:
	var a := Animation.new()
	a.length = length
	a.loop_mode = Animation.LOOP_LINEAR
	var crouched := Vector2(_hip.position.x, _hip.position.y + CAPSULE_HEIGHT * (1.0 - squash) * 0.35)
	_add_pos_keys(a, _hip, [[0.0, crouched], [length, crouched]])
	_track_scale(a, _model_root, squash)
	return a


func _make_crouch_move_anim(length: float) -> Animation:
	var a := _make_walk_anim(length, 0.12, 2.0)
	_track_scale(a, _model_root, 0.62)
	return a


func _make_fire_anim() -> Animation:
	var a := Animation.new()
	a.length = 0.18
	a.loop_mode = Animation.LOOP_NONE
	_add_rot_keys(a, _arm_r, [[0.0, 0.0], [0.06, -0.45], [0.18, 0.0]])
	_add_pos_keys(a, _hip, [[0.0, _hip.position], [0.06, _hip.position + Vector2(-2, 0)], [0.18, _hip.position]])
	return a


func _make_death_anim() -> Animation:
	var a := Animation.new()
	a.length = 0.55
	a.loop_mode = Animation.LOOP_NONE
	_add_rot_keys(a, _model_root, [[0.0, 0.0], [0.55, PI * 0.5]])
	_add_pos_keys(a, _hip, [[0.0, _hip.position], [0.55, _hip.position + Vector2(10, 8)]])
	return a


func _add_pos_keys(anim: Animation, node: Node2D, keys: Array) -> void:
	var ti := anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(ti, NodePath(str(get_path_to(node)) + ":position"))
	for k in keys:
		anim.track_insert_key(ti, float(k[0]), k[1] as Vector2)


func _add_rot_keys(anim: Animation, node: Node2D, keys: Array) -> void:
	var ti := anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(ti, NodePath(str(get_path_to(node)) + ":rotation"))
	for k in keys:
		anim.track_insert_key(ti, float(k[0]), float(k[1]))


func _track_scale(anim: Animation, node: Node2D, squash: float) -> void:
	var ti := anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(ti, NodePath(str(get_path_to(node)) + ":scale"))
	anim.track_insert_key(ti, 0.0, Vector2(1.0, squash))
	anim.track_insert_key(ti, anim.length, Vector2(1.0, squash))


func _idle_clip_for_posture() -> String:
	match posture:
		"sit":
			return _anim_crouch_idle
		"cover":
			return _anim_hide
		_:
			return _anim_idle


func _move_clip_for_posture() -> String:
	match posture:
		"sit":
			return _anim_crouch_run
		"cover":
			return _anim_crouch_run
		"run":
			return _anim_run
		_:
			return _anim_walk


func _is_playing_anim(anim_name: String) -> bool:
	if _anim == null or anim_name == "" or not _anim.is_playing():
		return false
	return String(_anim.current_animation) == anim_name


func _play_idle() -> void:
	var clip := _idle_clip_for_posture()
	if _anim == null or clip == "" or is_dead or is_dying:
		return
	if _is_playing_anim(clip):
		return
	_anim.play(clip)


func _play_locomotion() -> void:
	var clip := _move_clip_for_posture()
	if _anim == null or clip == "" or is_dead or is_dying:
		return
	if _is_playing_anim(clip):
		return
	_anim.play(clip)


func _anim_length(anim_name: String) -> float:
	if _anim == null or anim_name == "":
		return 0.0
	var a := _anim.get_animation(anim_name)
	if a == null:
		return 0.0
	return maxf(a.length, 0.05)


func face_world(world_target: Vector2) -> void:
	_face_toward(world_target)


func facing_forward() -> Vector2:
	return _face_dir


func facing_forward_xz() -> Vector2:
	return _face_dir


func play_fire() -> void:
	if is_dead or is_dying:
		return
	if _anim == null or _anim_fire == "":
		await get_tree().create_timer(0.15).timeout
		return
	_anim.play(_anim_fire)
	await get_tree().create_timer(_anim_length(_anim_fire)).timeout
	if not is_dead and not is_dying and not is_moving:
		_play_idle()


func _face_toward(world_target: Vector2) -> void:
	var d := world_target - global_position
	if d.length_squared() < 0.0001:
		return
	_face_dir = d.normalized()
	_apply_facing_sprite()


func _apply_facing_sprite() -> void:
	if _sprite == null:
		return
	## Stub faces left; mirror when looking right.
	var tex := _unit_tex(TEX_STUB)
	if _sprite.texture != tex:
		_sprite.texture = tex
	var face_right := _face_dir.x > 0.05
	if _sprite.flip_h != face_right:
		_sprite.flip_h = face_right
	_sprite.material = null
	_fit_sprite()


func _set_overlay_alpha(alpha: float, tint: Color) -> void:
	if _sprite == null:
		return
	var a := clampf(alpha, 0.0, 1.0)
	_sprite.modulate = Color(1, 1, 1, 1).lerp(Color(tint.r, tint.g, tint.b, 1.0), a)


func _clear_overlay() -> void:
	if _sprite != null:
		_sprite.modulate = Color.WHITE


func _build_hp_bar() -> void:
	_hp_root = Node2D.new()
	_hp_root.name = "HpBar"
	_hp_root.position = Vector2.ZERO
	_ui_root.add_child(_hp_root)
	_hp_bg = ColorRect.new()
	_hp_bg.color = Color(0.08, 0.08, 0.1, 0.92)
	_hp_bg.size = Vector2(HP_BAR_W, HP_BAR_H)
	_hp_bg.position = Vector2(-HP_BAR_W * 0.5, 0)
	_hp_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_root.add_child(_hp_bg)
	_hp_fill = ColorRect.new()
	_hp_fill.color = Color(0.22, 0.82, 0.28, 1.0)
	_hp_fill.size = Vector2(HP_BAR_W, HP_BAR_H * 0.72)
	_hp_fill.position = Vector2(-HP_BAR_W * 0.5, HP_BAR_H * 0.14)
	_hp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_root.add_child(_hp_fill)


func setup(id: String, player_nick: String, unit_color: Color) -> void:
	player_id = id
	nick = player_nick
	color = unit_color
	_alive_color = unit_color
	_refresh_label()
	_refresh_hp_bar()


func set_level(value: int) -> void:
	level = maxi(0, value)
	_refresh_label()


func set_max_hp(value: int) -> void:
	if value > 0:
		max_hp = value
		_max_initialized = true
		_refresh_label()
		_refresh_hp_bar()


func set_hp(value: int, animate_death: bool = true, front_blocked: bool = false) -> void:
	var prev := hp
	hp = value
	if not _max_initialized:
		max_hp = maxi(hp, 1)
		_max_initialized = true
	elif hp > max_hp:
		max_hp = hp
	_refresh_label()
	_refresh_hp_bar()
	if animate_death and prev > 0 and hp <= 0 and not is_dead:
		play_death(front_blocked)
	elif hp > 0 and is_dead:
		_reset_alive_visual()


func apply_hit(damage: int, hp_after: int, front_blocked: bool = false, crit: bool = false) -> void:
	show_damage_number(damage, crit)
	await flash_hit()
	var will_die := hp > 0 and hp_after <= 0 and not is_dead
	set_hp(hp_after, false)
	if will_die:
		await play_death(front_blocked)


func apply_hits(hits: Array, hp_after: int, front_blocked: bool = false) -> void:
	if hits.is_empty():
		await flash_hit()
		set_hp(hp_after, false)
		return
	var shown := 0
	for i in range(hits.size()):
		var h: Variant = hits[i]
		if typeof(h) != TYPE_DICTIONARY:
			continue
		var dmg := int(h.get("damage", 0))
		var is_crit := bool(h.get("crit", false))
		if dmg <= 0:
			continue
		if shown > 0:
			await get_tree().create_timer(0.22).timeout
		show_damage_number(dmg, is_crit, 0.0, float(shown) * 14.0)
		shown += 1
	await flash_hit()
	var will_die := hp > 0 and hp_after <= 0 and not is_dead
	set_hp(hp_after, false)
	if will_die:
		await play_death(front_blocked)


func apply_heal(heal: int, hp_after: int) -> void:
	if heal > 0:
		show_heal_number(heal)
	await flash_heal()
	set_hp(hp_after, false)


func show_heal_number(heal: int) -> void:
	_float_label("+%d" % heal, Color(0.3, 0.95, 0.4, 1.0))


func flash_heal() -> void:
	var tint := Color(0.55, 1.0, 0.65, 1.0)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "scale", Vector2(1.12, 1.12), 0.08)
	tw.tween_method(func(a: float) -> void: _set_overlay_alpha(a, tint), 0.0, 0.7, 0.08)
	tw.chain().set_parallel(true)
	tw.tween_property(self, "scale", Vector2.ONE, 0.12)
	tw.tween_method(func(a: float) -> void: _set_overlay_alpha(a, tint), 0.7, 0.0, 0.12)
	await tw.finished
	_clear_overlay()


func snap_to(world_pos: Vector2) -> void:
	if _move_tween != null and is_instance_valid(_move_tween):
		_move_tween.kill()
	_move_tween = null
	is_moving = false
	position = world_pos
	_play_idle()


func animate_move_to(world_pos: Vector2, with_sfx: bool = false, stop_at_end: bool = true) -> void:
	if is_dead or is_dying:
		return
	if _move_tween != null and is_instance_valid(_move_tween):
		_move_tween.kill()
	is_moving = true
	if with_sfx:
		if posture == "run":
			_run_foot_hex = 0
		else:
			_run_foot_hex = 0
			Sfx.play_walk()
	_face_toward(world_pos)
	_play_locomotion()
	var dur := MOVE_DURATION_RUN if posture == "run" else MOVE_DURATION
	var tw := create_tween()
	_move_tween = tw
	if stop_at_end:
		tw.tween_property(self, "position", world_pos, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	else:
		tw.tween_property(self, "position", world_pos, dur).set_trans(Tween.TRANS_LINEAR)
	await tw.finished
	if _move_tween == tw:
		position = world_pos
		_move_tween = null
		if stop_at_end:
			is_moving = false
			_run_foot_hex = 0
			_play_idle()


func show_damage_number(damage: int, crit: bool = false, x_off: float = 0.0, y_off: float = 0.0) -> void:
	if crit:
		_float_label("крит -%d" % damage, Color(1.0, 0.85, 0.2, 1.0), x_off, y_off)
	else:
		_float_label("-%d" % damage, Color(1.0, 0.35, 0.25, 1.0), x_off, y_off)


func show_miss() -> void:
	_float_label("мимо", Color(0.75, 0.78, 0.85, 1.0))


func _float_label(text: String, col: Color, x_off: float = 0.0, y_off: float = 0.0) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", FONT_FLOAT)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	lbl.add_theme_constant_override("outline_size", 5)
	lbl.z_index = 16
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var local_off := Vector2(-20 + x_off, -_body_px() - 28.0 - y_off)
	var fx := _fx_layer()
	if fx != null:
		fx.add_child(lbl)
		lbl.global_position = global_position + local_off
	else:
		lbl.position = local_off
		add_child(lbl)
	var start_y := lbl.position.y
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", start_y - 22.0, 0.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.75).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(lbl.queue_free)


func apply_miss() -> void:
	show_miss()
	await flash_miss()


func flash_miss() -> void:
	var tint := Color(0.7, 0.75, 0.85, 1.0)
	var tw := create_tween()
	tw.tween_method(func(a: float) -> void: _set_overlay_alpha(a, tint), 0.0, 0.55, 0.08)
	tw.tween_method(func(a: float) -> void: _set_overlay_alpha(a, tint), 0.55, 0.0, 0.18)
	await tw.finished
	_clear_overlay()


func set_posture(value: String) -> void:
	match value:
		"sit":
			posture = "sit"
		"cover":
			posture = "cover"
		"run":
			posture = "run"
		_:
			posture = "stand"
	if not is_dying and not is_dead:
		_apply_posture_visual()
		if is_moving:
			_play_locomotion()
		else:
			_play_idle()
	_refresh_label()


func set_aim_preview(info: Variant) -> void:
	_aim_chance = info
	_refresh_aim_visual()


func clear_aim_preview() -> void:
	if _aim_chance == null:
		return
	_aim_chance = null
	_refresh_aim_visual()


func flash_hit() -> void:
	var tint := Color(1.0, 0.45, 0.35, 1.0)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "scale", Vector2(1.15, 1.15), 0.08)
	tw.tween_method(func(a: float) -> void: _set_overlay_alpha(a, tint), 0.0, 0.75, 0.08)
	tw.chain().set_parallel(true)
	tw.tween_property(self, "scale", Vector2.ONE, 0.12)
	tw.tween_method(func(a: float) -> void: _set_overlay_alpha(a, tint), 0.75, 0.0, 0.12)
	await tw.finished
	_clear_overlay()


func play_death(front_blocked: bool = false) -> void:
	if is_dying or is_dead:
		return
	is_dying = true
	is_dead = true
	clear_aim_preview()
	if _move_tween != null and is_instance_valid(_move_tween):
		_move_tween.kill()
	_move_tween = null
	is_moving = false
	Sfx.play_death()
	var clip := _anim_death_plain if front_blocked else _anim_death_rifle
	if _anim != null and clip != "":
		_anim.play(clip)
		await get_tree().create_timer(_anim_length(clip)).timeout
	else:
		var tw := create_tween()
		tw.tween_property(self, "scale", Vector2(0.2, 0.2), 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		await tw.finished
	_on_death_finished()


func _on_death_finished() -> void:
	is_dying = false
	if _ui_root:
		_ui_root.visible = false
	if _head_marker:
		_head_marker.visible = false
	if _label:
		_label.visible = false
	if _hp_root:
		_hp_root.visible = false
	if _aim_label:
		_aim_label.visible = false
	_clear_overlay()
	modulate = Color(0.55, 0.55, 0.55, 0.9)


func _reset_alive_visual() -> void:
	is_dead = false
	is_dying = false
	is_moving = false
	scale = Vector2.ONE
	rotation = 0.0
	modulate = Color.WHITE
	color = _alive_color
	_clear_overlay()
	if _model_root:
		_model_root.rotation = 0.0
		_model_root.scale = Vector2.ONE
	if _ui_root:
		_ui_root.visible = true
	if _head_marker:
		_head_marker.visible = true
	if _label:
		_label.visible = true
	if _hp_root:
		_hp_root.visible = true
	_apply_posture_visual()
	_refresh_hp_bar()
	_play_idle()


func _refresh_label() -> void:
	if _label == null:
		return
	if level > 0:
		_label.text = "%s [%d]" % [nick, level]
	else:
		_label.text = nick


func _hp_ratio() -> float:
	var pool := maxf(float(max_hp), 1.0)
	return clampf(float(maxi(hp, 0)) / pool, 0.0, 1.0)


func _hp_bar_color(ratio: float) -> Color:
	if ratio >= 0.5:
		var t := (1.0 - ratio) * 2.0
		return Color(0.22, 0.82, 0.28).lerp(Color(0.95, 0.82, 0.18), t)
	var t2 := (0.5 - ratio) * 2.0
	return Color(0.95, 0.82, 0.18).lerp(Color(0.9, 0.18, 0.14), t2)


func _refresh_hp_bar() -> void:
	if _hp_fill == null:
		return
	var ratio := _hp_ratio()
	var fill_w := HP_BAR_W * ratio
	_hp_fill.size = Vector2(maxf(fill_w, 0.001), HP_BAR_H * 0.72)
	_hp_fill.position = Vector2(-HP_BAR_W * 0.5, HP_BAR_H * 0.14)
	_hp_fill.visible = ratio > 0.001
	_hp_fill.color = _hp_bar_color(ratio)


func _refresh_aim_visual() -> void:
	if _aim_label == null:
		return
	if _aim_chance == null or typeof(_aim_chance) != TYPE_DICTIONARY:
		_aim_label.visible = false
		return
	var info: Dictionary = _aim_chance
	var text := "блок"
	var col := Color(0.95, 0.25, 0.22, 0.95)
	if bool(info.get("blocked", false)):
		col = Color(0.7, 0.7, 0.72, 0.95)
		text = "блок"
	elif not bool(info.get("can_shoot", true)):
		col = Color(0.85, 0.7, 0.25, 0.95)
		text = "—"
	elif info.has("melee_reach") and not bool(info.get("melee_reach", true)):
		col = Color(0.85, 0.75, 0.35, 0.95)
		text = "даль"
	else:
		text = "%d%%" % int(round(float(info.get("chance", 0.0)) * 100.0))
		col = Color(0.95, 0.35, 0.3, 0.95)
	_aim_label.text = text
	_aim_label.modulate = col
	_aim_label.visible = true


func _apply_posture_visual() -> void:
	if _model_root == null:
		return
	match posture:
		"sit":
			_model_root.scale = Vector2(1.0, 0.72)
		"cover":
			_model_root.scale = Vector2(1.0, 0.58)
		_:
			_model_root.scale = Vector2.ONE
	_sync_drop_shadow()
