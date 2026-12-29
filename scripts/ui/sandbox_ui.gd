extends Control
class_name ZZSandboxUI

## Offline character sandbox: viewer, free equip, animation checks. No login.

signal closed

const PREVIEW_RT := Vector2i(1200, 720)
const PREVIEW_YAW_SENS := 0.012
const PREVIEW_PITCH_SENS := 0.010
const PREVIEW_PITCH_MIN := -0.35
const PREVIEW_PITCH_MAX := 1.20
const PREVIEW_DIST_MIN := 2.2
const PREVIEW_DIST_MAX := 9.0
const PREVIEW_DIST_DEFAULT := 6.45
const PREVIEW_ZOOM_STEP := 0.88
const PREVIEW_FOCUS := Vector3(0.0, 0.70, 0.0)
const PREVIEW_PITCH_DEFAULT := 0.42
const PREVIEW_CAM_MIN_Y := 0.22
## Preview uses the full height under the header. Buttons sit under the inventory.
const PREVIEW_SPLIT := 0.46
const PREVIEW_WIDTH_FACTOR := 1.3
const PREVIEW_TOP := 50.0
const PREVIEW_BOTTOM := 8.0
const CONTROLS_H := 176.0
const PREVIEW_CONTROLS_GAP := 6.0

var inventory_ui: ZZInventoryUI
var _unit: ZZUnitView
var _preview_vp: SubViewport
var _preview_pivot: Node3D
var _preview_cam: Camera3D
var _preview_rect: TextureRect
var _preview_host: Control
var _dragging: bool = false
var _hand_slot: String = "primary"
var _status: Label
var _inv_btn: Button
var _death_row: HBoxContainer
var _controls: VBoxContainer
var _split: float = PREVIEW_SPLIT
var _inventory_seeded: bool = false
var _preview_yaw: float = 0.0
var _preview_pitch: float = PREVIEW_PITCH_DEFAULT
var _preview_dist: float = PREVIEW_DIST_DEFAULT
var _fire_buttons: Dictionary = {}
var _preview_fire_serial: int = 0


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 80
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(_on_sandbox_resized)
	_build()


func open() -> void:
	if not _load_catalog():
		if _status != null:
			_status.text = "Не найден client/data/items.json"
			_status.visible = true
		visible = true
		return
	visible = true
	_fit_preview_rt()
	_ensure_preview()
	_reset_preview_view()
	_open_inventory()
	_sync_held_weapon()
	_play_idle_pose()
	call_deferred("_align_inventory")


func close() -> void:
	_preview_fire_serial += 1
	visible = false
	if inventory_ui != null and inventory_ui.visible:
		inventory_ui.close()
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _load_catalog() -> bool:
	var path := "res://data/items.json"
	if not FileAccess.file_exists(path):
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	ZZLos.apply_item_catalog(parsed)
	return ZZLos.has_item_catalog()


func _build() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.06, 0.055, 0.05, 1.0)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bg)

	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 16.0
	top.offset_top = 10.0
	top.offset_right = -16.0
	top.offset_bottom = 46.0
	top.add_theme_constant_override("separation", 12)
	add_child(top)

	var back := _btn("Назад")
	back.pressed.connect(close)
	top.add_child(back)

	var title := Label.new()
	title.text = "Просмотр персонажа"
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(0.92, 0.90, 0.84))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)

	_inv_btn = _btn("Инвентарь")
	_inv_btn.pressed.connect(_open_inventory)
	top.add_child(_inv_btn)

	_status = Label.new()
	_status.text = ""
	_status.visible = false
	_status.add_theme_font_size_override("font_size", 12)
	_status.add_theme_color_override("font_color", Color(0.70, 0.68, 0.62))
	_status.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_status.offset_left = 16.0
	_status.offset_top = -28.0
	_status.offset_right = -16.0
	_status.offset_bottom = -8.0
	add_child(_status)

	_preview_host = Control.new()
	_preview_host.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_preview_host.anchor_right = _split
	_preview_host.offset_left = 16.0
	_preview_host.offset_top = PREVIEW_TOP
	_preview_host.offset_right = -8.0
	_preview_host.offset_bottom = -PREVIEW_BOTTOM
	_preview_host.mouse_filter = Control.MOUSE_FILTER_STOP
	_preview_host.clip_contents = true
	_preview_host.gui_input.connect(_on_preview_gui_input)
	_preview_host.resized.connect(_fit_preview_rt)
	add_child(_preview_host)

	_preview_vp = SubViewport.new()
	_preview_vp.name = "SandboxPreviewVP"
	_preview_vp.own_world_3d = true
	_preview_vp.transparent_bg = false
	_preview_vp.handle_input_locally = false
	_preview_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_preview_vp.size = PREVIEW_RT
	add_child(_preview_vp)

	_preview_rect = TextureRect.new()
	_preview_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_preview_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_preview_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_host.add_child(_preview_rect)
	call_deferred("_bind_preview_texture")

	_controls = VBoxContainer.new()
	_controls.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_controls.anchor_left = _split
	_controls.anchor_right = 1.0
	_controls.offset_left = 8.0
	_controls.offset_top = PREVIEW_TOP
	_controls.offset_right = -16.0
	_controls.offset_bottom = PREVIEW_TOP + CONTROLS_H
	_controls.add_theme_constant_override("separation", 2)
	add_child(_controls)
	var controls := _controls

	controls.add_child(_row_label("Поза"))
	var pose := HBoxContainer.new()
	pose.add_theme_constant_override("separation", 4)
	controls.add_child(pose)
	_add_action(pose, "Стоя", func(): _set_pose("stand"))
	_add_action(pose, "Сидя", func(): _set_pose("sit"))
	_add_action(pose, "Укрытие", func(): _set_pose("cover"))

	controls.add_child(_row_label("Движение"))
	var move := HBoxContainer.new()
	move.add_theme_constant_override("separation", 4)
	controls.add_child(move)
	_add_action(move, "Стоять", func(): _set_moving(false))
	_add_action(move, "Идти", func(): _set_moving(true, false))
	_add_action(move, "Бег", func(): _set_moving(true, true))

	controls.add_child(_row_label("Действие"))
	var act := HBoxContainer.new()
	act.add_theme_constant_override("separation", 4)
	controls.add_child(act)
	_fire_buttons["shoot"] = _add_action(act, "Выстрел", _play_fire.bind("shoot"))
	_fire_buttons["burst"] = _add_action(act, "Очередь", _play_fire.bind("burst"))
	_fire_buttons["duplet"] = _add_action(act, "Дуплет", _play_fire.bind("duplet"))
	_add_action(act, "Бросок", _play_throw)
	_add_action(act, "Перезарядка", _play_reload)
	_add_action(act, "В руках: осн.", _toggle_hand)

	controls.add_child(_row_label("Смерть"))
	_death_row = HBoxContainer.new()
	_death_row.name = "DeathRow"
	_death_row.add_theme_constant_override("separation", 4)
	controls.add_child(_death_row)
	_rebuild_death_buttons(3)

	inventory_ui = ZZInventoryUI.new()
	inventory_ui.name = "SandboxInventory"
	inventory_ui.sandbox_local = true
	add_child(inventory_ui)
	inventory_ui.equip_requested.connect(func(_id: String, _slot: String): _sync_held_weapon())
	inventory_ui.unequip_requested.connect(func(_slot: String): _sync_held_weapon())
	inventory_ui.closed.connect(func():
		if _inv_btn != null:
			_inv_btn.visible = true
	)


func _btn(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 28)
	return b


func _action_style(bg: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.content_margin_left = 6.0
	s.content_margin_right = 6.0
	s.content_margin_top = 1.0
	s.content_margin_bottom = 1.0
	s.set_corner_radius_all(2)
	return s


func _action_btn(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 20)
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", Color(0.90, 0.88, 0.82))
	b.add_theme_color_override("font_hover_color", Color(0.98, 0.96, 0.90))
	b.add_theme_color_override("font_pressed_color", Color(0.98, 0.96, 0.90))
	var normal := _action_style(Color(0.16, 0.15, 0.13, 1.0))
	var hover := _action_style(Color(0.24, 0.22, 0.18, 1.0))
	var pressed := _action_style(Color(0.12, 0.11, 0.10, 1.0))
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("disabled", normal)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b


func _row_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", Color(0.72, 0.70, 0.64))
	return l


func _add_action(row: HBoxContainer, text: String, cb: Callable) -> Button:
	var b := _action_btn(text)
	b.pressed.connect(cb)
	row.add_child(b)
	if text.begins_with("В руках"):
		b.name = "HandBtn"
	return b


func _on_sandbox_resized() -> void:
	_fit_preview_rt()
	call_deferred("_align_inventory")


func _align_inventory() -> void:
	if inventory_ui == null or _preview_host == null:
		return
	if _preview_host.size.y < 8.0:
		return
	inventory_ui.align_sandbox_top(_preview_host.position.y)
	fit_sandbox_column()


func fit_sandbox_column() -> void:
	if inventory_ui == null or _preview_host == null:
		return
	var canvas_w := size.x
	if canvas_w < 8.0:
		return
	var inv_w := inventory_ui.sandbox_shell_width()
	var need := inv_w + 8.0 + 16.0
	var base_split := clampf(1.0 - need / canvas_w, 0.28, PREVIEW_SPLIT)
	var base_preview_w := canvas_w * base_split - 24.0
	var split := (base_preview_w * PREVIEW_WIDTH_FACTOR + 24.0) / canvas_w
	_split = split
	_preview_host.anchor_right = _split
	if _controls != null:
		_controls.anchor_left = _split
	inventory_ui.sandbox_split = _split
	var available := canvas_w * (1.0 - _split) - 8.0 - 16.0
	inventory_ui.sandbox_fit = minf(1.0, maxf(available, 1.0) / inv_w) if inv_w > 0.0 else 1.0
	inventory_ui.align_sandbox_top(_preview_host.position.y)
	place_sandbox_controls()


func place_sandbox_controls() -> void:
	if _controls == null or inventory_ui == null:
		return
	var inv_bottom := inventory_ui.sandbox_shell_bottom()
	if inv_bottom <= 0.0:
		return
	var top := inv_bottom + PREVIEW_CONTROLS_GAP
	_controls.offset_top = top
	_controls.offset_bottom = top + CONTROLS_H


func _fit_preview_rt() -> void:
	if _preview_vp == null or _preview_host == null:
		return
	var host := _preview_host.size
	if host.x < 8.0 or host.y < 8.0:
		return
	## Match the pane so the station floor fills it, without side bars.
	var px := Vector2i(maxi(8, int(round(host.x * 2.0))), maxi(8, int(round(host.y * 2.0))))
	if _preview_vp.size != px:
		_preview_vp.size = px
	if _preview_rect != null:
		_preview_rect.texture = _preview_vp.get_texture()


func _bind_preview_texture() -> void:
	if _preview_rect == null or _preview_vp == null:
		return
	_fit_preview_rt()
	if _preview_rect.texture == null:
		_preview_vp.size = PREVIEW_RT
		_preview_rect.texture = _preview_vp.get_texture()


func _ensure_preview() -> void:
	if _unit != null and is_instance_valid(_unit):
		return
	for c in _preview_vp.get_children():
		c.queue_free()
	_preview_vp.positional_shadow_atlas_size = 2048
	_preview_vp.msaa_3d = Viewport.MSAA_2X
	var world := Node3D.new()
	_preview_vp.add_child(world)
	_add_battle_light(world)
	world.add_child(_make_ground())
	_preview_pivot = Node3D.new()
	_preview_pivot.name = "PreviewPivot"
	world.add_child(_preview_pivot)
	_unit = ZZUnitView.new()
	_preview_pivot.add_child(_unit)
	## Feet on the station ground. Framing looks a little lower so the figure sits higher.
	_unit.position = Vector3.ZERO
	_unit.setup("sandbox", "Просмотр", Color(0.55, 0.5, 0.42))
	if _unit.get_node_or_null("UnitUI") != null:
		_unit.get_node("UnitUI").visible = false
	_preview_cam = Camera3D.new()
	_preview_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	_preview_cam.fov = 33.0
	_preview_cam.current = true
	world.add_child(_preview_cam)
	_reset_preview_view()
	_rebuild_death_buttons(_unit.preview_death_count())
	call_deferred("_bind_preview_texture")


func _make_ground() -> MeshInstance3D:
	var ground := MeshInstance3D.new()
	ground.name = "SandboxGround"
	var plane := PlaneMesh.new()
	## Past the preview horizon, so the station floor fills the pane.
	plane.size = Vector2(64.0, 64.0)
	ground.mesh = plane
	ground.position = Vector3(0.0, 0.0, 0.0)
	var mat := StandardMaterial3D.new()
	var tex: Texture2D = load("res://assets/maps/backgrounds/gas_station.jpg")
	mat.albedo_texture = tex
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	## One map spans 16 m. Offset puts the road and oil stain under the boots, not a tile seam.
	mat.uv1_scale = Vector3(4.0, 4.0, 1.0)
	mat.uv1_offset = Vector3(0.5, 0.5, 0.0)
	mat.roughness = 0.94
	mat.metallic = 0.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ground.material_override = mat
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ground


func _add_battle_light(world: Node3D) -> void:
	## Same key, fill, rim and ambient as the battle view.
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.11, 0.10, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.63, 0.74)
	env.ambient_light_energy = 0.26
	env.fog_enabled = false
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.02
	env_node.environment = env
	world.add_child(env_node)
	var sun := DirectionalLight3D.new()
	sun.name = "BattleSun"
	sun.transform = Transform3D(
		Basis(
			Vector3(0.866025, 0.0, -0.5),
			Vector3(-0.353553, 0.707107, -0.612372),
			Vector3(0.353553, 0.707107, 0.612372)
		),
		Vector3.ZERO
	)
	sun.light_color = Color(1.0, 0.95, 0.88)
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	sun.shadow_opacity = 1.0
	sun.shadow_blur = 1.0
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.5
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = true
	world.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-25, -130, 0)
	fill.light_color = Color(0.62, 0.74, 0.90)
	fill.light_energy = 0.22
	fill.shadow_enabled = false
	world.add_child(fill)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-10, 160, 0)
	rim.light_color = Color(0.88, 0.93, 1.0)
	rim.light_energy = 0.12
	rim.shadow_enabled = false
	world.add_child(rim)


func _reset_preview_view() -> void:
	_preview_yaw = 0.0
	_preview_pitch = PREVIEW_PITCH_DEFAULT
	_preview_dist = PREVIEW_DIST_DEFAULT
	_dragging = false
	if _preview_pivot != null:
		_preview_pivot.rotation = Vector3.ZERO
	_apply_preview_camera()


func _preview_min_pitch() -> float:
	if _preview_dist <= 0.01:
		return PREVIEW_PITCH_MIN
	var floor_pitch := asin(clampf((PREVIEW_CAM_MIN_Y - PREVIEW_FOCUS.y) / _preview_dist, -1.0, 1.0))
	return maxf(PREVIEW_PITCH_MIN, floor_pitch)


func _apply_preview_camera() -> void:
	if _preview_cam == null or not is_instance_valid(_preview_cam):
		return
	_preview_pitch = clampf(_preview_pitch, _preview_min_pitch(), PREVIEW_PITCH_MAX)
	var cp := cos(_preview_pitch)
	var offset := Vector3(
		sin(_preview_yaw) * cp,
		sin(_preview_pitch),
		cos(_preview_yaw) * cp
	) * _preview_dist
	_preview_cam.position = PREVIEW_FOCUS + offset
	_preview_cam.look_at(PREVIEW_FOCUS, Vector3.UP)


func _on_preview_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			_preview_host.accept_event()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_preview_dist = clampf(_preview_dist * PREVIEW_ZOOM_STEP, PREVIEW_DIST_MIN, PREVIEW_DIST_MAX)
			_apply_preview_camera()
			_preview_host.accept_event()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_preview_dist = clampf(_preview_dist / PREVIEW_ZOOM_STEP, PREVIEW_DIST_MIN, PREVIEW_DIST_MAX)
			_apply_preview_camera()
			_preview_host.accept_event()
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_preview_yaw -= mm.relative.x * PREVIEW_YAW_SENS
		## Drag up lifts the camera so the hands can be seen from above.
		_preview_pitch = clampf(
			_preview_pitch - mm.relative.y * PREVIEW_PITCH_SENS,
			_preview_min_pitch(),
			PREVIEW_PITCH_MAX
		)
		_apply_preview_camera()
		_preview_host.accept_event()


func _open_inventory() -> void:
	if inventory_ui == null:
		return
	inventory_ui.sandbox_local = true
	if not _inventory_seeded:
		inventory_ui.apply_state(_sandbox_state())
		_inventory_seeded = true
	inventory_ui.open_for("Просмотр", false)
	if _inv_btn != null:
		_inv_btn.visible = false
	call_deferred("_align_inventory")


func _sandbox_state() -> Dictionary:
	var stacks: Array = []
	for entry in ZZLos.catalog_items():
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var id := str(entry.get("id", ""))
		if id == "":
			continue
		var qty := 10 if str(entry.get("type", "")) == "ammo" else 1
		stacks.append({"item_id": id, "qty": qty})
	var stats := {
		"strength": 99, "agility": 99, "endurance": 99,
		"intuition": 99, "accuracy": 99, "intelligence": 99,
	}
	return {
		"inventory": stacks,
		"equipped": {"primary": "", "secondary": "", "armor": ""},
		"quick": ["", "", "", ""],
		"inventory_weight": 0.0,
		"carry_weight": 999.0,
		"overweight": false,
		"level": 99,
		"stats": stats,
	}


func _equipped_id(slot: String) -> String:
	if inventory_ui == null:
		return ""
	return inventory_ui._get_slot_item(slot)


func _sync_held_weapon() -> void:
	if _unit == null or not is_instance_valid(_unit):
		return
	var primary := _equipped_id("primary")
	var secondary := _equipped_id("secondary")
	var shown := primary if _hand_slot == "primary" else secondary
	if shown == "":
		shown = secondary if _hand_slot == "primary" else primary
	if _unit.held_weapon != shown:
		_preview_fire_serial += 1
	_unit.set_held_weapon(shown)
	_refresh_fire_buttons()
	var hand_btn := find_child("HandBtn", true, false) as Button
	if hand_btn != null:
		hand_btn.text = "В руках: осн." if _hand_slot == "primary" else "В руках: доп."


func _toggle_hand() -> void:
	_hand_slot = "secondary" if _hand_slot == "primary" else "primary"
	_sync_held_weapon()


func _alive_unit() -> bool:
	return _unit != null and is_instance_valid(_unit)


func _play_idle_pose() -> void:
	if not _alive_unit():
		return
	_preview_fire_serial += 1
	_unit.preview_reset()
	_unit.set_posture("stand")


func _set_pose(posture: String) -> void:
	if not _alive_unit():
		return
	if _unit.is_dead or _unit.is_dying:
		_unit.preview_reset()
	_unit.set_posture(posture)


func _set_moving(moving: bool, running: bool = false) -> void:
	if not _alive_unit():
		return
	if _unit.is_dead or _unit.is_dying:
		_unit.preview_reset()
	if moving and running:
		_unit.set_posture("run")
	elif moving and _unit.posture == "run":
		_unit.set_posture("stand")
	_unit.preview_set_moving(moving)


func _weapon_params() -> Dictionary:
	if not _alive_unit():
		return {}
	var params: Variant = ZZLos.item_def(_unit.held_weapon).get("params", {})
	return params if typeof(params) == TYPE_DICTIONARY else {}


func _can_preview_fire(action: String) -> bool:
	if not _alive_unit():
		return false
	if _unit.held_weapon == "" or _unit.held_weapon == "knife":
		return action == "shoot"
	var params := _weapon_params()
	match action:
		"shoot":
			return int(params.get("shoot_ap", 0)) > 0
		"burst":
			return int(params.get("burst_ap", 0)) > 0
		"duplet":
			return int(params.get("duplet_ap", 0)) > 0
	return false


func _refresh_fire_buttons() -> void:
	for action: String in _fire_buttons:
		var b: Button = _fire_buttons[action]
		b.visible = _can_preview_fire(action)
	if _alive_unit() and _fire_buttons.has("shoot"):
		var melee := _unit.held_weapon == "" or _unit.held_weapon == "knife"
		(_fire_buttons["shoot"] as Button).text = "Удар" if melee else "Выстрел"


func _play_fire(action: String = "shoot") -> void:
	if not _can_preview_fire(action):
		return
	if _unit.is_dead or _unit.is_dying:
		_unit.preview_reset()
	_preview_fire_serial += 1
	var preview_serial := _preview_fire_serial
	_unit.is_moving = false
	_unit.play_fire()
	var unit := _unit
	if unit.held_weapon == "" or unit.held_weapon == "knife":
		return
	var serial := unit._fire_serial
	var weapon := unit.held_weapon
	var rounds := 1
	var gap := 0.0
	if action == "burst":
		rounds = int(_weapon_params().get("burst_size", 0))
		if rounds <= 0:
			rounds = 3
		gap = 0.075
	elif action == "duplet":
		rounds = 2
		gap = 0.04
	await ZZUnitView.wait_fire_aim(unit)
	for i in range(rounds):
		if i > 0:
			await get_tree().create_timer(gap).timeout
		if not is_inside_tree() or not is_visible_in_tree():
			return
		if not is_instance_valid(unit) or not unit.is_inside_tree():
			return
		if _preview_fire_serial != preview_serial:
			return
		if unit._fire_serial != serial or unit.held_weapon != weapon or unit.is_dead or unit.is_dying:
			return
		Sfx.play_shoot(weapon, action)
		unit.play_muzzle_flash(action)


func _play_throw() -> void:
	if not _alive_unit():
		return
	if _unit.is_dead or _unit.is_dying:
		_unit.preview_reset()
	_preview_fire_serial += 1
	_unit.play_throw()


func _play_reload() -> void:
	if not _alive_unit():
		return
	_preview_fire_serial += 1
	if _unit.is_dead or _unit.is_dying:
		_unit.preview_reset()
	_unit.is_moving = false
	_unit.play_reload()


func _rebuild_death_buttons(count: int) -> void:
	if _death_row == null:
		return
	for child in _death_row.get_children():
		_death_row.remove_child(child)
		child.queue_free()
	var n := maxi(count, 0)
	for i in n:
		var index := i
		_add_action(_death_row, "Смерть %d" % (index + 1), func(): _play_death(index))


func _play_death(index: int) -> void:
	if not _alive_unit():
		return
	_preview_fire_serial += 1
	_unit.is_moving = false
	_unit.preview_play_death(index)
