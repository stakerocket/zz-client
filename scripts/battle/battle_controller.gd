extends Node
class_name ZZBattleController

## From server rules only (lobby_state / battle_start / state.rules). Start at 0 until applied.
var move_cost_stand: int = 0
var move_cost_sit: int = 0
var move_ap_run_frac: float = 0.5
var shoot_cost: int = 0
var posture_cost: int = 0
var medkit_cost: int = 0
var medkit_heal_min: int = 0
var medkit_heal_max: int = 0
var reload_cost: int = 0
var switch_weapon_cost: int = 1
var inventory_ap_cost: int = 2
## Max AP/HP from player snapshot or ZZLos.compute_* after rules.
var max_ap: int = 0
var max_hp: int = 0
const PROJECTILE_TIME := 0.045
const ProjectileBoltScript := preload("res://scripts/battle/projectile_bolt.gd")
const BloodImpactScene := preload("res://effects/BloodImpact.tscn")
const WallImpactScene := preload("res://effects/WallImpact.tscn")

signal ap_changed(value: int)
signal hp_changed(value: int)
signal medkits_changed(value: int)
signal ammo_changed(in_mag: int, reserve: int)
signal weapons_changed(weapons: Array, active_idx: int)
signal turn_changed(turn: int)
signal timer_changed(seconds_left: float)
signal input_lock_changed(locked: bool)
signal history_changed(lines: Array)
signal battle_started
signal battle_ended(winner_id: String)
signal room_players_changed(nicks: Array, matches: Array)
signal chat_received(nick: String, text: String, channel: String)
signal queue_left
signal rules_changed
signal inventory_state_received(data: Dictionary)
signal battle_inventory_opened(data: Dictionary)
## Enemy hover dossier: payload {player, world_pos: Vector3, shooter_world_pos: Vector3} or {}.
signal enemy_dossier_changed(payload: Dictionary)

var ws: ZZWSClient
var grid: ZZGridView
var units_root: Node3D
const BattlePlanScript := preload("res://scripts/battle/battle_plan.gd")
const BattleNetScript := preload("res://scripts/battle/battle_net.gd")
const BattlePlaybackScript := preload("res://scripts/battle/battle_playback.gd")
const GrenadePreviewScript := preload("res://scripts/battle/grenade_preview.gd")
var quick_aim_id: String = ""
var _grenade_preview: Node3D
var _plan = BattlePlanScript.new()
var _net = BattleNetScript.new()
var _playback = BattlePlaybackScript.new()

var local_nick: String = ""
var your_id: String = ""
## Last login/connect failure text for the UI (empty if none).
var last_connect_error: String = ""
var _join_waiting: bool = false
var _join_ok: bool = false
var input_locked: bool = true
var local_ap: int = 0
var local_hp: int = 0
var local_medkits: int = 5
## Hotbar item ids from inventory quick slots (len 4).
var local_quick: Array = ["", "", "", ""]
## Last known inventory stacks (for quick-slot qty badges).
var local_inventory: Array = []
signal quick_changed
## Ammo: server state is source of truth; local queue mirrors like medkits until resolve.
var local_ammo_in_mag: int = 6
var local_ammo_reserve: int = 24
var local_weapons: Array = []
var local_active_weapon_idx: int = 0
var _turn_start_weapons: Array = []
var _turn_start_active_weapon_idx: int = 0
var _turn_start_quick: Array = ["", "", "", ""]
var _turn_start_equipped: Dictionary = {"primary": "", "secondary": "", "armor": ""}
var local_mag_size: int = 6
## Fire mode for next attack: "single" | "burst" | "duplet".
var fire_mode: String = "single"
signal fire_mode_changed(mode: String)
var local_pos: Vector2i = Vector2i.ZERO
var local_posture: String = "stand"
var action_queue: Array = []
var players: Dictionary = {} # id -> dict
var unit_nodes: Dictionary = {} # id -> ZZUnitView
var turn_deadline_ms: int = 30000
var _deadline_left: float = 0.0
var current_turn: int = 1
var in_battle: bool = false
## Симуляция — локальный план хода. Сам ход — откат и проигрыш серверных событий.
const PHASE_SIMULATION := 0
const PHASE_TURN := 1
var phase: int = PHASE_SIMULATION
## Очередь resolve занята. Не режим: sync без событий симуляцию не останавливает.
var _playing_events: bool = false
var _shot_fx_pending: int = 0
## In-flight reload / move / heal clips that outlive their AP clock.
var _timeline_jobs: int = 0
## Local plan preview. Bumped when the path is replaced, undone, or the turn resolves.
var _local_path_gen: int = 0
## Actor id -> true while that unit is still walking the current timeline chain.
var _move_chain_busy: Dictionary = {}
## Shot waves are spaced by server clock. 1 AP matches a standing hex step.
var _prev_shot_clock: int = -1
var _prev_shot_start_msec: int = 0
var _resolve_queue: Array = [] # pending battle_state / battle_end payloads
var _turn_start_pos: Vector2i = Vector2i.ZERO
var _turn_start_yaw: float = 0.0
var _turn_start_ap: int = 0
var _turn_start_posture: String = "stand"
var _turn_start_medkits: int = 5
var _turn_start_ammo_in_mag: int = 6
var _turn_start_ammo_reserve: int = 24
## Last hover path steps (excluding start), for click-to-queue.
var _hover_path: Array = []
var _hover_path_ap: int = 0
var _hover_affordable_steps: int = 0
var _end_turn_sent: bool = false
## LCtrl: soft red wash for active weapon range.
var _range_overlay_on: bool = false
## Space toggle: hide cover props + dark wash on blocked hexes.
var _obstacle_clear_on: bool = false

var _colors := [
	Color(0.30, 0.65, 0.95),
	Color(0.95, 0.55, 0.25),
	Color(0.35, 0.82, 0.45),
	Color(0.90, 0.35, 0.75),
	Color(0.95, 0.85, 0.30),
	Color(0.45, 0.85, 0.90),
	Color(0.85, 0.45, 0.35),
	Color(0.65, 0.55, 0.95),
]


func setup(ws_client: ZZWSClient, grid_view: ZZGridView, units: Node3D) -> void:
	ws = ws_client
	grid = grid_view
	units_root = units
	_plan.setup(self)
	_net.setup(self)
	_playback.setup(self)
	ws.message_received.connect(_on_message)
	grid.tile_clicked.connect(_on_tile_clicked)
	grid.tile_hovered.connect(_on_tile_hovered)
	grid.unit_cell_pick = _pick_unit_cell_at_screen


func set_local_nick(nick: String) -> void:
	local_nick = nick
	room_players_changed.emit([local_nick], [])


func _ensure_ws() -> bool:
	if ws.is_open():
		return true
	ws.connect_to_server()
	var tries := 0
	while not ws.is_open() and tries < 50:
		await get_tree().create_timer(0.1).timeout
		tries += 1
	return ws.is_open()


func connect_and_join_lobby(nick: String) -> bool:
	if nick == "":
		last_connect_error = "Введите ник"
		return false
	local_nick = nick
	last_connect_error = ""
	if not await _ensure_ws():
		last_connect_error = "Сервер недоступен"
		return false
	_join_waiting = true
	_join_ok = false
	ws.send_dict(ZZProtocol.join_lobby(nick))
	var tries := 0
	while _join_waiting and tries < 50:
		await get_tree().create_timer(0.1).timeout
		tries += 1
	var waiting := _join_waiting
	_join_waiting = false
	if waiting or not _join_ok:
		if last_connect_error == "":
			last_connect_error = "Сервер недоступен"
		ws.disconnect_from_server()
		return false
	return true


func request_inventory_get() -> void:
	if not ws.is_open() or in_battle:
		return
	ws.send_dict(ZZProtocol.inventory_get())


func request_inventory_equip(item_id: String, slot: String) -> void:
	if item_id == "" or slot == "":
		return
	if in_battle:
		if not can_simulate():
			return
		action_queue.append(ZZProtocol.equip_action(item_id, slot))
		_apply_local_equip(item_id, slot)
		_emit_history()
		return
	if not ws.is_open():
		return
	ws.send_dict(ZZProtocol.inventory_equip(item_id, slot))


func request_inventory_unequip(slot: String) -> void:
	if slot == "":
		return
	if in_battle:
		if not can_simulate():
			return
		action_queue.append(ZZProtocol.unequip_action(slot))
		_apply_local_unequip(slot)
		_emit_history()
		return
	if not ws.is_open():
		return
	ws.send_dict(ZZProtocol.inventory_unequip(slot))


func request_inventory_withdraw(item_id: String, qty: int = 1) -> void:
	if in_battle or item_id == "" or not ws.is_open():
		return
	ws.send_dict(ZZProtocol.inventory_withdraw(item_id, qty))


func request_inventory_deposit(item_id: String, qty: int = 1) -> void:
	if in_battle or item_id == "" or not ws.is_open():
		return
	ws.send_dict(ZZProtocol.inventory_deposit(item_id, qty))


func request_set_level(level: int) -> void:
	if in_battle or not ws.is_open():
		return
	ws.send_dict(ZZProtocol.set_level(level))


func request_spend_stat(stat: String, delta: int) -> void:
	if in_battle or stat == "" or not ws.is_open():
		return
	ws.send_dict(ZZProtocol.spend_stat(stat, delta))


## Spend inventory_ap_cost and open inventory overlay from local battle snapshot.
func request_inventory_open() -> void:
	if not can_simulate():
		return
	if local_ap < inventory_ap_cost:
		return
	action_queue.append(ZZProtocol.inventory_action())
	local_ap -= inventory_ap_cost
	ap_changed.emit(local_ap)
	_emit_history()
	battle_inventory_opened.emit(_local_inventory_snapshot())


func _local_inventory_snapshot() -> Dictionary:
	var pd: Dictionary = players.get(your_id, {}) if your_id != "" else {}
	var inv: Variant = pd.get("inventory", local_inventory)
	if typeof(inv) != TYPE_ARRAY:
		inv = local_inventory
	var planned: Array = []
	var has_throw := false
	for a in action_queue:
		if typeof(a) == TYPE_DICTIONARY and str(a.get("type", "")) == "throw":
			has_throw = true
			break
	if has_throw:
		for s in inv:
			if typeof(s) != TYPE_DICTIONARY:
				continue
			var copy: Dictionary = s.duplicate()
			var id := str(copy.get("item_id", ""))
			if ZZLos.quick_aim(id):
				copy["qty"] = stack_qty(id)
			if int(copy.get("qty", 0)) > 0:
				planned.append(copy)
		inv = planned
	return {
		"inventory": inv,
		"equipped": _local_equipped(),
		"quick": local_quick.duplicate(),
		"inventory_weight": float(pd.get("inventory_weight", 0.0)),
		"carry_weight": float(pd.get("carry_weight", 50.0)),
		"overweight": bool(pd.get("overweight", false)),
		"level": maxi(1, int(pd.get("level", 1))),
	}


func _local_equipped() -> Dictionary:
	if your_id != "" and players.has(your_id):
		var eq: Variant = players[your_id].get("equipped", {})
		if typeof(eq) == TYPE_DICTIONARY:
			return {
				"primary": str(eq.get("primary", "")),
				"secondary": str(eq.get("secondary", "")),
				"armor": str(eq.get("armor", "")),
			}
	return {"primary": "", "secondary": "", "armor": ""}


func _store_local_equipped(eq: Dictionary) -> void:
	if your_id == "" or not players.has(your_id):
		return
	players[your_id]["equipped"] = {
		"primary": str(eq.get("primary", "")),
		"secondary": str(eq.get("secondary", "")),
		"armor": str(eq.get("armor", "")),
	}
	players[your_id]["quick"] = local_quick.duplicate()


func _apply_local_equip(item_id: String, slot: String) -> void:
	var eq := _local_equipped()
	var item_type := str(ZZLos.item_def(item_id).get("type", ""))
	if slot == "primary" or slot == "secondary":
		if item_type != "weapon":
			return
		if slot == "primary":
			if str(eq.get("secondary", "")) == item_id:
				eq["secondary"] = str(eq.get("primary", ""))
			_clear_quick_refs(item_id)
			eq["primary"] = item_id
		else:
			if str(eq.get("primary", "")) == item_id:
				eq["primary"] = str(eq.get("secondary", ""))
			_clear_quick_refs(item_id)
			eq["secondary"] = item_id
		_store_local_equipped(eq)
		_rebuild_weapons_from_equipped()
	elif slot == "armor":
		if item_type != "armor":
			return
		_clear_quick_refs(item_id)
		eq["armor"] = item_id
		_store_local_equipped(eq)
	elif slot.begins_with("quick_"):
		if not ZZLos.can_use_quick_slot(item_id):
			return
		var qi := int(slot.trim_prefix("quick_"))
		while local_quick.size() < 4:
			local_quick.append("")
		for i in range(local_quick.size()):
			if str(local_quick[i]) == item_id:
				local_quick[i] = ""
		if qi >= 0 and qi < local_quick.size():
			local_quick[qi] = item_id
		_store_local_equipped(eq)
		quick_changed.emit()
	else:
		return


func _apply_local_unequip(slot: String) -> void:
	var eq := _local_equipped()
	if slot == "primary" or slot == "secondary" or slot == "armor":
		eq[slot] = ""
		_store_local_equipped(eq)
		if slot != "armor":
			_rebuild_weapons_from_equipped()
	elif slot.begins_with("quick_"):
		var qi := int(slot.trim_prefix("quick_"))
		while local_quick.size() < 4:
			local_quick.append("")
		if qi >= 0 and qi < local_quick.size():
			local_quick[qi] = ""
		_store_local_equipped(eq)
		quick_changed.emit()


func _clear_quick_refs(item_id: String) -> void:
	for i in range(local_quick.size()):
		if str(local_quick[i]) == item_id:
			local_quick[i] = ""
	quick_changed.emit()


func _rebuild_weapons_from_equipped() -> void:
	var eq := _local_equipped()
	var prev_by_id: Dictionary = {}
	_sync_active_weapon_ammo_local()
	for w in local_weapons:
		if typeof(w) == TYPE_DICTIONARY:
			var wid := str(w.get("id", ""))
			if wid != "":
				prev_by_id[wid] = (w as Dictionary).duplicate()
	var active_id := ""
	if local_active_weapon_idx >= 0 and local_active_weapon_idx < local_weapons.size():
		if typeof(local_weapons[local_active_weapon_idx]) == TYPE_DICTIONARY:
			active_id = str(local_weapons[local_active_weapon_idx].get("id", ""))
	local_weapons.clear()
	var seen: Dictionary = {}
	for slot_key in ["primary", "secondary"]:
		var wid2 := str(eq.get(slot_key, ""))
		if wid2 == "" or seen.has(wid2):
			continue
		seen[wid2] = true
		if prev_by_id.has(wid2):
			local_weapons.append((prev_by_id[wid2] as Dictionary).duplicate())
		else:
			local_weapons.append(_weapon_dict_from_catalog(wid2))
	local_active_weapon_idx = 0
	if active_id != "":
		for i in range(local_weapons.size()):
			if str(local_weapons[i].get("id", "")) == active_id:
				local_active_weapon_idx = i
				break
	if local_weapons.is_empty():
		_apply_unarmed_stats()
		local_ammo_in_mag = 0
		local_ammo_reserve = 0
		weapons_changed.emit(local_weapons, local_active_weapon_idx)
		ammo_changed.emit(local_ammo_in_mag, local_ammo_reserve)
		_sync_unit_held_weapon(your_id)
		return
	var aw: Dictionary = local_weapons[local_active_weapon_idx]
	_apply_active_weapon_stats(aw)
	_clamp_fire_mode()
	_set_ammo_from_weapon(aw)
	weapons_changed.emit(local_weapons, local_active_weapon_idx)
	ammo_changed.emit(local_ammo_in_mag, local_ammo_reserve)
	_sync_unit_held_weapon(your_id)


func _weapon_dict_from_catalog(item_id: String, loaded_ammo_id: String = "") -> Dictionary:
	var def := ZZLos.item_def(item_id)
	var params: Variant = def.get("params", {})
	var p: Dictionary = params if typeof(params) == TYPE_DICTIONARY else {}
	var melee := bool(p.get("melee", false))
	var body_min := int(p.get("damage_min", 0))
	var body_max := int(p.get("damage_max", 0))
	if melee:
		return {
			"id": item_id,
			"melee": true,
			"range": int(p.get("range", 1)),
			"shoot_ap": int(p.get("shoot_ap", 0)),
			"damage_min": body_min,
			"damage_max": body_max,
			"weapon_damage_min": body_min,
			"weapon_damage_max": body_max,
			"ammo_damage": 0,
			"accuracy": float(p.get("accuracy", 0.0)),
			"mag_size": 0,
			"ammo_in_mag": 1,
			"ammo_reserve": 0,
			"reload_ap": 0,
			"caliber": "",
			"loaded_ammo_id": "",
		}
	var mag := maxi(1, int(p.get("mag_size", 6)))
	var ammo_id := loaded_ammo_id if loaded_ammo_id != "" else _ammo_id_for_weapon(item_id)
	var total := stack_qty(ammo_id) if ammo_id != "" else 0
	var in_mag := mini(mag, total) if total > 0 else 0
	var a_dmg := ZZLos.ammo_damage(ammo_id)
	var burst_ap := int(p.get("burst_ap", 0))
	var burst_size := int(p.get("burst_size", 0))
	if burst_ap > 0 and burst_size <= 0:
		burst_size = 3
	return {
		"id": item_id,
		"melee": false,
		"range": int(p.get("range", 0)),
		"shoot_ap": int(p.get("shoot_ap", 0)),
		"burst_ap": burst_ap,
		"burst_size": burst_size,
		"duplet_ap": int(p.get("duplet_ap", 0)),
		"damage_min": body_min + a_dmg,
		"damage_max": body_max + a_dmg,
		"weapon_damage_min": body_min,
		"weapon_damage_max": body_max,
		"ammo_damage": a_dmg,
		"accuracy": float(p.get("accuracy", 0.0)),
		"mag_size": mag,
		"ammo_in_mag": in_mag,
		"ammo_reserve": maxi(0, total - in_mag),
		"reload_ap": int(p.get("reload_ap", 0)),
		"caliber": str(p.get("caliber", "")),
		"loaded_ammo_id": ammo_id,
	}


func _ammo_id_for_weapon(weapon_id: String) -> String:
	return ZZLos.ammo_id_for_weapon(weapon_id)


func request_select_ammo(ammo_id: String) -> void:
	if not can_simulate() or ammo_id == "":
		return
	if local_active_weapon_idx < 0 or local_active_weapon_idx >= local_weapons.size():
		return
	var w: Dictionary = local_weapons[local_active_weapon_idx]
	var wid := str(w.get("id", ""))
	if not ZZLos.ammo_fits_weapon(ammo_id, wid):
		return
	if str(w.get("loaded_ammo_id", "")) == ammo_id:
		return
	action_queue.append(ZZProtocol.select_ammo_action(ammo_id))
	_apply_local_select_ammo(ammo_id)
	_emit_history()


func _apply_local_select_ammo(ammo_id: String) -> void:
	if local_active_weapon_idx < 0 or local_active_weapon_idx >= local_weapons.size():
		return
	var w: Dictionary = local_weapons[local_active_weapon_idx]
	var wid := str(w.get("id", ""))
	if not ZZLos.ammo_fits_weapon(ammo_id, wid):
		return
	## Empty mag into reserve of old type (reserve already tracked as stack remainder).
	w["ammo_in_mag"] = 0
	w["loaded_ammo_id"] = ammo_id
	var total := stack_qty(ammo_id)
	w["ammo_reserve"] = total
	var body_min := int(w.get("weapon_damage_min", 0))
	var body_max := int(w.get("weapon_damage_max", 0))
	if body_min == 0 and body_max == 0:
		var wp: Variant = ZZLos.item_def(wid).get("params", {})
		if typeof(wp) == TYPE_DICTIONARY:
			body_min = int(wp.get("damage_min", 0))
			body_max = int(wp.get("damage_max", 0))
			w["weapon_damage_min"] = body_min
			w["weapon_damage_max"] = body_max
	var a_dmg := ZZLos.ammo_damage(ammo_id)
	w["ammo_damage"] = a_dmg
	w["damage_min"] = body_min + a_dmg
	w["damage_max"] = body_max + a_dmg
	local_weapons[local_active_weapon_idx] = w
	local_ammo_in_mag = 0
	local_ammo_reserve = total
	_apply_active_weapon_stats(w)
	weapons_changed.emit(local_weapons, local_active_weapon_idx)
	ammo_changed.emit(local_ammo_in_mag, local_ammo_reserve)


func send_chat(text: String, channel: String = "lobby") -> void:
	if text.strip_edges() == "":
		return
	if not ws.is_open():
		return
	if channel != "battle":
		channel = "lobby"
	ws.send_dict(ZZProtocol.chat(text, channel))


func connect_and_find(nick: String) -> bool:
	if nick == "":
		return false
	if not await _ensure_ws():
		return false
	ws.send_dict(ZZProtocol.find_match(nick))
	return true


func connect_and_find_bot(nick: String) -> bool:
	if nick == "":
		return false
	if not await _ensure_ws():
		return false
	ws.send_dict(ZZProtocol.find_bot_match(nick))
	return true


func cancel_find_match() -> void:
	if not ws.is_open():
		return
	ws.send_dict(ZZProtocol.cancel_match())


func can_simulate() -> bool:
	return in_battle and phase == PHASE_SIMULATION and not input_locked and not _playing_events


func _claim_motion_for_phase() -> void:
	var owner := ZZUnitView.MOTION_TURN if phase == PHASE_TURN else ZZUnitView.MOTION_SIM
	for pid in unit_nodes.keys():
		var uv: ZZUnitView = unit_nodes[pid]
		if uv == null or not is_instance_valid(uv):
			continue
		## В симуляции шаг ведёт только свой боец. Бот ждёт сам ход.
		if phase == PHASE_SIMULATION and str(pid) != your_id:
			uv.claim_motion(ZZUnitView.MOTION_NONE)
		else:
			uv.claim_motion(owner)


func _enter_turn() -> void:
	cancel_quick_aim()
	phase = PHASE_TURN
	_cancel_local_path_preview()
	_claim_motion_for_phase()
	_set_locked(true)
	_rewind_local_to_turn_start()


func _enter_simulation() -> void:
	phase = PHASE_SIMULATION
	_claim_motion_for_phase()


func request_end_turn() -> void:
	if not can_simulate() or _end_turn_sent:
		return
	_commit_end_turn()


func request_posture(posture: String) -> void:
	if not can_simulate():
		return
	if posture != "stand" and posture != "sit" and posture != "cover" and posture != "run":
		return
	if local_ap < posture_cost:
		return
	if local_posture == posture:
		return
	action_queue.append(ZZProtocol.posture_action(posture))
	local_ap -= posture_cost
	local_posture = posture
	ap_changed.emit(local_ap)
	_apply_local_posture_visual()
	_emit_history()


func request_medkit() -> void:
	if not can_simulate():
		return
	if local_ap < medkit_cost:
		return
	if local_medkits <= 0:
		return
	var act := ZZProtocol.medkit_action()
	action_queue.append(act)
	local_ap -= medkit_cost
	local_medkits -= 1
	ap_changed.emit(local_ap)
	medkits_changed.emit(local_medkits)
	_emit_history()
	_preview_medkit(act)


func _preview_medkit(act: Dictionary) -> void:
	var uv: ZZUnitView = unit_nodes.get(your_id)
	if uv == null or not is_instance_valid(uv):
		return
	var delay := float(maxi(0, medkit_cost - 1)) * ZZUnitView.MOVE_DURATION
	if delay > 0.0:
		await get_tree().create_timer(delay).timeout
	if phase != PHASE_SIMULATION or not is_instance_valid(uv) or uv.is_dead or uv.is_dying:
		return
	if unit_nodes.get(your_id) != uv:
		return
	for queued in action_queue:
		if is_same(queued, act):
			uv.begin_heal()
			return


func request_reload() -> void:
	if not can_simulate():
		return
	cancel_quick_aim()
	if _active_weapon_melee() or local_mag_size <= 0 or reload_cost <= 0:
		return
	if local_ap < reload_cost:
		return
	# Client-only: no point queuing reload when mag is already full (or no reserve).
	if local_ammo_in_mag >= local_mag_size or local_ammo_reserve <= 0:
		return
	action_queue.append(ZZProtocol.reload_action())
	local_ap -= reload_cost
	var after := _sim_reload_ammo(local_ammo_in_mag, local_ammo_reserve)
	local_ammo_in_mag = after.x
	local_ammo_reserve = after.y
	_sync_active_weapon_ammo_local()
	## Immediate UI click; resolve also plays reload SFX for all actors.
	Sfx.play_reload()
	ap_changed.emit(local_ap)
	ammo_changed.emit(local_ammo_in_mag, local_ammo_reserve)
	weapons_changed.emit(local_weapons, local_active_weapon_idx)
	_emit_history()


func request_weapon_slot(slot_index: int) -> void:
	if not can_simulate():
		return
	if quick_aim_id != "":
		## Пока выбран прицельный быстрый слот, клик по оружию только возвращает стрельбу.
		cancel_quick_aim()
		if slot_index != local_active_weapon_idx:
			request_switch_weapon(slot_index)
		return
	if slot_index < 0 or slot_index >= local_weapons.size():
		return
	if slot_index == local_active_weapon_idx:
		## ЛКМ по активному слоту — всегда смена режима огня (ПКМ — перезарядка).
		cycle_fire_mode()
		return
	request_switch_weapon(slot_index)


func cycle_fire_mode() -> void:
	var modes := _available_fire_modes()
	if modes.size() <= 1:
		return
	var idx := modes.find(fire_mode)
	if idx < 0:
		idx = 0
	else:
		idx = (idx + 1) % modes.size()
	fire_mode = str(modes[idx])
	Sfx.play_click()
	fire_mode_changed.emit(fire_mode)
	_emit_history()


func _available_fire_modes() -> Array:
	var modes: Array = []
	var w := _active_weapon_dict()
	if int(w.get("shoot_ap", 0)) > 0:
		modes.append("single")
	if int(w.get("burst_ap", 0)) > 0:
		modes.append("burst")
	if int(w.get("duplet_ap", 0)) > 0:
		modes.append("duplet")
	return modes


func _active_weapon_dict() -> Dictionary:
	if local_active_weapon_idx < 0 or local_active_weapon_idx >= local_weapons.size():
		return ZZLos.unarmed_weapon()
	var w: Variant = local_weapons[local_active_weapon_idx]
	if typeof(w) == TYPE_DICTIONARY and str((w as Dictionary).get("id", "")) != "":
		return w
	return ZZLos.unarmed_weapon()


func _apply_unarmed_stats() -> void:
	var w := ZZLos.unarmed_weapon()
	if not w.is_empty():
		_apply_active_weapon_stats(w)
	else:
		shoot_cost = 0
		reload_cost = 0
		local_mag_size = 0
	if fire_mode != "single":
		fire_mode = "single"
		fire_mode_changed.emit(fire_mode)


func _active_weapon_melee() -> bool:
	var w := _active_weapon_dict()
	return bool(w.get("melee", false)) or ZZLos.is_melee_weapon(str(w.get("id", "")))


func _clamp_fire_mode() -> void:
	var modes := _available_fire_modes()
	if modes.is_empty():
		return
	if modes.find(fire_mode) < 0:
		fire_mode = str(modes[0])
		fire_mode_changed.emit(fire_mode)


func request_switch_weapon(slot_index: int) -> void:
	if not can_simulate():
		return
	if slot_index < 0 or slot_index >= local_weapons.size():
		return
	if slot_index == local_active_weapon_idx:
		return
	if local_ap < switch_weapon_cost:
		return
	action_queue.append(ZZProtocol.switch_weapon_action(slot_index))
	local_ap -= switch_weapon_cost
	_apply_local_switch(slot_index)
	Sfx.play_weapon_switch()
	ap_changed.emit(local_ap)
	_emit_history()


func _apply_local_switch(slot_index: int) -> void:
	_sync_active_weapon_ammo_local()
	local_active_weapon_idx = slot_index
	var modes := _available_fire_modes()
	fire_mode = str(modes[0]) if not modes.is_empty() else "single"
	fire_mode_changed.emit(fire_mode)
	var w: Dictionary = local_weapons[slot_index]
	_apply_active_weapon_stats(w)
	local_ammo_in_mag = int(w.get("ammo_in_mag", 0))
	local_ammo_reserve = int(w.get("ammo_reserve", 0))
	## weapons first so UI active_idx is correct before set_ammo/set_reload_cost.
	weapons_changed.emit(local_weapons, local_active_weapon_idx)
	ammo_changed.emit(local_ammo_in_mag, local_ammo_reserve)
	_sync_unit_held_weapon(your_id)


func _apply_active_weapon_stats(w: Dictionary) -> void:
	ZZLos.apply_weapon(w)
	shoot_cost = int(w.get("shoot_ap", shoot_cost))
	var melee := bool(w.get("melee", false)) or ZZLos.is_melee_weapon(str(w.get("id", "")))
	if melee:
		reload_cost = 0
		local_mag_size = 0
	else:
		reload_cost = int(w.get("reload_ap", reload_cost))
		local_mag_size = maxi(1, int(w.get("mag_size", local_mag_size)))


func _sync_active_weapon_ammo_local() -> void:
	if local_active_weapon_idx < 0 or local_active_weapon_idx >= local_weapons.size():
		return
	if typeof(local_weapons[local_active_weapon_idx]) != TYPE_DICTIONARY:
		return
	local_weapons[local_active_weapon_idx]["ammo_in_mag"] = local_ammo_in_mag
	local_weapons[local_active_weapon_idx]["ammo_reserve"] = local_ammo_reserve


func request_undo() -> void:
	if not can_simulate():
		return
	if action_queue.is_empty():
		return
	# Path was queued as many move actions — undo the whole trailing streak at once.
	var last: Variant = action_queue[action_queue.size() - 1]
	if typeof(last) == TYPE_DICTIONARY and str(last.get("type", "")) == "move":
		while not action_queue.is_empty():
			var a: Variant = action_queue[action_queue.size() - 1]
			if typeof(a) != TYPE_DICTIONARY or str(a.get("type", "")) != "move":
				break
			action_queue.pop_back()
	else:
		action_queue.pop_back()
	_recompute_local_from_queue()


func _commit_end_turn() -> void:
	if _end_turn_sent or not in_battle:
		return
	# Snapshot before rewind — same payload for manual end and timer auto-send.
	var actions: Array = action_queue.duplicate(true)
	_end_turn_sent = true
	_enter_turn()
	if ws != null and ws.is_open():
		ws.send_dict(ZZProtocol.end_turn(actions))


func _process(delta: float) -> void:
	if in_battle:
		_refresh_prop_occlusion()
	else:
		_set_range_overlay(false)
		_set_obstacle_clear(false)
		return
	if _playing_events:
		_set_range_overlay(false)
		return
	if not _resolve_queue.is_empty():
		_pump_resolve_queue()
		return
	# Keep ticking after end_turn so the waiting player still sees remaining time.
	if _deadline_left > 0.0:
		_deadline_left -= delta
		timer_changed.emit(_deadline_left)
	# Auto-flush planned queue near/at zero (and on server turn_timeout).
	if not _end_turn_sent and not input_locked and _deadline_left <= 0.0:
		timer_changed.emit(0.0)
		_commit_end_turn()
	var typing := _is_text_input_focused()
	var want_range := (
		not input_locked
		and not _end_turn_sent
		and not typing
		and Input.is_key_pressed(KEY_CTRL)
	)
	_set_range_overlay(want_range)
	## Space clear-mode is toggle (handled in _unhandled_input); keep off while typing.
	if typing and _obstacle_clear_on:
		_set_obstacle_clear(false)


func _on_message(data: Dictionary) -> void:
	_net.on_message(data)


func _pump_resolve_queue() -> void:
	if _playing_events or _resolve_queue.is_empty():
		return
	var item: Dictionary = _resolve_queue.pop_front()
	_playing_events = true
	_set_locked(true)
	# Deferred so the coroutine is not started from a WS signal stack.
	call_deferred("_run_resolve", item)


func _run_resolve(item: Dictionary) -> void:
	var data: Dictionary = item.get("data", {})
	var kind: String = str(item.get("kind", "state"))
	var events: Array = _as_array(data.get("events", []))
	var incoming_turn := int(data.get("turn", current_turn))
	# Mid-join / disconnect roster sync: same turn, no events — keep local plan.
	var sync_only := (
		kind == "state"
		and in_battle
		and events.is_empty()
		and incoming_turn == current_turn
	)
	if sync_only:
		_apply_state(data.get("state", {}), false, false)
		_playing_events = false
		## Pump locks input for every battle_state. Sync during planning must give HUD back.
		if phase == PHASE_SIMULATION and not _end_turn_sent:
			_set_locked(false)
		## Reach was skipped while _playing_events; restore if still planning.
		_refresh_reach_preview()
		return
	if kind == "state":
		turn_deadline_ms = int(data.get("turn_deadline_ms", 30000))
		if data.has("turn"):
			current_turn = incoming_turn
			turn_changed.emit(current_turn)
	if phase != PHASE_TURN:
		_enter_turn()
	await _play_events(events)
	if kind != "end" and ws != null and ws.is_open():
		ws.send_dict(ZZProtocol.playback_done(incoming_turn))
	if kind == "end":
		in_battle = false
		phase = PHASE_SIMULATION
		_apply_state(data.get("state", {}), false, false)
		timer_changed.emit(0.0)
		battle_ended.emit(str(data.get("winner_id", "")))
	else:
		_apply_state(data.get("state", {}), true, false)
		_start_deadline()
		_enter_simulation()
	## HUD слушает input_lock_changed и смотрит can_simulate().
	## Пока _playing_events, кнопка «Завершить» остаётся выключенной.
	_playing_events = false
	if kind != "end" and in_battle:
		_set_locked(false)
	_refresh_unit_outlines()
	_refresh_reach_preview()


func _apply_battle_start(data: Dictionary) -> void:
	in_battle = true
	your_id = str(data.get("your_id", ""))
	turn_deadline_ms = int(data.get("turn_deadline_ms", 30000))
	_resolve_queue.clear()
	_playing_events = false
	_apply_combat_rules(data.get("rules", {}))
	_apply_state(data.get("state", {}), true, true)
	_start_deadline()
	_enter_simulation()
	_set_locked(false)
	battle_started.emit()


func _apply_combat_rules(rules: Variant) -> void:
	if typeof(rules) != TYPE_DICTIONARY:
		return
	var r: Dictionary = rules
	if r.is_empty():
		return
	ZZLos.apply_rules(r)
	move_cost_stand = ZZLos.rule_i("move_ap_stand")
	move_cost_sit = ZZLos.rule_i("move_ap_sit")
	move_ap_run_frac = ZZLos.rule_f("move_ap_run_frac")
	if move_ap_run_frac <= 0.0:
		move_ap_run_frac = 0.5
	shoot_cost = ZZLos.rule_i("shoot_ap")
	posture_cost = ZZLos.rule_i("posture_ap")
	medkit_cost = ZZLos.rule_i("medkit_ap")
	medkit_heal_min = ZZLos.rule_i("medkit_heal_min")
	medkit_heal_max = ZZLos.rule_i("medkit_heal_max")
	if medkit_heal_max < medkit_heal_min:
		medkit_heal_max = medkit_heal_min
	reload_cost = ZZLos.rule_i("weapon_reload_ap")
	switch_weapon_cost = ZZLos.rule_i("switch_weapon_ap")
	if switch_weapon_cost <= 0:
		switch_weapon_cost = 1
	inventory_ap_cost = ZZLos.rule_i("inventory_ap")
	if inventory_ap_cost <= 0:
		inventory_ap_cost = 2
	var mag := ZZLos.rule_i("weapon_mag_size")
	if mag > 0:
		local_mag_size = mag
	if max_ap <= 0:
		max_ap = ZZLos.compute_max_ap()
	if max_hp <= 0:
		max_hp = ZZLos.compute_max_hp()
	rules_changed.emit()


func _apply_quick_from_payload(data: Dictionary) -> void:
	local_quick = ["", "", "", ""]
	var q: Variant = data.get("quick", [])
	if typeof(q) == TYPE_ARRAY:
		for i in range(mini(4, q.size())):
			local_quick[i] = str(q[i])
	var inv: Variant = data.get("inventory", [])
	if typeof(inv) == TYPE_ARRAY and (not inv.is_empty() or (in_battle and data.has("inventory"))):
		local_inventory = inv
	var eq: Variant = data.get("equipped", {})
	if typeof(eq) == TYPE_DICTIONARY and your_id != "" and players.has(your_id):
		players[your_id]["equipped"] = {
			"primary": str(eq.get("primary", "")),
			"secondary": str(eq.get("secondary", "")),
			"armor": str(eq.get("armor", "")),
		}
		players[your_id]["quick"] = local_quick.duplicate()
	_turn_start_quick = local_quick.duplicate()
	_turn_start_equipped = _local_equipped().duplicate()
	quick_changed.emit()


func stack_qty(item_id: String) -> int:
	var qty := _inventory_stack_qty(item_id)
	if in_battle and phase == PHASE_SIMULATION and item_id != "" and ZZLos.quick_aim(item_id):
		for a in action_queue:
			if typeof(a) == TYPE_DICTIONARY and str(a.get("type", "")) == "throw" and str(a.get("item_id", "")) == item_id:
				qty -= 1
	return maxi(0, qty)


func _inventory_stack_qty(item_id: String) -> int:
	if item_id == "":
		return 0
	for s in local_inventory:
		if typeof(s) == TYPE_DICTIONARY and str(s.get("item_id", "")) == item_id:
			return int(s.get("qty", 0))
	## Medkit qty is also mirrored in local_medkits during battle.
	if str(ZZLos.item_def(item_id).get("type", "")) == "medkit":
		return local_medkits
	return 0


func _apply_local_weapon(pd: Dictionary) -> void:
	if not pd.has("weapon") and not pd.has("weapons"):
		return
	local_weapons.clear()
	var raw_ws: Variant = pd.get("weapons", [])
	if typeof(raw_ws) == TYPE_ARRAY:
		for item in raw_ws:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			## Skip empty wire slots (unequipped → id "").
			if str((item as Dictionary).get("id", "")) == "":
				continue
			local_weapons.append((item as Dictionary).duplicate())
	var w: Variant = pd.get("weapon")
	## Legacy single `weapon` only if it has a real id — never invent a HUD weapon.
	if local_weapons.is_empty() and typeof(w) == TYPE_DICTIONARY and str(w.get("id", "")) != "":
		local_weapons.append((w as Dictionary).duplicate())
	local_active_weapon_idx = clampi(int(pd.get("active_weapon_idx", 0)), 0, maxi(0, local_weapons.size() - 1))
	_turn_start_weapons = []
	for item in local_weapons:
		_turn_start_weapons.append((item as Dictionary).duplicate())
	_turn_start_active_weapon_idx = local_active_weapon_idx
	if typeof(w) != TYPE_DICTIONARY or str(w.get("id", "")) == "":
		if local_active_weapon_idx < local_weapons.size():
			w = local_weapons[local_active_weapon_idx]
		else:
			w = null
	if typeof(w) == TYPE_DICTIONARY and str(w.get("id", "")) != "":
		_apply_active_weapon_stats(w)
		_clamp_fire_mode()
		weapons_changed.emit(local_weapons, local_active_weapon_idx)
		_set_ammo_from_weapon(w)
	else:
		_apply_unarmed_stats()
		local_ammo_in_mag = 0
		local_ammo_reserve = 0
		weapons_changed.emit(local_weapons, local_active_weapon_idx)
		ammo_changed.emit(local_ammo_in_mag, local_ammo_reserve)


func _player_stat(pd: Dictionary, key: String) -> int:
	var fallback := ZZLos.default_stat()
	var st: Variant = pd.get("stats", {})
	if typeof(st) != TYPE_DICTIONARY:
		return fallback
	return int(st.get(key, fallback))


func _evaluate_shot_at(from: Vector2i, shooter_posture: String, target_pd: Dictionary) -> Dictionary:
	var tgt_posture := str(target_pd.get("posture", "stand"))
	if tgt_posture == "":
		tgt_posture = "stand"
	var self_pd: Dictionary = players.get(your_id, {})
	return ZZLos.evaluate_shot(
		grid.walls_dict(),
		grid.wall_objects_dict(),
		from.x, from.y,
		int(target_pd.get("x", 0)), int(target_pd.get("y", 0)),
		shooter_posture,
		tgt_posture,
		_player_stat(self_pd, "accuracy"),
		_player_stat(target_pd, "agility")
	)


func _set_ammo_from_weapon(w: Dictionary) -> void:
	var melee := bool(w.get("melee", false)) or ZZLos.is_melee_weapon(str(w.get("id", "")))
	if melee:
		local_mag_size = 0
	elif w.has("mag_size"):
		local_mag_size = maxi(1, int(w.get("mag_size", local_mag_size)))
	local_ammo_in_mag = int(w.get("ammo_in_mag", local_ammo_in_mag))
	local_ammo_reserve = int(w.get("ammo_reserve", local_ammo_reserve))
	_turn_start_ammo_in_mag = local_ammo_in_mag
	_turn_start_ammo_reserve = local_ammo_reserve
	ammo_changed.emit(local_ammo_in_mag, local_ammo_reserve)


func _apply_ammo_after_event(actor_id: String, e: Dictionary) -> void:
	# Always prefer event fields when present (0 is valid).
	if not e.has("ammo_in_mag_after"):
		return
	var in_mag := int(e.get("ammo_in_mag_after", 0))
	var reserve := int(e.get("ammo_reserve_after", local_ammo_reserve if actor_id == your_id else 0))
	if players.has(actor_id):
		var pd: Dictionary = players[actor_id]
		var w: Variant = pd.get("weapon", {})
		if typeof(w) != TYPE_DICTIONARY:
			w = {}
		w["ammo_in_mag"] = in_mag
		w["ammo_reserve"] = reserve
		pd["weapon"] = w
		players[actor_id] = pd
	if actor_id == your_id:
		local_ammo_in_mag = in_mag
		local_ammo_reserve = reserve
		_turn_start_ammo_in_mag = in_mag
		_turn_start_ammo_reserve = reserve
		ammo_changed.emit(local_ammo_in_mag, local_ammo_reserve)


func _sim_reload_ammo(in_mag: int, reserve: int) -> Vector2i:
	var need := local_mag_size - in_mag
	if need > 0 and reserve > 0:
		var take: int = mini(need, reserve)
		in_mag += take
		reserve -= take
	return Vector2i(in_mag, reserve)


func _refresh_unit_outlines() -> void:
	if grid == null:
		return
	# During turn replay, hide hex rings under units (don't slide them hex-to-hex).
	if phase == PHASE_TURN:
		grid.clear_unit_outlines()
		return
	var enemies: Array = []
	for pid in players.keys():
		if str(pid) == your_id:
			continue
		var pd: Dictionary = players[pid]
		if int(pd.get("hp", 0)) <= 0:
			continue
		enemies.append(Vector2i(int(pd.get("x", -1)), int(pd.get("y", -1))))
	var own := local_pos
	if your_id != "" and players.has(your_id) and int(players[your_id].get("hp", 0)) <= 0:
		own = Vector2i(-1, -1)
	grid.set_unit_outlines(own, enemies)


func _play_events(events: Variant) -> void:
	await _playback.play_events(events)


func _as_array(value: Variant) -> Array:
	if typeof(value) == TYPE_ARRAY:
		return value
	return []


func _present_shot_result_now(e: Dictionary, from: Vector3, defer_death: bool = false) -> void:
	if bool(e.get("hit_wall", false)):
		return
	var target_id := str(e.get("target_id", ""))
	var target: ZZUnitView = unit_nodes.get(target_id)
	if target == null or not is_instance_valid(target):
		return
	var damage := int(e.get("damage", 0))
	var hp_after := int(e.get("hp_after", 0))
	var crit := bool(e.get("crit", false))
	var hits_v: Variant = e.get("hits", [])
	var hits: Array = hits_v if typeof(hits_v) == TYPE_ARRAY else []
	var act_type := str(e.get("type", "shoot"))
	if damage > 0:
		var body_hit := _blood_hit_point(target, from)
		spawn_blood_impact(body_hit, body_hit - from)
		target.prepare_death()
		if act_type == "duplet" or hits.size() <= 1:
			var hdmg := damage
			var hcrit := crit
			if hits.size() == 1 and typeof(hits[0]) == TYPE_DICTIONARY:
				hdmg = int(hits[0].get("damage", damage))
				hcrit = bool(hits[0].get("crit", crit))
			target.apply_hit(hdmg, hp_after, _death_fall_yaw(target_id, target), hcrit)
		else:
			target.apply_hits(hits, hp_after, _death_fall_yaw(target_id, target))
		if hp_after <= 0:
			if defer_death:
				_playback.defer_death(target_id, _death_fall_yaw(target_id, target))
			else:
				target.play_death(_death_fall_yaw(target_id, target))
	else:
		target.apply_miss()
		target.set_hp(hp_after, false)
	if players.has(target_id):
		players[target_id]["hp"] = hp_after
	if target_id == your_id:
		local_hp = hp_after
		hp_changed.emit(local_hp)


func _unit_muzzle(uv: ZZUnitView) -> Vector3:
	if uv != null and is_instance_valid(uv):
		return uv.muzzle_world()
	return Vector3(0.0, ZZUnitView.CAPSULE_HEIGHT * 0.62, 0.0)


func _unit_aim_point(uv: ZZUnitView) -> Vector3:
	return uv.global_position + Vector3(0, uv.model_settings.chest_height(uv.posture), 0)


## Entry wound: chest height, on the side the tracer arrived from.
func _blood_hit_point(target: ZZUnitView, from: Vector3) -> Vector3:
	var chest := _unit_aim_point(target)
	var incoming := chest - from
	incoming.y = 0.0
	if incoming.length_squared() < 0.0001:
		return chest
	return chest - incoming.normalized() * ZZUnitView.CAPSULE_RADIUS


## Tracer flies to the target's chest or to the surface of the obstacle it hits.
func _shot_impact_at(cell: Vector2i, muzzle: Vector3, target_id: String = "", hit_wall: bool = false) -> Vector3:
	var impact := grid.grid_to_world(cell.x, cell.y)
	var target: ZZUnitView = null
	if target_id != "":
		target = unit_nodes.get(target_id) as ZZUnitView
	if target != null and not is_instance_valid(target):
		target = null
	if hit_wall:
		var desired_y := muzzle.y
		if target != null:
			desired_y = _unit_aim_point(target).y
		return grid.obstacle_impact_point(cell.x, cell.y, muzzle, desired_y)
	if target != null:
		return _blood_hit_point(target, muzzle)
	impact.y = impact.y + ZZUnitView.CAPSULE_HEIGHT * 0.62
	return impact


func _pick_unit_cell_at_screen(screen_pos: Vector2) -> Vector2i:
	var pid := _unit_id_at_screen(screen_pos)
	if pid == "" or not players.has(pid):
		return Vector2i(-1, -1)
	var pd: Dictionary = players[pid]
	if int(pd.get("hp", 0)) <= 0:
		return Vector2i(-1, -1)
	return Vector2i(int(pd.get("x", -1)), int(pd.get("y", -1)))


func _unit_id_at_screen(screen_pos: Vector2) -> String:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return ""
	var origin := cam.project_ray_origin(screen_pos)
	var dir := cam.project_ray_normal(screen_pos)
	if dir.length_squared() < 0.0001:
		return ""
	dir = dir.normalized()
	var best_id := ""
	var best_t := INF
	var pick_r := ZZGridView.HEX_SIZE * 0.9
	for pid in unit_nodes.keys():
		var uv: ZZUnitView = unit_nodes[pid]
		if uv == null or not is_instance_valid(uv) or uv.is_dead or uv.is_dying:
			continue
		var pick_h := uv.model_settings.height * 0.85
		var t := _ray_hit_unit_t(origin, dir, uv.global_position, pick_h, pick_r)
		if t >= 0.0 and t < best_t:
			best_t = t
			best_id = str(pid)
	return best_id


func _ray_hit_unit_t(origin: Vector3, dir: Vector3, feet: Vector3, height: float, radius: float) -> float:
	# Closest approach between camera ray and vertical unit axis.
	var axis_b := feet + Vector3(0, maxf(height, 0.5), 0)
	var ray_b := origin + dir * 250.0
	var pts := Geometry3D.get_closest_points_between_segments(origin, ray_b, feet, axis_b)
	if pts.size() < 2:
		return -1.0
	if pts[0].distance_to(pts[1]) > radius:
		return -1.0
	var t := (pts[0] - origin).dot(dir)
	if t < 0.0:
		return -1.0
	return t


func _death_fall_yaw(pid: String, uv: ZZUnitView) -> float:
	if uv == null or not is_instance_valid(uv):
		return NAN
	var current := uv.facing_yaw()
	if grid == null:
		return current
	if _death_corridor_clear(pid, uv, current):
		return current
	var pd: Dictionary = players.get(pid, {})
	var cell := Vector2i(int(pd.get("x", 0)), int(pd.get("y", 0)))
	var origin := grid.grid_to_world(cell.x, cell.y)
	var best_yaw := current
	var best_clear := -1
	var best_turn := INF
	for n in ZZLos.hex_neighbors(cell.x, cell.y):
		var nb: Vector2i = n
		## grid_to_world works off-map too, so edge deaths can fall outward.
		var delta := grid.grid_to_world(nb.x, nb.y) - origin
		delta.y = 0.0
		if delta.length_squared() < 0.0001:
			continue
		var yaw := uv.yaw_for_death_fall(delta)
		var clear_n := _death_corridor_clear_count(pid, uv, yaw)
		var turn := absf(wrapf(yaw - current, -PI, PI))
		if clear_n > best_clear or (clear_n == best_clear and turn < best_turn):
			best_clear = clear_n
			best_turn = turn
			best_yaw = yaw
	return best_yaw


func _death_corridor_clear(pid: String, uv: ZZUnitView, yaw: float) -> bool:
	return _death_corridor_clear_count(pid, uv, yaw) >= _death_corridor_checks()


func _death_corridor_samples() -> int:
	return 5


func _death_corridor_checks() -> int:
	return _death_corridor_samples() * 3


func _death_corridor_clear_count(pid: String, uv: ZZUnitView, yaw: float) -> int:
	var pd: Dictionary = players.get(pid, {})
	var cell := Vector2i(int(pd.get("x", 0)), int(pd.get("y", 0)))
	var origin := grid.grid_to_world(cell.x, cell.y)
	var fall := uv.death_fall_dir_world(yaw)
	if fall.length_squared() < 0.0001:
		return 0
	fall = fall.normalized()
	var side := Vector3(-fall.z, 0.0, fall.x)
	var clear_n := 0
	var samples := _death_corridor_samples()
	var reach := uv.death_fall_reach()
	for i in samples:
		var dist := reach * float(i + 1) / float(samples)
		for lat in [-0.38, 0.0, 0.38]:
			var at := origin + fall * dist + side * float(lat)
			if _death_point_clear(pid, cell, at):
				clear_n += 1
	return clear_n


func _death_point_clear(pid: String, cell: Vector2i, at: Vector3) -> bool:
	var hit := grid.world_to_grid(at)
	var center := grid.grid_to_world(hit.x, hit.y)
	var flat := Vector2(at.x - center.x, at.z - center.z).length()
	## Off the slab: empty space, not an object.
	if flat > ZZGridView.HEX_SIZE:
		return true
	if hit == cell:
		return true
	if grid.has_wall(hit.x, hit.y) or _hex_has_other_unit(pid, hit):
		return false
	return true


func _hex_has_other_unit(pid: String, cell: Vector2i) -> bool:
	for other_id in players.keys():
		if str(other_id) == pid:
			continue
		var od: Dictionary = players[other_id]
		if int(od.get("x", -1)) == cell.x and int(od.get("y", -1)) == cell.y:
			return true
	return false


func _fly_projectile(from: Vector3, to: Vector3, _tint: Color, preview: bool = false) -> void:
	var bolt: Node3D = ProjectileBoltScript.new()
	bolt.set_meta("zz_preview", preview)
	bolt.set("tint", Color(1.0, 0.97, 0.92, 0.78))
	units_root.add_child(bolt)
	var start := from
	var end := to
	if start.y < 0.12:
		start.y = 0.12
	## The node is the tail. Stop early so the head, not the tail, arrives at `end`.
	var delta := end - start
	var dist := delta.length()
	var length := minf(ZZProjectileBolt.TRACER_SIZE.z, maxf(dist, 0.05))
	if bolt.has_method("set_streak_length"):
		bolt.set_streak_length(length)
	var stop := end
	if dist > length:
		stop = start + delta * ((dist - length) / dist)
	bolt.global_position = start
	bolt.aim_at(end)
	var tw := units_root.create_tween()
	tw.tween_property(bolt, "global_position", stop, PROJECTILE_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw.finished
	if is_instance_valid(bolt):
		bolt.queue_free()


func _preview_shoot(target_id: String, outcome: Dictionary, action: String = "shoot", rounds: int = 1) -> void:
	if phase != PHASE_SIMULATION:
		return
	var actor: ZZUnitView = unit_nodes.get(your_id)
	var target: ZZUnitView = unit_nodes.get(target_id)
	if actor == null or target == null:
		return
	if not is_instance_valid(actor) or not is_instance_valid(target):
		return
	var hit_wall := bool(outcome.get("blocked", false))
	var impact_cell := Vector2i(int(players.get(target_id, {}).get("x", 0)), int(players.get(target_id, {}).get("y", 0)))
	if hit_wall:
		impact_cell = outcome.get("wall", Vector2i.ZERO)
	actor.face_world(grid.grid_to_world(impact_cell.x, impact_cell.y))
	var attack_weapon := str(_active_weapon_dict().get("id", ""))
	if attack_weapon == "unarmed" or attack_weapon == "knife":
		var expected_weapon := "" if attack_weapon == "unarmed" else "knife"
		if actor.held_weapon != expected_weapon:
			actor.set_held_weapon(expected_weapon)
		actor.play_punch()
		await get_tree().create_timer(ZZUnitView.PUNCH_IMPACT_TIME).timeout
		if phase != PHASE_SIMULATION or not is_instance_valid(actor):
			return
		var punch_dist := ZZLos.hex_distance(local_pos.x, local_pos.y, int(players.get(target_id, {}).get("x", 0)), int(players.get(target_id, {}).get("y", 0)))
		if not hit_wall and punch_dist <= int(_active_weapon_dict().get("range", 1)) and is_instance_valid(target) and not target.is_dead and not target.is_dying:
			target.flash_hit()
		return
	actor.play_fire()
	await ZZUnitView.wait_fire_aim(actor)
	if phase != PHASE_SIMULATION or not is_instance_valid(actor) or not actor.is_inside_tree():
		return
	var muzzle := _unit_muzzle(actor)
	var tracer_end := _shot_impact_at(impact_cell, muzzle, target_id, hit_wall)
	actor.play_muzzle_flash(action, true, units_root)
	if rounds > 1:
		_preview_remaining_muzzle_flashes(actor, action, rounds)
	await _fly_projectile(muzzle, tracer_end, actor.color, true)
	if hit_wall:
		_wall_burst_at(tracer_end, tracer_end - muzzle, true, impact_cell)
		return
	if phase == PHASE_SIMULATION and is_instance_valid(target) and not target.is_dead and not target.is_dying:
		target.flash_hit()


func _preview_remaining_muzzle_flashes(actor: ZZUnitView, action: String, rounds: int) -> void:
	var gap := 0.075 if action == "burst" else 0.04
	var initial := actor._muzzle_fx
	var weapon := actor.held_weapon
	for i in range(1, rounds):
		await get_tree().create_timer(gap).timeout
		if not is_instance_valid(actor) or not actor.is_inside_tree() or phase != PHASE_SIMULATION:
			return
		if not is_instance_valid(initial) or initial.is_queued_for_deletion():
			return
		if actor._muzzle_fx != initial or actor.held_weapon != weapon:
			return
		actor.play_muzzle_flash(action, true, units_root)


func spawn_blood_impact(hit_pos: Vector3, shot_dir: Vector3) -> void:
	if units_root == null:
		return
	var fx: Node3D = BloodImpactScene.instantiate()
	units_root.add_child(fx)
	fx.play(hit_pos, shot_dir)


func _wall_burst_at(world_pos: Vector3, shot_dir: Vector3, preview: bool = false, cell: Vector2i = Vector2i(-1, -1)) -> void:
	if units_root == null:
		return
	var fx: Node3D = WallImpactScene.instantiate()
	if preview:
		fx.set_meta("zz_preview", true)
	units_root.add_child(fx)
	var tint := Color(0.72, 0.70, 0.66)
	if grid != null and cell.x >= 0 and cell.y >= 0:
		tint = grid.obstacle_impact_color(cell.x, cell.y)
	fx.play(world_pos, shot_dir, tint)


func _clear_preview_projectiles() -> void:
	if units_root == null:
		return
	for child in units_root.get_children():
		if child.has_meta("zz_preview") and bool(child.get_meta("zz_preview")):
			child.queue_free()


func _apply_map_size_from_state(st: Dictionary) -> void:
	if grid == null:
		return
	if not st.has("grid_w") and not st.has("grid"):
		return
	var cols := int(st.get("grid_w", st.get("grid", 0)))
	var rows := int(st.get("grid_h", 0))
	# Legacy square payload: only `grid` set.
	if not st.has("grid_h") and st.has("grid") and not st.has("grid_w"):
		rows = cols
	if cols < 1 or rows < 1:
		return
	grid.set_map_size(cols, rows)


func _apply_state(state: Variant, reset_queue: bool, snap_positions: bool) -> void:
	if typeof(state) != TYPE_DICTIONARY:
		return
	var st: Dictionary = state
	_apply_map_size_from_state(st)
	if st.has("rules"):
		_apply_combat_rules(st.get("rules", {}))
	if st.has("turn"):
		current_turn = int(st.get("turn"))
		turn_changed.emit(current_turn)
	if st.has("walls"):
		grid.set_walls(st.get("walls", []))
	if reset_queue:
		action_queue.clear()
		_emit_history()
	players.clear()
	var list: Array = st.get("players", [])
	var seen: Dictionary = {}
	var idx := 0
	for p0 in list:
		if typeof(p0) != TYPE_DICTIONARY:
			continue
		var pd0: Dictionary = p0
		var pid0 := str(pd0.get("id", ""))
		if pid0 != "":
			players[pid0] = pd0
	for p in list:
		if typeof(p) != TYPE_DICTIONARY:
			continue
		var pd: Dictionary = p
		var pid := str(pd.get("id", ""))
		seen[pid] = true
		players[pid] = pd
		_ensure_unit(pid, str(pd.get("nick", "?")), idx, str(pd.get("model_id", "")))
		var uv: ZZUnitView = unit_nodes[pid]
		if pd.has("max_hp"):
			uv.set_max_hp(maxi(1, int(pd.get("max_hp", 100))))
		var hp_val := int(pd.get("hp", 0))
		var gx := int(pd.get("x", 0))
		var gy := int(pd.get("y", 0))
		if uv.is_dead or uv.is_dying:
			uv.set_hp(hp_val, false)
		elif hp_val <= 0:
			## Place the corpse on its hex before the side fall.
			uv.snap_to(grid.grid_to_world(gx, gy))
			uv.prepare_death()
			uv.set_hp(hp_val, snap_positions, _death_fall_yaw(pid, uv))
		else:
			uv.set_hp(hp_val, snap_positions)
		var posture := str(pd.get("posture", "stand"))
		if posture == "":
			posture = "stand"
		uv.set_posture(posture)
		_sync_unit_held_weapon(pid)
		## Level in nick for enemies only.
		if pid != your_id:
			uv.set_level(maxi(1, int(pd.get("level", 1))))
		else:
			uv.set_level(0)
		if not uv.is_dead and not uv.is_dying and not uv.is_moving:
			uv.snap_to(grid.grid_to_world(gx, gy))
		if pid == your_id:
			local_ap = int(pd.get("ap", 0))
			if pd.has("max_ap"):
				max_ap = maxi(1, int(pd.get("max_ap", max_ap)))
			local_hp = hp_val
			local_medkits = int(pd.get("medkits", 0))
			if pd.has("max_hp"):
				max_hp = maxi(1, int(pd.get("max_hp", max_hp)))
				uv.set_max_hp(max_hp)
			else:
				max_hp = maxi(uv.max_hp, local_hp)
			local_pos = Vector2i(gx, gy)
			local_posture = posture
			_turn_start_pos = local_pos
			_turn_start_yaw = uv.facing_yaw()
			_turn_start_ap = local_ap
			_turn_start_posture = local_posture
			_turn_start_medkits = local_medkits
			_apply_local_weapon(pd)
			_sync_unit_held_weapon(your_id)
			_apply_quick_from_payload(pd)
			ap_changed.emit(local_ap)
			hp_changed.emit(local_hp)
			medkits_changed.emit(local_medkits)
		idx += 1
	for pid in unit_nodes.keys():
		if seen.has(pid):
			continue
		var orphan: Node = unit_nodes[pid]
		unit_nodes.erase(pid)
		if is_instance_valid(orphan):
			orphan.queue_free()
	_refresh_unit_outlines()
	_refresh_reach_preview()


func _cancel_local_path_preview() -> void:
	_local_path_gen += 1


func _rewind_local_to_turn_start() -> void:
	_cancel_local_path_preview()
	_clear_preview_projectiles()
	local_pos = _turn_start_pos
	local_posture = _turn_start_posture
	if unit_nodes.has(your_id):
		var uv: ZZUnitView = unit_nodes[your_id]
		if uv != null and is_instance_valid(uv) and not uv.is_dead:
			uv.snap_to(grid.grid_to_world(_turn_start_pos.x, _turn_start_pos.y))
			uv.set_facing_yaw(_turn_start_yaw)
			uv.set_posture(_turn_start_posture)
			_sync_unit_held_weapon(your_id)
	if grid != null:
		grid.set_highlight(Vector2i(-1, -1))
	_clear_hover_path()
	_refresh_reach_preview()


func clear_battle_visuals() -> void:
	cancel_quick_aim()
	if is_inside_tree():
		for fx in get_tree().get_nodes_in_group("grenade_fx"):
			fx.queue_free()
	_resolve_queue.clear()
	_playing_events = false
	phase = PHASE_SIMULATION
	action_queue.clear()
	players.clear()
	local_posture = "stand"
	_emit_history()
	_clear_preview_projectiles()
	for pid in unit_nodes.keys():
		var uv: Node = unit_nodes[pid]
		if is_instance_valid(uv):
			if uv is ZZUnitView and is_instance_valid(uv._muzzle_fx):
				uv._muzzle_fx.queue_free()
			uv.queue_free()
	unit_nodes.clear()
	_range_overlay_on = false
	_obstacle_clear_on = false
	if grid != null:
		grid.set_highlight(Vector2i(-1, -1))
		grid.clear_obstacle_clear()
		grid.clear_walls()
		grid.clear_unit_outlines()
		grid.clear_reach_preview()
		grid.clear_range_preview()
	_clear_hover_path()
	_clear_aim_previews()


func _held_weapon_id_from_player(pd: Dictionary) -> String:
	var weapons: Variant = pd.get("weapons", [])
	var idx := int(pd.get("active_weapon_idx", 0))
	if typeof(weapons) == TYPE_ARRAY and idx >= 0 and idx < weapons.size() and typeof(weapons[idx]) == TYPE_DICTIONARY:
		var listed := str(weapons[idx].get("id", ""))
		if listed != "":
			return listed
	var weapon: Variant = pd.get("weapon", {})
	if typeof(weapon) == TYPE_DICTIONARY:
		return str(weapon.get("id", ""))
	return ""


func _local_held_weapon_id() -> String:
	if local_active_weapon_idx >= 0 and local_active_weapon_idx < local_weapons.size():
		if typeof(local_weapons[local_active_weapon_idx]) == TYPE_DICTIONARY:
			return str(local_weapons[local_active_weapon_idx].get("id", ""))
	if local_weapons.is_empty():
		for a in action_queue:
			if typeof(a) == TYPE_DICTIONARY and str((a as Dictionary).get("type", "")) == "unequip":
				return ""
	if your_id != "" and players.has(your_id) and typeof(players[your_id]) == TYPE_DICTIONARY:
		return _held_weapon_id_from_player(players[your_id])
	return ""


func _sync_unit_held_weapon(pid: String) -> void:
	if pid == "" or not unit_nodes.has(pid):
		return
	var uv: ZZUnitView = unit_nodes[pid]
	if uv == null or not is_instance_valid(uv):
		return
	var weapon_id := ""
	if pid == your_id:
		weapon_id = _local_held_weapon_id()
	elif players.has(pid) and typeof(players[pid]) == TYPE_DICTIONARY:
		weapon_id = _held_weapon_id_from_player(players[pid])
	uv.set_held_weapon(weapon_id)


func _ensure_unit(pid: String, nick: String, idx: int, model_id: String = "") -> void:
	if unit_nodes.has(pid):
		return
	var uv := ZZUnitView.new()
	if model_id != "":
		uv.model_id = model_id
	units_root.add_child(uv)
	var color: Color = _colors[idx % _colors.size()]
	uv.setup(pid, nick, color)
	unit_nodes[pid] = uv
	if phase == PHASE_TURN:
		uv.claim_motion(ZZUnitView.MOTION_TURN)
	elif pid == your_id:
		uv.claim_motion(ZZUnitView.MOTION_SIM)
	else:
		uv.claim_motion(ZZUnitView.MOTION_NONE)
	_sync_unit_held_weapon(pid)


func _start_deadline() -> void:
	_end_turn_sent = false
	_deadline_left = float(turn_deadline_ms) / 1000.0
	timer_changed.emit(_deadline_left)


func _set_locked(locked: bool) -> void:
	input_locked = locked
	input_lock_changed.emit(locked)
	if locked:
		cancel_quick_aim()
		_clear_hover_path()
		_clear_aim_previews()
	_refresh_reach_preview()


func can_quick_aim(item_id: String) -> bool:
	if not can_simulate() or item_id == "" or not local_quick.has(item_id):
		return false
	if not ZZLos.quick_aim(item_id):
		return false
	## Сейчас прицельный быстрый слот бросает гранату. Другие метательные предметы
	## подключаются сюда тем же параметром quick_aim.
	if str(ZZLos.item_def(item_id).get("type", "")) != "grenade":
		return false
	var p: Dictionary = GrenadePreviewScript.params(item_id)
	var cost := int(p.get("use_ap", 0))
	var me: Dictionary = players.get(your_id, {})
	if int(me.get("level", 1)) < int(p.get("min_level", 1)):
		return false
	var rise := posture_cost if local_posture == "cover" else 0
	return cost > 0 and stack_qty(item_id) > 0 and local_ap >= cost + rise


func toggle_quick_aim(item_id: String) -> void:
	if quick_aim_id == item_id and item_id != "":
		cancel_quick_aim()
		return
	if not can_quick_aim(item_id):
		return
	quick_aim_id = item_id
	_clear_hover_path()
	_clear_aim_previews()
	if grid != null:
		var g := grid.hovered_cell()
		if ZZGridView.in_bounds(g):
			_show_quick_aim_preview(g)
	quick_changed.emit()


func cancel_quick_aim() -> void:
	var was_active := quick_aim_id != ""
	quick_aim_id = ""
	if _grenade_preview != null and is_instance_valid(_grenade_preview):
		_grenade_preview.clear()
	if was_active:
		quick_changed.emit()


func sync_quick_aim() -> void:
	if quick_aim_id != "" and not can_quick_aim(quick_aim_id):
		cancel_quick_aim()


func _show_quick_aim_preview(g: Vector2i) -> void:
	if grid == null or quick_aim_id == "":
		return
	if str(ZZLos.item_def(quick_aim_id).get("type", "")) != "grenade":
		return
	if _grenade_preview == null or not is_instance_valid(_grenade_preview):
		_grenade_preview = GrenadePreviewScript.new()
		_grenade_preview.grid = grid
		grid.add_child(_grenade_preview)
	if not ZZGridView.in_bounds(g):
		_grenade_preview.clear()
		return
	var start := grid.to_global(grid.grid_to_world(local_pos.x, local_pos.y)) + Vector3(0, 1.5, 0)
	var me: Dictionary = players.get(your_id, {})
	_grenade_preview.show_preview(quick_aim_id, local_pos, g, _player_stat(me, "accuracy"), start, can_quick_aim(quick_aim_id))


func _queue_quick_aim(g: Vector2i) -> void:
	if not ZZGridView.in_bounds(g) or not can_quick_aim(quick_aim_id):
		return
	if str(ZZLos.item_def(quick_aim_id).get("type", "")) != "grenade":
		return
	var item_id := quick_aim_id
	var cost := int(GrenadePreviewScript.params(item_id).get("use_ap", 0))
	if local_posture == "cover":
		action_queue.append(ZZProtocol.posture_action("sit"))
		local_ap -= posture_cost
		local_posture = "sit"
		_apply_local_posture_visual()
	var act := ZZProtocol.throw_action(item_id, g.x, g.y, _enemy_id_at(g))
	action_queue.append(act)
	local_ap -= cost
	if unit_nodes.has(your_id):
		var uv: ZZUnitView = unit_nodes[your_id]
		if uv != null and is_instance_valid(uv) and g != local_pos:
			uv.face_world(grid.grid_to_world(g.x, g.y))
	if not can_quick_aim(item_id):
		cancel_quick_aim()
	ap_changed.emit(local_ap)
	quick_changed.emit()
	_emit_history()
	if quick_aim_id != "" and grid != null:
		_show_quick_aim_preview(grid.hovered_cell())


func _consume_grenade_visual(item_id: String, remaining: int) -> void:
	var next: Array = []
	for s in local_inventory:
		if typeof(s) == TYPE_DICTIONARY and str(s.get("item_id", "")) == item_id:
			if remaining > 0:
				var copy: Dictionary = s.duplicate()
				copy["qty"] = remaining
				next.append(copy)
		else:
			next.append(s)
	local_inventory = next
	if players.has(your_id):
		players[your_id]["inventory"] = next
	quick_changed.emit()


func _on_tile_hovered(g: Vector2i) -> void:
	if not in_battle or phase == PHASE_TURN:
		_clear_hover_path()
		_clear_aim_previews()
		return
	## After end_turn input is locked — still show dossier on enemy hover (no aim/path).
	if input_locked:
		_clear_hover_path()
		_clear_aim_previews(false)
		if not _try_show_enemy_dossier(g):
			enemy_dossier_changed.emit({})
		return
	if quick_aim_id != "":
		_clear_hover_path()
		_clear_aim_previews()
		_show_quick_aim_preview(g)
		return
	if _try_show_enemy_aim(g):
		_clear_hover_path()
		return
	_clear_aim_previews()
	_update_path_preview(g)


func _clear_aim_previews(clear_dossier: bool = true) -> void:
	for pid in unit_nodes.keys():
		var uv: ZZUnitView = unit_nodes[pid]
		if uv != null and is_instance_valid(uv):
			uv.clear_aim_preview()
	if clear_dossier:
		enemy_dossier_changed.emit({})


func _enemy_id_at(g: Vector2i) -> String:
	if g.x < 0:
		return ""
	for pid in players.keys():
		if pid == your_id:
			continue
		var pd: Dictionary = players[pid]
		if int(pd.get("hp", 0)) <= 0:
			continue
		if int(pd.get("x", -1)) == g.x and int(pd.get("y", -1)) == g.y:
			return pid
	return ""


func _dossier_anchor(uv: ZZUnitView) -> Vector3:
	return uv.global_position + Vector3(0, uv.model_settings.height * 0.55, 0)


func _try_show_enemy_dossier(g: Vector2i) -> bool:
	var target_id := _enemy_id_at(g)
	if target_id == "":
		return false
	var uv: ZZUnitView = unit_nodes.get(target_id)
	if uv == null or not is_instance_valid(uv):
		return true
	var pd2: Dictionary = players.get(target_id, {})
	var world_pos := _dossier_anchor(uv)
	var shooter_pos := world_pos
	var self_uv: ZZUnitView = unit_nodes.get(your_id)
	if self_uv != null and is_instance_valid(self_uv):
		shooter_pos = _dossier_anchor(self_uv)
	enemy_dossier_changed.emit({
		"player": pd2,
		"world_pos": world_pos,
		"shooter_world_pos": shooter_pos,
	})
	return true


func _try_show_enemy_aim(g: Vector2i) -> bool:
	var target_id := _enemy_id_at(g)
	if target_id == "":
		return false
	_clear_aim_previews(false)
	var uv: ZZUnitView = unit_nodes.get(target_id)
	if uv == null or not is_instance_valid(uv):
		return true
	var pd2: Dictionary = players.get(target_id, {})
	## Aim as sit if rising from cover (same as auto-queue).
	var aim_posture := local_posture
	var rise_cost := 0
	if local_posture == "cover":
		aim_posture = "sit"
		rise_cost = posture_cost
	var outcome := _evaluate_shot_at(local_pos, aim_posture, pd2)
	var blocked := bool(outcome.get("blocked", false))
	var tx := int(pd2.get("x", 0))
	var ty := int(pd2.get("y", 0))
	var dist := ZZLos.hex_distance(local_pos.x, local_pos.y, tx, ty)
	var melee := _active_weapon_melee()
	var wr := int(_active_weapon_dict().get("range", ZZLos.weapon_range()))
	var melee_reach := (not melee) or dist <= maxi(1, wr)
	## Melee out of reach still aimable (target may close); firearms need LOS/AP only.
	var can_fire_pose := ZZLos.can_shoot_from(local_posture) or local_posture == "cover"
	var fire_ap := shoot_cost
	if fire_mode == "burst":
		fire_ap = int(_active_weapon_dict().get("burst_ap", 0))
	elif fire_mode == "duplet":
		fire_ap = int(_active_weapon_dict().get("duplet_ap", 0))
	var mag_ok := true
	if fire_mode == "burst" and not melee:
		var need := maxi(1, int(_active_weapon_dict().get("burst_size", 3)))
		mag_ok = local_ammo_in_mag >= need
	var can_shoot := can_fire_pose and fire_ap > 0 and local_ap >= fire_ap + rise_cost and not blocked and mag_ok
	var chance := float(outcome.get("chance", 0.0))
	if fire_mode == "burst" and not blocked:
		chance = maxf(0.0, chance - ZZLos.rule_f("burst_hit_penalty"))
	## Like 2d: chance label only — no aim ray / reticle.
	uv.set_aim_preview({
		"blocked": blocked,
		"chance": chance,
		"can_shoot": can_shoot,
		"melee_reach": melee_reach,
	})
	_try_show_enemy_dossier(g)
	return true


func _occupied_keys_except_self() -> Dictionary:
	var blocked: Dictionary = {}
	for pid in players.keys():
		if pid == your_id:
			continue
		var pd: Dictionary = players[pid]
		if int(pd.get("hp", 0)) <= 0:
			continue
		blocked[ZZLos.wall_key(int(pd.get("x", 0)), int(pd.get("y", 0)))] = true
	return blocked


func _path_preview_steps() -> int:
	# Search horizon ×2 max AP so hover can target farther cells; draw only affordable prefix.
	# Run: ~2 hexes per AP → horizon scales with 1/frac.
	if local_posture == "run" and move_ap_run_frac > 0.0:
		return maxi(1, int(ceil(float(max_ap) / move_ap_run_frac * 2.0)))
	return maxi(1, int(ceil(float(max_ap) * 2.0)))


func _path_to(g: Vector2i) -> Dictionary:
	if local_posture == "cover":
		return {"path": [], "ap": 0, "affordable_steps": 0}
	var step := _move_cost_for(local_posture)
	var frac := 0.0
	if local_posture == "run":
		frac = move_ap_run_frac
		step = 1
	elif step <= 0:
		return {"path": [], "ap": 0, "affordable_steps": 0}
	# budget_ap = remaining AP (affordable prefix); max_steps = 2 × max_ap pool.
	var streak := _run_streak_in_queue() if local_posture == "run" else 0
	return ZZPathfind.find_path(
		local_pos, g, grid.walls_dict(), _occupied_keys_except_self(),
		step, local_ap, ZZGridView.GRID_COLS, ZZGridView.GRID_ROWS, _path_preview_steps(), frac, streak
	)


func _refresh_reach_preview() -> void:
	if grid == null:
		return
	if not can_simulate():
		grid.clear_reach_preview()
		return
	if local_posture == "cover" or local_ap <= 0:
		grid.clear_reach_preview()
		return
	var step := _move_cost_for(local_posture)
	var frac := 0.0
	if local_posture == "run":
		frac = move_ap_run_frac
		step = 1
	elif step <= 0:
		grid.clear_reach_preview()
		return
	var streak := _run_streak_in_queue() if local_posture == "run" else 0
	var cells := ZZPathfind.reachable_cells(
		local_pos, grid.walls_dict(), _occupied_keys_except_self(),
		step, local_ap, ZZGridView.GRID_COLS, ZZGridView.GRID_ROWS, frac, streak
	)
	grid.set_reach_preview(cells)
	if _range_overlay_on:
		_refresh_range_preview()


func _is_text_input_focused() -> bool:
	var fo := get_viewport().gui_get_focus_owner()
	return fo is LineEdit or fo is TextEdit


func _refresh_prop_occlusion() -> void:
	if grid == null:
		return
	var cam := get_viewport().get_camera_3d()
	var feet: Array = []
	for pid in unit_nodes.keys():
		var uv: ZZUnitView = unit_nodes[pid]
		if uv == null or not is_instance_valid(uv) or uv.is_dead or uv.is_dying:
			continue
		feet.append(uv.global_position)
	grid.update_occlusion_fade(cam, feet)


func _unhandled_input(event: InputEvent) -> void:
	if not in_battle:
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if _is_text_input_focused():
		return
	match event.keycode:
		KEY_ESCAPE:
			if quick_aim_id != "":
				cancel_quick_aim()
				get_viewport().set_input_as_handled()
		KEY_SPACE:
			_set_obstacle_clear(not _obstacle_clear_on)
			get_viewport().set_input_as_handled()
		KEY_R:
			request_undo()
			get_viewport().set_input_as_handled()


func _set_obstacle_clear(on: bool) -> void:
	if on == _obstacle_clear_on:
		return
	_obstacle_clear_on = on
	if grid != null:
		grid.set_obstacle_clear(on)


func _set_range_overlay(on: bool) -> void:
	if on == _range_overlay_on:
		return
	_range_overlay_on = on
	if on:
		_refresh_range_preview()
	elif grid != null:
		grid.clear_range_preview()


func _refresh_range_preview() -> void:
	if grid == null or not _range_overlay_on:
		return
	if not can_simulate():
		grid.clear_range_preview()
		return
	var wr := int(_active_weapon_dict().get("range", 0))
	if wr <= 0:
		wr = ZZLos.weapon_range()
	if wr <= 0:
		grid.clear_range_preview()
		return
	var cells: Array = []
	var cols := ZZGridView.GRID_COLS
	var rows := ZZGridView.GRID_ROWS
	for y in rows:
		for x in cols:
			var d := ZZLos.hex_distance(local_pos.x, local_pos.y, x, y)
			if d >= 1 and d <= wr:
				cells.append(Vector2i(x, y))
	grid.set_range_preview(cells)


func _clear_hover_path() -> void:
	_hover_path.clear()
	_hover_path_ap = 0
	_hover_affordable_steps = 0
	if grid != null:
		grid.clear_path_preview()


func _update_path_preview(g: Vector2i) -> void:
	if grid == null:
		return
	if g.x < 0 or g == local_pos:
		_clear_hover_path()
		return
	var result := _path_to(g)
	var path: Array = result.get("path", [])
	var ap_cost := int(result.get("ap", 0))
	var affordable := int(result.get("affordable_steps", 0))
	if path.is_empty():
		_clear_hover_path()
		return
	_hover_path = path.duplicate()
	_hover_path_ap = ap_cost
	_hover_affordable_steps = affordable
	var draw_cells: Array = [local_pos]
	draw_cells.append_array(_hover_path)
	var affordable_ap := ap_cost
	if affordable < _hover_path.size():
		if local_posture == "run":
			affordable_ap = ZZPathfind.run_extra_ap(_run_streak_in_queue(), affordable)
		else:
			affordable_ap = affordable * _move_cost_for(local_posture)
	grid.set_path_preview(draw_cells, ap_cost, affordable, affordable_ap)


func _on_tile_clicked(g: Vector2i) -> void:
	if not can_simulate():
		return
	if quick_aim_id != "":
		_queue_quick_aim(g)
		return
	for pid in players.keys():
		var pd: Dictionary = players[pid]
		if int(pd.get("x", -1)) == g.x and int(pd.get("y", -1)) == g.y and pid != your_id:
			_queue_shoot(pid)
			return
	# Click any cell on the previewed path (or a freshly reachable target):
	# enqueue one move action per hex under the hood.
	_queue_path_or_move(g)


func _move_cost_for(posture: String) -> int:
	if posture == "sit":
		return move_cost_sit
	if posture == "cover":
		return 0
	if posture == "run":
		return 1 # odd-step; even free — use _run_step_cost / path ceil
	return move_cost_stand


func _run_step_cost(streak: int) -> int:
	# 1-based next step: odd pay 1, even free (matches server NextMoveAPCost).
	if (streak + 1) % 2 == 1:
		return 1
	return 0


func _run_streak_in_queue() -> int:
	return _plan.streak_of(action_queue, _turn_start_posture)


func _path_steps_to_click(g: Vector2i) -> Array:
	# Prefer truncating the current hover path if the click is on it.
	if not _hover_path.is_empty():
		for i in range(_hover_path.size()):
			var cell: Vector2i = _hover_path[i]
			if cell == g:
				# Queue at most the green (affordable) prefix toward the click.
				var until := mini(i + 1, _hover_affordable_steps)
				if until <= 0:
					return []
				return _hover_path.slice(0, until)
	var result := _path_to(g)
	var path: Array = result.get("path", [])
	var affordable := int(result.get("affordable_steps", 0))
	if affordable <= 0:
		return []
	if path.size() > affordable:
		return path.slice(0, affordable)
	return path


func _queue_path_or_move(g: Vector2i) -> void:
	var path: Array = _path_steps_to_click(g)
	if path.is_empty():
		return
	if local_posture == "cover":
		return
	var run := local_posture == "run"
	var step_cost := _move_cost_for(local_posture)
	if not run and step_cost <= 0:
		return
	var moved_cells: Array = []
	var prev := local_pos
	var streak := _run_streak_in_queue() if run else 0
	for step in path:
		var cell: Vector2i = step
		if not ZZLos.is_hex_neighbor(prev.x, prev.y, cell.x, cell.y):
			break
		if grid.has_wall(cell.x, cell.y):
			break
		var cost := _run_step_cost(streak) if run else step_cost
		if local_ap < cost:
			break
		# One ActionMove per hex — server resolves them as a chain.
		action_queue.append(ZZProtocol.move_action(cell.x, cell.y))
		local_ap -= cost
		if run:
			streak += 1
		prev = cell
		local_pos = cell
		moved_cells.append(cell)
	if moved_cells.is_empty():
		return
	ap_changed.emit(local_ap)
	grid.set_highlight(local_pos)
	_refresh_unit_outlines()
	_emit_history()
	_clear_hover_path()
	if unit_nodes.has(your_id):
		_animate_local_path(moved_cells)


func _animate_local_path(cells: Array) -> void:
	var uv: ZZUnitView = unit_nodes.get(your_id)
	if uv == null or not is_instance_valid(uv):
		return
	if phase != PHASE_SIMULATION:
		return
	_local_path_gen += 1
	var gen := _local_path_gen
	uv.claim_motion(ZZUnitView.MOTION_SIM)
	# Local plan preview — silent; SFX only during turn resolve playback.
	for i in range(cells.size()):
		if gen != _local_path_gen or phase != PHASE_SIMULATION:
			return
		var g: Vector2i = cells[i]
		var stop_at_end := i == cells.size() - 1
		await uv.animate_move_to(grid.grid_to_world(g.x, g.y), false, stop_at_end, ZZUnitView.MOTION_SIM)
		if gen != _local_path_gen or phase != PHASE_SIMULATION:
			return


func _queue_shoot(target_id: String) -> void:
	## From cover: auto sit (+posture AP) then fire. Server still rejects naked shoot-from-cover.
	var rise_from_cover := local_posture == "cover"
	if not ZZLos.can_shoot_from(local_posture) and not rise_from_cover:
		return
	_clamp_fire_mode()
	var w := _active_weapon_dict()
	var melee := _active_weapon_melee()
	var mode := fire_mode
	var ap_cost := shoot_cost
	var rounds := 1
	if mode == "burst":
		ap_cost = int(w.get("burst_ap", 0))
		rounds = maxi(1, int(w.get("burst_size", 3)))
		if not melee and local_ammo_in_mag < rounds:
			return
		if ap_cost <= 0 or rounds < 1:
			return
	elif mode == "duplet":
		ap_cost = int(w.get("duplet_ap", 0))
		rounds = 2
		if ap_cost <= 0 or (not melee and local_ammo_in_mag < 2):
			return
	elif shoot_cost <= 0:
		return
	var rise_cost := posture_cost if rise_from_cover else 0
	if local_ap < rise_cost + ap_cost:
		return
	if not melee and local_ammo_in_mag < rounds:
		return
	if rise_from_cover:
		action_queue.append(ZZProtocol.posture_action("sit"))
		local_ap -= rise_cost
		local_posture = "sit"
		_apply_local_posture_visual()
	var pd: Dictionary = players.get(target_id, {})
	## Melee: plan even out of range — target may walk in; OOR at resolve still spends AP.
	var outcome := _evaluate_shot_at(local_pos, local_posture, pd)
	match mode:
		"burst":
			action_queue.append(ZZProtocol.burst_action(target_id))
		"duplet":
			action_queue.append(ZZProtocol.duplet_action(target_id))
		_:
			action_queue.append(ZZProtocol.shoot_action(target_id))
	local_ap -= ap_cost
	if not melee:
		local_ammo_in_mag = maxi(0, local_ammo_in_mag - rounds)
		_sync_active_weapon_ammo_local()
	ap_changed.emit(local_ap)
	ammo_changed.emit(local_ammo_in_mag, local_ammo_reserve)
	weapons_changed.emit(local_weapons, local_active_weapon_idx)
	_emit_history()
	_preview_shoot(target_id, outcome, mode, rounds)


func _apply_local_posture_visual() -> void:
	if unit_nodes.has(your_id):
		var uv: ZZUnitView = unit_nodes[your_id]
		if uv != null and is_instance_valid(uv):
			uv.set_posture(local_posture)


func _yaw_toward_target(from_pos: Vector2i, target_id: String, fallback_yaw: float) -> float:
	if target_id == "" or grid == null or not unit_nodes.has(your_id):
		return fallback_yaw
	var actor: ZZUnitView = unit_nodes[your_id]
	var target: ZZUnitView = unit_nodes.get(target_id)
	if actor == null or target == null or not is_instance_valid(actor) or not is_instance_valid(target):
		return fallback_yaw
	return actor.yaw_toward(
		grid.grid_to_world(from_pos.x, from_pos.y),
		target.global_position
	)


func _recompute_local_from_queue() -> void:
	_cancel_local_path_preview()
	_clear_preview_projectiles()
	_plan.apply_queue(action_queue)
	if unit_nodes.has(your_id):
		var uv: ZZUnitView = unit_nodes[your_id]
		if uv != null and is_instance_valid(uv) and not uv.is_dead:
			uv.snap_to(grid.grid_to_world(local_pos.x, local_pos.y))
			uv.set_facing_yaw(_plan.yaw)
			uv.set_posture(local_posture)
			_sync_unit_held_weapon(your_id)
	if grid != null:
		grid.set_highlight(local_pos if local_pos != _turn_start_pos else Vector2i(-1, -1))
	_clear_hover_path()
	_refresh_reach_preview()
	ap_changed.emit(local_ap)
	medkits_changed.emit(local_medkits)
	ammo_changed.emit(local_ammo_in_mag, local_ammo_reserve)
	weapons_changed.emit(local_weapons, local_active_weapon_idx)
	quick_changed.emit()
	_refresh_unit_outlines()
	_emit_history()
	sync_quick_aim()
	if quick_aim_id != "" and grid != null:
		_show_quick_aim_preview(grid.hovered_cell())
	if not action_queue.is_empty():
		var last: Dictionary = action_queue[action_queue.size() - 1]
		var last_t := str(last.get("type", ""))
		if last_t == "shoot" or last_t == "burst" or last_t == "duplet":
			var tid := str(last.get("target_id", ""))
			var tpd: Dictionary = players.get(tid, {})
			var outcome := _evaluate_shot_at(local_pos, local_posture, tpd)
			var preview_rounds := 1
			if last_t == "duplet":
				preview_rounds = 2
			elif last_t == "burst":
				preview_rounds = maxi(1, int(_active_weapon_dict().get("burst_size", 3)))
			_preview_shoot(tid, outcome, last_t, preview_rounds)


func _emit_history() -> void:
	_refresh_reach_preview()
	_plan.apply_queue(action_queue)
	history_changed.emit(_plan.history_lines())
