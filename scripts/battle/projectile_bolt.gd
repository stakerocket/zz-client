extends Node3D
class_name ZZProjectileBolt

var tint: Color = Color(1.0, 0.97, 0.92, 0.78)
const TRACER_SIZE := Vector3(0.010, 0.010, 1.50)


func _ready() -> void:
	var mesh := BoxMesh.new()
	mesh.size = TRACER_SIZE
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = tint
	mat.emission_enabled = true
	mat.emission = Color(tint.r, tint.g, tint.b)
	mat.emission_energy_multiplier = 1.15
	mi.material_override = mat
	## look_at aims -Z. Keep the tail on the muzzle and the streak toward the target.
	mi.position = Vector3(0.0, 0.0, -TRACER_SIZE.z * 0.5)
	add_child(mi)


func set_streak_length(length: float) -> void:
	length = maxf(length, 0.05)
	var mi := get_child(0) as MeshInstance3D
	if mi == null:
		return
	var mesh := mi.mesh as BoxMesh
	if mesh == null:
		return
	mesh.size = Vector3(TRACER_SIZE.x, TRACER_SIZE.y, length)
	mi.position = Vector3(0.0, 0.0, -length * 0.5)


func aim_at(target: Vector3) -> void:
	var dir := target - global_position
	if dir.length_squared() < 0.0001:
		return
	var up := Vector3.UP
	if absf(dir.normalized().dot(up)) > 0.98:
		up = Vector3.RIGHT
	look_at(target, up)
