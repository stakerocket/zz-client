extends Node3D

## Placeholder grenade, arcing flight and explosion.

const PUFF_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 tint : source_color = vec4(1.0);
uniform float opacity = 1.0;
uniform float variant = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float angle = atan(p.y, p.x);
	float noise = sin(p.x * 7.0 + variant) * sin(p.y * 6.0 - variant * 1.7);
	float r = length(p) + 0.10 * sin(angle * 3.0 + variant) + 0.08 * noise;
	float a = 1.0 - smoothstep(0.20, 0.95, r);
	ALBEDO = tint.rgb * (1.0 + 0.08 * noise);
	ALPHA = a * opacity;
}
"""

const GROUND_OFFSET := 0.12

static var _shader: Shader
static var _explosion_sound: AudioStreamWAV

var flying := false
var landed := false
var _holder: Node3D
var _model: Node3D
var _start := Vector3.ZERO
var _end := Vector3.ZERO
var _wall := Vector3.ZERO
var _blocked := false
var _flight_time := 0.0
var _duration := 0.7
var _height := 1.5
var _trail: MeshInstance3D

var explosion_radius := 1
var _exploded := false
var _age := 0.0
var _puffs: Array[Dictionary] = []
var _debris: Array[Dictionary] = []
var _light: OmniLight3D
var _wave: MeshInstance3D
var _wave_mat: StandardMaterial3D
var _scorch: MeshInstance3D
var _scorch_mat: StandardMaterial3D


func _ready() -> void:
	add_to_group("grenade_fx")
	top_level = true
	global_transform = Transform3D.IDENTITY
	process_priority = 20


static func arc_point(a: Vector3, b: Vector3, t: float, height: float) -> Vector3:
	var p := a.lerp(b, t)
	p.y += 4.0 * height * t * (1.0 - t)
	return p


static func arc_height(a: Vector3, b: Vector3) -> float:
	var d := Vector2(b.x - a.x, b.z - a.z).length()
	return clampf(0.65 + d * 0.28, 0.65, 2.3)


static func _mat(color: Color, transparent: bool = false, unshaded: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.8
	if transparent:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


static func make_model() -> Node3D:
	var root := Node3D.new()
	root.name = "GrenadePlaceholder"
	var body := SphereMesh.new()
	body.radius = 0.10
	body.height = 0.25
	body.radial_segments = 10
	body.rings = 6
	_part(root, body, _mat(Color(0.30, 0.36, 0.16)), Vector3.ZERO)

	var metal := _mat(Color(0.62, 0.62, 0.56))
	var cap := CylinderMesh.new()
	cap.top_radius = 0.045
	cap.bottom_radius = 0.05
	cap.height = 0.08
	cap.radial_segments = 8
	_part(root, cap, metal, Vector3(0, 0.14, 0))

	var lever := BoxMesh.new()
	lever.size = Vector3(0.035, 0.19, 0.06)
	_part(root, lever, metal, Vector3(0.085, 0.065, 0))

	var ring := TorusMesh.new()
	ring.inner_radius = 0.025
	ring.outer_radius = 0.042
	ring.rings = 10
	ring.ring_segments = 6
	var r := _part(root, ring, metal, Vector3(-0.065, 0.15, 0))
	r.rotation.x = PI * 0.5
	root.scale = Vector3.ONE * 1.45
	return root


static func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func hold(unit: Node3D) -> void:
	_ensure_model()
	_holder = unit
	_follow_holder()


func _ensure_model() -> void:
	if _model == null:
		_model = make_model()
		add_child(_model)


func _follow_holder() -> void:
	if _holder != null and is_instance_valid(_holder) and _holder.is_inside_tree():
		_model.global_position = _holder.punch_world()


func launch(start: Vector3, ground_end: Vector3, blocked: bool = false, wall_ground: Vector3 = Vector3.ZERO) -> void:
	_ensure_model()
	_holder = null
	_start = start
	_end = ground_end + Vector3(0, GROUND_OFFSET, 0)
	_blocked = blocked
	var horizontal := Vector2(_end.x - start.x, _end.z - start.z).length()
	_duration = clampf(0.45 + horizontal * 0.075, 0.45, 0.90)
	_height = arc_height(_start, _end)
	if blocked:
		var dir := wall_ground - ground_end
		dir.y = 0.0
		if dir.length_squared() > 0.0001:
			dir = dir.normalized()
		_wall = ground_end + dir * 0.30
		_wall.y = ground_end.y + 0.85
		_height = minf(_height, 0.9)
	_flight_time = 0.0
	_model.global_position = start
	flying = true
	_trail = MeshInstance3D.new()
	_trail.mesh = ImmediateMesh.new()
	var tm := _mat(Color(1.0, 0.93, 0.75, 0.45), true, true)
	_trail.material_override = tm
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_trail)


func _flight_position(t: float) -> Vector3:
	if not _blocked:
		return arc_point(_start, _end, t, _height)
	if t < 0.78:
		return arc_point(_start, _wall, t / 0.78, _height)
	var u := (t - 0.78) / 0.22
	var p := _wall.lerp(_end, u)
	p.y = lerpf(_wall.y, _end.y, u * u)
	return p


func _process(delta: float) -> void:
	if _holder != null and not flying and not landed:
		_follow_holder()
	if flying:
		_flight_time += delta
		var t := clampf(_flight_time / _duration, 0.0, 1.0)
		_model.global_position = _flight_position(t)
		_model.rotation += Vector3(9.0, 4.0, 6.0) * delta
		_update_trail(t)
		if t >= 1.0:
			flying = false
			landed = true
			_model.queue_free()
			_model = null
			if _trail != null:
				_trail.queue_free()
				_trail = null
			_explode()
	if _exploded:
		_age += delta
		_update_explosion(delta)


func _update_trail(t: float) -> void:
	if _trail == null:
		return
	var mesh := _trail.mesh as ImmediateMesh
	mesh.clear_surfaces()
	if t <= 0.001:
		return
	mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	var begin := maxf(0.0, t - 0.35)
	for i in range(9):
		mesh.surface_add_vertex(to_local(_flight_position(lerpf(begin, t, float(i) / 8.0))))
	mesh.surface_end()


func _explode() -> void:
	_exploded = true
	_age = 0.0
	var center := _end
	center.y -= GROUND_OFFSET

	if _shader == null:
		_shader = Shader.new()
		_shader.code = PUFF_SHADER

	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.62, 0.25)
	_light.light_energy = 6.0
	var area := float(maxi(1, explosion_radius))
	var spread_scale := 1.0 + (area - 1.0) * 0.85
	var size_scale := 1.0 + (area - 1.0) * 0.35
	_light.omni_range = 5.0 + (area - 1.0) * 2.0
	_light.shadow_enabled = false
	add_child(_light)
	_light.global_position = center + Vector3(0, 0.8, 0)

	for i in range(10):
		var angle := TAU * float(i) / 10.0 + randf_range(-0.2, 0.2)
		var spread := 0.0 if i == 0 else randf_range(0.8, 1.8) * spread_scale
		_add_puff(true, center + Vector3(0, 0.35, 0),
			Vector3(cos(angle) * spread, randf_range(0.5, 1.6), sin(angle) * spread),
			(randf_range(0.85, 1.35) if i > 0 else 1.65) * size_scale,
			randf_range(0.35, 0.55), 0.0)

	for i in range(12):
		var angle := TAU * float(i) / 12.0 + randf_range(-0.25, 0.25)
		var spread := randf_range(0.35, 1.15) * spread_scale
		_add_puff(false, center + Vector3(cos(angle) * 0.15, 0.3, sin(angle) * 0.15),
			Vector3(cos(angle) * spread, randf_range(0.65, 1.35), sin(angle) * spread),
			randf_range(0.75, 1.25) * size_scale, randf_range(1.1, 1.6), randf_range(0.03, 0.15))

	var debris_mat := _mat(Color(0.20, 0.16, 0.12))
	var spark_mat := _mat(Color(1.0, 0.65, 0.18), false, true)
	for i in range(16):
		var box := BoxMesh.new()
		var s := randf_range(0.045, 0.10)
		box.size = Vector3(s, s * 0.8, s * 1.3)
		var mi := _part(self, box, spark_mat if i % 3 == 0 else debris_mat, Vector3.ZERO)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.global_position = center + Vector3(0, 0.2, 0)
		var angle := randf_range(0.0, TAU)
		var speed := randf_range(1.2, 3.2) * spread_scale
		_debris.append({
			"mesh": mi,
			"velocity": Vector3(cos(angle) * speed, randf_range(2.0, 4.2), sin(angle) * speed),
			"ground": center.y + 0.03,
		})

	var torus := TorusMesh.new()
	torus.inner_radius = 0.88
	torus.outer_radius = 1.0
	torus.rings = 32
	torus.ring_segments = 6
	_wave_mat = _mat(Color(1.0, 0.78, 0.45, 0.65), true, true)
	_wave = _part(self, torus, _wave_mat, Vector3.ZERO)
	_wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wave.global_position = center + Vector3(0, 0.06, 0)

	var disc := CylinderMesh.new()
	disc.top_radius = 0.65 * size_scale
	disc.bottom_radius = 0.65 * size_scale
	disc.height = 0.01
	disc.radial_segments = 20
	_scorch_mat = _mat(Color(0.08, 0.07, 0.06, 0.45), true, true)
	_scorch = _part(self, disc, _scorch_mat, Vector3.ZERO)
	_scorch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_scorch.global_position = center + Vector3(0, 0.015, 0)

	var audio := AudioStreamPlayer.new()
	audio.stream = _sound()
	audio.volume_db = -3.0
	audio.pitch_scale = randf_range(0.94, 1.06)
	add_child(audio)
	audio.play()
	_update_explosion(0.0)


func _add_puff(fire: bool, pos: Vector3, velocity: Vector3, size: float, life: float, delay: float) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("variant", randf_range(0.0, TAU))
	mat.render_priority = 2 if fire else 1
	var mi := _part(self, quad, mat, Vector3.ZERO)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.global_position = pos
	var shade := randf_range(0.20, 0.36)
	_puffs.append({
		"mesh": mi, "mat": mat, "velocity": velocity,
		"size": size, "life": life, "delay": delay, "fire": fire,
		"shade": shade,
	})


func _update_explosion(delta: float) -> void:
	var basis := Basis.IDENTITY
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		basis = cam.global_transform.basis.orthonormalized()

	for p in _puffs:
		var mi: MeshInstance3D = p["mesh"]
		var mat: ShaderMaterial = p["mat"]
		var age := _age - float(p["delay"])
		var t := clampf(age / float(p["life"]), 0.0, 1.0)
		mi.visible = age >= 0.0 and t < 1.0
		if not mi.visible:
			continue
		var velocity: Vector3 = p["velocity"]
		mi.global_position += velocity * delta
		velocity.x *= exp(-2.8 * delta)
		velocity.z *= exp(-2.8 * delta)
		p["velocity"] = velocity
		var size := float(p["size"]) * lerpf(0.35, 1.25, 1.0 - pow(1.0 - t, 3.0))
		mi.global_transform = Transform3D(basis.scaled(Vector3.ONE * size), mi.global_position)
		if bool(p["fire"]):
			var col := Color(1.0, 0.92, 0.55).lerp(Color(1.0, 0.43, 0.06), clampf(t * 2.2, 0.0, 1.0))
			col = col.lerp(Color(0.55, 0.16, 0.05), clampf((t - 0.45) / 0.55, 0.0, 1.0))
			mat.set_shader_parameter("tint", col)
			mat.set_shader_parameter("opacity", 0.95 * (1.0 - smoothstep(0.35, 1.0, t)))
		else:
			var shade := float(p["shade"]) + 0.15 * t
			mat.set_shader_parameter("tint", Color(shade, shade * 0.97, shade * 0.93))
			mat.set_shader_parameter("opacity", 0.62 * clampf(t / 0.12, 0.0, 1.0) * pow(1.0 - t, 1.2))

	for d in _debris:
		var mi: MeshInstance3D = d["mesh"]
		var velocity: Vector3 = d["velocity"]
		velocity.y -= 9.8 * delta
		var pos := mi.global_position + velocity * delta
		if pos.y < float(d["ground"]):
			pos.y = float(d["ground"])
			velocity = Vector3(velocity.x * 0.4, -velocity.y * 0.25, velocity.z * 0.4)
		mi.global_position = pos
		mi.rotation += Vector3(7.0, 5.0, 3.0) * delta
		d["velocity"] = velocity
		mi.visible = _age < 1.0

	_light.light_energy = 6.0 * maxf(0.0, 1.0 - _age / 0.30)
	var wt := clampf(_age / 0.40, 0.0, 1.0)
	var wave_radius := 1.45 + float(maxi(1, explosion_radius) - 1) * 0.866
	var wr := lerpf(0.15, wave_radius, 1.0 - (1.0 - wt) * (1.0 - wt))
	_wave.scale = Vector3(wr, 0.15, wr)
	_wave_mat.albedo_color.a = 0.65 * (1.0 - wt)
	_wave.visible = wt < 1.0
	_scorch_mat.albedo_color.a = 0.45 * (1.0 - clampf((_age - 1.0) / 0.65, 0.0, 1.0))

	if _age >= 1.65:
		queue_free()


static func _sound() -> AudioStreamWAV:
	if _explosion_sound != null:
		return _explosion_sound
	var rate := 22050
	var count := int(rate * 1.1)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var low := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var noise := rng.randf_range(-1.0, 1.0)
		low = lerpf(low, noise, 0.12)
		var env := exp(-4.2 * t) * minf(1.0, t / 0.005)
		var v := (low * 1.8 + noise * 0.35 * exp(-18.0 * t) + sin(TAU * 55.0 * t) * 0.35) * env
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 26000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	_explosion_sound = wav
	return wav
