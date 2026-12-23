extends Node3D

@onready var _particles: GPUParticles3D = $GPUParticles3D


func play(hit_pos: Vector3, shot_dir: Vector3) -> void:
	global_position = hit_pos
	if shot_dir.length_squared() >= 0.0001:
		var dir := shot_dir.normalized()
		var up := Vector3.UP
		if absf(dir.dot(up)) > 0.98:
			up = Vector3.RIGHT
		look_at(global_position + dir, up)
	if _particles == null:
		return
	_particles.restart()
	_particles.emitting = true
	await get_tree().create_timer(_particles.lifetime + 0.15).timeout
	queue_free()
