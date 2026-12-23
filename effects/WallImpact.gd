extends Node3D

@onready var _particles: GPUParticles3D = $GPUParticles3D


func play(hit_pos: Vector3, shot_dir: Vector3, tint: Color = Color(0.72, 0.70, 0.66)) -> void:
	global_position = hit_pos
	if shot_dir.length_squared() >= 0.0001:
		var dir := shot_dir.normalized()
		var up := Vector3.UP
		if absf(dir.dot(up)) > 0.98:
			up = Vector3.RIGHT
		look_at(global_position + dir, up)
	if _particles == null:
		return
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(tint.r, tint.g, tint.b, 1.0)
	_particles.material_override = mat
	_particles.restart()
	_particles.emitting = true
	await get_tree().create_timer(_particles.lifetime + 0.15).timeout
	queue_free()
