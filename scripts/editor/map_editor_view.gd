extends Control
class_name ZZMapEditorView

signal cell_pressed(cell: Vector2i)
signal cell_hovered(cell: Vector2i)
signal object_dropped(index: int, from_cell: Vector2i, to_cell: Vector2i)
signal object_selected(index: int)

const CAM_PITCH_DEG := -26.565
const CAM_YAW_DEG := 0.0
const CAM_HEIGHT := 28.0
const ORTHO_SIZE := 17.0
const PAN_KEY_SPEED := 18.0
const RMB_DRAG_PX := 6.0
const PADDING_TOP := 110.0
const DRAG_PX := 4.0
const SEL_RIM := """
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, depth_draw_opaque;
uniform vec4 rim_color : source_color = vec4(1.0, 0.86, 0.22, 1.0);
uniform float rim_width = 0.045;
void vertex() {
	VERTEX += normalize(NORMAL) * rim_width;
}
void fragment() {
	ALBEDO = rim_color.rgb;
	EMISSION = rim_color.rgb * 1.35;
}
"""

var doc: ZZMapDocument
var tool := "select"
var hover := Vector2i(-1, -1)
var selected := Vector2i(-1, -1)
var selected_object := -1
var los_from := Vector2i(-1, -1)
var preview_kind := ""
var preview_rot := 0
var preview_start := Vector2i(-1, -1)
var preview_cells: Array[Vector2i] = []
var show_cover := false
var show_los := true
var layers_on := false

var _camera: Camera3D
var _grid: ZZGridView
var _marks: Node3D
var _ghost: Node3D
var _side: Control
var _focus := Vector3.ZERO
var _panning := false
var _rmb_armed := false
var _rmb_dragged := false
var _rmb_press := Vector2.ZERO
var _pan_last := Vector2.ZERO
var _mmb := false
var _drag_index := -1
var _drag_from := Vector2i(-1, -1)
var _drag_prop: Node3D
var _drag_prop_pos := Vector3.ZERO
var _press_cell := Vector2i(-1, -1)
var _press_screen := Vector2.ZERO
var _drag_moved := false
var _left_ctrl := false
var _hex_mesh: ArrayMesh
var _sel_rim: ShaderMaterial


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_camera = get_parent().get_node("Camera3D")
	_grid = get_parent().get_node("World/Grid")
	_marks = get_parent().get_node("World/Marks")
	_ghost = get_parent().get_node_or_null("World/Ghost") as Node3D
	if _ghost == null:
		_ghost = Node3D.new()
		_ghost.name = "Ghost"
		get_parent().get_node("World").add_child(_ghost)
	_side = get_parent().get_node_or_null("SideScroll")
	_hex_mesh = _make_hex_mesh(ZZGridView.HEX_SIZE * 0.92)
	_sel_rim = _make_sel_rim()
	_grid.set_process_unhandled_input(false)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = ORTHO_SIZE
	_camera.near = 0.05
	_camera.far = 200.0
	_camera.current = true
	_setup_environment()
	_setup_lights()
	get_viewport().size_changed.connect(_on_viewport_resized)
	set_process_input(true)


func bind_document(next: ZZMapDocument) -> void:
	doc = next
	rebuild()
	_focus = _content_focus()
	_clamp_focus()
	_apply_camera()


func rebuild() -> void:
	if doc == null or _grid == null:
		return
	_cancel_drag_visual()
	_grid.set_map_size(doc.width, doc.height)
	var tex := str(doc.background.get("texture", ""))
	var col := Color.from_string(str(doc.background.get("color", "#3a342c")), Color(0.23, 0.20, 0.17))
	_grid.set_ground_look(tex, col)
	_grid.set_editor_objects(doc.objects)
	_grid.set_obstacle_clear(layers_on)
	_grid.set_highlight(hover if hover.x >= 0 else Vector2i(-1, -1))
	_apply_selection_tint()
	_rebuild_marks()
	_refresh_ghost()
	_clamp_focus()
	_apply_camera()


func refresh_background() -> void:
	rebuild()


func _content_focus() -> Vector3:
	if doc != null and _grid != null:
		if not doc.objects.is_empty():
			var cells: Array = doc.objects[0].get("cells", [])
			if not cells.is_empty():
				return _grid.grid_to_world(int(cells[0].x), int(cells[0].y))
	return _grid.map_center() if _grid != null else Vector3.ZERO


func set_preview(cells: Array) -> void:
	preview_cells.clear()
	for c in cells:
		preview_cells.append(c)
	_refresh_ghost()


func set_place_preview(kind: String, start: Vector2i, rot: int) -> void:
	preview_kind = kind
	preview_rot = rot
	preview_start = start
	preview_cells.clear()
	if doc != null and kind != "" and start.x >= 0:
		preview_cells = doc.footprint_cells(kind, start, rot)
	_refresh_ghost()


func clear_place_preview() -> void:
	preview_kind = ""
	preview_start = Vector2i(-1, -1)
	preview_cells.clear()
	_refresh_ghost()


func set_selected_object(index: int) -> void:
	selected_object = index
	if doc != null and index >= 0 and index < doc.objects.size():
		var cells: Array = doc.objects[index].get("cells", [])
		if not cells.is_empty():
			selected = Vector2i(int(cells[0].x), int(cells[0].y))
	elif index < 0:
		selected = Vector2i(-1, -1)
	_apply_selection_tint()
	_rebuild_marks()


func set_layers(on: bool) -> void:
	layers_on = on
	_cancel_drag_visual()
	_drag_index = -1
	if _grid != null:
		_grid.set_obstacle_clear(on)
	_rebuild_marks()


func refresh_marks() -> void:
	_rebuild_marks()


func left_ctrl_held() -> bool:
	return _left_ctrl


func is_place_tool(kind: String = "") -> bool:
	var id := kind if kind != "" else tool
	return id in ["concrete_barrier", "concrete_barrier_wall", "car", "shop_office", "window"]


func cell_under_cursor() -> Vector2i:
	return _pick(_to_viewport(get_local_mouse_position()))


func _setup_environment() -> void:
	var env_node := get_parent().get_node("WorldEnvironment") as WorldEnvironment
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.11, 0.10, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.63, 0.74)
	env.ambient_light_energy = 0.26
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.02
	env_node.environment = env


func _setup_lights() -> void:
	var sun := get_parent().get_node("DirectionalLight3D") as DirectionalLight3D
	sun.light_color = Color(1.0, 0.95, 0.88)
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	sun.shadow_opacity = 1.0
	sun.shadow_blur = 1.0
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.5
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = true
	var fill := get_parent().get_node("FillLight3D") as DirectionalLight3D
	fill.rotation_degrees = Vector3(-25, -130, 0)
	fill.light_color = Color(0.62, 0.74, 0.90)
	fill.light_energy = 0.22
	fill.shadow_enabled = false
	var rim := get_parent().get_node("RimLight3D") as DirectionalLight3D
	rim.rotation_degrees = Vector3(-10, 160, 0)
	rim.light_color = Color(0.88, 0.93, 1.0)
	rim.light_energy = 0.12
	rim.shadow_enabled = false


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.echo:
			return
		if key.keycode == KEY_CTRL and key.location != KEY_LOCATION_RIGHT:
			var was := _left_ctrl
			_left_ctrl = key.pressed
			if was != _left_ctrl:
				var cell := cell_under_cursor()
				hover = cell
				cell_hovered.emit(cell)
				if _grid != null:
					_grid.set_highlight(cell if cell.x >= 0 else Vector2i(-1, -1))
				_rebuild_marks()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_left_ctrl = false


func _process(delta: float) -> void:
	if _camera == null or _typing():
		return
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_A):
		dir.x -= 1.0
	if Input.is_key_pressed(KEY_D):
		dir.x += 1.0
	if Input.is_key_pressed(KEY_W):
		dir.y -= 1.0
	if Input.is_key_pressed(KEY_S):
		dir.y += 1.0
	if dir != Vector2.ZERO:
		_pan_keys(dir.normalized() * PAN_KEY_SPEED * delta)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		var screen := _to_viewport(mb.position)
		if mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			if mb.pressed:
				_rmb_armed = mb.button_index == MOUSE_BUTTON_RIGHT
				_mmb = mb.button_index == MOUSE_BUTTON_MIDDLE
				_rmb_dragged = _mmb
				_panning = _mmb
				_rmb_press = screen
				_pan_last = screen
			else:
				_rmb_armed = false
				_mmb = false
				_panning = false
				_clamp_focus()
				_apply_camera()
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_press_screen = screen
				_press_cell = _pick(screen)
				_drag_moved = false
				_begin_drag(_press_cell)
			else:
				_finish_press(_pick(screen))
			accept_event()
			return
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			accept_event()
			return
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		var screen := _to_viewport(mm.position)
		if _rmb_armed and not _rmb_dragged and screen.distance_to(_rmb_press) >= RMB_DRAG_PX:
			_rmb_dragged = true
			_panning = true
			_pan_last = screen
		if _panning:
			_pan_drag(screen - _pan_last)
			_pan_last = screen
			accept_event()
			return
		var cell := _pick(screen)
		if cell != hover:
			hover = cell
			cell_hovered.emit(cell)
			_grid.set_highlight(cell if cell.x >= 0 else Vector2i(-1, -1))
			_rebuild_marks()
		if _drag_index >= 0:
			if not _drag_moved and screen.distance_to(_press_screen) >= DRAG_PX:
				_drag_moved = true
				clear_place_preview()
			if _drag_moved and cell.x >= 0:
				_update_drag(cell)
		accept_event()


func _begin_drag(cell: Vector2i) -> void:
	_drag_index = -1
	_drag_prop = null
	if doc == null or cell.x < 0 or tool == "erase" or layers_on:
		return
	if _left_ctrl:
		return
	var idx := doc.cell_object_index(cell.x, cell.y)
	if idx < 0:
		return
	_drag_index = idx
	_drag_from = cell
	_drag_prop = _grid.wall_prop_at(cell.x, cell.y)
	if _drag_prop != null:
		_drag_prop_pos = _drag_prop.position
	set_selected_object(idx)
	object_selected.emit(idx)


func _update_drag(cell: Vector2i) -> void:
	if _drag_prop == null or not is_instance_valid(_drag_prop) or _drag_from.x < 0:
		return
	var delta := _grid.grid_to_world(cell.x, cell.y) - _grid.grid_to_world(_drag_from.x, _drag_from.y)
	_drag_prop.position = _drag_prop_pos + delta


func _finish_press(cell: Vector2i) -> void:
	var idx := _drag_index
	var from := _drag_from
	var moved := _drag_moved
	_drag_index = -1
	_drag_moved = false
	if idx >= 0 and moved and cell.x >= 0 and cell != from:
		_drag_prop = null
		object_dropped.emit(idx, from, cell)
		return
	_cancel_drag_visual()
	if _press_cell.x >= 0:
		cell_pressed.emit(_press_cell)
	elif _press_cell.x < 0:
		cell_pressed.emit(Vector2i(-1, -1))
	_press_cell = Vector2i(-1, -1)


func _cancel_drag_visual() -> void:
	if _drag_prop != null and is_instance_valid(_drag_prop):
		_drag_prop.position = _drag_prop_pos
	_drag_prop = null


func _pick(screen: Vector2) -> Vector2i:
	if _grid == null or doc == null or _camera == null:
		return Vector2i(-1, -1)
	var from := _camera.project_ray_origin(screen)
	var dir := _camera.project_ray_normal(screen)
	if absf(dir.y) < 0.0001:
		return Vector2i(-1, -1)
	var t := (0.0 - from.y) / dir.y
	if t < 0.0:
		return Vector2i(-1, -1)
	var ground := from + dir * t
	var cell := _grid.world_to_grid(ground)
	if not doc.in_bounds(cell.x, cell.y):
		return Vector2i(-1, -1)
	var center := _grid.grid_to_world(cell.x, cell.y)
	var dx := center.x - ground.x
	var dz := center.z - ground.z
	var max_d := ZZGridView.HEX_SIZE * 1.75
	if dx * dx + dz * dz > max_d * max_d:
		return Vector2i(-1, -1)
	return cell


func _to_viewport(local: Vector2) -> Vector2:
	var canvas := get_global_transform_with_canvas() * local
	var xf := get_viewport().get_canvas_transform()
	return xf.affine_inverse() * canvas


func _pan_drag(delta_screen: Vector2) -> void:
	var right := _camera.global_transform.basis.x
	var up := _camera.global_transform.basis.y
	right.y = 0.0
	up.y = 0.0
	if right.length_squared() > 0.0001:
		right = right.normalized()
	if up.length_squared() > 0.0001:
		up = up.normalized()
	var vp_h := get_viewport().get_visible_rect().size.y
	var scale := _camera.size / maxf(vp_h, 1.0)
	_focus -= right * delta_screen.x * scale
	_focus += up * delta_screen.y * scale
	_clamp_focus()
	_apply_camera()


func _pan_keys(delta_xz: Vector2) -> void:
	var right := _camera.global_transform.basis.x
	var forward := -_camera.global_transform.basis.z
	right.y = 0.0
	forward.y = 0.0
	if right.length_squared() > 0.0001:
		right = right.normalized()
	if forward.length_squared() > 0.0001:
		forward = forward.normalized()
	_focus += right * delta_xz.x + forward * -delta_xz.y
	_clamp_focus()
	_apply_camera()


func _apply_camera() -> void:
	if _camera == null:
		return
	var basis := Basis.from_euler(Vector3(deg_to_rad(CAM_PITCH_DEG), deg_to_rad(CAM_YAW_DEG), 0.0))
	var forward := -basis.z.normalized()
	_camera.global_position = _focus - forward * CAM_HEIGHT
	_camera.rotation_degrees = Vector3(CAM_PITCH_DEG, CAM_YAW_DEG, 0.0)
	_camera.size = ORTHO_SIZE


func _ground_at_screen(screen_pos: Vector2) -> Vector3:
	var from := _camera.project_ray_origin(screen_pos)
	var dir := _camera.project_ray_normal(screen_pos)
	if absf(dir.y) < 0.0001:
		return Vector3(from.x, 0.0, from.z)
	var t := (0.0 - from.y) / dir.y
	return from + dir * t


func _map_view_rect() -> Rect2:
	var vp := get_viewport().get_visible_rect()
	var right := vp.position.x + vp.size.x
	if _side != null and _side.visible:
		var side_canvas := _side.get_global_rect().position
		var side_vp := get_viewport().get_canvas_transform().affine_inverse() * side_canvas
		right = minf(right, side_vp.x)
	return Rect2(vp.position, Vector2(maxf(right - vp.position.x, 1.0), vp.size.y))


func _clamp_focus() -> void:
	if _grid == null or _camera == null:
		return
	_focus.y = 0.0
	var view := _map_view_rect()
	if view.size.x < 1.0 or view.size.y < 1.0:
		return
	var mid_x := view.position.x + view.size.x * 0.5
	var mid_y := view.position.y + view.size.y * 0.5
	var top_y := view.position.y + PADDING_TOP
	var bottom_y := view.position.y + view.size.y
	var left_x := view.position.x
	var right_x := view.position.x + view.size.x
	var basis := Basis.from_euler(Vector3(deg_to_rad(CAM_PITCH_DEG), deg_to_rad(CAM_YAW_DEG), 0.0))
	var screen_up := basis.y
	screen_up.y = 0.0
	var screen_right := basis.x
	screen_right.y = 0.0
	if screen_up.length_squared() < 0.0001 or screen_right.length_squared() < 0.0001:
		return
	screen_up = screen_up.normalized()
	screen_right = screen_right.normalized()
	var ext := _grid.map_extents()
	var center := _grid.map_center()
	var map_south := center.z + ext.z
	var map_north := center.z - ext.z
	var map_west := center.x - ext.x
	var map_east := center.x + ext.x
	var map_w := map_east - map_west
	var map_d := map_south - map_north
	if map_w < 1.0 or map_d < 1.0:
		return
	for _i in 12:
		_apply_camera()
		var dx := 0.0
		var dz := 0.0
		var z_top := _ground_at_screen(Vector2(mid_x, top_y)).z
		var z_bot := _ground_at_screen(Vector2(mid_x, bottom_y)).z
		if z_bot - z_top >= map_d - 0.05:
			dz = ((z_top + z_bot) * 0.5) - center.z
		else:
			if z_bot - map_south > 0.02:
				dz += z_bot - map_south
			if map_north - z_top > 0.02:
				dz -= map_north - z_top
		var x_l := _ground_at_screen(Vector2(left_x, mid_y)).x
		var x_r := _ground_at_screen(Vector2(right_x, mid_y)).x
		if absf(x_r - x_l) >= map_w - 0.05:
			dx = center.x - (x_l + x_r) * 0.5
		else:
			if map_west - x_l > 0.02:
				dx += map_west - x_l
			if x_r - map_east > 0.02:
				dx -= x_r - map_east
		if absf(dx) <= 0.02 and absf(dz) <= 0.02:
			break
		_focus += screen_right * dx + screen_up * dz
		_focus.y = 0.0


func _on_viewport_resized() -> void:
	_clamp_focus()
	_apply_camera()


func _rebuild_marks() -> void:
	if _marks == null or doc == null or _grid == null:
		return
	for child in _marks.get_children():
		_marks.remove_child(child)
		child.free()
	if show_cover and not layers_on:
		var walls := doc.walls_dict()
		for key in walls.keys():
			var parts := str(key).split(",")
			if parts.size() < 2:
				continue
			_marks.add_child(_hex_mark(Vector2i(int(parts[0]), int(parts[1])), _cover_color(str(walls[key]))))
	if show_los and los_from.x >= 0 and hover.x >= 0:
		_draw_los(los_from, hover)


func _cover_color(kind: String) -> Color:
	match kind:
		"concrete_barrier", "car", "half", "block":
			return Color(0.72, 0.58, 0.28, 0.28)
		"window":
			return Color(0.55, 0.7, 0.78, 0.28)
		_:
			return Color(0.45, 0.22, 0.18, 0.28)


func _draw_los(a: Vector2i, b: Vector2i) -> void:
	var walls := doc.walls_dict()
	var line := ZZLos.hex_ray(a.x, a.y, b.x, b.y, doc.object_ids_dict())
	var blocked := false
	for c in line:
		var cell: Vector2i = c
		if cell != a and cell != b and walls.has("%d,%d" % [cell.x, cell.y]):
			var kind := str(walls["%d,%d" % [cell.x, cell.y]])
			if kind in ["concrete_barrier_wall", "shop_office", "full", "block_wall"]:
				blocked = true
		var col := Color(0.9, 0.25, 0.2, 0.7) if blocked else Color(0.35, 0.9, 0.45, 0.7)
		_marks.add_child(_hex_mark(cell, col))
	var ray := _los_ray_line(a, b, Color(0.95, 0.95, 0.85, 0.95) if not blocked else Color(0.95, 0.45, 0.35, 0.95))
	_marks.add_child(ray)
	var from := _grid.grid_to_world(a.x, a.y) + Vector3(0, 0.07, 0)
	var to := _grid.grid_to_world(b.x, b.y) + Vector3(0, 0.07, 0)
	if from.distance_to(to) > 0.001:
		ray.look_at(ray.global_position + (to - from), Vector3.UP)


func _los_ray_line(a: Vector2i, b: Vector2i, color: Color) -> MeshInstance3D:
	var from := _grid.grid_to_world(a.x, a.y) + Vector3(0, 0.07, 0)
	var to := _grid.grid_to_world(b.x, b.y) + Vector3(0, 0.07, 0)
	var delta := to - from
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.035, 0.02, maxf(delta.length(), 0.01))
	mi.mesh = box
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = from + delta * 0.5
	return mi


func _hex_mark(cell: Vector2i, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _hex_mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = _grid.grid_to_world(cell.x, cell.y) + Vector3(0, 0.04, 0)
	return mi


func _make_hex_mesh(size: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array[Vector3] = []
	for i in 6:
		var ang := deg_to_rad(60.0 * float(i))
		pts.append(Vector3(size * cos(ang), 0.0, size * sin(ang)))
	for i in 6:
		var j := (i + 1) % 6
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3.ZERO)
		st.set_normal(Vector3.UP)
		st.add_vertex(pts[i])
		st.set_normal(Vector3.UP)
		st.add_vertex(pts[j])
	return st.commit()


func _refresh_ghost() -> void:
	if _ghost == null:
		return
	for child in _ghost.get_children():
		_ghost.remove_child(child)
		child.free()
	_ghost.visible = not layers_on
	if layers_on or preview_kind == "" or preview_cells.is_empty() or _grid == null:
		return
	var prop := _grid.make_editor_prop(preview_kind, preview_cells)
	if prop == null:
		return
	_ghost.add_child(prop)
	_tint_ghost(prop)


func _tint_ghost(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.transparency = 0.35
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_tint_ghost(child)


func _apply_selection_tint() -> void:
	if _grid == null or doc == null:
		return
	var seen := {}
	for i in doc.objects.size():
		for c in doc.objects[i].get("cells", []):
			var prop := _grid.wall_prop_at(int(c.x), int(c.y))
			if prop == null:
				continue
			var id := prop.get_instance_id()
			if seen.has(id):
				continue
			seen[id] = true
			_tint_prop(prop, i == selected_object)


func _make_sel_rim() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = SEL_RIM
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("rim_color", Color(1.0, 0.86, 0.22, 1.0))
	mat.set_shader_parameter("rim_width", 0.045)
	return mat


func _tint_prop(node: Node, selected_on: bool) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var already := bool(mi.get_meta("zz_sel_tint", false))
		if selected_on and not already:
			if not mi.has_meta("zz_orig_override"):
				mi.set_meta("zz_orig_override", mi.material_override)
			var base: Material = mi.material_override
			if base == null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
				base = mi.get_active_material(0)
			if base != null:
				var dup := base.duplicate() as Material
				dup.next_pass = _sel_rim
				mi.material_override = dup
			mi.set_meta("zz_sel_tint", true)
		elif not selected_on and already:
			if mi.has_meta("zz_orig_override"):
				mi.material_override = mi.get_meta("zz_orig_override")
				mi.remove_meta("zz_orig_override")
			mi.set_meta("zz_sel_tint", false)
	for child in node.get_children():
		_tint_prop(child, selected_on)


func _typing() -> bool:
	var focus := get_viewport().gui_get_focus_owner()
	return focus is LineEdit or focus is TextEdit or focus is SpinBox
