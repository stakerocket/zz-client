extends SceneTree

## Headless parity: hex_ray cells for a fixed shot pair.


func _init() -> void:
	var los: GDScript = load("res://scripts/battle/los.gd")
	if los == null:
		push_error("los.gd missing")
		quit(1)
		return
	if not _check_ray(los, 0, 0, 5, 2, [
		Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 1),
		Vector2i(3, 1), Vector2i(4, 2), Vector2i(5, 2),
	]):
		return
	if not _check_ray(los, 0, 0, 5, 1, [
		Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 1),
		Vector2i(3, 0), Vector2i(4, 1), Vector2i(5, 1),
	]):
		return
	if not _check_ray(los, 0, 0, 9, 5, [
		Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 1), Vector2i(3, 1),
		Vector2i(4, 2), Vector2i(5, 3), Vector2i(6, 4), Vector2i(7, 4),
		Vector2i(8, 5), Vector2i(9, 5),
	]):
		return
	if not _check_ray(los, 1, 12, 9, 12, [
		Vector2i(1, 12), Vector2i(3, 12), Vector2i(5, 12),
		Vector2i(7, 12), Vector2i(9, 12),
	]):
		return
	if not _check_ray(los, 1, 12, 8, 12, [
		Vector2i(1, 12), Vector2i(3, 12), Vector2i(4, 12),
		Vector2i(5, 12), Vector2i(6, 12), Vector2i(8, 12),
	]):
		return
	if not _check_ray(los, 20, 20, 26, 32, [
		Vector2i(20, 20), Vector2i(21, 21), Vector2i(21, 22), Vector2i(22, 24),
		Vector2i(23, 25), Vector2i(23, 26), Vector2i(24, 28), Vector2i(25, 29),
		Vector2i(25, 30), Vector2i(26, 32),
	]):
		return
	# One prop on both sides of the seam blocks; two touching props leave it open.
	var walls := {"2,12": "concrete_barrier_wall", "2,13": "concrete_barrier_wall"}
	if los.obstacles_on_shot(walls, {"2,12": 1, "2,13": 1}, 1, 12, 9, 12).is_empty():
		push_error("shot slips through the seam of one prop")
		quit(1)
		return
	if not los.obstacles_on_shot(walls, {"2,12": 1, "2,13": 2}, 1, 12, 9, 12).is_empty():
		push_error("shot is blocked between two touching props of one kind")
		quit(1)
		return
	var seam := Vector2i(2, 12)
	if not los.hex_ray(1, 12, 9, 12, {"2,12": 0, "2,13": 0}).has(seam):
		push_error("editor ray slips through the seam of one prop")
		quit(1)
		return
	if los.hex_ray(1, 12, 9, 12, {"2,12": 0, "2,13": 1}).has(seam):
		push_error("editor ray is blocked between two props")
		quit(1)
		return
	print("seam ok")
	quit(0)


func _check_ray(los: GDScript, x0: int, y0: int, x1: int, y1: int, want: Array) -> bool:
	var ray: Array = los.hex_ray(x0, y0, x1, y1)
	var parts: PackedStringArray = []
	for c in ray:
		var cell: Vector2i = c
		parts.append("%d,%d" % [cell.x, cell.y])
	print("hex_ray %d,%d -> %d,%d: " % [x0, y0, x1, y1], " ".join(parts))
	if ray.size() != want.size():
		push_error("hex_ray length mismatch")
		quit(1)
		return false
	for i in want.size():
		if ray[i] != want[i]:
			push_error("hex_ray parity mismatch")
			quit(1)
			return false
	return true
