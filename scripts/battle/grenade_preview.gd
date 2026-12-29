extends Node3D

## Planning preview only. The server decides the actual landing cell and damage.
const FX := preload("res://effects/grenade_fx.gd")

var grid: ZZGridView
var _content: Node3D


static func params(item_id: String) -> Dictionary:
	var p: Variant = ZZLos.item_def(item_id).get("params", {})
	return p if typeof(p) == TYPE_DICTIONARY else {}


static func is_full_wall(g: ZZGridView, cell: Vector2i) -> bool:
	return g.has_wall(cell.x, cell.y) and ZZLos.cover_tier(g.wall_kind(cell.x, cell.y)) == "full"


static func flight(g: ZZGridView, from: Vector2i, to: Vector2i) -> Dictionary:
	var line := ZZLos.hex_line(from.x, from.y, to.x, to.y)
	for i in range(1, line.size()):
		var cell: Vector2i = line[i]
		if is_full_wall(g, cell):
			return {"landing": line[i - 1], "blocked": true, "wall": cell}
	return {"landing": to, "blocked": false, "wall": to}


static func evaluate(g: ZZGridView, item_id: String, from: Vector2i, target: Vector2i, accuracy: int) -> Dictionary:
	var p := params(item_id)
	var max_range := maxi(0, int(p.get("range", 0)))
	var line := ZZLos.hex_line(from.x, from.y, target.x, target.y)
	var aim: Vector2i = line[mini(max_range, line.size() - 1)]
	var dist := ZZLos.hex_distance(from.x, from.y, aim.x, aim.y)
	var chance := float(p.get("accuracy", 0.8))
	chance += float(accuracy) * ZZLos.rule_f("hit_per_accuracy_stat")
	chance -= float(maxi(0, dist - 1)) * float(p.get("accuracy_penalty_per_hex", 0.02))
	var cap := ZZLos.rule_f("hit_chance_cap")
	if cap <= 0.0:
		cap = 0.95
	chance = clampf(chance, 0.0, cap)
	var out := flight(g, from, aim)
	out["aim"] = aim
	out["chance"] = chance
	out["limited"] = aim != target
	return out


func clear() -> void:
	if _content != null and is_instance_valid(_content):
		_content.queue_free()
	_content = null


func show_preview(item_id: String, from: Vector2i, target: Vector2i, accuracy: int, start: Vector3, affordable: bool) -> void:
	clear()
	if grid == null:
		return
	_content = Node3D.new()
	add_child(_content)
	var out := evaluate(grid, item_id, from, target, accuracy)
	var landing: Vector2i = out["landing"]
	var radius := int(params(item_id).get("radius", 0))
	var center_color := Color(1.0, 0.42, 0.12, 0.55)
	var edge_color := Color(1.0, 0.65, 0.20, 0.30)
	if not affordable:
		center_color = Color(0.6, 0.6, 0.6, 0.4)
		edge_color = Color(0.6, 0.6, 0.6, 0.22)

	var axial := ZZLos.offset_to_axial(landing.x, landing.y)
	for dq in range(-radius, radius + 1):
		for dr in range(-radius, radius + 1):
			var cell := ZZLos.axial_to_offset(axial.x + dq, axial.y + dr)
			var d := ZZLos.hex_distance(landing.x, landing.y, cell.x, cell.y)
			if d > radius or not ZZGridView.in_bounds(cell):
				continue
			if is_full_wall(grid, cell):
				continue
			if bool(flight(grid, landing, cell)["blocked"]):
				continue
			_hex(cell, center_color if d == 0 else edge_color)

	if target != landing:
		_hex(target, Color(0.85, 0.85, 0.85, 0.22))

	var end := grid.to_global(grid.grid_to_world(landing.x, landing.y)) + Vector3(0, FX.GROUND_OFFSET, 0)
	var points := PackedVector3Array()
	var height: float = FX.arc_height(start, end)
	for i in range(25):
		points.append(to_local(FX.arc_point(start, end, float(i) / 24.0, height)))
	var line_mesh := ImmediateMesh.new()
	line_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for pt in points:
		line_mesh.surface_add_vertex(pt)
	line_mesh.surface_end()
	var arc := MeshInstance3D.new()
	arc.mesh = line_mesh
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_color = Color(1.0, 0.85, 0.45)
	arc.material_override = lm
	arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_content.add_child(arc)

	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 40
	label.outline_size = 10
	label.pixel_size = 0.008
	label.modulate = Color(1.0, 0.90, 0.65)
	var text := "%d%% · %d ОД" % [roundi(float(out["chance"]) * 100.0), int(params(item_id).get("use_ap", 0))]
	if bool(out["blocked"]):
		text = "Стена · %d ОД" % int(params(item_id).get("use_ap", 0))
	elif bool(out["limited"]):
		text += "\nМакс. дальность"
	label.text = text
	_content.add_child(label)
	label.global_position = end + Vector3(0, 0.15, 0)
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var down := -cam.global_transform.basis.y
		down.y = 0.0
		if down.length_squared() > 0.0001:
			var label_offset := 1.25 + float(maxi(1, radius) - 1) * ZZGridView.HEX_SIZE * sqrt(3.0) * 1.5
			label.global_position = end + down.normalized() * label_offset + Vector3(0, 0.15, 0)


func _hex(cell: Vector2i, color: Color) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := ZZGridView.HEX_SIZE * 0.94
	for i in range(6):
		var a0 := deg_to_rad(60.0 * float(i))
		var a1 := deg_to_rad(60.0 * float(i + 1))
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3.ZERO)
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(cos(a0) * r, 0, sin(a0) * r))
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(cos(a1) * r, 0, sin(a1) * r))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = color
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_content.add_child(mi)
	mi.global_position = grid.to_global(grid.grid_to_world(cell.x, cell.y)) + Vector3(0, 0.035, 0)
