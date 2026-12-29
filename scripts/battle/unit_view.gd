extends Node3D
class_name ZZUnitView

## Neighbor hex step is √3 × 0.5 ≈ 0.866 m. 0.58 s/hex ≈ 1.49 m/s, matched to the planted walk step.
const MOVE_DURATION := 0.58
## Run travel is independent of walk. 0.17 s/hex ≈ 5.1 m/s.
const MOVE_DURATION_RUN := 0.17
## Default body height; each model can override it in unit_models.gd.
const CAPSULE_HEIGHT := 1.80
const CAPSULE_RADIUS := 0.30
const UnitModels := preload("res://scripts/battle/unit_models.gd")
const BloodPuddle := preload("res://effects/blood_puddle.gd")
const WEAPON_SCENES := {
	"glock17": preload("res://assets/weapons/glock17.tscn"),
	"revolver_38": preload("res://assets/weapons/revolver_38.tscn"),
	"uzi": preload("res://assets/weapons/uzi.tscn"),
	"ak47": preload("res://assets/weapons/ak47.tscn"),
	"saiga12": preload("res://assets/weapons/saiga12.tscn"),
	"sawed_off": preload("res://assets/weapons/sawed_off.tscn"),
	"knife": preload("res://assets/weapons/knife.tscn"),
}
## Pistol hold scale. Grip comes from Marker3D; the mesh sits between the palms.
const PISTOL_SCALE := {
	"glock17": 0.26,
	"revolver_38": 0.28,
	"uzi": 0.44,
}
const RIFLE_SCALE_MIN := 0.42
const RIFLE_SCALE_MAX := 1.15
## Sawed-off Grip-to-Guard is much longer than the hands, so the rifle fit
## shrinks it to RIFLE_SCALE_MIN. Hold scale is set directly.
const SAWED_OFF_SCALE := 0.54432
## Mesh length is 1.0, so hold scale equals world length in meters.
## AK-47 with a fixed stock is 880 mm. Saiga average of 12K/12S/12 is 1038 mm.
const AK47_SCALE := 0.88
const SAIGA12_SCALE := 1.038
const KNIFE_SCALE := 0.30
const ANIM_IDLE := "idle"
const ANIM_PISTOL_IDLE := "pistol_idle"
const ANIM_PISTOL_WALK := "pistol_walk"
const ANIM_PISTOL_RUN := "pistol_run"
const ANIM_RIFLE_IDLE := "rifle_idle"
const ANIM_RIFLE_WALK := "rifle_walk"
const ANIM_RIFLE_CROUCH_WALK := "rifle_crouch_walk"
const ANIM_RIFLE_RUN := "rifle_run"
const ANIM_PISTOL_CROUCH_IDLE := "pistol_crouch_idle"
const ANIM_RIFLE_CROUCH_IDLE := "rifle_crouch_idle"
const ANIM_RIFLE_FIRE := "rifle_fire"
const ANIM_RIFLE_RELOAD := "rifle_reload"
const ANIM_RIFLE_STAND_RELOAD := "rifle_stand_reload"
const ANIM_WALK := "walk"
const ANIM_RUN := "run"
const ANIM_BLEND := 0.15
const ANIM_CROUCH_IDLE := "crouch_idle"
const ANIM_CROUCH_RUN := "crouch_walk"
const ANIM_HIDE := "cover"
const ANIM_FIRE := "fire"
const ANIM_PUNCH := "punch"
const ANIM_THROW := "throw"
## The right hand passes over the shoulder and releases the item here.
const THROW_RELEASE_TIME := 0.8
const PUNCH_IMPACT_TIME := 16.0 / 30.0
const ANIM_DEATH_1 := "death1"
const ANIM_DEATH_2 := "death2"
const ANIM_DEATH_3 := "death3"
const HP_BAR_W := 0.90
const HP_BAR_H := 0.107
const FONT_NICK := 47
const FONT_FLOAT := 96
const DAMAGE_LABEL_SCALE := 0.7
const FONT_AIM := FONT_FLOAT # chance popup same size/style as damage

var player_id: String = ""
var nick: String = ""
var level: int = 0
var hp: int = 100
var max_hp: int = 100
var color: Color = Color(0.3, 0.65, 0.95)
var is_dead: bool = false
var is_dying: bool = false
var is_moving: bool = false
## Кто ведёт шаг: симуляция плана или сам ход. Чужой режим твин не трогает.
const MOTION_NONE := 0
const MOTION_SIM := 1
const MOTION_TURN := 2
var motion_owner: int = MOTION_NONE

var _model_root: Node3D
var _model: Node3D
var _anim: AnimationPlayer
var _skeleton: Skeleton3D
var _hips_bone: int = -1
var _hips_rest_xz: Vector2 = Vector2.ZERO
var _blood_puddle: Node3D
var _meshes: Array[MeshInstance3D] = []
var held_weapon: String = ""
var _weapon_stance: String = ""
var _weapon_attach: BoneAttachment3D
var _weapon_nodes: Dictionary = {}
var _cover_grip_base: Dictionary = {}
var _cover_grip_applied: Dictionary = {}
var _cover_rifle_anchor: Vector3 = Vector3.INF
const COVER_WEAPON_TRANSITION := 0.45
var _cover_weapon_time: float = COVER_WEAPON_TRANSITION
var _last_weapon_skin: String = ""
var _last_weapon_in_cover: bool = false
var _weapon_start_offset: Transform3D = Transform3D.IDENTITY
var _weapon_start_hand: Vector3 = Vector3.ZERO
var _cover_weapon_lift: float = 0.0
var _anim_idle: String = ""
var _anim_pistol_idle: String = ""
var _anim_pistol_walk: String = ""
var _anim_pistol_run: String = ""
var _anim_rifle_idle: String = ""
var _anim_rifle_walk: String = ""
var _anim_rifle_crouch_walk: String = ""
var _anim_rifle_run: String = ""
var _anim_pistol_crouch_idle: String = ""
var _anim_rifle_crouch_idle: String = ""
var _anim_rifle_fire: String = ""
var _anim_rifle_reload: String = ""
var _anim_rifle_stand_reload: String = ""
var _stand_reload_weapon_weight: float = 0.0
var _stand_reload_reference: Array[Transform3D] = []
var _anim_walk: String = ""
var _anim_run: String = ""
var _upper_bones: Array[int] = []
var _pistol_upper: Dictionary = {}
var _rifle_upper: Dictionary = {}
var _pistol_crouch_upper: Dictionary = {}
var _pistol_crouch_spine: Quaternion = Quaternion.IDENTITY
var _rifle_crouch_upper: Dictionary = {}
var _crouch_walk_upper_tracks: Dictionary = {}
var _anim_crouch_idle: String = ""
var _anim_crouch_run: String = ""
var _anim_hide: String = ""
var _anim_fire: String = ""
var _anim_punch: String = ""
var _punch_serial: int = 0
signal throw_released
var _anim_throw: String = ""
var _throw_active: bool = false
var _throw_overlay: bool = false
var _throw_time: float = 0.0
var _throw_did_release: bool = false
var _throw_tracks: Dictionary = {}
var _throw_base: Dictionary = {}
signal _fire_aim_finished
var _fire_serial: int = 0
var _fire_aim_pending: bool = false
var _fire_aim_elapsed: float = 0.0
var _fire_aim_duration: float = 0.0
var _knife_attack_weight: float = 0.0
## Sit or run shot: legs keep the posture clip, standing fire pose is copied onto upper bones.
var _fire_overlay_clip: String = ""
var _fire_overlay_time: float = 0.0
var _fire_overlay_len: float = 0.0
var _fire_overlay_tracks: Dictionary = {}
const FIRE_OVERLAY_BLEND_IN := 0.10
## Hold the aimed pose briefly before the shot so aiming is readable.
const FIRE_AIM_HOLD := 0.25
## Time in the firing clip where recoil begins.
const FIRE_RECOIL_START := 0.13
var _fire_retime_clip: String = ""
var _fire_retime_elapsed: float = 0.0
var _fire_retime_overlay: bool = false
const FIRE_OVERLAY_BLEND_OUT := 0.22
var _fire_overlay_weight: float = 0.0
var _fire_overlay_returning: bool = false
var _fire_overlay_serial: int = 0
const PISTOL_FIRE_DURATION := 0.9
const PISTOL_RECOIL_ATTACK := 0.035
const PISTOL_RECOIL_DURATION := 0.22
const PISTOL_RECOIL_HAND_DEG := 12.0
var _pistol_fire_active: bool = false
var _pistol_fire_time: float = 0.0
var _pistol_fire_end: float = 0.0
var _pistol_fire_weight: float = 0.0
var _pistol_recoil_time: float = -1.0
var _pistol_recoil_from: float = 0.0
var _pistol_recoil_strength: float = 1.0
var _pistol_recoil: float = 0.0
var _pistol_fire_base: Dictionary = {}
var _pistol_fire_spine: Quaternion = Quaternion.IDENTITY
var _anim_death_rifle: String = ""
var _anim_death_plain: String = ""
var _death_clips: Array[String] = []
var _death_clip: String = ""
var _death_fall_local: Vector3 = Vector3.ZERO
var _death_fall_reach: float = 0.0
var _ui_root: Node3D
var _label: Label3D
var _aim_label: Label3D
var _hp_root: Node3D
var _hp_bg: MeshInstance3D
var _hp_fill: MeshInstance3D
var _hp_bg_mesh: BoxMesh
var _hp_fill_mesh: BoxMesh
var _hp_fill_mat: StandardMaterial3D
var _mat: StandardMaterial3D
var _alive_color: Color = Color(0.3, 0.65, 0.95)
var _max_initialized: bool = false
var _move_tween: Tween
var posture: String = "stand"
var _aim_chance: Variant = null
var _feet_y: float = 0.0
## Select before adding the unit to the scene tree.
@export var model_id: String = UnitModels.DEFAULT_ID
var model_settings: UnitModels.Settings
var _ui_target_y: float = 0.0
var _ui_from_y: float = 0.0
var _ui_transition: float = 1.0
var _ui_height_initialized: bool = false


func _ready() -> void:
	model_settings = UnitModels.get_settings(model_id)
	_death_fall_local = model_settings.death_falls["death1"]["local"]
	_death_fall_reach = float(model_settings.death_falls["death1"]["reach"])
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(color.r, color.g, color.b, 0.0)
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.roughness = 0.55

	_model_root = Node3D.new()
	_model_root.name = "ModelRoot"
	_model_root.scale = Vector3.ONE * model_settings.scale
	add_child(_model_root)
	_spawn_model()

	# Screen-aligned UI (copies camera basis) — no Label3D billboard tilt.
	_ui_root = Node3D.new()
	_ui_root.name = "UnitUI"
	_ui_root.position = Vector3(0, model_settings.nameplate_height(posture), 0)
	add_child(_ui_root)

	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	_label.font_size = FONT_NICK
	_label.outline_size = 9
	_label.position = Vector3(0, 0.19, 0)
	_label.render_priority = 8
	_label.no_depth_test = true
	_ui_root.add_child(_label)

	_build_hp_bar()

	_aim_label = Label3D.new()
	_aim_label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	_aim_label.font_size = FONT_AIM
	_aim_label.outline_size = 16
	_aim_label.position = Vector3(0, model_settings.height + 1.15, 0)
	_aim_label.visible = false
	_aim_label.render_priority = 10
	_aim_label.no_depth_test = true
	add_child(_aim_label)

	_refresh_label()
	_refresh_hp_bar()
	_apply_posture_visual()
	_play_idle()


func _spawn_model() -> void:
	_model = model_settings.scene.instantiate() as Node3D
	_model_root.add_child(_model)
	_collect_meshes(_model)
	_polish_model_meshes()
	_anim = _find_anim_player(_model)
	_skeleton = _find_skeleton(_model)
	_cache_hips_bone()
	_ensure_weapon_attach()
	if _anim != null:
		## Sanitize "crouching _idle" → crouching_idle, then bind clips.
		_prepare_locomotion_anims()
		_anim_idle = _resolve_anim(ANIM_IDLE, "idle")
		_anim_pistol_idle = _resolve_anim_named(ANIM_PISTOL_IDLE)
		_anim_pistol_walk = _resolve_anim_named(ANIM_PISTOL_WALK)
		_anim_pistol_run = _resolve_anim_named(ANIM_PISTOL_RUN)
		_anim_rifle_idle = _resolve_anim_named(ANIM_RIFLE_IDLE)
		_anim_rifle_walk = _resolve_anim_named(ANIM_RIFLE_WALK)
		_anim_rifle_crouch_walk = _resolve_anim_named(ANIM_RIFLE_CROUCH_WALK)
		_anim_rifle_run = _resolve_anim_named(ANIM_RIFLE_RUN)
		_anim_pistol_crouch_idle = _resolve_anim_named(ANIM_PISTOL_CROUCH_IDLE)
		_anim_rifle_crouch_idle = _resolve_anim_named(ANIM_RIFLE_CROUCH_IDLE)
		_anim_rifle_fire = _resolve_anim_named(ANIM_RIFLE_FIRE)
		_anim_rifle_reload = _resolve_anim_named(ANIM_RIFLE_RELOAD)
		_anim_rifle_stand_reload = _resolve_anim_named(ANIM_RIFLE_STAND_RELOAD)
		_anim_walk = _resolve_anim(ANIM_WALK, "walk")
		if _anim_walk == "":
			_anim_walk = _anim_idle
		_anim_run = _resolve_anim(ANIM_RUN, "run")
		if _anim_run == "":
			_anim_run = _anim_walk
		_anim_crouch_idle = _resolve_anim(ANIM_CROUCH_IDLE, "crouch_idle")
		if _anim_crouch_idle == "":
			_anim_crouch_idle = _resolve_anim("", "crouching_idle")
		if _anim_crouch_idle == "":
			_anim_crouch_idle = _anim_idle
		_anim_crouch_run = _resolve_anim(ANIM_CROUCH_RUN, "crouch_walk")
		if _anim_crouch_run == "":
			_anim_crouch_run = _resolve_anim("", "crouching_run")
		if _anim_crouch_run == "":
			_anim_crouch_run = _anim_crouch_idle
		_anim_hide = _resolve_anim(ANIM_HIDE, "cover")
		if _anim_hide == "":
			_anim_hide = _resolve_anim("", "hiding")
		if _anim_hide == "":
			_anim_hide = _anim_idle
		_anim_punch = _resolve_anim_named(ANIM_PUNCH)
		_anim_throw = _resolve_anim_named(ANIM_THROW)
		_anim_fire = _resolve_anim(ANIM_FIRE, "fire")
		if _anim_fire == "":
			_anim_fire = _anim_idle
		_death_clips.clear()
		_anim_death_rifle = _resolve_anim(ANIM_DEATH_1, "")
		if _anim_death_rifle == "":
			_anim_death_rifle = _resolve_anim("", "fall")
		if _anim_death_rifle != "":
			_death_clips.append(_anim_death_rifle)
		var death2 := _resolve_anim(ANIM_DEATH_2, "")
		if death2 != "" and not _death_clips.has(death2):
			_death_clips.append(death2)
		var death3 := _resolve_anim_named(ANIM_DEATH_3)
		if death3 != "" and not _death_clips.has(death3) and model_settings.death_falls.has("death3"):
			_death_clips.append(death3)
		_anim_death_plain = _anim_death_rifle
		if _anim_death_plain == "" and not _death_clips.is_empty():
			_anim_death_plain = _death_clips[0]
		# Advance manually so walk/run can pin Hips after each pose.
		_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		_anim.playback_default_blend_time = ANIM_BLEND
		_anim.active = true
		_cache_weapon_upper_poses()
	if _meshes.is_empty():
		push_warning("ZZUnitView: %s has no meshes, falling back to capsule" % model_settings.scene.resource_path)
		_spawn_capsule_fallback()
	else:
		_model_root.position.y = -model_settings.foot_sink


func _polish_model_meshes() -> void:
	## Unit meshes import with LOD generation off, so the helmet keeps its full silhouette.
	for mi in _meshes:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var mesh := mi.mesh
		if mesh == null:
			continue
		for si in range(mesh.get_surface_count()):
			var mat := mi.get_active_material(si)
			if mat is BaseMaterial3D:
				var bm: BaseMaterial3D = mat
				## Shared imported material: no duplicate() per unit.
				bm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				bm.metallic = model_settings.metallic
				bm.roughness = model_settings.roughness
				if bm.normal_enabled:
					bm.normal_scale = model_settings.normal_scale
				bm.metallic_specular = model_settings.metallic_specular


func _is_death_clip(key_l: String) -> bool:
	if key_l.contains("death") or key_l.contains("fall") or key_l.contains("defeat"):
		return true
	for key in [ANIM_DEATH_1, ANIM_DEATH_2, ANIM_DEATH_3]:
		if model_settings.animations.has(key) and key_l.get_file() == str(model_settings.animations[key]).to_lower().get_file():
			return true
	return false


func _keeps_hip_sway(key_l: String) -> bool:
	## Idle sway is hip translation; freezing XZ plants the mesh and skates the feet.
	return _is_death_clip(key_l) or key_l.contains("idle") or key_l.get_file() == ANIM_PUNCH or key_l.get_file() == ANIM_THROW


func _prepare_locomotion_anims() -> void:
	for lib_name in _anim.get_animation_library_list():
		var lib: AnimationLibrary = _anim.get_animation_library(lib_name)
		## Snapshot keys — we may rename while iterating.
		var keys: Array = lib.get_animation_list()
		for anim_key in keys:
			var src := lib.get_animation(anim_key)
			if src == null:
				continue
			var dup: Animation = src.duplicate(true)
			var key_l := String(anim_key).to_lower()
			## Keep idle sway and fall/defeat root motion; strip walk/run drift.
			if not _keeps_hip_sway(key_l):
				_strip_hips_root_motion_tracks(dup)
			if _is_death_clip(key_l) or key_l.contains("fire") or key_l.get_file() == ANIM_PUNCH or key_l.get_file() == ANIM_THROW:
				dup.loop_mode = Animation.LOOP_NONE
			else:
				dup.loop_mode = Animation.LOOP_LINEAR
			## Keep imported clip names. rider.glb uses spaces.
			lib.remove_animation(anim_key)
			if lib.has_animation(String(anim_key)):
				lib.remove_animation(String(anim_key))
			lib.add_animation(String(anim_key), dup)


func _strip_hips_root_motion_tracks(anim: Animation) -> void:
	# Best-effort: freeze Hips translation keys (Godot track types vary by import).
	for ti in range(anim.get_track_count() - 1, -1, -1):
		var path := String(anim.track_get_path(ti))
		if not path.contains(model_settings.hips_bone):
			continue
		var t := anim.track_get_type(ti)
		if t == Animation.TYPE_POSITION_3D:
			var keys := anim.track_get_key_count(ti)
			if keys <= 0:
				continue
			var base: Vector3 = anim.track_get_key_value(ti, 0)
			for k in keys:
				var v: Vector3 = anim.track_get_key_value(ti, k)
				anim.track_set_key_value(ti, k, Vector3(base.x, v.y, base.z))
		elif t == Animation.TYPE_VALUE:
			# Some imports store Vector3 as value tracks on :position.
			if not path.contains("position"):
				continue
			var keys_v := anim.track_get_key_count(ti)
			if keys_v <= 0:
				continue
			var base_v: Variant = anim.track_get_key_value(ti, 0)
			if typeof(base_v) != TYPE_VECTOR3:
				continue
			var b: Vector3 = base_v
			for k in keys_v:
				var vv: Variant = anim.track_get_key_value(ti, k)
				if typeof(vv) != TYPE_VECTOR3:
					continue
				var v3: Vector3 = vv
				anim.track_set_key_value(ti, k, Vector3(b.x, v3.y, b.z))


func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n as Skeleton3D
	for c in n.get_children():
		var found := _find_skeleton(c)
		if found != null:
			return found
	return null


func _cache_hips_bone() -> void:
	_hips_bone = -1
	if _skeleton == null:
		return
	for i in _skeleton.get_bone_count():
		var bname := String(_skeleton.get_bone_name(i))
		if bname.contains(model_settings.hips_bone):
			_hips_bone = i
			var rest := _skeleton.get_bone_rest(i).origin
			_hips_rest_xz = Vector2(rest.x, rest.z)
			return


func _lock_hips_in_place() -> void:
	if _skeleton == null or _hips_bone < 0:
		return
	# Death clip may intentionally move the root; don't fight it.
	if is_dying or is_dead:
		return
	if _anim != null and _keeps_hip_sway(String(_anim.current_animation).to_lower()):
		return
	var p := _skeleton.get_bone_pose_position(_hips_bone)
	_skeleton.set_bone_pose_position(
		_hips_bone,
		Vector3(_hips_rest_xz.x, p.y, _hips_rest_xz.y)
	)


func _spawn_capsule_fallback() -> void:
	var capsule := CapsuleMesh.new()
	capsule.radius = CAPSULE_RADIUS
	capsule.height = CAPSULE_HEIGHT
	var body := MeshInstance3D.new()
	body.mesh = capsule
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = color
	body_mat.roughness = 0.55
	body.material_override = body_mat
	body.position = Vector3(0, CAPSULE_HEIGHT * 0.5, 0)
	_model_root.add_child(body)
	_meshes.append(body)


func _find_anim_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n as AnimationPlayer
	for c in n.get_children():
		var found := _find_anim_player(c)
		if found != null:
			return found
	return null


func _collect_meshes(n: Node) -> void:
	if n is MeshInstance3D:
		_meshes.append(n as MeshInstance3D)
	for c in n.get_children():
		_collect_meshes(c)


func _resolve_anim_named(preferred: String) -> String:
	if _anim == null:
		return ""
	preferred = str(model_settings.animations.get(preferred, preferred))
	for n in _anim.get_animation_list():
		var s := String(n)
		if s == preferred or s.ends_with("/" + preferred):
			return s
	return ""


func _resolve_anim(preferred: String, hint: String) -> String:
	if preferred != "":
		var exact := _resolve_anim_named(preferred)
		if exact != "":
			return exact
	if _anim == null or hint == "":
		return ""
	var hint_l := hint.to_lower()
	for n in _anim.get_animation_list():
		var s := String(n)
		var sl := s.to_lower()
		## Prefer clip whose leaf name contains the hint (skip junk Layer0).
		if sl.contains("layer"):
			continue
		if sl.contains(hint_l) or sl.get_file().contains(hint_l):
			return s
	return ""


func _is_playing_anim(anim_name: String) -> bool:
	if _anim == null or anim_name == "" or not _anim.is_playing():
		return false
	var cur := String(_anim.current_animation)
	return cur == anim_name or cur.ends_with("/" + anim_name) or cur.get_file() == anim_name


func _stance_for_weapon(weapon_id: String) -> String:
	match weapon_id:
		"revolver_38", "glock17", "uzi":
			return "pistol"
		"sawed_off", "saiga12", "ak47":
			return "rifle"
		_:
			return ""


func _weapon_idle_clip() -> String:
	if _weapon_stance == "pistol" and _anim_pistol_idle != "":
		return _anim_pistol_idle
	if _weapon_stance == "rifle" and _anim_rifle_idle != "":
		return _anim_rifle_idle
	return _anim_idle


func _weapon_crouch_idle_clip() -> String:
	if _weapon_stance == "pistol" and _anim_pistol_crouch_idle != "":
		return _anim_pistol_crouch_idle
	if _weapon_stance == "rifle" and _anim_rifle_crouch_idle != "":
		return _anim_rifle_crouch_idle
	return _anim_crouch_idle


func _idle_clip_for_posture() -> String:
	match posture:
		"sit":
			return _weapon_crouch_idle_clip()
		"cover":
			return _anim_hide
		_:
			return _weapon_idle_clip()


func set_held_weapon(weapon_id: String) -> void:
	var stance := _stance_for_weapon(weapon_id)
	if held_weapon == weapon_id and _weapon_stance == stance:
		return
	var previous_stance := _weapon_stance
	_cancel_throw()
	if _pistol_fire_active:
		_restore_cover_grip(true)
		_clear_pistol_fire()
	held_weapon = weapon_id
	_weapon_stance = stance
	_update_held_weapon_visual()
	if is_dead or is_dying:
		return
	if is_moving:
		if previous_stance != stance and (posture == "sit" or posture == "cover") and (previous_stance in ["rifle", "pistol"] or stance in ["rifle", "pistol"]):
			_play_locomotion()
		return
	_play_idle()


func _weapon_skin() -> String:
	if WEAPON_SCENES.has(held_weapon):
		return held_weapon
	return ""


func _ensure_weapon_attach() -> void:
	if _skeleton == null or _weapon_attach != null:
		return
	var hand := model_settings.bone_prefix + "RightHand"
	if _skeleton.find_bone(hand) < 0 and model_settings.bone_prefix == "mixamorig_":
		hand = "mixamorig:RightHand"
	if _skeleton.find_bone(hand) < 0:
		return
	_weapon_attach = BoneAttachment3D.new()
	_weapon_attach.name = "WeaponAttach"
	_weapon_attach.bone_name = hand
	_skeleton.add_child(_weapon_attach)
	for weapon_id in WEAPON_SCENES.keys():
		var node: Node3D = (WEAPON_SCENES[weapon_id] as PackedScene).instantiate() as Node3D
		_weapon_attach.add_child(node)
		_prepare_weapon_mesh(node)
		node.visible = false
		_weapon_nodes[weapon_id] = node


func _prepare_weapon_mesh(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for child in node.get_children():
		_prepare_weapon_mesh(child)


func _update_held_weapon_visual() -> void:
	_restore_cover_grip()
	if _weapon_nodes.is_empty():
		return
	var skin := ""
	if not is_dead and not is_dying and not _throw_active:
		skin = _weapon_skin()
	for weapon_id in _weapon_nodes.keys():
		var node: Node3D = _weapon_nodes[weapon_id]
		node.visible = weapon_id == skin
	if skin == "":
		_last_weapon_skin = ""
		_last_weapon_in_cover = false
		_cover_weapon_time = COVER_WEAPON_TRANSITION
		return
	var gun: Node3D = _weapon_nodes[skin]
	var grip := _weapon_marker_local(gun, "Grip")
	if not grip.is_finite():
		return
	var in_cover := posture == "cover" and _anim != null and String(_anim.current_animation) == _anim_hide
	if in_cover:
		if not _last_weapon_in_cover or _last_weapon_skin != skin:
			if _last_weapon_skin == skin and not _last_weapon_in_cover:
				_cover_weapon_time = 0.0
			else:
				_cover_weapon_time = COVER_WEAPON_TRANSITION
	else:
		_cover_weapon_time = COVER_WEAPON_TRANSITION

	if in_cover and _fit_weapon_in_cover(gun, skin, grip):
		if _cover_weapon_time < COVER_WEAPON_TRANSITION:
			var carried := _model_root.global_transform * _weapon_start_offset
			var target := gun.global_transform
			var weight := clampf(_cover_weapon_time / COVER_WEAPON_TRANSITION, 0.0, 1.0)
			var start_hand := _model_root.to_global(_weapon_start_hand)
			var current_hand := _cover_pos("RightHandMiddle1")
			var end_hand := _skeleton.to_global(_cover_rifle_fixed_anchor()) + Vector3.UP * _cover_weapon_lift
			var hand_path := end_hand - start_hand
			if hand_path.length_squared() > 0.0001:
				weight = clampf((current_hand - start_hand).dot(hand_path) / hand_path.length_squared(), 0.0, 1.0)
			var from_rot := carried.basis.orthonormalized().get_rotation_quaternion()
			var to_rot := target.basis.orthonormalized().get_rotation_quaternion()
			var scale_value := target.basis.get_scale().x
			var blended_basis := Basis(from_rot.slerp(to_rot, weight)).scaled(Vector3.ONE * scale_value)
			var start_grip := carried * grip
			var target_grip := target * grip
			# Follow the right hand immediately and settle onto the ground with it.
			var blended_grip := start_grip + (current_hand - start_hand)
			blended_grip += (target_grip - start_grip - hand_path) * weight
			gun.global_transform = Transform3D(blended_basis, blended_grip - blended_basis * grip)
			_keep_transition_weapon_above_ground(gun)
		_last_weapon_in_cover = true
		_last_weapon_skin = skin
		return

	if skin == "knife":
		_fit_knife_in_hand(gun, grip)
	elif PISTOL_SCALE.has(skin):
		_fit_pistol_between_hands(gun, float(PISTOL_SCALE[skin]), grip)
	else:
		_fit_rifle_to_hands(gun, grip, _weapon_marker_local(gun, "Guard"))
		if _stand_reload_weapon_weight > 0.0:
			_fit_rifle_for_standing_reload(gun, grip, _weapon_marker_local(gun, "Guard"))

	_last_weapon_in_cover = false
	_last_weapon_skin = skin
	if _skeleton != null and _cover_bone("RightHand") >= 0:
		_weapon_start_offset = _model_root.global_transform.affine_inverse() * gun.global_transform
		if _cover_bone("RightHandMiddle1") >= 0:
			_weapon_start_hand = _model_root.to_local(_cover_pos("RightHandMiddle1"))


## Keep the weapon from passing through the ground while it is being lowered.
func _keep_transition_weapon_above_ground(gun: Node3D) -> void:
	if not gun.has_meta("cover_transition_points"):
		var vertices := PackedVector3Array()
		for child in gun.find_children("*", "MeshInstance3D", true, false):
			var mi := child as MeshInstance3D
			if mi.mesh == null:
				continue
			var to_gun := gun.global_transform.affine_inverse() * mi.global_transform
			for s in range(mi.mesh.get_surface_count()):
				for v: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
					vertices.append(to_gun * v)
		var selected := PackedVector3Array()
		var seen := {}
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				for dz in range(-1, 2):
					if dx == 0 and dy == 0 and dz == 0:
						continue
					var dir := Vector3(dx, dy, dz)
					var best := -INF
					var best_i := -1
					for i in range(vertices.size()):
						var value := vertices[i].dot(dir)
						if value > best:
							best = value
							best_i = i
					if best_i >= 0 and not seen.has(best_i):
						seen[best_i] = true
						selected.append(vertices[best_i])
		gun.set_meta("cover_transition_points", selected)
	var points: PackedVector3Array = gun.get_meta("cover_transition_points")
	var low := INF
	for p in points:
		low = minf(low, (gun.global_transform * p).y)
	var floor_y := global_position.y + 0.002
	if low < floor_y:
		gun.global_position.y += floor_y - low


## Hold the knife in the right hand while using the unarmed animations.
func _fit_knife_in_hand(gun: Node3D, grip: Vector3) -> void:
	if _skeleton == null:
		return
	_skeleton.force_update_all_bone_transforms()
	var wrist := _bone_world(model_settings.bone_prefix + "RightHand")
	var middle := _bone_world(model_settings.bone_prefix + "RightHandMiddle1")
	var index := _bone_world(model_settings.bone_prefix + "RightHandIndex1")
	var pinky := _bone_world(model_settings.bone_prefix + "RightHandPinky1")
	if not wrist.is_finite() or not middle.is_finite() or not index.is_finite() or not pinky.is_finite():
		return
	var along := (middle - wrist).normalized()
	var blade := pinky - index
	blade -= along * blade.dot(along)
	if blade.length_squared() < 0.000001:
		return
	blade = blade.normalized()
	var x := -blade
	var y := along
	var z := x.cross(y).normalized()
	var basis := Basis(x, y, z).orthonormalized()
	if _knife_attack_weight > 0.0:
		## During the stab the blade continues the direction of the fist.
		var stab_x := -along
		var stab_y := -blade
		var stab := Basis(stab_x, stab_y, stab_x.cross(stab_y).normalized()).orthonormalized()
		var weight := smoothstep(0.0, 1.0, _knife_attack_weight)
		basis = Basis(basis.get_rotation_quaternion().slerp(stab.get_rotation_quaternion(), weight))
	var palm := wrist.lerp(middle, 0.75)
	var cavity := _finger_cavity_world("Right")
	if cavity.is_finite():
		palm = palm.lerp(cavity, 0.5)
	gun.global_transform = Transform3D(
		basis.scaled(Vector3.ONE * KNIFE_SCALE),
		palm - basis * (grip * KNIFE_SCALE)
	)


func _update_knife_attack_weight(delta: float) -> void:
	var target := 0.0
	if held_weapon == "knife" and _anim != null and _anim_punch != "" and not is_dead and not is_dying:
		if _fire_overlay_clip == _anim_punch:
			if not _fire_overlay_returning:
				target = 1.0
		elif _is_playing_anim(_anim_punch):
			var remaining := _anim.current_animation_length - _anim.current_animation_position
			if remaining > ANIM_BLEND:
				target = 1.0
	if held_weapon != "knife" or is_dead or is_dying:
		_knife_attack_weight = 0.0
		return
	_knife_attack_weight = move_toward(_knife_attack_weight, target, delta / ANIM_BLEND)


## Two-hand pistol stance: grip center between the palms, barrel along facing.
func _fit_pistol_between_hands(gun: Node3D, world_scale: float, grip_marker: Vector3) -> void:
	if _skeleton == null or gun == null:
		return
	_skeleton.force_update_all_bone_transforms()
	var grip_local := Vector3(grip_marker.x, grip_marker.y, 0.0)
	var right := _palm_world("Right")
	var left := _palm_world("Left")
	if not right.is_finite() or not left.is_finite():
		_fit_held_weapon(gun, world_scale, grip_local, 0.08, 0.045)
		return
	var right_cav := _finger_cavity_world("Right")
	var left_cav := _finger_cavity_world("Left")
	if right_cav.is_finite():
		right = right.lerp(right_cav, 0.85)
	if left_cav.is_finite():
		left = left.lerp(left_cav, 0.85)
	var hold := (right + left) * 0.5
	var aim := facing_forward_xz()
	aim.y = 0.0
	if aim.length_squared() < 0.0001:
		aim = Vector3(0.0, 0.0, 1.0)
	else:
		aim = aim.normalized()
	var basis := Basis()
	basis.x = -aim
	basis.y = Vector3.UP
	basis.z = basis.x.cross(basis.y)
	if basis.z.length_squared() < 0.0001:
		return
	basis.z = basis.z.normalized()
	basis.y = basis.z.cross(basis.x).normalized()
	basis = basis.orthonormalized()
	if _pistol_fire_active and _pistol_recoil > 0.0:
		var recoil := _pistol_recoil * smoothstep(0.0, 1.0, _pistol_fire_weight)
		basis = Basis(_pistol_recoil_axis(), deg_to_rad(PISTOL_RECOIL_HAND_DEG) * recoil) * basis
	gun.global_transform = Transform3D(
		basis.scaled(Vector3.ONE * world_scale),
		hold - basis * (grip_local * world_scale)
	)


func _fit_held_weapon(gun: Node3D, world_scale: float, grip_local: Vector3, palm_ahead: float, drop: float) -> void:
	if _skeleton == null or gun == null:
		return
	_skeleton.force_update_all_bone_transforms()
	var hand_i := _skeleton.find_bone(_weapon_attach.bone_name)
	if hand_i < 0:
		return
	var wrist: Vector3 = _skeleton.to_global(_skeleton.get_bone_global_pose(hand_i).origin)
	var aim := facing_forward_xz()
	aim.y = 0.0
	if aim.length_squared() < 0.0001:
		aim = Vector3(0.0, 0.0, 1.0)
	else:
		aim = aim.normalized()
	var palm := wrist + aim * palm_ahead + Vector3(0.0, -drop, 0.0)
	var basis := Basis()
	basis.x = -aim
	basis.y = Vector3.UP
	basis.z = basis.x.cross(basis.y)
	if basis.z.length_squared() < 0.0001:
		return
	basis.z = basis.z.normalized()
	basis.y = basis.z.cross(basis.x).normalized()
	basis = basis.orthonormalized()
	gun.global_transform = Transform3D(
		basis.scaled(Vector3.ONE * world_scale),
		palm - basis * (grip_local * world_scale)
	)


func _weapon_marker_local(gun: Node3D, marker_name: String) -> Vector3:
	var marker := gun.get_node_or_null(marker_name) as Node3D
	if marker == null:
		return Vector3.INF
	return marker.position


## World point at the barrel lip of the weapon currently in hand.
func punch_world() -> Vector3:
	if _skeleton != null:
		var hand := _bone_world(model_settings.bone_prefix + "RightHandMiddle1")
		if hand.is_finite():
			return hand
	return global_position + Vector3(0.0, model_settings.height * 0.62, 0.0)


func muzzle_world() -> Vector3:
	var fallback := global_position + Vector3(0.0, model_settings.height * 0.62, 0.0)
	if is_dead or is_dying:
		return fallback
	var skin := _weapon_skin()
	if skin == "" or not _weapon_nodes.has(skin):
		return fallback
	var gun: Node3D = _weapon_nodes[skin]
	if gun == null or not is_instance_valid(gun) or not gun.visible:
		return fallback
	var muzzle := gun.get_node_or_null("Muzzle") as Node3D
	if muzzle == null:
		return fallback
	return muzzle.global_position


const MuzzleFlashScene := preload("res://effects/MuzzleFlash.tscn")
var _muzzle_fx: Node3D


func play_muzzle_flash(action: String = "shoot", preview: bool = false, parent_node: Node3D = null) -> void:
	if not is_inside_tree() or held_weapon == "" or held_weapon == "knife":
		return
	_trigger_pistol_recoil()
	var skin := _weapon_skin()
	if skin == "" or not _weapon_nodes.has(skin):
		return
	var gun: Node3D = _weapon_nodes[skin]
	if gun == null or not is_instance_valid(gun) or not gun.visible:
		return
	var muzzle := gun.get_node_or_null("Muzzle") as Node3D
	if muzzle == null:
		return
	var fx := _muzzle_fx
	if (
		not is_instance_valid(fx)
		or fx.is_queued_for_deletion()
		or bool(fx.get_meta("zz_preview", false)) != preview
	):
		var container := parent_node
		if container == null:
			container = get_parent() as Node3D
		if container == null:
			return
		fx = MuzzleFlashScene.instantiate() as Node3D
		fx.set_meta("zz_preview", preview)
		container.add_child(fx)
		_muzzle_fx = fx
	fx.fire(self, muzzle, held_weapon, action)


## Right palm on the pistol grip, left palm on the handguard. Scale follows the hand span.
func _fit_rifle_to_hands(gun: Node3D, grip: Vector3, guard: Vector3) -> void:
	if _skeleton == null or gun == null:
		return
	if not grip.is_finite() or not guard.is_finite():
		return
	_skeleton.force_update_all_bone_transforms()
	var right := _palm_world("Right")
	var left := _palm_world("Left")
	if not right.is_finite() or not left.is_finite():
		return
	var left_cav := _finger_cavity_world("Left")
	## Sawed-off pistol grip sits in the curled right fingers, not on the back of the palm.
	if String(gun.name).begins_with("sawed_off"):
		var right_cav := _finger_cavity_world("Right")
		if right_cav.is_finite():
			right = right_cav
	else:
		right += Vector3(0.0, 0.020, 0.0)
	if left_cav.is_finite():
		left = left.lerp(left_cav, 0.55)
	var world_dir := left - right
	var span := world_dir.length()
	var local_dir := guard - grip
	var local_span := local_dir.length()
	## Hands already carry the pose and yaw. Facing only rejects a backwards span.
	var ahead := world_dir.dot(facing_forward_xz())
	if span < 0.12 or local_span < 0.01:
		_fit_held_weapon(gun, 0.88, grip, 0.02, 0.0)
		return
	if ahead < -0.02:
		world_dir = -world_dir
	world_dir /= span
	local_dir /= local_span
	var scale := clampf(span / local_span, RIFLE_SCALE_MIN, RIFLE_SCALE_MAX)
	if String(gun.name).begins_with("sawed_off"):
		scale = SAWED_OFF_SCALE
	elif String(gun.name).begins_with("ak47"):
		scale = AK47_SCALE
	elif String(gun.name).begins_with("saiga12"):
		scale = SAIGA12_SCALE
	var basis := _basis_mapping_hold(local_dir, world_dir)
	if basis.determinant() == 0.0:
		return
	gun.global_transform = Transform3D(
		basis.scaled(Vector3.ONE * scale),
		right - basis * (grip * scale)
	)


## The left hand leaves the rifle during a standing reload, so the rifle follows the right hand.
func _fit_rifle_for_standing_reload(gun: Node3D, grip: Vector3, guard: Vector3) -> void:
	if _skeleton == null or _anim == null or _anim_rifle_stand_reload == "":
		return
	if not grip.is_finite() or not guard.is_finite():
		return
	if _stand_reload_reference.is_empty():
		_cache_standing_reload_reference()
	var hand := _cover_bone("RightHand")
	if hand < 0:
		return
	var ref_hand := _stand_reload_reference[hand]
	var ref_right := _reload_reference_point("RightHand").lerp(_reload_reference_point("RightHandMiddle1"), 0.48)
	var ref_left := _reload_reference_point("LeftHand").lerp(_reload_reference_point("LeftHandMiddle1"), 0.48)
	var cavity := Vector3.ZERO
	var count := 0
	for leaf in ["HandIndex2", "HandIndex3", "HandMiddle2", "HandMiddle3", "HandRing2", "HandRing3", "HandPinky2", "HandPinky3"]:
		if _cover_bone("Left" + leaf) >= 0:
			cavity += _reload_reference_point("Left" + leaf)
			count += 1
	if count > 0:
		ref_left = ref_left.lerp(cavity / float(count), 0.55)
	var skeleton_basis := _skeleton.global_basis.orthonormalized()
	if String(gun.name).begins_with("sawed_off"):
		var right_cavity := Vector3.ZERO
		var right_count := 0
		for leaf in ["HandIndex2", "HandIndex3", "HandMiddle2", "HandMiddle3", "HandRing2", "HandRing3", "HandPinky2", "HandPinky3"]:
			if _cover_bone("Right" + leaf) >= 0:
				right_cavity += _reload_reference_point("Right" + leaf)
				right_count += 1
		if right_count > 0:
			ref_right = right_cavity / float(right_count)
	else:
		ref_right += _skeleton.global_basis.inverse() * Vector3(0.0, 0.020, 0.0)
	var ref_dir := skeleton_basis * (ref_left - ref_right)
	if ref_dir.length_squared() < 0.000001:
		return
	var ref_basis := _basis_mapping_hold((guard - grip).normalized(), ref_dir.normalized())
	var ref_world_hand := (skeleton_basis * ref_hand.basis).orthonormalized()
	var current_hand := (skeleton_basis * _skeleton.get_bone_global_pose(hand).basis).orthonormalized()
	var target := (current_hand * ref_world_hand.inverse() * ref_basis).orthonormalized()

	var right := _palm_world("Right")
	if String(gun.name).begins_with("sawed_off"):
		var current_cavity := _finger_cavity_world("Right")
		if current_cavity.is_finite():
			right = current_cavity
	else:
		right += Vector3(0.0, 0.020, 0.0)
	var normal := gun.global_transform.basis
	var scale_value := normal.get_scale().x
	var weight := smoothstep(0.0, 1.0, _stand_reload_weapon_weight)
	var rotation := normal.orthonormalized().get_rotation_quaternion().slerp(target.get_rotation_quaternion(), weight)
	var basis := Basis(rotation)
	gun.global_transform = Transform3D(basis.scaled(Vector3.ONE * scale_value), right - basis * (grip * scale_value))


func _reload_reference_point(leaf: String) -> Vector3:
	var idx := _cover_bone(leaf)
	if idx < 0:
		return Vector3.ZERO
	return _stand_reload_reference[idx].origin


func _cache_standing_reload_reference() -> void:
	var anim := _anim.get_animation(_anim_rifle_stand_reload)
	var count := _skeleton.get_bone_count()
	var positions: Array[Vector3] = []
	var rotations: Array[Quaternion] = []
	var scales: Array[Vector3] = []
	for i in count:
		var rest := _skeleton.get_bone_rest(i)
		positions.append(rest.origin)
		rotations.append(rest.basis.get_rotation_quaternion())
		scales.append(rest.basis.get_scale())
	var bones := {}
	for i in count:
		bones[String(_skeleton.get_bone_name(i))] = i
	for ti in anim.get_track_count():
		if not anim.track_is_enabled(ti) or anim.track_get_key_count(ti) == 0:
			continue
		var bone_name := _track_bone_name(anim.track_get_path(ti))
		if not bones.has(bone_name):
			continue
		var i: int = bones[bone_name]
		match anim.track_get_type(ti):
			Animation.TYPE_POSITION_3D:
				positions[i] = anim.position_track_interpolate(ti, 0.0)
			Animation.TYPE_ROTATION_3D:
				rotations[i] = anim.rotation_track_interpolate(ti, 0.0)
			Animation.TYPE_SCALE_3D:
				scales[i] = anim.scale_track_interpolate(ti, 0.0)
	var local: Array[Transform3D] = []
	for i in count:
		local.append(Transform3D(Basis(rotations[i]) * Basis.from_scale(scales[i]), positions[i]))
	_stand_reload_reference.resize(count)
	for i in count:
		var pose := local[i]
		var parent := _skeleton.get_bone_parent(i)
		while parent >= 0:
			pose = local[parent] * pose
			parent = _skeleton.get_bone_parent(parent)
		_stand_reload_reference[i] = pose


func _cover_bone(leaf: String) -> int:
	var idx := _skeleton.find_bone(model_settings.bone_prefix + leaf)
	if idx < 0 and model_settings.bone_prefix == "mixamorig_":
		idx = _skeleton.find_bone("mixamorig:" + leaf)
	return idx


func _cover_pos(leaf: String) -> Vector3:
	return _skeleton.to_global(_skeleton.get_bone_global_pose(_cover_bone(leaf)).origin)


func _restore_cover_grip(force: bool = false) -> void:
	if _cover_grip_base.is_empty():
		return
	if _skeleton != null:
		for idx: int in _cover_grip_base:
			var current := _skeleton.get_bone_pose_rotation(idx)
			var applied: Quaternion = _cover_grip_applied[idx]
			if force or current.is_equal_approx(applied):
				_skeleton.set_bone_pose_rotation(idx, _cover_grip_base[idx])
		_skeleton.force_update_all_bone_transforms()
	_cover_grip_base.clear()
	_cover_grip_applied.clear()


func _rotate_cover_bone(idx: int, rotation: Basis) -> void:
	var gp := _skeleton.global_transform * _skeleton.get_bone_global_pose(idx)
	var parent := _skeleton.get_bone_parent(idx)
	var pp := _skeleton.global_transform
	if parent >= 0:
		pp = _skeleton.global_transform * _skeleton.get_bone_global_pose(parent)
	var local := pp.basis.inverse() * (rotation * gp.basis)
	_skeleton.set_bone_pose_rotation(idx, local.orthonormalized().get_rotation_quaternion())
	_skeleton.force_update_all_bone_transforms()


func _aim_cover_bone(leaf: String, child: String, target: Vector3) -> void:
	var a := _cover_pos(leaf)
	var b := _cover_pos(child)
	if a.distance_squared_to(b) < 0.00000001 or a.distance_squared_to(target) < 0.00000001:
		return
	var current := (b - a).normalized()
	var desired := (target - a).normalized()
	if current.dot(desired) < -0.9999:
		return
	_rotate_cover_bone(_cover_bone(leaf), Basis(Quaternion(current, desired)))


func _move_cover_hand(side: String, offset: Vector3) -> void:
	for leaf: String in ["Arm", "ForeArm", "Hand"]:
		if _cover_bone(side + leaf) < 0:
			return
	var shoulder := _cover_pos(side + "Arm")
	var elbow := _cover_pos(side + "ForeArm")
	var hand := _cover_pos(side + "Hand")
	var target := hand + offset
	var l1 := shoulder.distance_to(elbow)
	var l2 := elbow.distance_to(hand)
	if shoulder.distance_to(target) <= 0.001 or l1 <= 0.001 or l2 <= 0.001:
		return
	var d := clampf(shoulder.distance_to(target), absf(l1 - l2) + 0.001, l1 + l2 - 0.001)
	var arm_dir := (target - shoulder).normalized()
	var x := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var radius := sqrt(maxf(0.0, l1 * l1 - x * x))
	var pole := (elbow - shoulder) - arm_dir * (elbow - shoulder).dot(arm_dir)
	if pole.length_squared() <= 0.00000001:
		return
	var new_elbow := shoulder + arm_dir * x + pole.normalized() * radius
	var hand_idx := _cover_bone(side + "Hand")
	var hand_rot := (_skeleton.global_transform * _skeleton.get_bone_global_pose(hand_idx)).basis.orthonormalized()
	_aim_cover_bone(side + "Arm", side + "ForeArm", new_elbow)
	_aim_cover_bone(side + "ForeArm", side + "Hand", target)
	var current_rot := (_skeleton.global_transform * _skeleton.get_bone_global_pose(hand_idx)).basis.orthonormalized()
	_rotate_cover_bone(hand_idx, hand_rot * current_rot.inverse())


## Fixed right-hand position from the cover animation, independent of idle sway.
func _cover_rifle_fixed_anchor() -> Vector3:
	if _cover_rifle_anchor.is_finite():
		return _cover_rifle_anchor
	var anim := _anim.get_animation(_anim_hide)
	var t := minf(0.5, anim.length)
	var result := Transform3D.IDENTITY
	var idx := _cover_bone("RightHandMiddle1")
	while idx >= 0:
		var rest := _skeleton.get_bone_rest(idx)
		var pos := rest.origin
		var rot := rest.basis.get_rotation_quaternion()
		var scl := rest.basis.get_scale()
		var bone_name := String(_skeleton.get_bone_name(idx))
		for ti in range(anim.get_track_count()):
			if not anim.track_is_enabled(ti) or anim.track_get_key_count(ti) == 0:
				continue
			var path := anim.track_get_path(ti)
			if path.get_subname_count() == 0 or String(path.get_subname(0)) != bone_name:
				continue
			match anim.track_get_type(ti):
				Animation.TYPE_POSITION_3D:
					pos = anim.position_track_interpolate(ti, t)
				Animation.TYPE_ROTATION_3D:
					rot = anim.rotation_track_interpolate(ti, t)
				Animation.TYPE_SCALE_3D:
					scl = anim.scale_track_interpolate(ti, t)
		if idx == _hips_bone and not _keeps_hip_sway(_anim_hide.to_lower()):
			pos.x = _hips_rest_xz.x
			pos.z = _hips_rest_xz.y
		result = Transform3D(Basis(rot).scaled_local(scl), pos) * result
		idx = _skeleton.get_bone_parent(idx)
	_cover_rifle_anchor = result.origin
	return _cover_rifle_anchor


## Lay any weapon flat on the ground beneath the right hand.
func _fit_weapon_in_cover(gun: Node3D, skin: String, grip: Vector3) -> bool:
	var bones: Array[String] = ["RightArm", "RightForeArm", "RightHand", "RightHandMiddle1"]
	for leaf in bones:
		if _cover_bone(leaf) < 0:
			return false
	if not gun.has_meta("cover_bounds"):
		var bottom := INF
		var top := -INF
		for child in gun.find_children("*", "MeshInstance3D", true, false):
			var mi := child as MeshInstance3D
			if mi.mesh == null:
				continue
			var to_gun := gun.global_transform.affine_inverse() * mi.global_transform
			for s in range(mi.mesh.get_surface_count()):
				for v: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
					var local := to_gun * v
					bottom = minf(bottom, local.z)
					top = maxf(top, local.z)
		if not is_finite(bottom):
			return false
		gun.set_meta("cover_bounds", Vector2(bottom, top))
	var bounds: Vector2 = gun.get_meta("cover_bounds")
	var world_scale := AK47_SCALE
	if PISTOL_SCALE.has(skin):
		world_scale = float(PISTOL_SCALE[skin])
	elif skin == "sawed_off":
		world_scale = SAWED_OFF_SCALE
	elif skin == "saiga12":
		world_scale = SAIGA12_SCALE
	elif skin == "knife":
		world_scale = KNIFE_SCALE
	var knuckle := _skeleton.to_global(_cover_rifle_fixed_anchor())
	var forward := facing_forward_xz()
	var direction := Vector3.UP.cross(forward).normalized()
	var x := -direction
	var z := Vector3.UP
	var y := z.cross(x).normalized()
	var basis := Basis(x, y, z)
	var anchor := Vector3(grip.x, grip.y + 0.038, 0.0)
	if skin != "ak47":
		var muzzle := _weapon_marker_local(gun, "Muzzle")
		if muzzle.is_finite():
			anchor.y = lerpf(grip.y, muzzle.y, 0.65)
	if skin == "knife":
		anchor = grip
	if skin == "uzi":
		# Place the rear stock of the Uzi beneath the right hand.
		anchor.x = 0.33
	var origin := knuckle - basis * (anchor * world_scale)
	origin.y = global_position.y + 0.002 - bounds.x * world_scale
	var lift := 0.03 + ((bounds.y - bounds.x) * world_scale - 0.074744 * AK47_SCALE)
	lift = maxf(lift, 0.0)
	if skin == "sawed_off":
		# The grip is thinner than the barrels, so keep the hand lower on it.
		lift = 0.03

	for leaf: String in ["RightArm", "RightForeArm", "RightHand"]:
		var idx := _cover_bone(leaf)
		_cover_grip_base[idx] = _skeleton.get_bone_pose_rotation(idx)
	_cover_weapon_lift = lift
	var lift_weight := smoothstep(0.0, 1.0, _cover_weapon_time / COVER_WEAPON_TRANSITION)
	_move_cover_hand("Right", Vector3.UP * lift * lift_weight)
	for idx: int in _cover_grip_base:
		_cover_grip_applied[idx] = _skeleton.get_bone_pose_rotation(idx)
	_weapon_attach.on_skeleton_update()
	gun.global_transform = Transform3D(basis.scaled(Vector3.ONE * world_scale), origin)
	return true

func _palm_world(side: String) -> Vector3:
	var wrist := _bone_world(model_settings.bone_prefix + ("%sHand" % side))
	var knuckle := _bone_world(model_settings.bone_prefix + ("%sHandMiddle1" % side))
	if not wrist.is_finite():
		return wrist
	if not knuckle.is_finite():
		return wrist
	return wrist.lerp(knuckle, 0.48)


func _finger_cavity_world(side: String) -> Vector3:
	var acc := Vector3.ZERO
	var count := 0
	for leaf in ["HandIndex2", "HandIndex3", "HandMiddle2", "HandMiddle3", "HandRing2", "HandRing3", "HandPinky2", "HandPinky3"]:
		var p := _bone_world(model_settings.bone_prefix + ("%s%s" % [side, leaf]))
		if p.is_finite():
			acc += p
			count += 1
	if count == 0:
		return Vector3.INF
	return acc / float(count)


func _bone_world(bone_name: String) -> Vector3:
	var idx := _skeleton.find_bone(bone_name)
	if idx < 0 and model_settings.bone_prefix == "mixamorig_":
		idx = _skeleton.find_bone(bone_name.replace("_", ":"))
	if idx < 0:
		return Vector3.INF
	return _skeleton.to_global(_skeleton.get_bone_global_pose(idx).origin)


## Maps the grip-to-handguard axis onto the right-to-left palm line and keeps the rifle upright.
func _basis_mapping_hold(local_dir: Vector3, world_dir: Vector3) -> Basis:
	var local_basis := _hold_basis(local_dir)
	var world_basis := _hold_basis(world_dir)
	if local_basis.determinant() == 0.0 or world_basis.determinant() == 0.0:
		return Basis()
	return (world_basis * local_basis.inverse()).orthonormalized()


func _hold_basis(forward: Vector3) -> Basis:
	var up := Vector3.UP - forward * Vector3.UP.dot(forward)
	if up.length_squared() < 0.0001:
		up = Vector3.FORWARD - forward * Vector3.FORWARD.dot(forward)
	if up.length_squared() < 0.0001:
		return Basis()
	up = up.normalized()
	var side := up.cross(forward)
	if side.length_squared() < 0.0001:
		return Basis()
	side = side.normalized()
	up = forward.cross(side).normalized()
	var basis := Basis()
	basis.x = side
	basis.y = up
	basis.z = forward
	return basis.orthonormalized()


func _clip_leaf(anim_name: String) -> String:
	if anim_name.contains("/"):
		return anim_name.get_file()
	return anim_name


func _is_upper_weapon_bone(bone_name: String) -> bool:
	var n := bone_name.to_lower()
	if n.contains("hips") or n.contains("upleg") or n.contains("leg") or n.contains("foot") or n.contains("toe"):
		return false
	return (
		n.contains("spine")
		or n.contains("neck")
		or n.contains("head")
		or n.contains("shoulder")
		or n.contains("arm")
		or n.contains("hand")
		or n.contains("thumb")
		or n.contains("index")
		or n.contains("middle")
		or n.contains("ring")
		or n.contains("pinky")
	)


func _cache_weapon_upper_poses() -> void:
	_upper_bones.clear()
	_pistol_upper.clear()
	_rifle_upper.clear()
	_pistol_crouch_upper.clear()
	_rifle_crouch_upper.clear()
	_crouch_walk_upper_tracks.clear()
	if _skeleton == null or _anim == null:
		return
	for i in _skeleton.get_bone_count():
		if _is_upper_weapon_bone(String(_skeleton.get_bone_name(i))):
			_upper_bones.append(i)
	if _anim_pistol_idle != "":
		_pistol_upper = _sample_upper_pose(_anim_pistol_idle)
	if _anim_rifle_idle != "":
		_rifle_upper = _sample_upper_pose(_anim_rifle_idle)
	if _anim_pistol_crouch_idle != "":
		_pistol_crouch_upper = _sample_upper_pose(_anim_pistol_crouch_idle)
	if _anim_rifle_crouch_idle != "":
		_rifle_crouch_upper = _sample_upper_pose(_anim_rifle_crouch_idle)


func _sample_upper_pose(clip: String) -> Dictionary:
	var pose := {}
	var prev_blend := _anim.playback_default_blend_time
	_anim.playback_default_blend_time = 0.0
	_anim.play(clip, 0.0)
	_anim.seek(0.0, true)
	_anim.advance(0.0)
	if _skeleton != null:
		_skeleton.force_update_all_bone_transforms()
	for i in _upper_bones:
		pose[i] = [
			_skeleton.get_bone_pose_rotation(i),
			_skeleton.get_bone_pose_position(i),
		]
	if _skeleton != null and clip == _anim_pistol_idle:
		var spine := _cover_bone("Spine")
		if spine >= 0:
			_pistol_fire_spine = _skeleton.get_bone_global_pose(spine).basis.orthonormalized().get_rotation_quaternion()
	if _skeleton != null and clip == _anim_pistol_crouch_idle:
		var spine := _cover_bone("Spine")
		if spine >= 0:
			_pistol_crouch_spine = _skeleton.get_bone_global_pose(spine).basis.orthonormalized().get_rotation_quaternion()
	_anim.playback_default_blend_time = prev_blend
	return pose


func _weapon_upper_pose(crouched: bool) -> Dictionary:
	if crouched:
		if _weapon_stance == "pistol" and not _pistol_crouch_upper.is_empty():
			return _pistol_crouch_upper
		if _weapon_stance == "rifle" and not _rifle_crouch_upper.is_empty():
			return _rifle_crouch_upper
	if _weapon_stance == "pistol":
		return _pistol_upper
	return _rifle_upper


func _apply_weapon_upper() -> void:
	if _skeleton == null or is_dying or is_dead or _weapon_stance == "":
		return
	if _anim == null or not _anim.is_playing():
		return
	var leaf := _clip_leaf(String(_anim.current_animation))
	var walk_leaf := _clip_leaf(_anim_walk)
	var run_leaf := _clip_leaf(_anim_run)
	var crouch_leaf := _clip_leaf(_anim_crouch_run)
	if _weapon_stance == "pistol" and not _pistol_crouch_upper.is_empty():
		var pistol_crouch := leaf == crouch_leaf or (_anim_rifle_crouch_walk != "" and leaf == _clip_leaf(_anim_rifle_crouch_walk))
		if pistol_crouch:
			_apply_pistol_crouch_upper()
			return
	if leaf != walk_leaf and leaf != run_leaf and leaf != crouch_leaf:
		return
	if leaf == crouch_leaf and _apply_crouch_walk_upper():
		return
	var pose: Dictionary = _weapon_upper_pose(leaf == crouch_leaf)
	if pose.is_empty():
		return
	for bone_i in pose.keys():
		var stored: Array = pose[bone_i]
		_skeleton.set_bone_pose_rotation(int(bone_i), stored[0])
		_skeleton.set_bone_pose_position(int(bone_i), stored[1])


## Keep the crouched pistol pose steady while the pelvis and legs move.
func _apply_pistol_crouch_upper() -> void:
	for bone_i: int in _pistol_crouch_upper:
		var stored: Array = _pistol_crouch_upper[bone_i]
		_skeleton.set_bone_pose_rotation(bone_i, stored[0])
		_skeleton.set_bone_pose_position(bone_i, stored[1])
	var spine := _cover_bone("Spine")
	if spine >= 0:
		var local := _pistol_crouch_spine
		var parent := _skeleton.get_bone_parent(spine)
		if parent >= 0:
			_skeleton.force_update_all_bone_transforms()
			var parent_rot := _skeleton.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
			local = parent_rot.inverse() * _pistol_crouch_spine
		_skeleton.set_bone_pose_rotation(spine, local.normalized())


func _apply_crouch_walk_upper() -> bool:
	var clip := ""
	if _weapon_stance == "pistol":
		clip = _anim_pistol_walk
	elif _weapon_stance == "rifle":
		clip = _anim_rifle_walk
	if clip == "" or not _anim.has_animation(clip):
		return false
	var anim := _anim.get_animation(clip)
	if anim == null or anim.length <= 0.0:
		return false
	if not _crouch_walk_upper_tracks.has(clip):
		var upper: Dictionary = {}
		for bone_i in _upper_bones:
			upper[String(_skeleton.get_bone_name(bone_i))] = bone_i
		var tracks: Array = []
		for ti in anim.get_track_count():
			if not anim.track_is_enabled(ti) or anim.track_get_key_count(ti) == 0:
				continue
			var bone := _track_bone_name(anim.track_get_path(ti))
			if not upper.has(bone):
				continue
			var track_type := anim.track_get_type(ti)
			if track_type == Animation.TYPE_ROTATION_3D or track_type == Animation.TYPE_POSITION_3D:
				tracks.append([int(upper[bone]), ti, track_type])
		_crouch_walk_upper_tracks[clip] = tracks
	var cached: Array = _crouch_walk_upper_tracks[clip]
	if cached.is_empty():
		return false
	var base_length := _anim.current_animation_length
	var phase := _anim.current_animation_position / base_length if base_length > 0.0 else 0.0
	var t := fposmod(phase, 1.0) * anim.length
	for track in cached:
		var bone_i: int = track[0]
		var ti: int = track[1]
		if int(track[2]) == Animation.TYPE_ROTATION_3D:
			_skeleton.set_bone_pose_rotation(bone_i, anim.rotation_track_interpolate(ti, t))
		else:
			_skeleton.set_bone_pose_position(bone_i, anim.position_track_interpolate(ti, t))
	return true


func _move_clip_for_posture() -> String:
	match posture:
		"sit", "cover":
			if (_weapon_stance == "rifle" or _weapon_stance == "pistol") and _anim_rifle_crouch_walk != "":
				return _anim_rifle_crouch_walk
			## Low profile: crouch-run while shifting in cover.
			return _anim_crouch_run
		"run":
			if _weapon_stance == "rifle" and _anim_rifle_run != "":
				return _anim_rifle_run
			if _weapon_stance == "pistol" and _anim_pistol_run != "":
				return _anim_pistol_run
			return _anim_run
		_:
			if _weapon_stance == "rifle" and _anim_rifle_walk != "":
				return _anim_rifle_walk
			if _weapon_stance == "pistol" and _anim_pistol_walk != "":
				return _anim_pistol_walk
			return _anim_walk


func _play_idle() -> void:
	var clip := _idle_clip_for_posture()
	if _anim == null or clip == "" or is_dead or is_dying:
		return
	if _is_playing_anim(clip):
		return
	_play_clip(clip)


func _play_locomotion() -> void:
	var clip := _move_clip_for_posture()
	if _anim == null or clip == "" or is_dead or is_dying:
		return
	# Critical: StringName != String would restart the clip every hex.
	if _is_playing_anim(clip):
		return
	_play_clip(clip)


func _play_clip(clip: String, blend: float = ANIM_BLEND) -> void:
	var speed := 1.0
	if clip == _anim_walk:
		speed = float(model_settings.animation_speeds["walk"])
	elif clip == _anim_rifle_walk:
		speed = float(model_settings.animation_speeds["rifle_walk"])
	elif clip == _anim_rifle_run:
		speed = float(model_settings.animation_speeds["rifle_run"])
	elif clip == _anim_pistol_walk:
		speed = float(model_settings.animation_speeds["pistol_walk"])
	elif clip == _anim_pistol_run:
		speed = float(model_settings.animation_speeds["pistol_run"])
	elif clip == _anim_crouch_run or clip == _anim_rifle_crouch_walk:
		speed = float(model_settings.animation_speeds["crouch_walk"])
	if clip == _anim_hide and _weapon_skin() != "" and blend > 0.0:
		blend = COVER_WEAPON_TRANSITION
	_anim.play(clip, blend, speed)


func prepare_death() -> void:
	if _death_clips.is_empty():
		_death_clip = _anim_death_rifle if _anim_death_rifle != "" else _anim_death_plain
	else:
		_death_clip = _death_clips[randi() % _death_clips.size()]
	_set_death_fall()


func _set_death_fall() -> void:
	var key := "death1"
	var death2 := _resolve_anim_named(ANIM_DEATH_2)
	if _death_clip.ends_with(ANIM_DEATH_2) or (death2 != "" and _death_clip == death2):
		key = "death2"
	var death3 := _resolve_anim_named(ANIM_DEATH_3)
	if death3 != "" and _death_clip == death3:
		key = "death3"
	_death_fall_local = model_settings.death_falls[key]["local"]
	_death_fall_reach = float(model_settings.death_falls[key]["reach"])


func death_fall_reach() -> float:
	return _death_fall_reach


func death_fall_dir_world(yaw: float = NAN) -> Vector3:
	var use_yaw := facing_yaw() if is_nan(yaw) else yaw
	var local := _death_fall_local
	var c := cos(use_yaw)
	var s := sin(use_yaw)
	return Vector3(local.x * c + local.z * s, 0.0, -local.x * s + local.z * c)


func yaw_for_death_fall(world_dir: Vector3) -> float:
	var dir := world_dir
	dir.y = 0.0
	if dir.length_squared() < 0.0001:
		return facing_yaw()
	var want := atan2(dir.x, dir.z)
	var local_ang := atan2(_death_fall_local.x, _death_fall_local.z)
	return want - local_ang


func _anim_length(anim_name: String) -> float:
	if _anim == null or anim_name == "":
		return 0.0
	var a := _anim.get_animation(anim_name)
	if a == null:
		return 0.0
	return maxf(a.length, 0.05)


func face_world(world_target: Vector3) -> void:
	_face_toward(world_target)


func facing_forward_xz() -> Vector3:
	var yaw := facing_yaw()
	return Vector3(sin(yaw), 0.0, cos(yaw))


func facing_yaw() -> float:
	if _model_root == null:
		return 0.0
	## Sum Y turns up the Node3D chain. Sandbox/inventory rotate a parent pivot,
	## while battle turns only ModelRoot — both must aim the held weapon.
	var yaw := 0.0
	var node: Node = _model_root
	while node is Node3D:
		yaw += (node as Node3D).rotation.y
		node = node.get_parent()
	return yaw


func set_facing_yaw(yaw: float) -> void:
	if _model_root == null:
		return
	_model_root.rotation.y = yaw


func yaw_toward(from_world: Vector3, to_world: Vector3) -> float:
	var d := to_world - from_world
	d.y = 0.0
	if d.length_squared() < 0.0001:
		return facing_yaw()
	return atan2(d.x, d.z) + model_settings.yaw_offset


func _fire_clip() -> String:
	if _weapon_stance == "rifle" and _anim_rifle_fire != "":
		return _anim_rifle_fire
	if _anim_fire == "" or _anim_fire == _anim_idle:
		return _idle_clip_for_posture()
	return _anim_fire


func _reload_clip_for_posture() -> String:
	if posture != "sit" and posture != "cover" and _anim_rifle_stand_reload != "":
		return _anim_rifle_stand_reload
	return _anim_rifle_reload


func start_reload(window: float = 0.0) -> bool:
	if is_dead or is_dying:
		return false
	var clip := _reload_clip_for_posture()
	if _anim == null or _weapon_stance != "rifle" or clip == "":
		return false
	var speed := 1.0
	var natural := reload_clip_length()
	if window > 0.05 and natural > window:
		speed = natural / window
	_cancel_throw()
	_anim.play(clip, ANIM_BLEND, speed)
	return true


func reload_clip_length() -> float:
	var clip := _reload_clip_for_posture()
	if clip == "":
		return 0.35
	return maxf(_anim_length(clip), 0.35)


func reload_play_length(window: float) -> float:
	var natural := reload_clip_length()
	if window > 0.05 and natural > window:
		return window
	return natural


func finish_reload_pose() -> void:
	if not is_dead and not is_dying and not is_moving:
		_play_idle()


func play_reload() -> bool:
	if not start_reload():
		return false
	await get_tree().create_timer(reload_clip_length()).timeout
	finish_reload_pose()
	return true


func play_fire() -> void:
	if is_dead or is_dying:
		return
	_cancel_throw()
	if (held_weapon == "" or held_weapon == "knife") and _anim_punch != "":
		play_punch()
		return
	var fire_clip := _fire_clip()
	if _anim == null or fire_clip == "":
		await get_tree().create_timer(0.15).timeout
		return
	if fire_clip == "":
		fire_clip = _idle_clip_for_posture()
	_fire_serial += 1
	var fire_serial := _fire_serial
	if _fire_aim_pending:
		_fire_aim_pending = false
		_fire_aim_finished.emit()
	_fire_aim_pending = true
	_fire_aim_elapsed = 0.0
	_fire_aim_duration = ANIM_BLEND
	_fire_retime_clip = ""
	_fire_retime_elapsed = 0.0
	if _weapon_stance == "pistol" and _skeleton != null and not _pistol_upper.is_empty():
		_clear_fire_overlay()
		_fire_retime_overlay = false
		if not _pistol_fire_active:
			_pistol_fire_weight = 0.0
		_pistol_fire_active = true
		_pistol_fire_time = 0.0
		_pistol_fire_end = PISTOL_FIRE_DURATION
		_fire_aim_duration = FIRE_OVERLAY_BLEND_IN * (1.0 - _pistol_fire_weight)
		if posture == "run" and is_moving:
			_play_locomotion()
		elif posture == "run":
			_play_idle()
		return
	if fire_clip == _anim_rifle_fire or fire_clip == _anim_fire:
		_fire_retime_clip = fire_clip
	## Sit and run keep their leg clip. The standing fire clip is only an upper-body overlay.
	if (posture == "sit" or posture == "run") and fire_clip != _idle_clip_for_posture():
		_fire_retime_overlay = true
		_begin_fire_overlay(fire_clip)
		_fire_aim_duration = FIRE_OVERLAY_BLEND_IN * (1.0 - _fire_overlay_weight)
		var serial := _fire_overlay_serial
		await get_tree().create_timer(_fire_overlay_len).timeout
		var still_this_shot := _fire_overlay_clip == fire_clip and serial == _fire_overlay_serial
		if still_this_shot:
			_fire_overlay_returning = true
		if still_this_shot and not is_dead and not is_dying:
			if is_moving:
				_play_locomotion()
			elif posture == "sit" or posture == "run":
				_play_idle()
		return
	_fire_retime_overlay = false
	var restart := _fire_retime_clip != "" and _is_playing_anim(fire_clip)
	_play_clip(fire_clip)
	if restart:
		_anim.seek(0.0, false)
	await get_tree().create_timer(_anim_length(fire_clip)).timeout
	if not is_inside_tree() or fire_serial != _fire_serial:
		return
	## The clip may already have finished. assigned_animation still identifies it
	## unless another action has taken over.
	if String(_anim.assigned_animation) != fire_clip:
		return
	if not is_dead and not is_dying and not is_moving:
		_play_idle()


static func wait_fire_aim(actor: ZZUnitView) -> void:
	if is_instance_valid(actor) and actor._fire_aim_pending:
		await actor._fire_aim_finished


func _exit_tree() -> void:
	_clear_blood_puddle()
	if _fire_aim_pending:
		_fire_aim_pending = false
		_fire_aim_finished.emit()


func _fire_animation_time(elapsed: float, length: float) -> float:
	var shot := _fire_aim_duration + FIRE_AIM_HOLD
	if shot <= 0.0 or shot >= length or length <= FIRE_RECOIL_START:
		return elapsed
	if elapsed <= shot:
		return FIRE_RECOIL_START * elapsed / shot
	if elapsed >= length:
		return length
	return lerpf(FIRE_RECOIL_START, length, (elapsed - shot) / (length - shot))


func _update_fire_aim(delta: float) -> void:
	if not _fire_aim_pending:
		return
	_fire_aim_elapsed += delta
	if _fire_aim_elapsed + 0.00001 >= _fire_aim_duration + FIRE_AIM_HOLD or is_dead or is_dying:
		_fire_aim_pending = false
		_fire_aim_finished.emit()


func play_punch() -> void:
	if is_dead or is_dying:
		return
	_cancel_throw()
	if _pistol_fire_active:
		_restore_cover_grip(true)
		_clear_pistol_fire()
	if _anim == null or _anim_punch == "":
		return
	_punch_serial += 1
	_fire_retime_clip = ""
	var serial := _punch_serial
	var length := _anim_length(_anim_punch)
	if posture == "sit" or posture == "run" or is_moving:
		_begin_fire_overlay(_anim_punch)
		var overlay_serial := _fire_overlay_serial
		await get_tree().create_timer(maxf(0.05, length - FIRE_OVERLAY_BLEND_OUT)).timeout
		if serial == _punch_serial and overlay_serial == _fire_overlay_serial and _fire_overlay_clip == _anim_punch:
			_fire_overlay_returning = true
		return
	_clear_fire_overlay()
	_anim.play(_anim_punch, ANIM_BLEND, 1.0)
	_anim.seek(0.0, false)
	await get_tree().create_timer(length).timeout
	if not is_inside_tree() or serial != _punch_serial or is_dead or is_dying:
		return
	if String(_anim.assigned_animation) != _anim_punch:
		return
	if is_moving:
		_play_locomotion()
	else:
		_play_idle()


## Shared throw animation for grenades and other throwable items.
func play_throw() -> bool:
	if is_dead or is_dying or _anim == null or _skeleton == null or _anim_throw == "":
		return false
	_restore_cover_grip(true)
	_restore_throw_base()
	if _pistol_fire_active:
		_clear_pistol_fire()
	_clear_fire_overlay()
	_fire_retime_clip = ""
	_fire_retime_overlay = false
	_fire_serial += 1
	if _fire_aim_pending:
		_fire_aim_pending = false
		_fire_aim_finished.emit()
	_punch_serial += 1

	_throw_active = true
	_throw_time = 0.0
	_throw_did_release = false
	_throw_overlay = posture != "stand" or is_moving
	if _throw_tracks.is_empty():
		var anim := _anim.get_animation(_anim_throw)
		for ti in anim.get_track_count():
			var bone_i := _skeleton.find_bone(_track_bone_name(anim.track_get_path(ti)))
			if bone_i < 0:
				continue
			var track_type := anim.track_get_type(ti)
			if track_type != Animation.TYPE_ROTATION_3D and track_type != Animation.TYPE_POSITION_3D:
				continue
			if not _throw_tracks.has(bone_i):
				_throw_tracks[bone_i] = [-1, -1]
			if track_type == Animation.TYPE_ROTATION_3D:
				_throw_tracks[bone_i][0] = ti
			else:
				_throw_tracks[bone_i][1] = ti
	if not _throw_overlay:
		_anim.play(_anim_throw, ANIM_BLEND, 1.0)
		_anim.seek(0.0, false)
	elif String(_anim.assigned_animation) == _anim_throw:
		if is_moving:
			_play_locomotion()
		else:
			_play_idle()
	_update_held_weapon_visual()
	return true


func _restore_throw_base() -> void:
	if _throw_base.is_empty():
		return
	if _skeleton != null:
		for idx: int in _throw_base:
			var base: Array = _throw_base[idx]
			_skeleton.set_bone_pose_rotation(idx, base[0])
			_skeleton.set_bone_pose_position(idx, base[1])
		_skeleton.force_update_all_bone_transforms()
	_throw_base.clear()


func _cancel_throw(return_to_pose: bool = true) -> void:
	if not _throw_active:
		return
	_restore_cover_grip(true)
	_restore_throw_base()
	_throw_active = false
	_throw_overlay = false
	_throw_time = 0.0
	if return_to_pose and _anim != null and not is_dead and not is_dying:
		if String(_anim.assigned_animation) == _anim_throw:
			if is_moving:
				_play_locomotion()
			else:
				_play_idle()
	_update_held_weapon_visual()


func _update_throw(delta: float) -> void:
	if not _throw_active:
		return
	if is_dead or is_dying or _anim == null or _skeleton == null:
		_cancel_throw(false)
		return
	if not _throw_overlay and String(_anim.assigned_animation) != _anim_throw:
		_cancel_throw(false)
		return
	_throw_time += delta
	var anim := _anim.get_animation(_anim_throw)
	var length := anim.length
	if not _throw_did_release and _throw_time >= THROW_RELEASE_TIME:
		_throw_did_release = true
		throw_released.emit()
	if not _throw_active:
		return
	if not _throw_overlay:
		if _throw_time >= length - ANIM_BLEND:
			_cancel_throw()
		return
	if _throw_time >= length:
		_cancel_throw()
		return

	var weight := smoothstep(0.0, 1.0, clampf(_throw_time / ANIM_BLEND, 0.0, 1.0))
	weight *= smoothstep(0.0, 1.0, clampf((length - _throw_time) / FIRE_OVERLAY_BLEND_OUT, 0.0, 1.0))
	var t := clampf(_throw_time, 0.0, length)
	for idx: int in _upper_bones:
		_throw_base[idx] = [
			_skeleton.get_bone_pose_rotation(idx),
			_skeleton.get_bone_pose_position(idx),
		]
		if _throw_tracks.has(idx):
			var tr: Array = _throw_tracks[idx]
			if int(tr[0]) >= 0:
				_skeleton.set_bone_pose_rotation(idx, anim.rotation_track_interpolate(int(tr[0]), t))
			if int(tr[1]) >= 0:
				_skeleton.set_bone_pose_position(idx, anim.position_track_interpolate(int(tr[1]), t))

	## Preserve the throw direction independently of the current pelvis tilt.
	var spine := _cover_bone("Spine")
	if spine >= 0:
		var chain: Array[int] = []
		var b := spine
		while b >= 0:
			chain.push_front(b)
			b = _skeleton.get_bone_parent(b)
		var desired := Quaternion.IDENTITY
		for idx in chain:
			var q := _skeleton.get_bone_rest(idx).basis.orthonormalized().get_rotation_quaternion()
			if _throw_tracks.has(idx) and int(_throw_tracks[idx][0]) >= 0:
				q = anim.rotation_track_interpolate(int(_throw_tracks[idx][0]), t)
			desired = desired * q
		var parent := _skeleton.get_bone_parent(spine)
		if parent >= 0:
			_skeleton.force_update_all_bone_transforms()
			var parent_rot := _skeleton.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
			desired = parent_rot.inverse() * desired
		_skeleton.set_bone_pose_rotation(spine, desired.normalized())

	if weight < 1.0:
		for idx: int in _throw_base:
			var base: Array = _throw_base[idx]
			var base_rot: Quaternion = base[0]
			var base_pos: Vector3 = base[1]
			_skeleton.set_bone_pose_rotation(idx, base_rot.slerp(_skeleton.get_bone_pose_rotation(idx), weight))
			_skeleton.set_bone_pose_position(idx, base_pos.lerp(_skeleton.get_bone_pose_position(idx), weight))
	_skeleton.force_update_all_bone_transforms()


func _begin_fire_overlay(clip: String) -> void:
	if clip == _anim_punch:
		_fire_retime_clip = ""
	if _fire_overlay_clip == "":
		_fire_overlay_weight = 0.0
	_fire_overlay_returning = false
	_fire_overlay_serial += 1
	_fire_overlay_clip = clip
	_fire_overlay_time = 0.0
	_fire_overlay_len = maxf(_anim_length(clip), 0.15)
	_cache_fire_overlay_tracks(clip)
	if posture == "run" and is_moving:
		_play_locomotion()
	elif posture == "sit":
		var idle := _weapon_crouch_idle_clip()
		if idle != "" and not _is_playing_anim(idle):
			_play_clip(idle)
	elif posture == "run":
		_play_idle()
	_apply_fire_overlay_upper()
	_sync_fire_weapon()


func _sync_fire_weapon() -> void:
	if _skeleton == null:
		return
	_skeleton.force_update_all_bone_transforms()
	if _weapon_attach != null:
		_weapon_attach.on_skeleton_update()
	_update_held_weapon_visual()


func _clear_fire_overlay() -> void:
	_fire_overlay_weight = 0.0
	_fire_overlay_returning = false
	_fire_overlay_clip = ""
	_fire_overlay_time = 0.0
	_fire_overlay_len = 0.0
	_fire_overlay_tracks.clear()


func _cache_fire_overlay_tracks(clip: String) -> void:
	_fire_overlay_tracks.clear()
	if _anim == null or _skeleton == null or clip == "":
		return
	var anim := _anim.get_animation(clip)
	if anim == null:
		return
	var upper: Dictionary = {}
	for bone_i in _upper_bones:
		upper[String(_skeleton.get_bone_name(bone_i))] = bone_i
	for ti in anim.get_track_count():
		var bone := _track_bone_name(anim.track_get_path(ti))
		if bone == "" or not upper.has(bone):
			continue
		var bone_i: int = int(upper[bone])
		if not _fire_overlay_tracks.has(bone_i):
			_fire_overlay_tracks[bone_i] = {"rot": -1, "pos": -1}
		var slot: Dictionary = _fire_overlay_tracks[bone_i]
		var track_type := anim.track_get_type(ti)
		if track_type == Animation.TYPE_ROTATION_3D:
			slot["rot"] = ti
		elif track_type == Animation.TYPE_POSITION_3D:
			slot["pos"] = ti


func _track_bone_name(path: NodePath) -> String:
	if path.get_subname_count() <= 0:
		return ""
	var bone := String(path.get_subname(0))
	for i in range(1, path.get_subname_count()):
		bone += ":" + String(path.get_subname(i))
	return bone


func _apply_fire_overlay_upper() -> void:
	if _fire_overlay_clip == "" or _skeleton == null or _anim == null or is_dead or is_dying:
		return
	var anim := _anim.get_animation(_fire_overlay_clip)
	if anim == null:
		return
	var t := clampf(_fire_overlay_time, 0.0, anim.length)
	if _fire_retime_overlay and _fire_retime_clip == _fire_overlay_clip:
		t = _fire_animation_time(t, anim.length)
	var weight := smoothstep(0.0, 1.0, _fire_overlay_weight)
	for bone_key in _fire_overlay_tracks.keys():
		var bone_i := int(bone_key)
		var slot: Dictionary = _fire_overlay_tracks[bone_key]
		var rot_i := int(slot.get("rot", -1))
		var pos_i := int(slot.get("pos", -1))
		if rot_i >= 0:
			var base_rot := _skeleton.get_bone_pose_rotation(bone_i)
			_skeleton.set_bone_pose_rotation(bone_i, base_rot.slerp(anim.rotation_track_interpolate(rot_i, t), weight))
		if pos_i >= 0:
			var base_pos := _skeleton.get_bone_pose_position(bone_i)
			_skeleton.set_bone_pose_position(bone_i, base_pos.lerp(anim.position_track_interpolate(pos_i, t), weight))


func _restore_pistol_fire_base() -> void:
	if _pistol_fire_base.is_empty():
		return
	if _skeleton != null:
		for idx: int in _pistol_fire_base:
			var base: Array = _pistol_fire_base[idx]
			_skeleton.set_bone_pose_rotation(idx, base[0])
			_skeleton.set_bone_pose_position(idx, base[1])
		_skeleton.force_update_all_bone_transforms()
	_pistol_fire_base.clear()


func _clear_pistol_fire() -> void:
	_restore_pistol_fire_base()
	_pistol_fire_active = false
	_pistol_fire_time = 0.0
	_pistol_fire_end = 0.0
	_pistol_fire_weight = 0.0
	_pistol_recoil_time = -1.0
	_pistol_recoil_from = 0.0
	_pistol_recoil = 0.0


func _trigger_pistol_recoil() -> void:
	if not _pistol_fire_active or _weapon_stance != "pistol" or is_dead or is_dying:
		return
	_pistol_recoil_from = _pistol_recoil
	_pistol_recoil_time = 0.0
	match held_weapon:
		"revolver_38":
			_pistol_recoil_strength = 1.25
		"uzi":
			_pistol_recoil_strength = 0.7
		_:
			_pistol_recoil_strength = 1.0
	_pistol_fire_end = maxf(_pistol_fire_end, _pistol_fire_time + PISTOL_RECOIL_DURATION + 0.1)


func _pistol_recoil_axis() -> Vector3:
	var forward := facing_forward_xz()
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		forward = Vector3(0.0, 0.0, 1.0)
	return forward.normalized().cross(Vector3.UP).normalized()


## Upper body from the standing pistol idle, with procedural recoil on each shot.
func _update_pistol_fire(delta: float) -> void:
	if not _pistol_fire_active or _skeleton == null:
		return
	if _weapon_stance != "pistol" or is_dead or is_dying:
		_clear_pistol_fire()
		return
	_pistol_fire_time += delta
	if _pistol_fire_time >= _pistol_fire_end:
		_pistol_fire_weight = maxf(0.0, _pistol_fire_weight - delta / FIRE_OVERLAY_BLEND_OUT)
	else:
		_pistol_fire_weight = minf(1.0, _pistol_fire_weight + delta / FIRE_OVERLAY_BLEND_IN)
	if _pistol_fire_time >= _pistol_fire_end and _pistol_fire_weight <= 0.0:
		_clear_pistol_fire()
		return

	if _pistol_recoil_time >= 0.0:
		_pistol_recoil_time += delta
		if _pistol_recoil_time < PISTOL_RECOIL_ATTACK:
			_pistol_recoil = lerpf(_pistol_recoil_from, _pistol_recoil_strength, _pistol_recoil_time / PISTOL_RECOIL_ATTACK)
		elif _pistol_recoil_time < PISTOL_RECOIL_DURATION:
			var recovery := (_pistol_recoil_time - PISTOL_RECOIL_ATTACK) / (PISTOL_RECOIL_DURATION - PISTOL_RECOIL_ATTACK)
			_pistol_recoil = _pistol_recoil_strength * (1.0 - smoothstep(0.0, 1.0, recovery))
		else:
			_pistol_recoil = 0.0
			_pistol_recoil_time = -1.0

	var weight := smoothstep(0.0, 1.0, _pistol_fire_weight)
	var keep_crouch := posture == "sit"
	for idx: int in _pistol_upper:
		_pistol_fire_base[idx] = [
			_skeleton.get_bone_pose_rotation(idx),
			_skeleton.get_bone_pose_position(idx),
		]
		if not keep_crouch:
			var stored: Array = _pistol_upper[idx]
			_skeleton.set_bone_pose_rotation(idx, stored[0])
			_skeleton.set_bone_pose_position(idx, stored[1])
	_skeleton.force_update_all_bone_transforms()

	## Keep the standing upper-body direction regardless of the pelvis tilt in this posture.
	var spine := _cover_bone("Spine")
	if spine >= 0 and not keep_crouch:
		var local := _pistol_fire_spine
		var parent := _skeleton.get_bone_parent(spine)
		if parent >= 0:
			var parent_rot := _skeleton.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
			local = parent_rot.inverse() * _pistol_fire_spine
		_skeleton.set_bone_pose_rotation(spine, local.normalized())

	var recoil := _pistol_recoil
	if recoil > 0.0:
		var axis := _pistol_recoil_axis()
		var forward := Vector3.UP.cross(axis).normalized()
		var offset := (-forward * 0.045 + Vector3.UP * 0.025) * recoil
		for side: String in ["Left", "Right"]:
			_move_cover_hand(side, offset)
			var hand := _cover_bone(side + "Hand")
			if hand >= 0:
				_rotate_cover_bone(hand, Basis(axis, deg_to_rad(PISTOL_RECOIL_HAND_DEG) * recoil))

	if weight < 1.0:
		for idx: int in _pistol_fire_base:
			var base: Array = _pistol_fire_base[idx]
			var base_rot: Quaternion = base[0]
			var base_pos: Vector3 = base[1]
			_skeleton.set_bone_pose_rotation(idx, base_rot.slerp(_skeleton.get_bone_pose_rotation(idx), weight))
			_skeleton.set_bone_pose_position(idx, base_pos.lerp(_skeleton.get_bone_pose_position(idx), weight))
	_skeleton.force_update_all_bone_transforms()


func _face_toward(world_target: Vector3) -> void:
	if _model_root == null:
		return
	var d := world_target - global_position
	d.y = 0.0
	if d.length_squared() < 0.0001:
		return
	var yaw := atan2(d.x, d.z) + model_settings.yaw_offset
	# Skip tiny yaw snaps between co-linear hexes (reduces visual hitch).
	if abs(wrapf(yaw - _model_root.rotation.y, -PI, PI)) < 0.02:
		return
	_model_root.rotation.y = yaw


func _set_overlay_alpha(alpha: float, tint: Color) -> void:
	_mat.albedo_color = Color(tint.r, tint.g, tint.b, clampf(alpha, 0.0, 1.0))
	for mi in _meshes:
		if mi == null or not is_instance_valid(mi):
			continue
		mi.material_overlay = _mat if alpha > 0.02 else null


func _clear_overlay() -> void:
	_set_overlay_alpha(0.0, color)


func _build_hp_bar() -> void:
	# Lives under _ui_root so it stays screen-aligned with the nick.
	_hp_root = Node3D.new()
	_hp_root.name = "HpBar"
	_hp_root.position = Vector3(0, 0.0, 0)
	_ui_root.add_child(_hp_root)

	_hp_bg_mesh = BoxMesh.new()
	_hp_bg_mesh.size = Vector3(HP_BAR_W, HP_BAR_H, 0.04)
	_hp_bg = MeshInstance3D.new()
	_hp_bg.mesh = _hp_bg_mesh
	var bg_mat := StandardMaterial3D.new()
	bg_mat.albedo_color = Color(0.08, 0.08, 0.1, 0.92)
	bg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg_mat.no_depth_test = true
	bg_mat.render_priority = 6
	_hp_bg.material_override = bg_mat
	_hp_root.add_child(_hp_bg)

	_hp_fill_mesh = BoxMesh.new()
	_hp_fill_mesh.size = Vector3(HP_BAR_W, HP_BAR_H * 0.72, 0.05)
	_hp_fill = MeshInstance3D.new()
	_hp_fill.mesh = _hp_fill_mesh
	_hp_fill.position = Vector3(0, 0, 0.02)
	_hp_fill_mat = StandardMaterial3D.new()
	_hp_fill_mat.albedo_color = Color(0.22, 0.82, 0.28, 1.0)
	_hp_fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hp_fill_mat.no_depth_test = true
	_hp_fill_mat.render_priority = 7
	_hp_fill.material_override = _hp_fill_mat
	_hp_root.add_child(_hp_fill)


func _update_ui_height(delta: float) -> void:
	if _ui_root == null:
		return
	var target: float = model_settings.nameplate_height(posture)
	if not _ui_height_initialized:
		_ui_height_initialized = true
		_ui_target_y = target
		_ui_root.position.y = target
		return
	if not is_equal_approx(target, _ui_target_y):
		_ui_from_y = _ui_root.position.y
		_ui_target_y = target
		_ui_transition = 0.0
	if _ui_transition < 1.0:
		_ui_transition = minf(1.0, _ui_transition + delta / ANIM_BLEND)
		_ui_root.position.y = lerpf(_ui_from_y, _ui_target_y, smoothstep(0.0, 1.0, _ui_transition))

func _face_screen(node: Node3D, cam: Camera3D) -> void:
	# Match camera orientation → UI stays level on screen (like reference plates).
	node.global_basis = cam.global_basis


func _process(delta: float) -> void:
	_cover_weapon_time = minf(COVER_WEAPON_TRANSITION, _cover_weapon_time + delta)
	var standing_reload := _anim != null and _anim_rifle_stand_reload != "" and String(_anim.current_animation) == _anim_rifle_stand_reload
	_stand_reload_weapon_weight = move_toward(_stand_reload_weapon_weight, 1.0 if standing_reload else 0.0, delta / ANIM_BLEND)
	_restore_cover_grip(true)
	_restore_pistol_fire_base()
	_restore_throw_base()
	if _anim != null and _anim.active:
		_anim.advance(delta)
		if _fire_retime_clip != "":
			_fire_retime_elapsed += delta
			if not _fire_retime_overlay:
				if _is_playing_anim(_fire_retime_clip) and not is_dead and not is_dying:
					var fire_length := _anim.get_animation(_fire_retime_clip).length
					_anim.seek(_fire_animation_time(_fire_retime_elapsed, fire_length), true)
				else:
					_fire_retime_clip = ""
		_lock_hips_in_place()
		_apply_weapon_upper()
		if _fire_overlay_clip != "":
			_fire_overlay_time += delta
			if _fire_overlay_returning:
				_fire_overlay_weight = maxf(0.0, _fire_overlay_weight - delta / FIRE_OVERLAY_BLEND_OUT)
			else:
				_fire_overlay_weight = minf(1.0, _fire_overlay_weight + delta / FIRE_OVERLAY_BLEND_IN)
			_apply_fire_overlay_upper()
			if _fire_overlay_returning and _fire_overlay_weight <= 0.0:
				_clear_fire_overlay()
	_update_knife_attack_weight(delta)
	_update_throw(delta)
	_update_pistol_fire(delta)
	_update_held_weapon_visual()
	_update_fire_aim(delta)
	_update_ui_height(delta)
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if _ui_root != null and _ui_root.visible:
		_face_screen(_ui_root, cam)
	if _aim_label != null and _aim_label.visible:
		_face_screen(_aim_label, cam)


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


func set_hp(value: int, animate_death: bool = true, death_yaw: float = NAN) -> void:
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
		play_death(death_yaw)
	elif hp > 0 and is_dead:
		_reset_alive_visual()


func apply_hit(damage: int, hp_after: int, death_yaw: float = NAN, crit: bool = false) -> void:
	show_damage_number(damage, crit)
	set_hp(hp_after, false)


## hits: Array of {damage, crit} — one float per cartridge (burst).
func apply_hits(hits: Array, hp_after: int, death_yaw: float = NAN) -> void:
	if hits.is_empty():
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
		# Vertical column only (no side shift).
		show_damage_number(dmg, is_crit, 0.0, float(shown) * 0.78 * DAMAGE_LABEL_SCALE)
		shown += 1
	set_hp(hp_after, false)


func begin_heal() -> void:
	flash_heal()


func finish_heal(heal: int, hp_after: int) -> void:
	if heal > 0:
		show_heal_number(heal)
	set_hp(hp_after, false)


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
	tw.tween_property(self, "scale", Vector3(1.12, 1.12, 1.12), 0.08)
	tw.tween_method(func(a: float) -> void: _set_overlay_alpha(a, tint), 0.0, 0.7, 0.08)
	tw.chain().set_parallel(true)
	tw.tween_property(self, "scale", Vector3.ONE, 0.12)
	tw.tween_method(func(a: float) -> void: _set_overlay_alpha(a, tint), 0.7, 0.0, 0.12)
	await tw.finished
	_clear_overlay()


func claim_motion(owner: int) -> void:
	if motion_owner == owner:
		return
	if _move_tween != null and is_instance_valid(_move_tween):
		_move_tween.kill()
	_move_tween = null
	is_moving = false
	motion_owner = owner


func snap_to(world_pos: Vector3) -> void:
	if _move_tween != null and is_instance_valid(_move_tween):
		_move_tween.kill()
	_move_tween = null
	is_moving = false
	_feet_y = world_pos.y
	position = Vector3(world_pos.x, _feet_y, world_pos.z)
	_play_idle()


func animate_move_to(world_pos: Vector3, _with_sfx: bool = false, stop_at_end: bool = true, owner: int = MOTION_TURN, duration: float = -1.0) -> void:
	if is_dead or is_dying:
		return
	if motion_owner != MOTION_NONE and motion_owner != owner:
		return
	motion_owner = owner
	if _move_tween != null and is_instance_valid(_move_tween):
		_move_tween.kill()
	is_moving = true
	_feet_y = world_pos.y
	var target := Vector3(world_pos.x, _feet_y, world_pos.z)
	_face_toward(target)
	_play_locomotion()
	var dur := duration
	if dur <= 0.0:
		dur = MOVE_DURATION_RUN if posture == "run" else MOVE_DURATION
	var tw := create_tween()
	_move_tween = tw
	# Mid-path: linear (no ease restart each hex). Last step: soft ease-out into idle.
	if stop_at_end:
		tw.tween_property(self, "position", target, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	else:
		tw.tween_property(self, "position", target, dur).set_trans(Tween.TRANS_LINEAR)
	# kill() does not emit finished. Poll validity so death or a replaced step cannot hang playback.
	while is_instance_valid(tw) and tw.is_valid():
		if is_dead or is_dying:
			return
		await get_tree().process_frame
	if is_dead or is_dying:
		return
	if motion_owner != owner:
		return
	if _move_tween == tw:
		position = target
		_move_tween = null
		if stop_at_end:
			is_moving = false
			_play_idle()


func show_damage_number(damage: int, crit: bool = false, x_off: float = 0.0, y_off: float = 0.0) -> void:
	if crit:
		_float_label("крит -%d" % damage, Color(1.0, 0.85, 0.2, 1.0), x_off, y_off, DAMAGE_LABEL_SCALE)
	else:
		_float_label("-%d" % damage, Color(1.0, 0.35, 0.25, 1.0), x_off, y_off, DAMAGE_LABEL_SCALE)


func show_miss() -> void:
	_float_label("мимо", Color(0.75, 0.78, 0.85, 1.0))


func _float_label(text: String, col: Color, x_off: float = 0.0, y_off: float = 0.0, label_scale: float = 1.0) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = FONT_FLOAT
	lbl.pixel_size *= label_scale
	lbl.outline_size = 18
	lbl.modulate = col
	lbl.position = Vector3(x_off, model_settings.height + 0.85 + y_off, 0)
	lbl.render_priority = 16 + int(y_off * 10.0)
	lbl.no_depth_test = true
	add_child(lbl)
	var start_y := lbl.position.y
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", start_y + 0.7, 0.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.75).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(lbl.queue_free)


func apply_miss() -> void:
	show_miss()
	flash_miss()


func flash_miss() -> void:
	var tint := Color(0.7, 0.75, 0.85, 1.0)
	var tw := create_tween()
	tw.tween_method(func(a: float) -> void: _set_overlay_alpha(a, tint), 0.0, 0.55, 0.08)
	tw.tween_method(func(a: float) -> void: _set_overlay_alpha(a, tint), 0.55, 0.0, 0.18)
	await tw.finished
	_clear_overlay()


## Sandbox preview: revive the mesh and play idle for the current posture.
func preview_reset() -> void:
	_reset_alive_visual()
	if _ui_root != null:
		_ui_root.visible = false
	if _label != null:
		_label.visible = false
	if _hp_root != null:
		_hp_root.visible = false


func preview_death_count() -> int:
	return _death_clips.size()


## Sandbox preview: play one death clip by index (0 = death1, 1 = death2, 2 = death3).
func preview_play_death(index: int) -> void:
	if is_dead or is_dying:
		preview_reset()
	if index >= 0 and index < _death_clips.size():
		_death_clip = _death_clips[index]
		_set_death_fall()
	play_death()


## Sandbox preview: loop walk/run for the current posture, or return to idle.
func preview_set_moving(moving: bool) -> void:
	if is_dead or is_dying:
		preview_reset()
	is_moving = moving
	if moving:
		_play_locomotion()
	else:
		_play_idle()


func set_posture(value: String) -> void:
	var next_posture := value if value in ["sit", "cover", "run"] else "stand"
	if _throw_active and next_posture != posture:
		_cancel_throw()
	match value:
		"sit":
			posture = "sit"
		"cover":
			posture = "cover"
		"run":
			posture = "run"
		_:
			posture = "stand"
	if posture != "sit" and posture != "run":
		_clear_fire_overlay()
	if posture == "cover" and _pistol_fire_active:
		_pistol_fire_end = minf(_pistol_fire_end, _pistol_fire_time)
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
	## Instant overlay: does not scale the unit or hold the event queue.
	var tint := Color(1.0, 0.45, 0.35, 1.0)
	_set_overlay_alpha(0.75, tint)
	var tw := create_tween()
	tw.tween_method(func(a: float) -> void: _set_overlay_alpha(a, tint), 0.75, 0.0, 0.12)
	tw.tween_callback(_clear_overlay)


func play_death(death_yaw: float = NAN) -> void:
	if is_dying or is_dead:
		return
	is_dying = true
	is_dead = true
	_cancel_throw(false)
	_clear_fire_overlay()
	if _pistol_fire_active:
		_restore_cover_grip(true)
		_clear_pistol_fire()
	clear_aim_preview()
	if _move_tween != null and is_instance_valid(_move_tween):
		_move_tween.kill()
	_move_tween = null
	is_moving = false
	if is_finite(death_yaw):
		set_facing_yaw(death_yaw)
	Sfx.play_death()
	if _death_clip == "":
		prepare_death()
	var clip := _death_clip if _death_clip != "" else (_anim_death_rifle if _anim_death_rifle != "" else _anim_death_plain)
	if _anim != null and clip != "":
		_play_clip(clip)
		await get_tree().create_timer(_anim_length(clip)).timeout
	else:
		var tint := Color(0.25, 0.25, 0.25, 1.0)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(self, "scale", Vector3(0.2, 0.2, 0.2), 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.tween_method(func(a: float) -> void: _set_overlay_alpha(a, tint), 0.0, 0.85, 0.4)
		await tw.finished
	_on_death_finished()


func _on_death_finished() -> void:
	is_dying = false
	# Keep corpse mesh in final death pose; only clear HUD.
	if _ui_root:
		_ui_root.visible = false
	if _label:
		_label.visible = false
	if _hp_root:
		_hp_root.visible = false
	elif _hp_bg:
		_hp_bg.visible = false
	if _hp_fill:
		_hp_fill.visible = false
	if _aim_label:
		_aim_label.visible = false
	_clear_overlay()
	_spawn_blood_puddle()


func _spawn_blood_puddle() -> void:
	_clear_blood_puddle()
	var host: Node = get_parent()
	if host == null:
		host = self
	var puddle: Node3D = BloodPuddle.new()
	host.add_child(puddle)
	var at := global_position
	if _skeleton != null and _hips_bone >= 0:
		_skeleton.force_update_all_bone_transforms()
		at = _skeleton.to_global(_skeleton.get_bone_global_pose(_hips_bone).origin)
		var spine := _skeleton.find_bone(model_settings.bone_prefix + "Spine")
		if spine >= 0:
			var spine_at: Vector3 = _skeleton.to_global(_skeleton.get_bone_global_pose(spine).origin)
			at = (at + spine_at) * 0.5
	at.y = global_position.y + 0.025
	puddle.global_position = at
	_blood_puddle = puddle


func _clear_blood_puddle() -> void:
	if _blood_puddle != null and is_instance_valid(_blood_puddle):
		_blood_puddle.queue_free()
	_blood_puddle = null


func _reset_alive_visual() -> void:
	_clear_blood_puddle()
	_cancel_throw(false)
	is_dead = false
	is_dying = false
	is_moving = false
	scale = Vector3.ONE
	position.y = _feet_y
	color = _alive_color
	_clear_overlay()
	if _ui_root:
		_ui_root.visible = true
	if _label:
		_label.visible = true
	if _hp_root:
		_hp_root.visible = true
	if _hp_bg:
		_hp_bg.visible = true
	if _hp_fill:
		_hp_fill.visible = true
	if _model_root:
		_model_root.visible = true
	_apply_posture_visual()
	_refresh_hp_bar()
	_play_idle()
	_update_held_weapon_visual()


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
	if _hp_fill == null or _hp_fill_mesh == null or _hp_fill_mat == null:
		return
	var ratio := _hp_ratio()
	var fill_w := HP_BAR_W * ratio
	# Resize mesh (not scale) so length matches HP exactly; grow from left edge.
	_hp_fill_mesh.size = Vector3(maxf(fill_w, 0.001), HP_BAR_H * 0.72, 0.05)
	_hp_fill.position = Vector3(-HP_BAR_W * 0.5 + fill_w * 0.5, 0.0, 0.02)
	_hp_fill.visible = ratio > 0.001
	_hp_fill_mat.albedo_color = _hp_bar_color(ratio)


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
		## Knife planned far: server skips unless target closes — show reach hint, not fake %.
		col = Color(0.85, 0.75, 0.35, 0.95)
		text = "даль"
	else:
		text = "%d%%" % int(round(float(info.get("chance", 0.0)) * 100.0))
		col = Color(0.95, 0.35, 0.3, 0.95)
	_aim_label.text = text
	_aim_label.modulate = col
	_aim_label.visible = true


func _apply_posture_visual() -> void:
	## Real Mixamo clips carry posture now — keep uniform scale.
	if _model_root == null:
		return
	_model_root.scale = Vector3.ONE * model_settings.scale
