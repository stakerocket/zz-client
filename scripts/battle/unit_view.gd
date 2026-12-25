extends Node3D
class_name ZZUnitView

## Neighbor hex step is √3 × 0.5 ≈ 0.866 m. 0.58 s/hex ≈ 1.49 m/s, matched to the planted walk step.
const MOVE_DURATION := 0.58
## Run travel is independent of walk. 0.17 s/hex ≈ 5.1 m/s.
const MOVE_DURATION_RUN := 0.17
## World meters: rider/rider.glb AABB Y ≈1.00 → MODEL_SCALE 1.801 ≈ 1.80 m tall.
const CAPSULE_HEIGHT := 1.80
const CAPSULE_RADIUS := 0.30
const MODEL_SCENE := preload("res://assets/units/rider/rider.glb")
const WEAPON_SCENES := {
	"glock17": preload("res://assets/weapons/glock17.tscn"),
	"revolver_38": preload("res://assets/weapons/revolver_38.tscn"),
	"uzi": preload("res://assets/weapons/uzi.tscn"),
	"ak47": preload("res://assets/weapons/ak47.tscn"),
	"saiga12": preload("res://assets/weapons/saiga12.tscn"),
	"sawed_off": preload("res://assets/weapons/sawed_off.tscn"),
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
const MODEL_SCALE := 1.801
## glTF metallic/roughness factors. 1.0 keeps rider2_rm channels at 1:1.
const UNIT_METALLIC := 1.0
const UNIT_ROUGHNESS := 1.0
## Dielectric highlight. Lower than the old 0.55 so cloth and leather stay matte.
const UNIT_METALLIC_SPECULAR := 0.30
## Normal strength. Below 1.0 so seams and rivets stay stable at isometric zoom.
const UNIT_NORMAL_SCALE := 0.95
## Rifle idle soles sit 7.12 mm above y=0. Drop the mesh so the gap is 1 mm.
const MODEL_FOOT_SINK := 0.00612
const MODEL_YAW_OFFSET := 0.0
const ANIM_IDLE := "idle"
const ANIM_PISTOL_IDLE := "pistol_idle"
const ANIM_PISTOL_WALK := "pistol_walk"
const ANIM_PISTOL_RUN := "pistol_run"
const ANIM_RIFLE_IDLE := "rifle_idle"
const ANIM_RIFLE_WALK := "rifle_walk"
const ANIM_RIFLE_RUN := "rifle_run"
const ANIM_PISTOL_CROUCH_IDLE := "pistol_crouch_idle"
const ANIM_RIFLE_CROUCH_IDLE := "rifle_crouch_idle"
const ANIM_RIFLE_FIRE := "rifle_fire"
const ANIM_RIFLE_RELOAD := "rifle_reload"
const ANIM_WALK := "walk"
const ANIM_RUN := "run"
## Mixamo walk planted step is slightly faster than hex travel. Slow the clip to match.
const WALK_ANIM_SPEED := 0.93
## Rifle walk/run planted steps are slower than hex travel. Speed the clips to match.
const RIFLE_WALK_ANIM_SPEED := 1.35
const RIFLE_RUN_ANIM_SPEED := 1.28
## Pistol walk plants faster than hex travel; pistol run plants slower.
const PISTOL_WALK_ANIM_SPEED := 0.63
const PISTOL_RUN_ANIM_SPEED := 1.86
const ANIM_BLEND := 0.15
const ANIM_CROUCH_IDLE := "crouch_idle"
const ANIM_CROUCH_RUN := "crouch_walk"
## Crouched walk planted step is slower than hex travel. Speed the clip up to match.
const CROUCH_WALK_ANIM_SPEED := 1.16
const ANIM_HIDE := "cover"
const ANIM_FIRE := "fire_001"
const ANIM_DEATH := "death"
const ANIM_DEATH_2 := "death2"
const ANIM_DEATH_3 := "death3"
## Farthest corpse point, model space at yaw 0. Reach is world meters after MODEL_SCALE.
const DEATH_FALL_LOCAL := Vector3(0.98455, 0.0, 0.17513)
const DEATH_FALL_REACH := 2.35
const DEATH2_FALL_LOCAL := Vector3(-0.13659, 0.0, 0.99063)
const DEATH2_FALL_REACH := 1.18
const DEATH3_FALL_LOCAL := Vector3(-0.11365, 0.0, -0.99352)
const DEATH3_FALL_REACH := 1.32
const HP_BAR_W := 0.90
const HP_BAR_H := 0.107
const FONT_NICK := 47
const FONT_FLOAT := 96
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
var _meshes: Array[MeshInstance3D] = []
var held_weapon: String = ""
var _weapon_stance: String = ""
var _weapon_attach: BoneAttachment3D
var _weapon_nodes: Dictionary = {}
var _anim_idle: String = ""
var _anim_pistol_idle: String = ""
var _anim_pistol_walk: String = ""
var _anim_pistol_run: String = ""
var _anim_rifle_idle: String = ""
var _anim_rifle_walk: String = ""
var _anim_rifle_run: String = ""
var _anim_pistol_crouch_idle: String = ""
var _anim_rifle_crouch_idle: String = ""
var _anim_rifle_fire: String = ""
var _anim_rifle_reload: String = ""
var _anim_walk: String = ""
var _anim_run: String = ""
var _upper_bones: Array[int] = []
var _pistol_upper: Dictionary = {}
var _rifle_upper: Dictionary = {}
var _pistol_crouch_upper: Dictionary = {}
var _rifle_crouch_upper: Dictionary = {}
var _anim_crouch_idle: String = ""
var _anim_crouch_run: String = ""
var _anim_hide: String = ""
var _anim_fire: String = ""
## Sit or run shot: legs keep the posture clip, standing fire pose is copied onto upper bones.
var _fire_overlay_clip: String = ""
var _fire_overlay_time: float = 0.0
var _fire_overlay_len: float = 0.0
var _fire_overlay_tracks: Dictionary = {}
var _anim_death_rifle: String = ""
var _anim_death_plain: String = ""
var _death_clips: Array[String] = []
var _death_clip: String = ""
var _death_fall_local: Vector3 = DEATH_FALL_LOCAL
var _death_fall_reach: float = DEATH_FALL_REACH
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


func _ready() -> void:
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(color.r, color.g, color.b, 0.0)
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.roughness = 0.55

	_model_root = Node3D.new()
	_model_root.name = "ModelRoot"
	_model_root.scale = Vector3.ONE * MODEL_SCALE
	add_child(_model_root)
	_spawn_model()

	# Screen-aligned UI (copies camera basis) — no Label3D billboard tilt.
	_ui_root = Node3D.new()
	_ui_root.name = "UnitUI"
	_ui_root.position = Vector3(0, CAPSULE_HEIGHT + 0.25, 0)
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
	_aim_label.position = Vector3(0, CAPSULE_HEIGHT + 1.15, 0)
	_aim_label.visible = false
	_aim_label.render_priority = 10
	_aim_label.no_depth_test = true
	add_child(_aim_label)

	_refresh_label()
	_refresh_hp_bar()
	_apply_posture_visual()
	_play_idle()


func _spawn_model() -> void:
	_model = MODEL_SCENE.instantiate() as Node3D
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
		_anim_rifle_run = _resolve_anim_named(ANIM_RIFLE_RUN)
		_anim_pistol_crouch_idle = _resolve_anim_named(ANIM_PISTOL_CROUCH_IDLE)
		_anim_rifle_crouch_idle = _resolve_anim_named(ANIM_RIFLE_CROUCH_IDLE)
		_anim_rifle_fire = _resolve_anim_named(ANIM_RIFLE_FIRE)
		_anim_rifle_reload = _resolve_anim_named(ANIM_RIFLE_RELOAD)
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
		_anim_fire = _resolve_anim(ANIM_FIRE, "fire")
		if _anim_fire == "":
			_anim_fire = _anim_idle
		_death_clips.clear()
		_anim_death_rifle = _resolve_anim(ANIM_DEATH, "")
		if _anim_death_rifle == "":
			_anim_death_rifle = _resolve_anim("", "fall")
		if _anim_death_rifle != "":
			_death_clips.append(_anim_death_rifle)
		var death2 := _resolve_anim(ANIM_DEATH_2, "")
		if death2 != "" and not _death_clips.has(death2):
			_death_clips.append(death2)
		var death3 := _resolve_anim(ANIM_DEATH_3, "")
		if death3 != "" and not _death_clips.has(death3):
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
		push_warning("ZZUnitView: rider/rider.glb has no meshes, falling back to capsule")
		_spawn_capsule_fallback()
	else:
		_model_root.position.y = -MODEL_FOOT_SINK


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
				bm.metallic = UNIT_METALLIC
				bm.roughness = UNIT_ROUGHNESS
				if bm.normal_enabled:
					bm.normal_scale = UNIT_NORMAL_SCALE
				bm.metallic_specular = UNIT_METALLIC_SPECULAR


func _is_death_clip(key_l: String) -> bool:
	return key_l.contains("death") or key_l.contains("fall") or key_l.contains("defeat")


func _keeps_hip_sway(key_l: String) -> bool:
	## Idle sway is hip translation; freezing XZ plants the mesh and skates the feet.
	return _is_death_clip(key_l) or key_l.contains("idle")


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
			if _is_death_clip(key_l) or key_l.contains("fire"):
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
		if not path.contains("Hips"):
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
		if bname.contains("Hips"):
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
	held_weapon = weapon_id
	_weapon_stance = stance
	_update_held_weapon_visual()
	if is_dead or is_dying or is_moving:
		return
	_play_idle()


func _weapon_skin() -> String:
	if WEAPON_SCENES.has(held_weapon):
		return held_weapon
	return ""


func _ensure_weapon_attach() -> void:
	if _skeleton == null or _weapon_attach != null:
		return
	var hand := "mixamorig_RightHand"
	if _skeleton.find_bone(hand) < 0:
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
	if _weapon_nodes.is_empty():
		return
	var skin := ""
	if not is_dead and not is_dying:
		skin = _weapon_skin()
	for weapon_id in _weapon_nodes.keys():
		var node: Node3D = _weapon_nodes[weapon_id]
		node.visible = weapon_id == skin
	if skin == "":
		return
	var gun: Node3D = _weapon_nodes[skin]
	var grip := _weapon_marker_local(gun, "Grip")
	if not grip.is_finite():
		return
	if PISTOL_SCALE.has(skin):
		_fit_pistol_between_hands(gun, float(PISTOL_SCALE[skin]), grip)
	else:
		_fit_rifle_to_hands(gun, grip, _weapon_marker_local(gun, "Guard"))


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
func muzzle_world() -> Vector3:
	var fallback := global_position + Vector3(0.0, CAPSULE_HEIGHT * 0.62, 0.0)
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


func _palm_world(side: String) -> Vector3:
	var wrist := _bone_world("mixamorig_%sHand" % side)
	var knuckle := _bone_world("mixamorig_%sHandMiddle1" % side)
	if not wrist.is_finite():
		return wrist
	if not knuckle.is_finite():
		return wrist
	return wrist.lerp(knuckle, 0.48)


func _finger_cavity_world(side: String) -> Vector3:
	var acc := Vector3.ZERO
	var count := 0
	for leaf in ["HandIndex2", "HandIndex3", "HandMiddle2", "HandMiddle3", "HandRing2", "HandRing3", "HandPinky2", "HandPinky3"]:
		var p := _bone_world("mixamorig_%s%s" % [side, leaf])
		if p.is_finite():
			acc += p
			count += 1
	if count == 0:
		return Vector3.INF
	return acc / float(count)


func _bone_world(bone_name: String) -> Vector3:
	var idx := _skeleton.find_bone(bone_name)
	if idx < 0:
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
	if leaf != walk_leaf and leaf != run_leaf and leaf != crouch_leaf:
		return
	var pose: Dictionary = _weapon_upper_pose(leaf == crouch_leaf)
	if pose.is_empty():
		return
	for bone_i in pose.keys():
		var stored: Array = pose[bone_i]
		_skeleton.set_bone_pose_rotation(int(bone_i), stored[0])
		_skeleton.set_bone_pose_position(int(bone_i), stored[1])


func _move_clip_for_posture() -> String:
	match posture:
		"sit":
			return _anim_crouch_run
		"cover":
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
		speed = WALK_ANIM_SPEED
	elif clip == _anim_rifle_walk:
		speed = RIFLE_WALK_ANIM_SPEED
	elif clip == _anim_rifle_run:
		speed = RIFLE_RUN_ANIM_SPEED
	elif clip == _anim_pistol_walk:
		speed = PISTOL_WALK_ANIM_SPEED
	elif clip == _anim_pistol_run:
		speed = PISTOL_RUN_ANIM_SPEED
	elif clip == _anim_crouch_run:
		speed = CROUCH_WALK_ANIM_SPEED
	_anim.play(clip, blend, speed)


func prepare_death() -> void:
	if _death_clips.is_empty():
		_death_clip = _anim_death_rifle if _anim_death_rifle != "" else _anim_death_plain
	else:
		_death_clip = _death_clips[randi() % _death_clips.size()]
	if _death_clip.ends_with(ANIM_DEATH_3) or _death_clip == ANIM_DEATH_3:
		_death_fall_local = DEATH3_FALL_LOCAL
		_death_fall_reach = DEATH3_FALL_REACH
	elif _death_clip.ends_with(ANIM_DEATH_2) or _death_clip == ANIM_DEATH_2:
		_death_fall_local = DEATH2_FALL_LOCAL
		_death_fall_reach = DEATH2_FALL_REACH
	else:
		_death_fall_local = DEATH_FALL_LOCAL
		_death_fall_reach = DEATH_FALL_REACH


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
	return atan2(d.x, d.z) + MODEL_YAW_OFFSET


func _fire_clip() -> String:
	if _weapon_stance == "rifle" and _anim_rifle_fire != "":
		return _anim_rifle_fire
	if _anim_fire == "" or _anim_fire == _anim_idle:
		return _idle_clip_for_posture()
	return _anim_fire


func start_reload(window: float = 0.0) -> bool:
	if is_dead or is_dying:
		return false
	if _anim == null or _weapon_stance != "rifle" or _anim_rifle_reload == "":
		return false
	var speed := 1.0
	var natural := reload_clip_length()
	if window > 0.05 and natural > window:
		speed = natural / window
	_anim.play(_anim_rifle_reload, ANIM_BLEND, speed)
	return true


func reload_clip_length() -> float:
	if _anim_rifle_reload == "":
		return 0.35
	return maxf(_anim_length(_anim_rifle_reload), 0.35)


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
	var fire_clip := _fire_clip()
	if _anim == null or fire_clip == "":
		await get_tree().create_timer(0.15).timeout
		return
	if fire_clip == "":
		fire_clip = _idle_clip_for_posture()
	## Sit and run keep their leg clip. The standing fire clip is only an upper-body overlay.
	if (posture == "sit" or posture == "run") and fire_clip != _idle_clip_for_posture():
		_begin_fire_overlay(fire_clip)
		await get_tree().create_timer(_fire_overlay_len).timeout
		var still_this_shot := _fire_overlay_clip == fire_clip
		if still_this_shot:
			_clear_fire_overlay()
		if still_this_shot and not is_dead and not is_dying:
			if is_moving:
				_play_locomotion()
			elif posture == "sit" or posture == "run":
				_play_idle()
		return
	_play_clip(fire_clip)
	await get_tree().create_timer(_anim_length(fire_clip)).timeout
	## Ход мог сменить клип, пока доигрывал превью-выстрел симуляции.
	if not _is_playing_anim(fire_clip):
		return
	if not is_dead and not is_dying and not is_moving:
		_play_idle()


func _begin_fire_overlay(clip: String) -> void:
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


func _clear_fire_overlay() -> void:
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
	for bone_key in _fire_overlay_tracks.keys():
		var bone_i := int(bone_key)
		var slot: Dictionary = _fire_overlay_tracks[bone_key]
		var rot_i := int(slot.get("rot", -1))
		var pos_i := int(slot.get("pos", -1))
		if rot_i >= 0:
			_skeleton.set_bone_pose_rotation(bone_i, anim.rotation_track_interpolate(rot_i, t))
		if pos_i >= 0:
			_skeleton.set_bone_pose_position(bone_i, anim.position_track_interpolate(pos_i, t))


func _face_toward(world_target: Vector3) -> void:
	if _model_root == null:
		return
	var d := world_target - global_position
	d.y = 0.0
	if d.length_squared() < 0.0001:
		return
	var yaw := atan2(d.x, d.z) + MODEL_YAW_OFFSET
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


func _face_screen(node: Node3D, cam: Camera3D) -> void:
	# Match camera orientation → UI stays level on screen (like reference plates).
	node.global_basis = cam.global_basis


func _process(delta: float) -> void:
	if _anim != null and _anim.active:
		_anim.advance(delta)
		_lock_hips_in_place()
		_apply_weapon_upper()
		if _fire_overlay_clip != "":
			_fire_overlay_time += delta
			_apply_fire_overlay_upper()
	_update_held_weapon_visual()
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
	flash_hit()
	set_hp(hp_after, false)


## hits: Array of {damage, crit} — one float per cartridge (burst).
func apply_hits(hits: Array, hp_after: int, death_yaw: float = NAN) -> void:
	if hits.is_empty():
		flash_hit()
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
		show_damage_number(dmg, is_crit, 0.0, float(shown) * 0.78)
		shown += 1
	flash_hit()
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
		_float_label("крит -%d" % damage, Color(1.0, 0.85, 0.2, 1.0), x_off, y_off)
	else:
		_float_label("-%d" % damage, Color(1.0, 0.35, 0.25, 1.0), x_off, y_off)


func show_miss() -> void:
	_float_label("мимо", Color(0.75, 0.78, 0.85, 1.0))


func _float_label(text: String, col: Color, x_off: float = 0.0, y_off: float = 0.0) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = FONT_FLOAT
	lbl.outline_size = 18
	lbl.modulate = col
	lbl.position = Vector3(x_off, CAPSULE_HEIGHT + 0.85 + y_off, 0)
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


## Sandbox preview: play one death clip by index (0 = death, 1 = death2, 2 = death3).
func preview_play_death(index: int) -> void:
	if is_dead or is_dying:
		preview_reset()
	if index >= 0 and index < _death_clips.size():
		_death_clip = _death_clips[index]
		if _death_clip.ends_with(ANIM_DEATH_3) or _death_clip == ANIM_DEATH_3:
			_death_fall_local = DEATH3_FALL_LOCAL
			_death_fall_reach = DEATH3_FALL_REACH
		elif _death_clip.ends_with(ANIM_DEATH_2) or _death_clip == ANIM_DEATH_2:
			_death_fall_local = DEATH2_FALL_LOCAL
			_death_fall_reach = DEATH2_FALL_REACH
		else:
			_death_fall_local = DEATH_FALL_LOCAL
			_death_fall_reach = DEATH_FALL_REACH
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
	_clear_fire_overlay()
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


func _reset_alive_visual() -> void:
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
	_model_root.scale = Vector3.ONE * MODEL_SCALE
