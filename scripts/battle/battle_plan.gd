extends RefCounted

## One walk of the planned queue. Recompute, history and run streak all use it.
const GrenadePreview := preload("res://scripts/battle/grenade_preview.gd")
var host
var streak: int = 0
var yaw: float = 0.0
var steps: Array = []


func setup(controller) -> void:
	host = controller


func reset_from_turn_start() -> void:
	host.local_pos = host._turn_start_pos
	host.local_ap = host._turn_start_ap
	host.local_posture = host._turn_start_posture
	host.local_medkits = host._turn_start_medkits
	host.local_ammo_in_mag = host._turn_start_ammo_in_mag
	host.local_ammo_reserve = host._turn_start_ammo_reserve
	host.local_weapons = []
	for item in host._turn_start_weapons:
		host.local_weapons.append((item as Dictionary).duplicate())
	host.local_active_weapon_idx = host._turn_start_active_weapon_idx
	host.local_quick = host._turn_start_quick.duplicate()
	host._store_local_equipped(host._turn_start_equipped.duplicate())
	if host.local_active_weapon_idx < host.local_weapons.size():
		host._apply_active_weapon_stats(host.local_weapons[host.local_active_weapon_idx])
	else:
		host._apply_unarmed_stats()
	yaw = host._turn_start_yaw
	streak = 0
	steps.clear()


func apply_queue(queue: Array) -> void:
	reset_from_turn_start()
	for a in queue:
		if typeof(a) != TYPE_DICTIONARY:
			continue
		apply_action(a)


func apply_action(act: Dictionary) -> void:
	var before_pos: Vector2i = host.local_pos
	var before_posture: String = host.local_posture
	var kind := str(act.get("type", ""))
	var step := {
		"type": kind,
		"act": act,
		"pos": before_pos,
		"posture": before_posture,
		"skipped": false,
		"move_cost": 0,
	}
	match kind:
		"move":
			var mcost: int
			if host.local_posture == "run":
				mcost = host._run_step_cost(streak)
				streak += 1
			else:
				mcost = host._move_cost_for(host.local_posture)
				streak = 0
			var next_pos := Vector2i(int(act.get("x", 0)), int(act.get("y", 0)))
			if host.unit_nodes.has(host.your_id):
				var face_uv: ZZUnitView = host.unit_nodes[host.your_id]
				if face_uv != null and is_instance_valid(face_uv) and host.grid != null:
					yaw = face_uv.yaw_toward(
						host.grid.grid_to_world(host.local_pos.x, host.local_pos.y),
						host.grid.grid_to_world(next_pos.x, next_pos.y)
					)
			host.local_pos = next_pos
			host.local_ap -= mcost
			step["move_cost"] = mcost
			step["pos"] = next_pos
		"shoot":
			if str(host._active_weapon_dict().get("id", "")) == "unarmed":
				step["unarmed"] = true
			host.local_ap -= host.shoot_cost
			if not host._active_weapon_melee():
				host.local_ammo_in_mag = maxi(0, host.local_ammo_in_mag - 1)
				host._sync_active_weapon_ammo_local()
			yaw = host._yaw_toward_target(host.local_pos, str(act.get("target_id", "")), yaw)
			streak = 0
		"burst":
			var bw: Dictionary = host._active_weapon_dict()
			var br := maxi(1, int(bw.get("burst_size", 3)))
			if not host._active_weapon_melee() and host.local_ammo_in_mag < br:
				step["skipped"] = true
				steps.append(step)
				return
			host.local_ap -= int(bw.get("burst_ap", host.shoot_cost))
			if not host._active_weapon_melee():
				host.local_ammo_in_mag = maxi(0, host.local_ammo_in_mag - br)
				host._sync_active_weapon_ammo_local()
			yaw = host._yaw_toward_target(host.local_pos, str(act.get("target_id", "")), yaw)
			streak = 0
		"duplet":
			var dw: Dictionary = host._active_weapon_dict()
			host.local_ap -= int(dw.get("duplet_ap", host.shoot_cost))
			if not host._active_weapon_melee():
				host.local_ammo_in_mag = maxi(0, host.local_ammo_in_mag - 2)
				host._sync_active_weapon_ammo_local()
			yaw = host._yaw_toward_target(host.local_pos, str(act.get("target_id", "")), yaw)
			streak = 0
		"posture":
			host.local_posture = str(act.get("posture", "stand"))
			host.local_ap -= host.posture_cost
			streak = 0
			step["posture"] = host.local_posture
		"throw":
			var throw_id := str(act.get("item_id", ""))
			var throw_params: Dictionary = ZZLos.item_def(throw_id).get("params", {})
			host.local_ap -= int(throw_params.get("use_ap", 0))
			streak = 0
			if host.unit_nodes.has(host.your_id) and host.grid != null:
				var throw_uv: ZZUnitView = host.unit_nodes[host.your_id]
				var throw_to := Vector2i(int(act.get("x", 0)), int(act.get("y", 0)))
				if throw_uv != null and is_instance_valid(throw_uv) and throw_to != host.local_pos:
					yaw = throw_uv.yaw_toward(
						host.grid.grid_to_world(host.local_pos.x, host.local_pos.y),
						host.grid.grid_to_world(throw_to.x, throw_to.y)
					)
		"medkit":
			host.local_ap -= host.medkit_cost
			host.local_medkits = maxi(0, host.local_medkits - 1)
			streak = 0
		"reload":
			host.local_ap -= host.reload_cost
			var after: Vector2i = host._sim_reload_ammo(host.local_ammo_in_mag, host.local_ammo_reserve)
			host.local_ammo_in_mag = after.x
			host.local_ammo_reserve = after.y
			host._sync_active_weapon_ammo_local()
			streak = 0
		"switch_weapon":
			host.local_ap -= host.switch_weapon_cost
			host._apply_local_switch(int(act.get("weapon_index", 0)))
			streak = 0
		"inventory":
			host.local_ap -= host.inventory_ap_cost
			streak = 0
		"equip":
			host._apply_local_equip(str(act.get("item_id", "")), str(act.get("slot", "")))
			streak = 0
		"unequip":
			host._apply_local_unequip(str(act.get("slot", "")))
			streak = 0
		"select_ammo":
			host._apply_local_select_ammo(str(act.get("item_id", "")))
			streak = 0
		_:
			streak = 0
	steps.append(step)


func run_streak_now() -> int:
	if host.local_posture == "run":
		return streak
	return 0


func streak_of(queue: Array, start_posture: String) -> int:
	var run := 0
	var posture := start_posture
	for a in queue:
		if typeof(a) != TYPE_DICTIONARY:
			continue
		var act: Dictionary = a
		var kind := str(act.get("type", ""))
		if kind == "posture":
			posture = str(act.get("posture", "stand"))
			run = 0
		elif kind == "move":
			if posture == "run":
				run += 1
			else:
				run = 0
		else:
			run = 0
	if posture == "run":
		return run
	return 0


func history_lines() -> Array:
	var lines: Array = []
	var move_run := 0
	var move_end: Vector2i = host._turn_start_pos
	var move_ap := 0
	for raw in steps:
		var step: Dictionary = raw
		if bool(step.get("skipped", false)):
			continue
		var kind := str(step.get("type", ""))
		var act: Dictionary = step.get("act", {})
		if kind == "move":
			move_end = step.get("pos", move_end)
			move_run += 1
			move_ap += int(step.get("move_cost", 0))
			continue
		_flush_moves(lines, move_run, move_end, move_ap)
		move_run = 0
		move_ap = 0
		match kind:
			"shoot", "burst", "duplet":
				var tid := str(act.get("target_id", ""))
				var nick := str(host.players.get(tid, {}).get("nick", tid))
				var tpd: Dictionary = host.players.get(tid, {})
				var outcome: Dictionary = host._evaluate_shot_at(step.get("pos", host.local_pos), str(step.get("posture", "stand")), tpd)
				var label := "Выстрел"
				if bool(step.get("unarmed", false)):
					label = "Удар кулаком"
				if kind == "burst":
					label = "Очередь"
				elif kind == "duplet":
					label = "Дуплет"
				if bool(outcome.get("blocked", false)):
					lines.append("%s → %s (блок)" % [label, nick])
				else:
					var chance := float(outcome.get("chance", 0.0))
					if kind == "burst":
						chance = maxf(0.0, chance - ZZLos.rule_f("burst_hit_penalty"))
					var pct := int(round(chance * 100.0))
					lines.append("%s → %s (%d%%)" % [label, nick, pct])
			"posture":
				var posture := str(step.get("posture", "stand"))
				var pose := "стоя"
				if posture == "sit":
					pose = "сидя"
				elif posture == "cover":
					pose = "укрылся"
				elif posture == "run":
					pose = "бег"
				lines.append("Стойка: %s" % pose)
			"throw":
				var gid := str(act.get("item_id", ""))
				var gdef: Dictionary = ZZLos.item_def(gid)
				var gp: Dictionary = gdef.get("params", {})
				var gfrom: Vector2i = step.get("pos", host.local_pos)
				var gto := Vector2i(int(act.get("x", 0)), int(act.get("y", 0)))
				var gout: Dictionary = GrenadePreview.evaluate(
					host.grid, gid, gfrom, gto,
					host._player_stat(host.players.get(host.your_id, {}), "accuracy")
				)
				var gresult := "стена" if bool(gout["blocked"]) else "%d%%" % roundi(float(gout["chance"]) * 100.0)
				lines.append("Бросок %s → (%d,%d) (%s) · %d ОД" % [str(gdef.get("name", gid)), gto.x, gto.y, gresult, int(gp.get("use_ap", 0))])
			"medkit":
				lines.append("Аптечка (+%d–%d ХП) · %d ОД" % [host.medkit_heal_min, host.medkit_heal_max, host.medkit_cost])
			"reload":
				lines.append("Перезарядка · %d ОД" % host.reload_cost)
			"switch_weapon":
				var widx := int(act.get("weapon_index", 0))
				var wname := "оружие"
				if widx < host.local_weapons.size() and typeof(host.local_weapons[widx]) == TYPE_DICTIONARY:
					var wid := str(host.local_weapons[widx].get("id", ""))
					if wid == "glock17":
						wname = "пистолет"
					elif wid != "":
						var def := ZZLos.item_def(wid)
						wname = str(def.get("name", wid))
				lines.append("Смена: %s · %d ОД" % [wname, host.switch_weapon_cost])
			"inventory":
				lines.append("Инвентарь · %d ОД" % host.inventory_ap_cost)
			"equip":
				var eid := str(act.get("item_id", ""))
				lines.append("Экипировка: %s" % str(ZZLos.item_def(eid).get("name", eid)))
			"unequip":
				lines.append("Снять: %s" % str(act.get("slot", "")))
			"select_ammo":
				var aid := str(act.get("item_id", ""))
				lines.append("Патроны: %s" % str(ZZLos.item_def(aid).get("name", aid)))
	_flush_moves(lines, move_run, move_end, move_ap)
	return lines


func _flush_moves(lines: Array, move_run: int, move_end: Vector2i, move_ap: int) -> void:
	if move_run <= 0:
		return
	if move_run == 1:
		lines.append("Ход (%d,%d) · %d ОД" % [move_end.x, move_end.y, move_ap])
	else:
		lines.append("Путь → (%d,%d) · %d кл. / %d ОД" % [move_end.x, move_end.y, move_run, move_ap])
