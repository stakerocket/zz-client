extends RefCounted

## Turn playback. Planning and network stay on the controller.
var c

func setup(controller) -> void:
	c = controller

func play_events(events: Variant) -> void:
	if c.grid != null:
		c.grid.clear_unit_outlines()
	var list: Array = c._as_array(events)
	if list.is_empty():
		return
	c._timeline_jobs = 0
	c._shot_fx_pending = 0
	c._move_chain_busy.clear()
	var max_clock := 1
	for ev in list:
		if typeof(ev) != TYPE_DICTIONARY:
			continue
		var e: Dictionary = ev
		max_clock = maxi(max_clock, int(e.get("clock", 1)))
		max_clock = maxi(max_clock, _event_start_clock(e))
	var rewound: Dictionary = {}
	for clock in range(1, max_clock + 1):
		var clock_started := Time.get_ticks_msec()
		_start_timeline_clock(list, clock, rewound)
		await _await_clock_shots(list, clock)
		var elapsed_ms := Time.get_ticks_msec() - clock_started
		var remain_ms := int(round(ZZUnitView.MOVE_DURATION * 1000.0)) - elapsed_ms
		if remain_ms > 0:
			await c.get_tree().create_timer(float(remain_ms) / 1000.0).timeout
		_finish_timeline_clock(list, clock)
		await _await_move_chains()
	await _await_timeline_tail()


func _event_start_clock(e: Dictionary) -> int:
	var start_clock := int(e.get("start_clock", 0))
	if start_clock > 0:
		return start_clock
	return maxi(1, int(e.get("clock", 1)))


func _start_timeline_clock(list: Array, clock: int, rewound: Dictionary) -> void:
	var moves_by_actor: Dictionary = {}
	for ev in list:
		if typeof(ev) != TYPE_DICTIONARY:
			continue
		var e: Dictionary = ev
		var t := str(e.get("type", ""))
		if _is_shot_type(t):
			if _shot_fx_clock(e) == clock:
				_launch_shoot_fx(e)
			continue
		if _event_start_clock(e) != clock:
			continue
		if t == "move":
			var aid := str(e.get("actor_id", ""))
			if not moves_by_actor.has(aid):
				moves_by_actor[aid] = []
			(moves_by_actor[aid] as Array).append(e)
			continue
		_start_timeline_action(e)
	for aid in moves_by_actor.keys():
		_run_timeline_moves(str(aid), moves_by_actor[aid], list, rewound)


func _start_timeline_action(e: Dictionary) -> void:
	match str(e.get("type", "")):
		"reload":
			_start_reload_clip(e)
		"medkit":
			_start_medkit_fx(e)
		"posture":
			_apply_posture_now(e)
		"switch_weapon":
			_apply_switch_weapon_now(e)
		_:
			pass


func _finish_timeline_clock(list: Array, clock: int) -> void:
	for ev in list:
		if typeof(ev) != TYPE_DICTIONARY:
			continue
		var e: Dictionary = ev
		if int(e.get("clock", 0)) != clock:
			continue
		var t := str(e.get("type", ""))
		if t == "reload":
			c._apply_ammo_after_event(str(e.get("actor_id", "")), e)
		elif t == "medkit":
			_finish_medkit_event(e)
		elif _is_shot_type(t):
			_finish_shot_event(e)


func _await_clock_shots(list: Array, clock: int) -> void:
	var waiting := false
	for ev in list:
		if typeof(ev) != TYPE_DICTIONARY:
			continue
		var e: Dictionary = ev
		if _is_shot_type(str(e.get("type", ""))) and int(e.get("clock", 0)) == clock:
			waiting = true
			break
	if not waiting:
		return
	while c._shot_fx_pending > 0:
		await c.get_tree().process_frame


func _await_move_chains() -> void:
	while not c._move_chain_busy.is_empty():
		await c.get_tree().process_frame


func _await_timeline_tail() -> void:
	while c._timeline_jobs > 0 or c._shot_fx_pending > 0:
		await c.get_tree().process_frame
	for pid in c.unit_nodes.keys():
		var uv: ZZUnitView = c.unit_nodes[pid]
		if uv != null and is_instance_valid(uv) and uv.is_dying:
			while is_instance_valid(uv) and uv.is_dying:
				await c.get_tree().process_frame


func _shot_fx_clock(e: Dictionary) -> int:
	var done := int(e.get("clock", 1))
	if done <= 1:
		return 1
	return done - 1


func _start_reload_clip(e: Dictionary) -> void:
	var actor_id := str(e.get("actor_id", ""))
	var uv: ZZUnitView = c.unit_nodes.get(actor_id)
	var cost := maxi(1, int(e.get("clock", 1)) - _event_start_clock(e) + 1)
	var window := float(cost) * ZZUnitView.MOVE_DURATION
	c._timeline_jobs += 1
	_run_reload_clip_tail(uv, window)


func _run_reload_clip_tail(uv: ZZUnitView, window: float) -> void:
	var wait_s := 0.35
	if uv != null and is_instance_valid(uv) and uv.start_reload(window):
		wait_s = uv.reload_play_length(window)
	await c.get_tree().create_timer(wait_s).timeout
	if uv != null and is_instance_valid(uv):
		uv.finish_reload_pose()
	c._timeline_jobs = maxi(0, c._timeline_jobs - 1)


func _start_medkit_fx(e: Dictionary) -> void:
	var actor_id := str(e.get("actor_id", ""))
	var uv: ZZUnitView = c.unit_nodes.get(actor_id)
	if uv != null and is_instance_valid(uv):
		uv.begin_heal()


func _finish_medkit_event(e: Dictionary) -> void:
	var actor_id := str(e.get("actor_id", ""))
	var heal := int(e.get("heal", 0))
	var hp_after := int(e.get("hp_after", 0))
	var medkits_after := int(e.get("medkits_after", 0))
	var uv: ZZUnitView = c.unit_nodes.get(actor_id)
	if uv != null and is_instance_valid(uv):
		uv.finish_heal(heal, hp_after)
	if c.players.has(actor_id):
		c.players[actor_id]["hp"] = hp_after
		c.players[actor_id]["medkits"] = medkits_after
	if actor_id == c.your_id:
		c.local_hp = hp_after
		c.local_medkits = medkits_after
		c._turn_start_medkits = medkits_after
		c.hp_changed.emit(c.local_hp)
		c.medkits_changed.emit(c.local_medkits)


func _apply_posture_now(e: Dictionary) -> void:
	var actor_id := str(e.get("actor_id", ""))
	var posture := str(e.get("posture", "stand"))
	var uv: ZZUnitView = c.unit_nodes.get(actor_id)
	if uv != null and is_instance_valid(uv):
		uv.set_posture(posture)
	if c.players.has(actor_id):
		c.players[actor_id]["posture"] = posture
	if actor_id == c.your_id:
		c.local_posture = posture


func _apply_switch_weapon_now(e: Dictionary) -> void:
	var actor_id := str(e.get("actor_id", ""))
	var idx := int(e.get("weapon_index", 0))
	var wid := str(e.get("weapon_id", ""))
	if c.players.has(actor_id):
		c.players[actor_id]["active_weapon_idx"] = idx
		if wid != "":
			var w: Variant = c.players[actor_id].get("weapon", {})
			if typeof(w) == TYPE_DICTIONARY:
				w["id"] = wid
			c.players[actor_id]["weapon"] = w
	if actor_id == c.your_id:
		c._apply_ammo_after_event(actor_id, e)
		if idx >= 0 and idx < c.local_weapons.size():
			c.local_active_weapon_idx = idx
			var slot: Dictionary = c.local_weapons[idx]
			if wid != "":
				slot["id"] = wid
			if e.has("ammo_in_mag_after"):
				slot["ammo_in_mag"] = int(e.get("ammo_in_mag_after", 0))
				slot["ammo_reserve"] = int(e.get("ammo_reserve_after", 0))
			c._apply_active_weapon_stats(slot)
			c.weapons_changed.emit(c.local_weapons, c.local_active_weapon_idx)
	if actor_id != c.your_id:
		Sfx.play_weapon_switch()
	c._sync_unit_held_weapon(actor_id)


func _run_timeline_moves(actor_id: String, steps: Array, list: Array, rewound: Dictionary) -> void:
	c._timeline_jobs += 1
	## Next clock must not kill the tween that is still finishing this hex.
	while bool(c._move_chain_busy.get(actor_id, false)):
		await c.get_tree().process_frame
	c._move_chain_busy[actor_id] = true
	var uv: ZZUnitView = c.unit_nodes.get(actor_id)
	if uv != null and is_instance_valid(uv) and not uv.is_dead and not uv.is_dying:
		if not rewound.has(actor_id) and not steps.is_empty():
			var first: Dictionary = steps[0]
			var from0 := Vector2i(int(first.get("from_x", 0)), int(first.get("from_y", 0)))
			uv.position = c.grid.grid_to_world(from0.x, from0.y)
			rewound[actor_id] = true
		## Run steps are shorter than a clock. Stretch them so the clock ends
		## when the hexes end: otherwise the unit freezes until the next clock.
		var step_dur := ZZUnitView.MOVE_DURATION / float(steps.size())
		for i in range(steps.size()):
			var e: Dictionary = steps[i]
			var continues := _actor_has_later_move(list, e, actor_id)
			await _play_move_event(e, not continues, step_dur)
			if not is_instance_valid(uv) or uv.is_dead or uv.is_dying:
				break
	c._move_chain_busy.erase(actor_id)
	c._timeline_jobs = maxi(0, c._timeline_jobs - 1)


func _actor_has_later_move(list: Array, current: Dictionary, actor_id: String) -> bool:
	var seen := false
	var current_clock := int(current.get("clock", 0))
	var current_to := Vector2i(int(current.get("to_x", 0)), int(current.get("to_y", 0)))
	for ev in list:
		if typeof(ev) != TYPE_DICTIONARY:
			continue
		var e: Dictionary = ev
		if (
			not seen
			and str(e.get("actor_id", "")) == actor_id
			and str(e.get("type", "")) == "move"
			and int(e.get("clock", 0)) == current_clock
			and int(e.get("to_x", 0)) == current_to.x
			and int(e.get("to_y", 0)) == current_to.y
		):
			seen = true
			continue
		if not seen:
			continue
		if str(e.get("actor_id", "")) != actor_id:
			continue
		return str(e.get("type", "")) == "move"
	return false


func _is_shot_type(t: String) -> bool:
	return t == "shoot" or t == "burst" or t == "duplet"


func _launch_shoot_fx(e: Dictionary) -> void:
	c._shot_fx_pending += 1
	_run_shoot_fx(e)


func _run_shoot_fx(e: Dictionary) -> void:
	await _play_shoot_event(e)
	c._shot_fx_pending = maxi(0, c._shot_fx_pending - 1)


func _await_shot_fx() -> void:
	while c._shot_fx_pending > 0:
		await c.get_tree().process_frame


func _play_move_event(e: Dictionary, stop_at_end: bool = true, duration: float = -1.0) -> void:
	if c.phase != c.PHASE_TURN:
		return
	var actor_id := str(e.get("actor_id", ""))
	var uv: ZZUnitView = c.unit_nodes.get(actor_id)
	if uv == null or not is_instance_valid(uv):
		return
	var from := Vector2i(int(e.get("from_x", 0)), int(e.get("from_y", 0)))
	var to := Vector2i(int(e.get("to_x", 0)), int(e.get("to_y", 0)))
	var from_w: Vector3 = c.grid.grid_to_world(from.x, from.y)
	# Avoid micro-snaps between chained steps (planning path is already smooth).
	if uv.global_position.distance_squared_to(from_w) > 0.0004:
		uv.position = from_w
	await uv.animate_move_to(c.grid.grid_to_world(to.x, to.y), true, stop_at_end, ZZUnitView.MOTION_TURN, duration)
	if not is_instance_valid(uv) or uv.is_dead or uv.is_dying:
		return
	if c.players.has(actor_id):
		c.players[actor_id]["x"] = to.x
		c.players[actor_id]["y"] = to.y
	if actor_id == c.your_id:
		c.local_pos = to


func _play_shoot_event(e: Dictionary) -> void:
	var actor_id := str(e.get("actor_id", ""))
	var target_id := str(e.get("target_id", ""))
	c._apply_ammo_after_event(actor_id, e)
	var actor: ZZUnitView = c.unit_nodes.get(actor_id)
	if actor == null or not is_instance_valid(actor):
		return
	var impact_cell := Vector2i(int(e.get("to_x", 0)), int(e.get("to_y", 0)))
	var hit_wall := bool(e.get("hit_wall", false))
	actor.face_world(c.grid.grid_to_world(impact_cell.x, impact_cell.y))
	# Fire pose + bolt slightly overlap for snappier feedback.
	actor.play_fire()
	var act_type := str(e.get("type", "shoot"))
	var weapon_id := str(e.get("weapon_id", ""))
	var rounds := int(e.get("rounds", 0))
	var hits_preview: Variant = e.get("hits", [])
	if rounds <= 0 and typeof(hits_preview) == TYPE_ARRAY:
		rounds = (hits_preview as Array).size()
	if rounds <= 0:
		rounds = 1
	## Burst: one gunshot SFX per cartridge (also on miss/wall — fire still happened).
	var shot_gap := 0.075 if act_type == "burst" else (0.04 if act_type == "duplet" else 0.0)
	for i in range(rounds):
		Sfx.play_shoot(weapon_id, act_type)
		if shot_gap > 0.0 and i < rounds - 1:
			await c.get_tree().create_timer(shot_gap).timeout
	await c.get_tree().create_timer(0.08).timeout
	var muzzle: Vector3 = c._unit_muzzle(actor)
	e["_fx_muzzle"] = muzzle
	var tracer_end: Vector3 = c._shot_impact_at(impact_cell, muzzle, target_id, hit_wall)
	await c._fly_projectile(muzzle, tracer_end, actor.color)


func _finish_shot_event(e: Dictionary) -> void:
	var actor_id := str(e.get("actor_id", ""))
	var actor: ZZUnitView = c.unit_nodes.get(actor_id)
	var muzzle: Vector3 = c._unit_muzzle(actor)
	if e.has("_fx_muzzle") and typeof(e.get("_fx_muzzle")) == TYPE_VECTOR3:
		muzzle = e.get("_fx_muzzle")
	if bool(e.get("hit_wall", false)):
		Sfx.play_hit_wall()
		var impact_cell := Vector2i(int(e.get("to_x", 0)), int(e.get("to_y", 0)))
		var wall_hit: Vector3 = c.grid.grid_to_world(impact_cell.x, impact_cell.y) + Vector3(0, 1.4, 0)
		c._wall_burst_at(wall_hit, wall_hit - muzzle, false, impact_cell)
		return
	c._present_shot_result_now(e, muzzle)


