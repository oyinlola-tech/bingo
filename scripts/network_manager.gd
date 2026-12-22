extends Node
## Supabase Postgres Changes wakes the client. Every state update is fetched
## from the authenticated snapshot RPC through the API.
signal connected_to_server()
signal disconnected_from_server(reason: String)
signal connection_error(message: String)
signal server_error(message: String)
signal room_created(data: Dictionary)
signal room_state_updated(data: Dictionary)
signal player_ready_updated(data: Dictionary)
signal match_started(data: Dictionary)
signal number_called_received(data: Dictionary)
signal match_over_received(data: Dictionary)
signal rematch_status_updated(data: Dictionary)
signal rematch_started(data: Dictionary)
signal opponent_disconnected(data: Dictionary)
signal leaderboard_received(entries: Array)
signal presence_updated(connected: bool)

var room_id := ""
var state: Dictionary = {}
var _socket := WebSocketPeer.new()
var _topic := ""
var _joined := false
var _heartbeat := 0.0
var _poll_time := 0.0
var _retry := 0.0
var _ref := 0
var _syncing := false
var _dirty := false
var _connecting := false
var _refreshing_token := false
var _following := false
var _last_connected := true
var _watch_generation := 0

func is_ws_connected() -> bool:
	return not room_id.is_empty()

func is_ws_connecting() -> bool:
	return _connecting

func get_server_url() -> String:
	return CloudApi.origin()

func get_default_server_url() -> String:
	return CloudApi.origin()

func set_server_url(_url: String) -> void:
	pass

func disconnect_from_server() -> void:
	_watch_generation += 1
	_socket.close()
	_joined = false
	room_id = ""
	state = {}
	_topic = ""
	_connecting = false

func create_room(_player_name: String, _avatar_idx: int, _timer: int, _url: String = "") -> void:
	_connecting = true
	var result := await CloudApi.room("create", {"minutes": 60})
	_connecting = false
	if result.has("error"):
		server_error.emit(result.error)
		return
	_attach(result.data)
	room_created.emit(result.data)

func join_room(code: String, _player_name: String = "", _avatar_idx: int = 0, _url: String = "") -> void:
	_connecting = true
	var result := await CloudApi.room("join", {"code": code.strip_edges().to_upper()})
	_connecting = false
	if result.has("error"):
		server_error.emit(result.error)
		return
	_attach(result.data)
	room_state_updated.emit(_lobby_data(state))

func _attach(snapshot: Dictionary) -> void:
	_watch_generation += 1
	_socket.close()
	state = snapshot
	room_id = str(snapshot.id)
	var file := FileAccess.open("user://active_room.txt", FileAccess.WRITE)
	if file: file.store_string(room_id)
	_topic = "realtime:bingo-" + room_id
	_joined = false
	_retry = 0
	_poll_time = 0
	_open_socket()
	if CloudApi.local_database:
		_watch_room(_watch_generation)

func _watch_room(generation: int) -> void:
	while generation == _watch_generation and not room_id.is_empty():
		var result := await CloudApi.request_api("watch", {
			"room": {"id": room_id, "revision": int(state.get("revision", 0))}
		})
		if generation != _watch_generation: return
		if result.has("error"):
			await get_tree().create_timer(2.0).timeout
		else:
			_apply(result.data)

func _lobby_data(s: Dictionary) -> Dictionary:
	var d := s.duplicate()
	d["phase"] = "setup"
	d["turn_timer_seconds"] = 0
	return d

func submit_board(board: Array) -> void:
	await _action("ready", {"board": board})

func start_room() -> void:
	await _action("start")

func call_number(num: int) -> void:
	await _action("call", {"number": num, "revision": int(state.get("revision", 0))})

func request_rematch() -> void:
	await _action("rematch")

func leave_room() -> void:
	var id := room_id
	var phase: String = str(state.get("phase", ""))
	disconnect_from_server()
	if FileAccess.file_exists("user://active_room.txt"): DirAccess.remove_absolute("user://active_room.txt")
	if not id.is_empty() and phase in ["waiting", "ready"]:
		var result := await CloudApi.room("leave", {"id": id})
		if result.has("error"):
			print("Room leave: ", result.error)

func request_leaderboard(_url: String = "") -> void:
	var result := await CloudApi.leaderboard()
	if result.has("error"):
		server_error.emit(result.error)
	else:
		LeaderboardManager.set_online_entries(result.data)
		leaderboard_received.emit(result.data)

func _action(op: String, fields: Dictionary = {}) -> void:
	if room_id.is_empty():
		server_error.emit("No active room")
		return
	fields["id"] = room_id
	var id := room_id
	var result := await CloudApi.room(op, fields)
	if id != room_id:
		return
	if result.has("error"):
		server_error.emit(result.error)
		_refresh()
		return
	_apply(result.data)

func _refresh() -> void:
	if room_id.is_empty():
		return
	if _syncing:
		_dirty = true
		return
	_syncing = true
	var id := room_id
	var result := await CloudApi.room("snapshot", {"id": id})
	_syncing = false
	if id == room_id and not result.has("error"):
		_apply(result.data)
	if _dirty:
		_dirty = false
		_refresh()

func _apply(next: Dictionary) -> void:
	if next.has("id") and str(next.id) != room_id:
		_follow_rematch(str(next.id))
		return
	if next.get("phase") == "left":
		return
	if int(next.get("revision", 0)) < int(state.get("revision", 0)):
		return
	if next.get("next_room_id") != null and str(next.next_room_id) != room_id:
		_follow_rematch(str(next.next_room_id))
		return
	var prev := state
	state = next
	if str(next.get("phase")) in ["cancelled", "expired"]:
		opponent_disconnected.emit({"name": "Room", "reason": str(next.phase)})
		disconnect_from_server()
		return
	var old_players: Array = prev.get("players", [])
	var players: Array = next.get("players", [])
	if old_players.size() == 2 and players.size() == 1:
		opponent_disconnected.emit({"name": "Your opponent", "reason": "left"})
	if old_players.size() < 2 and players.size() == 2:
		room_state_updated.emit(_lobby_data(next))
	var flags: Array = []
	for p in players:
		flags.append(bool(p.get("ready", false)))
	if players.size() == 2:
		var connected := bool(players[1 - int(next.seat_idx)].get("connected", true))
		if connected != _last_connected:
			_last_connected = connected
			presence_updated.emit(connected)
	player_ready_updated.emit({"ready_flags": flags})
	if prev.get("phase") != "playing" and next.get("phase") == "playing":
		var d := _lobby_data(next)
		d["turn_timer_seconds"] = 0
		match_started.emit(d)
	var before: Array = prev.get("called_numbers", [])
	var called: Array = next.get("called_numbers", [])
	if called.size() > before.size():
		var lines: Array = next.get("your_completed_lines", [])
		var old_lines: Array = prev.get("your_completed_lines", [])
		var new_lines: Array = []
		for l in lines:
			if not old_lines.has(l):
				new_lines.append(l)
		var counts: Array = []
		for p in players:
			counts.append(int(p.get("bingo_count", 0)))
		var winner := -1 if next.get("winner") == null else int(next.winner)
		number_called_received.emit({"number": called[-1], "called_numbers": called, "called_by": next.get("called_by", []),
			"caller": int(next.called_by[-1]) if not next.get("called_by", []).is_empty() else 0,
			"next_turn": next.current_turn, "your_completed_lines": lines, "your_new_lines": new_lines,
			"bingo_counts": counts, "winner": winner, "win_reason": _result_reason(winner, players, next)})
		if winner >= 0:
			match_over_received.emit({"winner": winner, "win_reason": _result_reason(winner, players, next), "bingo_counts": counts})
	if next.get("phase") == "completed" and prev.get("phase") == "playing" and called.size() == before.size():
		var counts: Array = []
		for p in players: counts.append(int(p.get("bingo_count", 0)))
		match_over_received.emit({"winner": int(next.winner), "win_reason": str(next.get("finish_reason", "")), "bingo_counts": counts})
	if next.get("phase") == "completed":
		rematch_status_updated.emit({"votes": next.get("votes", [false, false])})

func _result_reason(winner: int, players: Array, snapshot: Dictionary) -> String:
	var reason := _win_reason(winner, players)
	if snapshot.get("ranked") == false:
		reason += "\nCasual match · rankings unchanged"
	return reason

func _win_reason(winner: int, players: Array) -> String:
	if winner >= 0 and winner < players.size():
		return "%s completed five lines!" % str(players[winner].name)
	return ""

func _follow_rematch(id: String) -> void:
	if _following: return
	_following = true
	var result := await CloudApi.room("snapshot", {"id": id})
	_following = false
	if result.has("error"):
		server_error.emit(result.error)
		return
	_attach(result.data)
	var d := _lobby_data(result.data)
	d["turn_timer_seconds"] = 0
	rematch_started.emit(d)

func _open_socket() -> void:
	if CloudApi.local_database: return
	if CloudApi.realtime_url.is_empty() or CloudApi.public_key.is_empty() or room_id.is_empty():
		return
	_socket = WebSocketPeer.new()
	var base := CloudApi.realtime_url.replace("https://", "wss://").replace("http://", "ws://")
	_socket.connect_to_url(base + "/realtime/v1/websocket?apikey=" + CloudApi.public_key.uri_encode() + "&vsn=1.0.0")
	_joined = false
	_heartbeat = 0

func _send(topic: String, event: String, payload: Dictionary) -> void:
	if _socket.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	_ref += 1
	_socket.send_text(JSON.stringify({"topic": topic, "event": event, "payload": payload, "ref": str(_ref)}))

func _process(delta: float) -> void:
	if room_id.is_empty():
		return
	if CloudApi.local_database: return
	if CloudApi.token_expires > 0 and Time.get_unix_time_from_system() > CloudApi.token_expires - 90 and not _refreshing_token:
		_refresh_token()
	_socket.poll()
	var status := _socket.get_ready_state()
	if status == WebSocketPeer.STATE_OPEN:
		if not _joined:
			_joined = true
			_send(_topic, "phx_join", {"config": {"postgres_changes": [
				{"event": "UPDATE", "schema": "public", "table": "game_rooms", "filter": "id=eq." + room_id}
			]}, "access_token": CloudApi.realtime_token})
		_heartbeat += delta
		if _heartbeat >= 20:
			_heartbeat = 0
			_send("phoenix", "heartbeat", {})
		while _socket.get_available_packet_count() > 0:
			var msg: Variant = JSON.parse_string(_socket.get_packet().get_string_from_utf8())
			if msg is Dictionary and msg.get("event") in ["postgres_changes", "phx_error", "phx_close"]:
				_refresh()
				if msg.get("event") != "postgres_changes":
					_socket.close()
	elif status == WebSocketPeer.STATE_CLOSED:
		_retry += delta
		if _retry >= 5:
			_retry = 0
			_reconnect()
	_poll_time += delta
	if _poll_time >= 5:
		_poll_time = 0
		_refresh()

func _reconnect() -> void:
	var result := await CloudApi.session()
	if not result.has("error") and not room_id.is_empty():
		_open_socket()
		_refresh()


func _refresh_token() -> void:
	_refreshing_token = true
	var result := await CloudApi.session()
	_refreshing_token = false
	if not result.has("error") and _joined:
		_send(_topic, "access_token", {"access_token": CloudApi.realtime_token})
