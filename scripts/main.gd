extends Node

## Zoom bounds (both pinned to ORTHO_SIZE_FIXED while wheel zoom is off).
var _ortho_size_min := 17.0
var _ortho_size_max := 17.0
const ZOOM_STEP := 0.08
const PAN_KEY_SPEED := 18.0 # world units / sec
## Classic 2:1 isometric: arctan(0.5) ≈ 26.565° (alt. geometric iso −30°).
const CAM_PITCH_DEG := -26.565
## Yaw 0: map axes align with screen (rectangle). Non-zero yaw turns the field into a diamond.
const CAM_YAW_DEG := 0.0
const CAM_HEIGHT := 28.0
## Fixed ortho height ≈ old 42×36 “full map” zoom — unit size stays put; grid 72×62
## tuned for ~1:1 ground with 4K bg on 1440p. No fit-to-entire-map. Wheel zoom off.
const ORTHO_SIZE_FIXED := 17.0
const ORTHO_WHEEL_ZOOM := false
const RMB_DRAG_PX := 6.0
## Ground-edge slack, same default as the 2D battle camera.
var edge_padding := 0.0
## Screen px the view may rise past the north ground edge so crowns stay visible.
@export var padding_top: float = 110.0

## Battle-only ortho camera. Lobby/login must NEVER make this current.
@onready var battle_camera: Camera3D = $Camera3D
@onready var world: Node3D = $World
@onready var grid: ZZGridView = $World/Grid
@onready var units: Node3D = $World/Units
@onready var ui: ZZAppUI = $UI
@onready var ws: ZZWSClient = $WSClient
@onready var battle: ZZBattleController = $BattleController

var _panning := false
var _pan_last_screen := Vector2.ZERO
var _focus := Vector3.ZERO
var _rmb_armed := false
var _rmb_dragged := false
var _rmb_press_screen := Vector2.ZERO
## C toggles a close camera on the local unit so weapon hold fills about half the screen.
var _inspect_unit := false
var _inspect_saved_focus := Vector3.ZERO
const INSPECT_SCREEN_FRAC := 0.5
## Battle-only 3D environment (charcoal void). Detached outside battle.
var _battle_world_env: WorldEnvironment
var _battle_environment: Environment


func _ready() -> void:
	_apply_window_fill()
	_ensure_environment()
	battle.setup(ws, grid, units)
	_setup_battle_camera()
	_fit_camera_to_map()
	_set_battle_view_active(false)
	get_viewport().size_changed.connect(_on_viewport_size_changed)

	battle.ap_changed.connect(ui.set_ap)
	battle.hp_changed.connect(ui.set_hp)
	battle.turn_changed.connect(ui.set_turn)
	battle.timer_changed.connect(ui.set_timer_seconds)
	battle.battle_started.connect(_on_battle_started)
	battle.battle_ended.connect(_on_battle_ended)
	battle.rules_changed.connect(ui.refresh_lobby_stats_from_rules)
	battle.room_players_changed.connect(ui.set_room_players)
	battle.chat_received.connect(func(nick: String, text: String, channel: String):
		ui.append_chat(nick, text, channel)
	)
	battle.input_lock_changed.connect(func(locked: bool):
		var can_plan := battle.can_simulate()
		ui.set_end_enabled(can_plan)
		ui.set_undo_enabled(can_plan and not battle.action_queue.is_empty())
		_refresh_consumable_btns()
	)
	battle.history_changed.connect(func(_lines: Array):
		ui.set_undo_enabled(battle.can_simulate() and not battle.action_queue.is_empty())
		_refresh_consumable_btns()
	)
	battle.ap_changed.connect(func(_v):
		ui.set_posture(battle.local_posture)
		_refresh_consumable_btns()
	)
	battle.hp_changed.connect(func(_v):
		_refresh_consumable_btns()
	)
	battle.medkits_changed.connect(func(count: int):
		ui.set_medkit_count(count, battle.medkit_heal_min, battle.medkit_heal_max, battle.medkit_cost)
		_refresh_quick_bar()
		_refresh_consumable_btns()
	)
	battle.quick_changed.connect(func():
		_refresh_quick_bar()
		_refresh_consumable_btns()
	)
	battle.ammo_changed.connect(func(in_mag: int, reserve: int):
		ui.set_ammo(in_mag, reserve)
		ui.set_reload_cost(battle.reload_cost)
		_refresh_consumable_btns()
	)
	battle.weapons_changed.connect(func(weapons: Array, active_idx: int):
		ui.set_weapons(weapons, active_idx, battle.switch_weapon_cost)
		ui.set_reload_cost(battle.reload_cost)
		ui.set_shoot_cost(battle.shoot_cost)
		_refresh_consumable_btns()
		_refresh_fire_mode_hint()
	)
	battle.fire_mode_changed.connect(func(_mode: String):
		_refresh_fire_mode_hint()
	)

	ui.continue_pressed.connect(_on_continue)
	ui.sandbox_pressed.connect(func():
		_set_battle_view_active(false)
	)
	ui.editor_pressed.connect(func():
		_set_battle_view_active(false)
		get_tree().change_scene_to_file("res://scenes/map_editor.tscn")
	)
	ui.sandbox_closed.connect(func():
		_set_battle_view_active(false)
	)
	ui.find_match_pressed.connect(_on_find_match)
	ui.find_bot_pressed.connect(_on_find_bot)
	ui.cancel_match_pressed.connect(_on_cancel_match)
	battle.queue_left.connect(func(): ui.set_searching(false))
	battle.enemy_dossier_changed.connect(_on_enemy_dossier_changed)
	ui.end_turn_pressed.connect(battle.request_end_turn)
	ui.undo_pressed.connect(battle.request_undo)
	ui.posture_pressed.connect(battle.request_posture)
	ui.medkit_pressed.connect(battle.request_medkit)
	ui.reload_pressed.connect(battle.request_reload)
	ui.weapon_slot_pressed.connect(battle.request_weapon_slot)
	ui.quick_slot_pressed.connect(_on_quick_slot_pressed)
	ui.chat_submitted.connect(func(text: String, channel: String):
		battle.send_chat(text, channel)
	)
	ui.return_to_lobby_pressed.connect(_on_return_to_lobby)
	ui.inventory_open_pressed.connect(func():
		battle.request_inventory_get()
	)
	ui.battle_inventory_pressed.connect(battle.request_inventory_open)
	ui.inventory_equip_requested.connect(battle.request_inventory_equip)
	ui.inventory_unequip_requested.connect(battle.request_inventory_unequip)
	ui.inventory_withdraw_requested.connect(battle.request_inventory_withdraw)
	ui.inventory_deposit_requested.connect(battle.request_inventory_deposit)
	ui.set_level_requested.connect(battle.request_set_level)
	ui.spend_stat_requested.connect(battle.request_spend_stat)
	battle.inventory_state_received.connect(ui.apply_inventory_state)
	battle.battle_inventory_opened.connect(ui.open_battle_inventory)


func _apply_window_fill() -> void:
	## Lobby/login must fill the native window. Never use keep/expand (pillarbox).
	var w := get_window()
	if w == null:
		return
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	w.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	w.content_scale_size = Vector2i(1280, 720)


func _ensure_environment() -> void:
	## Battle Environment — re-apply each boot so shadow tweaks stick (lobby stays untouched).
	if _battle_environment == null:
		_battle_environment = Environment.new()
	var env := _battle_environment
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.11, 0.10, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	## Cool-neutral air in shade. Tune energy ~0.22–0.30 (higher = flatter umbra).
	env.ambient_light_color = Color(0.55, 0.63, 0.74)
	env.ambient_light_energy = 0.26
	env.fog_enabled = false
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.02
	if has_node("WorldEnvironment"):
		_battle_world_env = $WorldEnvironment
	else:
		_battle_world_env = WorldEnvironment.new()
		_battle_world_env.name = "WorldEnvironment"
		add_child(_battle_world_env)
	# Inactive outside battle — no shared clear color with lobby/login.
	_battle_world_env.environment = null
	if has_node("DirectionalLight3D"):
		var sun: DirectionalLight3D = $DirectionalLight3D
		## Warm key, closer to neutral. Tune energy ~0.95–1.10.
		sun.light_color = Color(1.0, 0.95, 0.88)
		sun.light_energy = 1.05
		sun.shadow_enabled = true
		sun.shadow_opacity = 1.0
		sun.shadow_blur = 1.0
		sun.shadow_bias = 0.03
		sun.shadow_normal_bias = 1.5
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_blend_splits = true
	_ensure_battle_fill_light()


func _ensure_battle_fill_light() -> void:
	## Soft opposite bounce for shade readability (no shadows).
	var fill := get_node_or_null("FillLight3D") as DirectionalLight3D
	if fill == null:
		fill = DirectionalLight3D.new()
		fill.name = "FillLight3D"
		add_child(fill)
	fill.rotation_degrees = Vector3(-25, -130, 0)
	## Cool sky from the opposite side. Tune energy ~0.22–0.32.
	fill.light_color = Color(0.62, 0.74, 0.90)
	fill.light_energy = 0.22
	fill.shadow_enabled = false
	var rim := get_node_or_null("RimLight3D") as DirectionalLight3D
	if rim == null:
		rim = DirectionalLight3D.new()
		rim.name = "RimLight3D"
		add_child(rim)
	rim.rotation_degrees = Vector3(-10, 160, 0)
	## Light cool rim on helmet and shoulders. Tune energy ~0.12–0.18.
	rim.light_color = Color(0.88, 0.93, 1.0)
	rim.light_energy = 0.12
	rim.shadow_enabled = false


func _set_battle_view_active(active: bool) -> void:
	## Single switch: battle camera + void env + world. Off = pure 2D lobby/login.
	world.visible = active
	if _battle_world_env != null:
		_battle_world_env.environment = _battle_environment if active else null
	if active:
		battle_camera.make_current()
	else:
		battle_camera.current = false


func _setup_battle_camera() -> void:
	battle_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_refresh_ortho_zoom_limits()
	battle_camera.size = ORTHO_SIZE_FIXED
	battle_camera.near = 0.05
	battle_camera.far = 200.0
	battle_camera.rotation_degrees = Vector3(CAM_PITCH_DEG, CAM_YAW_DEG, 0.0)
	battle_camera.current = false


func _on_continue(nick: String) -> void:
	battle.set_local_nick(nick)
	ui.set_room_players([nick], [])
	var ok: bool = await battle.connect_and_join_lobby(nick)
	if not ok:
		ui.show_login(false)
		var err := battle.last_connect_error
		ui.set_login_error(err if err != "" else "Сервер недоступен")
		return
	ui.show_lobby()
	ui.set_find_enabled(true)


func _on_find_match() -> void:
	ui.set_searching(true)
	var ok: bool = await battle.connect_and_find(ui.player_nick)
	if not ok:
		ui.set_searching(false)
		ui.show_login(false)
		var err := battle.last_connect_error
		ui.set_login_error(err if err != "" else "Сервер недоступен")


func _on_find_bot() -> void:
	ui.set_find_enabled(false)
	var ok: bool = await battle.connect_and_find_bot(ui.player_nick)
	if not ok:
		ui.set_find_enabled(true)
		ui.show_login(false)
		var err := battle.last_connect_error
		ui.set_login_error(err if err != "" else "Сервер недоступен")


func _on_cancel_match() -> void:
	battle.cancel_find_match()
	## Optimistic UI; server confirms with queue_left.
	ui.set_searching(false)


func _on_battle_started() -> void:
	_inspect_unit = false
	_set_battle_view_active(true)
	_fit_camera_to_map()
	ui.show_battle()
	ui.set_turn(battle.current_turn)
	ui.set_vital_caps(battle.max_hp, battle.max_ap)
	ui.set_shoot_cost(battle.shoot_cost)
	ui.set_mag_size(battle.local_mag_size)
	ui.set_ap(battle.local_ap)
	ui.set_hp(battle.local_hp)
	ui.set_posture(battle.local_posture)
	ui.set_ammo(battle.local_ammo_in_mag, battle.local_ammo_reserve)
	ui.set_reload_cost(battle.reload_cost)
	ui.set_medkit_count(
		battle.local_medkits, battle.medkit_heal_min, battle.medkit_heal_max, battle.medkit_cost
	)
	_refresh_quick_bar()
	ui.set_undo_enabled(false)
	_refresh_consumable_btns()


func _on_viewport_size_changed() -> void:
	if not world.visible or not battle.in_battle:
		return
	if _inspect_unit:
		_apply_unit_inspect_camera()
		return
	_refresh_ortho_zoom_limits()
	battle_camera.size = ORTHO_SIZE_FIXED
	_clamp_focus()
	_apply_camera_from_focus()


func _fit_camera_to_map() -> void:
	## Fixed unit scale (ORTHO_SIZE_FIXED); pan over the map — no fit-to-entire-grid.
	_refresh_ortho_zoom_limits()
	battle_camera.size = ORTHO_SIZE_FIXED
	var center := grid.map_center()
	var player := grid.grid_to_world(battle.local_pos.x, battle.local_pos.y)
	_focus = player.lerp(center, 0.28)
	_focus.y = 0.0
	_clamp_focus()
	_apply_camera_from_focus()


func _refresh_ortho_zoom_limits() -> void:
	## Size is fixed — not derived from map extents (larger grids just pan more).
	_ortho_size_min = ORTHO_SIZE_FIXED
	_ortho_size_max = ORTHO_SIZE_FIXED


func _ui_to_viewport(ui_pos: Vector2) -> Vector2:
	## Canvas Control → то же пространство, что Camera3D.project_ray / unproject.
	## canvas_transform учитывает stretch canvas_items (окно и fullscreen).
	var xf := get_viewport().get_canvas_transform()
	return xf.affine_inverse() * ui_pos


func _world_to_ui(world: Vector3) -> Vector2:
	## 3D world → canvas coords for Control overlays (dossier).
	if battle_camera == null:
		return Vector2.ZERO
	var vp_pos := battle_camera.unproject_position(world)
	return get_viewport().get_canvas_transform() * vp_pos


func _on_enemy_dossier_changed(payload: Dictionary) -> void:
	if payload.is_empty() or not payload.has("player"):
		ui.hide_enemy_dossier()
		return
	var pd: Variant = payload.get("player", {})
	if typeof(pd) != TYPE_DICTIONARY or (pd as Dictionary).is_empty():
		ui.hide_enemy_dossier()
		return
	var world_v: Variant = payload.get("world_pos", Vector3.ZERO)
	var world_pos: Vector3 = world_v if typeof(world_v) == TYPE_VECTOR3 else Vector3.ZERO
	var canvas_anchor := _world_to_ui(world_pos)
	var shooter_v: Variant = payload.get("shooter_world_pos", world_pos)
	var shooter_world: Vector3 = shooter_v if typeof(shooter_v) == TYPE_VECTOR3 else world_pos
	var canvas_shooter := _world_to_ui(shooter_world)
	ui.show_enemy_dossier(pd as Dictionary, canvas_anchor, canvas_shooter)


func _apply_camera_from_focus() -> void:
	# Fixed Fallout-like angle: place camera along -forward from focus.
	var basis := Basis.from_euler(Vector3(deg_to_rad(CAM_PITCH_DEG), deg_to_rad(CAM_YAW_DEG), 0.0))
	var forward := -basis.z.normalized()
	battle_camera.global_position = _focus - forward * CAM_HEIGHT
	battle_camera.rotation_degrees = Vector3(CAM_PITCH_DEG, CAM_YAW_DEG, 0.0)


func _process(delta: float) -> void:
	if not world.visible or not battle.in_battle:
		return
	if _inspect_unit:
		_apply_unit_inspect_camera()
		return
	var dir := Vector2.ZERO
	if Input.is_action_pressed("ui_left") or Input.is_key_pressed(KEY_A):
		dir.x -= 1.0
	if Input.is_action_pressed("ui_right") or Input.is_key_pressed(KEY_D):
		dir.x += 1.0
	if Input.is_action_pressed("ui_up") or Input.is_key_pressed(KEY_W):
		dir.y -= 1.0
	if Input.is_action_pressed("ui_down") or Input.is_key_pressed(KEY_S):
		dir.y += 1.0
	if dir != Vector2.ZERO:
		_pan_focus(dir.normalized() * PAN_KEY_SPEED * delta * (battle_camera.size / maxf(_ortho_size_min, 0.01)))
		_clamp_focus()
		_apply_camera_from_focus()


func _unhandled_input(event: InputEvent) -> void:
	if not world.visible or not battle.in_battle:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_C:
		if ui.chat_edit != null and ui.chat_edit.has_focus():
			return
		_toggle_unit_inspect()
		get_viewport().set_input_as_handled()
		return
	if _inspect_unit:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			if mb.pressed:
				_panning = true
				_pan_last_screen = mb.position
				get_viewport().set_input_as_handled()
			else:
				_panning = false
				_clamp_focus()
				_apply_camera_from_focus()
				get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_rmb_armed = true
				_rmb_dragged = false
				_rmb_press_screen = mb.position
				_pan_last_screen = mb.position
			else:
				if _rmb_armed and not _rmb_dragged and battle.quick_aim_id != "":
					battle.cancel_quick_aim()
				_rmb_armed = false
				_panning = false
				_clamp_focus()
				_apply_camera_from_focus()
			get_viewport().set_input_as_handled()
			return
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			if ORTHO_WHEEL_ZOOM:
				_zoom(1.0 / (1.0 + ZOOM_STEP))
			get_viewport().set_input_as_handled()
			return
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if ORTHO_WHEEL_ZOOM:
				_zoom(1.0 + ZOOM_STEP)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _rmb_armed and not _rmb_dragged:
			if mm.position.distance_to(_rmb_press_screen) >= RMB_DRAG_PX:
				_rmb_dragged = true
				_panning = true
				_pan_last_screen = mm.position
		if not _panning:
			return
		var delta_screen := mm.position - _pan_last_screen
		_pan_last_screen = mm.position
		# Drag map with cursor: screen right → world along camera right, screen up → along camera "up" on XZ.
		var right := battle_camera.global_transform.basis.x
		var up := battle_camera.global_transform.basis.y
		right.y = 0.0
		up.y = 0.0
		if right.length_squared() > 0.0001:
			right = right.normalized()
		if up.length_squared() > 0.0001:
			up = up.normalized()
		var scale := battle_camera.size / maxf(get_viewport().get_visible_rect().size.y, 1.0)
		_focus -= right * delta_screen.x * scale
		_focus += up * delta_screen.y * scale
		_clamp_focus()
		_apply_camera_from_focus()
		get_viewport().set_input_as_handled()


func _pan_focus(delta_xz: Vector2) -> void:
	var right := battle_camera.global_transform.basis.x
	var forward := -battle_camera.global_transform.basis.z
	right.y = 0.0
	forward.y = 0.0
	if right.length_squared() > 0.0001:
		right = right.normalized()
	if forward.length_squared() > 0.0001:
		forward = forward.normalized()
	# WASD: A/D along right, W/S along forward on ground.
	_focus += right * delta_xz.x + forward * (-delta_xz.y)


func _zoom(factor: float) -> void:
	battle_camera.size = clampf(battle_camera.size * factor, _ortho_size_min, _ortho_size_max)
	_clamp_focus()
	_apply_camera_from_focus()


func _toggle_unit_inspect() -> void:
	if _inspect_unit:
		_inspect_unit = false
		_focus = _inspect_saved_focus
		battle_camera.size = ORTHO_SIZE_FIXED
		_clamp_focus()
		_apply_camera_from_focus()
		return
	_inspect_saved_focus = _focus
	_inspect_unit = true
	_apply_unit_inspect_camera()


func _local_inspect_unit() -> ZZUnitView:
	if battle == null or battle.your_id == "":
		return null
	var uv: ZZUnitView = battle.unit_nodes.get(battle.your_id)
	if uv == null or not is_instance_valid(uv):
		return null
	return uv


func _apply_unit_inspect_camera() -> void:
	var uv := _local_inspect_unit()
	if uv == null or battle_camera == null:
		return
	var feet := uv.global_position
	var head := feet + Vector3(0.0, ZZUnitView.CAPSULE_HEIGHT, 0.0)
	var mid := feet.lerp(head, 0.5)
	_focus = mid
	## Start from a size near half-screen, then correct from the projected body height.
	battle_camera.size = ZZUnitView.CAPSULE_HEIGHT / INSPECT_SCREEN_FRAC
	_apply_camera_from_focus()
	var vp := get_viewport().get_visible_rect().size
	if vp.y < 1.0:
		return
	var feet_s := battle_camera.unproject_position(feet)
	var head_s := battle_camera.unproject_position(head)
	var body_px := absf(feet_s.y - head_s.y)
	var want_px := vp.y * INSPECT_SCREEN_FRAC
	if body_px > 1.0 and want_px > 1.0:
		battle_camera.size *= body_px / want_px
		_apply_camera_from_focus()
	var mid_s := battle_camera.unproject_position(mid)
	var center := get_viewport().get_visible_rect().get_center()
	var delta := mid_s - center
	var right := battle_camera.global_transform.basis.x
	var up := battle_camera.global_transform.basis.y
	var scale := battle_camera.size / vp.y
	_focus += right * delta.x * scale
	_focus -= up * delta.y * scale
	_apply_camera_from_focus()


func _ground_at_screen(screen_pos: Vector2) -> Vector3:
	var from := battle_camera.project_ray_origin(screen_pos)
	var dir := battle_camera.project_ray_normal(screen_pos)
	if absf(dir.y) < 0.0001:
		return Vector3(from.x, 0.0, from.z)
	var t := (0.0 - from.y) / dir.y
	return from + dir * t


func _map_dirt_half_ext() -> Vector3:
	## Half-size of DirtBed (plane = map extents * 2).
	var e := grid.map_extents()
	return Vector3(e.x, 0.0, e.z)


func _map_dirt_south_z() -> float:
	return grid.map_center().z + _map_dirt_half_ext().z


func _map_dirt_north_z() -> float:
	return grid.map_center().z - _map_dirt_half_ext().z


func _map_dirt_west_x() -> float:
	return grid.map_center().x - _map_dirt_half_ext().x


func _map_dirt_east_x() -> float:
	return grid.map_center().x + _map_dirt_half_ext().x


func _clamp_focus() -> void:
	## Keep the view on DirtBed. Top may rise by padding_top screen px so crowns stay visible.
	## If the ground is narrower than the view on an axis, center that axis. Zoom stays put.
	if grid == null:
		return
	_focus.y = 0.0
	var vp := get_viewport().get_visible_rect()
	if vp.size.x < 1.0 or vp.size.y < 1.0:
		return
	var mid_x := vp.position.x + vp.size.x * 0.5
	var mid_y := vp.position.y + vp.size.y * 0.5
	var top_y := vp.position.y + maxf(padding_top, 0.0)
	var bottom_y := vp.position.y + vp.size.y - edge_padding
	var left_x := vp.position.x + edge_padding
	var right_x := vp.position.x + vp.size.x - edge_padding
	var basis := Basis.from_euler(Vector3(deg_to_rad(CAM_PITCH_DEG), deg_to_rad(CAM_YAW_DEG), 0.0))
	var screen_up := basis.y
	screen_up.y = 0.0
	var screen_right := basis.x
	screen_right.y = 0.0
	if screen_up.length_squared() < 0.0001 or screen_right.length_squared() < 0.0001:
		return
	screen_up = screen_up.normalized()
	screen_right = screen_right.normalized()
	var map_south_z := _map_dirt_south_z()
	var map_north_z := _map_dirt_north_z()
	var map_west_x := _map_dirt_west_x()
	var map_east_x := _map_dirt_east_x()
	var map_w := map_east_x - map_west_x
	var map_d := map_south_z - map_north_z
	if map_w < 1.0 or map_d < 1.0:
		return
	var map_cx := grid.map_center().x
	var map_cz := grid.map_center().z
	for _i in 12:
		_apply_camera_from_focus()
		var dx := 0.0
		var dz := 0.0
		var z_top := _ground_at_screen(Vector2(mid_x, top_y)).z
		var z_bot := _ground_at_screen(Vector2(mid_x, bottom_y)).z
		var view_d := z_bot - z_top
		if view_d >= map_d - 0.05:
			dz = ((z_top + z_bot) * 0.5) - map_cz
		else:
			var excess_south := z_bot - map_south_z
			if excess_south > 0.02:
				dz += excess_south
			var excess_north := map_north_z - z_top
			if excess_north > 0.02:
				dz -= excess_north
		var x_view_l := _ground_at_screen(Vector2(left_x, mid_y)).x
		var x_view_r := _ground_at_screen(Vector2(right_x, mid_y)).x
		var view_w := absf(x_view_r - x_view_l)
		if view_w >= map_w - 0.05:
			dx = map_cx - (x_view_l + x_view_r) * 0.5
		else:
			var excess_west := map_west_x - x_view_l
			if excess_west > 0.02:
				dx += excess_west
			var excess_east := x_view_r - map_east_x
			if excess_east > 0.02:
				dx -= excess_east
		if absf(dx) <= 0.02 and absf(dz) <= 0.02:
			break
		_focus += screen_right * dx + screen_up * dz
		_focus.y = 0.0
	_focus.y = 0.0


func _refresh_quick_bar() -> void:
	var counts: Array = []
	for i in range(4):
		var id := ""
		if i < battle.local_quick.size():
			id = str(battle.local_quick[i])
		counts.append(battle.stack_qty(id) if id != "" else 0)
	ui.set_quick_slots(
		battle.local_quick,
		counts,
		battle.medkit_heal_min,
		battle.medkit_heal_max,
		battle.medkit_cost
	)


func _refresh_fire_mode_hint() -> void:
	var mode := battle.fire_mode
	var label := "Одиночный"
	if mode == "burst":
		label = "Очередь"
	elif mode == "duplet":
		label = "Дуплет"
	## Show on shoot cost / weapon area via status if available.
	if ui.has_method("set_fire_mode_hint"):
		ui.set_fire_mode_hint(label)
	elif ui.get("battle_status") != null:
		pass


func _on_quick_slot_pressed(slot_index: int) -> void:
	if slot_index < 0 or slot_index >= battle.local_quick.size():
		return
	var id := str(battle.local_quick[slot_index])
	if id == "":
		return
	var item_type := str(ZZLos.item_def(id).get("type", ""))
	if item_type == "ammo":
		battle.request_select_ammo(id)
	elif ZZLos.quick_aim(id):
		battle.toggle_quick_aim(id)


func _ammo_fits_active_weapon(ammo_id: String) -> bool:
	if battle.local_active_weapon_idx < 0 or battle.local_active_weapon_idx >= battle.local_weapons.size():
		return false
	var w: Variant = battle.local_weapons[battle.local_active_weapon_idx]
	if typeof(w) != TYPE_DICTIONARY:
		return false
	return ZZLos.ammo_fits_weapon(ammo_id, str(w.get("id", "")))


func _refresh_consumable_btns() -> void:
	battle.sync_quick_aim()
	var can_plan := battle.can_simulate()
	var aiming := battle.quick_aim_id != ""
	var ap_medkit := can_plan and battle.local_ap >= battle.medkit_cost
	var ap_reload := can_plan and battle.local_ap >= battle.reload_cost
	var ap_switch := can_plan and battle.local_ap >= battle.switch_weapon_cost
	var mag_needs := (
		battle.local_mag_size > 0
		and battle.local_ammo_in_mag < battle.local_mag_size
		and battle.local_ammo_reserve > 0
	)
	# Per quick slot: medkit needs AP+charges; empty/non-usable dimmed.
	for i in range(4):
		var id := ""
		if i < battle.local_quick.size():
			id = str(battle.local_quick[i])
		if id == "":
			ui.set_quick_affordance(i, false, false)
			continue
		var t := str(ZZLos.item_def(id).get("type", ""))
		if t == "medkit":
			var ok := ap_medkit and battle.local_medkits > 0
			ui.set_quick_affordance(i, ok, ok)
		elif t == "ammo":
			var can_sel := can_plan and _ammo_fits_active_weapon(id)
			ui.set_quick_affordance(i, can_sel, can_sel)
		elif ZZLos.quick_aim(id):
			var can_aim := battle.can_quick_aim(id)
			var selected := battle.quick_aim_id == id
			ui.set_quick_affordance(i, can_aim or selected, can_aim, selected)
		else:
			ui.set_quick_affordance(i, false, true)
	ui.set_medkit_affordance(
		ap_medkit and battle.local_medkits > 0,
		ap_medkit and battle.local_medkits > 0
	)
	# Active card: bright while planning. Dim only when mag needs reload and no AP
	# (full mag / melee stay bright — gray would look like “no AP” / inactive).
	var melee := false
	if battle.local_active_weapon_idx >= 0 and battle.local_active_weapon_idx < battle.local_weapons.size():
		var aw: Variant = battle.local_weapons[battle.local_active_weapon_idx]
		if typeof(aw) == TYPE_DICTIONARY:
			melee = bool(aw.get("melee", false)) or ZZLos.is_melee_weapon(str(aw.get("id", "")))
	var look_active := can_plan if (melee or not mag_needs) else ap_reload
	ui.set_quick_aim_active(aiming)
	ui.set_reload_affordance(ap_reload and mag_needs and not melee, look_active)
	ui.set_switch_weapon_affordance(ap_switch)


func _on_battle_ended(winner_id: String) -> void:
	if _inspect_unit:
		_inspect_unit = false
		_focus = _inspect_saved_focus
		battle_camera.size = ORTHO_SIZE_FIXED
		_clamp_focus()
		_apply_camera_from_focus()
	_panning = false
	_rmb_armed = false
	_rmb_dragged = false
	ui.set_end_enabled(false)
	ui.set_medkit_enabled(false)
	ui.set_reload_enabled(false)
	ui.show_battle_result(winner_id != "" and winner_id == battle.your_id)


func _on_return_to_lobby() -> void:
	_inspect_unit = false
	_set_battle_view_active(false)
	battle.clear_battle_visuals()
	ui.set_find_enabled(false)
	var ok: bool = await battle.connect_and_join_lobby(ui.player_nick)
	if not ok:
		ui.show_login(false)
		var err := battle.last_connect_error
		ui.set_login_error(err if err != "" else "Сервер недоступен")
		return
	ui.show_lobby()
	ui.set_find_enabled(true)
