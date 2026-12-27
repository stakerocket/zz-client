extends Node3D

const FLASH_TIME := 0.06

## Sizes are in world meters, independent of the weapon model scale.
const PROFILES := {
	"glock17": {"length": 0.196, "width": 0.14, "smoke": 2, "smoke_size": 0.17},
	"revolver_38": {"length": 0.224, "width": 0.154, "smoke": 2, "smoke_size": 0.17},
	"uzi": {"length": 0.224, "width": 0.154, "smoke": 2, "smoke_size": 0.17},
	"ak47": {"length": 0.42, "width": 0.238, "smoke": 3, "smoke_size": 0.20},
	"saiga12": {"length": 0.462, "width": 0.308, "smoke": 7, "smoke_size": 0.30},
	"sawed_off": {"length": 0.406, "width": 0.364, "smoke": 4, "smoke_size": 0.23},
}

const FLASH_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform bool core = false;
uniform float fade = 1.0;
uniform float variant = 0.0;

void fragment() {
	float a = 0.0;
	float heat = 0.0;
	if (core) {
		vec2 p = UV * 2.0 - 1.0;
		float r = length(p);
		float angle = atan(p.y, p.x);
		float rays = 0.48 + 0.42 * pow(abs(cos(angle * 2.5 + variant)), 4.0);
		float star = 1.0 - smoothstep(0.0, rays, r);
		float glow = pow(max(0.0, 1.0 - r), 2.0);
		a = clamp(star * 0.95 + glow * 0.45, 0.0, 1.0);
		heat = 1.0 - smoothstep(0.0, 0.48, r);
	} else {
		float x = UV.x;
		float y = (UV.y - 0.5) * 2.0;
		float width = (0.38 + 0.62 * sin(min(x * 3.2, 1.0) * 1.5708)) * pow(max(0.0, 1.0 - x), 0.8);
		width *= 0.88 + 0.12 * sin(x * 19.0 + variant * 3.0);
		float edge = abs(y) / max(width, 0.001);
		a = (1.0 - smoothstep(0.25, 1.0, edge)) * (1.0 - smoothstep(0.72, 1.0, x));
		heat = (1.0 - smoothstep(0.0, 0.65, edge)) * (1.0 - x);
	}
	ALBEDO = mix(vec3(1.0, 0.43, 0.08), vec3(1.0, 0.96, 0.72), heat);
	ALPHA = a * fade;
}
"""

const SMOKE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform float opacity = 0.0;
uniform float variant = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float angle = atan(p.y, p.x);
	float noise = sin(p.x * 7.0 + variant) * sin(p.y * 6.0 - variant * 1.7);
	float r = length(p) + 0.10 * sin(angle * 3.0 + variant) + 0.08 * noise;
	float a = 1.0 - smoothstep(0.15, 0.95, r);
	ALBEDO = vec3(0.72, 0.71, 0.68) + vec3(0.06 * noise);
	ALPHA = a * opacity;
}
"""

static var _flash_shader: Shader
static var _smoke_shader: Shader
static var _flame_mesh: ArrayMesh
static var _core_mesh: ArrayMesh

var actor: Node3D
var marker: Node3D
var weapon := ""
var _flash: Node3D
var _flames: Node3D
var _core: MeshInstance3D
var _light: OmniLight3D
var _flame_mat: ShaderMaterial
var _core_mat: ShaderMaterial
var _flash_age := 0.0
var _flash_frames := 0
var _light_energy := 2.5
var _direction := Vector3.FORWARD
var _puffs: Array[Dictionary] = []


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	process_priority = 10
	if _flash_shader == null:
		_flash_shader = Shader.new()
		_flash_shader.code = FLASH_SHADER
		_smoke_shader = Shader.new()
		_smoke_shader.code = SMOKE_SHADER
		_flame_mesh = _make_quad(true)
		_core_mesh = _make_quad(false)
	_flash = Node3D.new()
	_flash.name = "Flash"
	add_child(_flash)
	_flames = Node3D.new()
	_flash.add_child(_flames)
	_flame_mat = _material(_flash_shader)
	_flame_mat.set_shader_parameter("core", false)
	for i in range(3):
		var flame := _mesh(_flame_mesh, _flame_mat)
		flame.rotation.z = float(i) * PI / 3.0
		_flames.add_child(flame)
	_core_mat = _material(_flash_shader)
	_core_mat.set_shader_parameter("core", true)
	_core = _mesh(_core_mesh, _core_mat)
	_flash.add_child(_core)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.62, 0.28)
	_light.omni_range = 2.5
	_light.shadow_enabled = false
	_light.position = Vector3(0.0, 0.0, -0.12)
	_flash.add_child(_light)
	_flash.visible = false


func _material(shader: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	return mat


func _mesh(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _make_quad(along: bool) -> ArrayMesh:
	var vertices: Array[Vector3]
	if along:
		vertices = [
			Vector3(0.0, -0.5, 0.0), Vector3(0.0, -0.5, -1.0),
			Vector3(0.0, 0.5, -1.0), Vector3(0.0, 0.5, 0.0),
		]
	else:
		vertices = [
			Vector3(-0.5, -0.5, 0.0), Vector3(0.5, -0.5, 0.0),
			Vector3(0.5, 0.5, 0.0), Vector3(-0.5, 0.5, 0.0),
		]
	var uvs: Array[Vector2]
	if along:
		uvs = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	else:
		uvs = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array(vertices)
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array(uvs)
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func fire(unit: Node3D, muzzle: Node3D, weapon_id: String, action: String) -> void:
	actor = unit
	marker = muzzle
	weapon = weapon_id
	var profile: Dictionary = PROFILES.get(weapon_id, PROFILES["ak47"])
	var variation := randf_range(0.9, 1.1)
	var length := float(profile["length"]) * variation
	var width := float(profile["width"]) * variation
	_flames.scale = Vector3(width, width, length)
	_flames.rotation = Vector3(0.0, 0.0, randf_range(0.0, TAU))
	_core.scale = Vector3.ONE * width * 1.15
	var variant := randf_range(0.0, TAU)
	_flame_mat.set_shader_parameter("variant", variant)
	_core_mat.set_shader_parameter("variant", variant)
	var small_light := weapon_id in ["glock17", "revolver_38", "uzi"]
	_light_energy = 0.8 if small_light else 1.2
	_light.omni_range = 2.0 if small_light else 3.0
	_flash_age = 0.0
	_flash_frames = 0
	_flash.visible = true
	_follow_marker()
	_set_fade(1.0)
	_face_camera()

	var count := int(profile["smoke"])
	var smoke_size := float(profile["smoke_size"])
	var heavy := weapon_id == "saiga12"
	if weapon_id == "saiga12" and action != "duplet":
		count = int(PROFILES["ak47"]["smoke"])
		smoke_size = float(PROFILES["ak47"]["smoke_size"])
		heavy = false
	if action == "duplet":
		count = maxi(count, 5)
		smoke_size = maxf(smoke_size, 0.28)
		heavy = true
	elif action == "burst" and not heavy:
		## Keep a burst from producing more smoke than a shotgun.
		count = maxi(1, count - 1)
	var origin := marker.global_position
	var side := _direction.cross(Vector3.UP)
	if side.length_squared() < 0.0001:
		side = Vector3.RIGHT
	side = side.normalized()
	for i in range(count):
		var mat := _material(_smoke_shader)
		mat.set_shader_parameter("variant", randf_range(0.0, TAU))
		var mi := _mesh(_core_mesh, mat)
		add_child(mi)
		var spread := randf_range(-1.0, 1.0)
		var forward := randf_range(0.15, 0.85 if heavy else 0.55)
		var pos := origin + _direction * randf_range(0.02, 0.18 if heavy else 0.10)
		pos += side * spread * (0.06 if heavy else 0.025)
		var velocity := _direction * forward + side * spread * (0.38 if heavy else 0.18)
		velocity.y += randf_range(0.25, 0.55)
		mi.global_position = pos
		var puff := {
			"mesh": mi,
			"mat": mat,
			"velocity": velocity,
			"age": 0.0,
			"life": randf_range(0.65, 0.85) if heavy else randf_range(0.40, 0.65),
			"size": smoke_size * randf_range(0.85, 1.15),
			"opacity": 0.52 if heavy else 0.34,
		}
		_puffs.append(puff)
		_update_puff(puff)


func _follow_marker() -> void:
	if not is_instance_valid(marker) or not marker.is_inside_tree():
		_flash.visible = false
		return
	## Attach to the muzzle so the flash inherits every movement of the weapon.
	## Weapons point along their local -X axis.
	var gun := marker.get_parent() as Node3D
	if gun == null:
		gun = marker
	var gun_basis := gun.global_transform.basis
	var dir := -gun_basis.x
	if dir.length_squared() > 0.000001:
		_direction = dir.normalized()
	var up := gun_basis.y.normalized()
	up = up - _direction * up.dot(_direction)
	if up.length_squared() < 0.000001:
		up = Vector3.UP - _direction * Vector3.UP.dot(_direction)
	if up.length_squared() < 0.000001:
		up = Vector3.RIGHT - _direction * Vector3.RIGHT.dot(_direction)
	up = up.normalized()
	var z := -_direction
	var x := up.cross(z).normalized()
	var y := z.cross(x).normalized()
	if _flash.get_parent() != marker:
		_flash.reparent(marker, false)
	var inverse := marker.global_transform.basis.inverse()
	_flash.transform = Transform3D(inverse * Basis(x, y, z), Vector3.ZERO)


func _exit_tree() -> void:
	if is_instance_valid(_flash) and _flash.get_parent() != self:
		_flash.queue_free()


func _face_camera() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var b := cam.global_transform.basis.orthonormalized()
	if is_instance_valid(marker):
		_core.global_transform = Transform3D(b.scaled(Vector3.ONE * _core.scale.x), marker.global_position)


func _set_fade(value: float) -> void:
	_flame_mat.set_shader_parameter("fade", value)
	_core_mat.set_shader_parameter("fade", value)
	_light.light_energy = _light_energy * value


func _update_puff(puff: Dictionary) -> void:
	var mi: MeshInstance3D = puff["mesh"]
	var t := clampf(float(puff["age"]) / float(puff["life"]), 0.0, 1.0)
	var size := float(puff["size"]) * lerpf(0.55, 1.65, 1.0 - (1.0 - t) * (1.0 - t))
	var b := Basis.IDENTITY
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		b = cam.global_transform.basis.orthonormalized()
	mi.global_transform = Transform3D(b.scaled(Vector3.ONE * size), mi.global_position)
	var appear := lerpf(0.45, 1.0, clampf(t / 0.12, 0.0, 1.0))
	var mat: ShaderMaterial = puff["mat"]
	mat.set_shader_parameter("opacity", float(puff["opacity"]) * appear * pow(1.0 - t, 1.3))


func _process(delta: float) -> void:
	if not is_instance_valid(actor) or not actor.is_inside_tree() or actor.is_queued_for_deletion() or not is_instance_valid(_flash):
		queue_free()
		return
	if _flash.visible:
		_flash_age += delta
		_flash_frames += 1
		var switched := str(actor.get("held_weapon")) != weapon
		if (_flash_age >= FLASH_TIME and _flash_frames >= 2) or switched or not is_instance_valid(marker) or not marker.is_visible_in_tree():
			_flash.visible = false
		else:
			_follow_marker()
			_face_camera()
			_set_fade(clampf(1.0 - maxf(0.0, _flash_age - 0.025) / (FLASH_TIME - 0.025), 0.25, 1.0))
	for i in range(_puffs.size() - 1, -1, -1):
		var puff: Dictionary = _puffs[i]
		puff["age"] = float(puff["age"]) + delta
		var mi: MeshInstance3D = puff["mesh"]
		if float(puff["age"]) >= float(puff["life"]):
			mi.queue_free()
			_puffs.remove_at(i)
			continue
		var velocity: Vector3 = puff["velocity"]
		mi.global_position += velocity * delta
		velocity.x *= exp(-2.5 * delta)
		velocity.z *= exp(-2.5 * delta)
		puff["velocity"] = velocity
		_update_puff(puff)
	if not _flash.visible and _puffs.is_empty():
		queue_free()
