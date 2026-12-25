extends RefCounted

## Inbound battle/lobby messages. The controller applies state and playback.
var host


func setup(controller) -> void:
	host = controller


func on_message(data: Dictionary) -> void:
	var t: String = str(data.get("type", ""))
	match t:
		"lobby_state":
			host._apply_combat_rules(data.get("rules", {}))
			ZZLos.apply_item_catalog(data.get("item_catalog", {}))
			host.rules_changed.emit()
			host.room_players_changed.emit(host._as_array(data.get("players", [])), host._as_array(data.get("matches", [])))
			if host._join_waiting:
				host._join_ok = true
				host._join_waiting = false
		"inventory_state":
			host._apply_quick_from_payload(data)
			host.inventory_state_received.emit(data)
		"chat":
			var ch := str(data.get("channel", "lobby"))
			if ch != "battle":
				ch = "lobby"
			host.chat_received.emit(str(data.get("nick", "?")), str(data.get("text", "")), ch)
		"queued":
			pass
		"queue_left":
			host.queue_left.emit()
		"battle_start":
			host._apply_battle_start(data)
		"turn_timeout":
			if not host._end_turn_sent and not host.input_locked:
				host._commit_end_turn()
		"turn_resolving":
			host._enter_turn()
		"battle_state":
			host._resolve_queue.append({"kind": "state", "data": data})
		"battle_end":
			host._resolve_queue.append({"kind": "end", "data": data})
		"error":
			var err_msg := str(data.get("message", "Ошибка сервера"))
			if host._join_waiting:
				host._join_ok = false
				host._join_waiting = false
				host.last_connect_error = err_msg
		"pong":
			pass
		_:
			pass
