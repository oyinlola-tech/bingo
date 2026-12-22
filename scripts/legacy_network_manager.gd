extends Node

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

enum ConnState { DISCONNECTED, CONNECTING, CONNECTED }

const CONNECT_TIMEOUT_SECS := 8.0
const PING_INTERVAL_SECS := 20.0

var _ws: WebSocketPeer = null
var _state: ConnState = ConnState.DISCONNECTED
var _server_url: String = ""
var _pending_messages: Array[Dictionary] = []
var _connect_elapsed: float = 0.0
var _ping_elapsed: float = 0.0
var _intentional_close: bool = false

func _ready() -> void:
	_server_url = get_default_server_url()
	if LeaderboardManager != null and not LeaderboardManager.saved_server_url.is_empty():
		_server_url = LeaderboardManager.saved_server_url

func get_default_server_url() -> String:
	if OS.has_feature("web"):
		var win: JavaScriptObject = JavaScriptBridge.get_interface("window")
		if win != null and win.location != null:
			var proto: String = str(win.location.protocol)
			var host: String = str(win.location.host)
			if not host.is_empty() and not host.begins_with("localhost") and not host.begins_with("127.0.0.1"):
				var ws_proto: String = "wss://" if proto == "https:" else "ws://"
				return ws_proto + host
	return "ws://localhost:8080"

func get_server_url() -> String:
	if _server_url.is_empty():
		_server_url = get_default_server_url()
	return _server_url

func set_server_url(url: String) -> void:
	var trimmed: String = url.strip_edges()
	if trimmed.is_empty():
		trimmed = get_default_server_url()
	_server_url = trimmed

func is_ws_connected() -> bool:
	return _state == ConnState.CONNECTED and _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN

func is_ws_connecting() -> bool:
	return _state == ConnState.CONNECTING

func get_connection_state() -> ConnState:
	return _state

func connect_to_server(url: String = "") -> bool:
	if not url.is_empty():
		set_server_url(url)

	var target: String = get_server_url()
	if not (target.begins_with("ws://") or target.begins_with("wss://")):
		connection_error.emit("Server URL must start with ws:// or wss://")
		return false

	if _ws != null:
		_intentional_close = true
		_ws.close()
		_ws = null

	_ws = WebSocketPeer.new()
	_intentional_close = false
	_connect_elapsed = 0.0
	_ping_elapsed = 0.0

	var err: Error = _ws.connect_to_url(target)
	if err != OK:
		_ws = null
		_state = ConnState.DISCONNECTED
		connection_error.emit("Could not connect to %s" % target)
		return false

	_state = ConnState.CONNECTING
	return true

func disconnect_from_server() -> void:
	_pending_messages.clear()
	_intentional_close = true
	if _ws != null:
		_ws.close()
		_ws = null
	var was_connected: bool = (_state != ConnState.DISCONNECTED)
	_state = ConnState.DISCONNECTED
	if was_connected:
		disconnected_from_server.emit("Disconnected")

func send_or_connect(payload: Dictionary, url: String = "") -> void:
	if not url.is_empty() and url.strip_edges() != _server_url:
		set_server_url(url)
		disconnect_from_server()

	if is_ws_connected():
		_send_raw(payload)
		return

	_pending_messages.append(payload)
	if _state == ConnState.DISCONNECTED:
		connect_to_server(get_server_url())

func create_room(player_name: String, avatar_idx: int, turn_timer_secs: int, url: String = "") -> void:
	send_or_connect({
		"type": "create_room",
		"name": player_name,
		"avatar_idx": avatar_idx,
		"turn_timer_seconds": turn_timer_secs,
	}, url)

func join_room(room_code: String, player_name: String, avatar_idx: int, url: String = "") -> void:
	send_or_connect({
		"type": "join_room",
		"code": room_code.strip_edges().to_upper(),
		"name": player_name,
		"avatar_idx": avatar_idx,
	}, url)

func submit_board(board: Array) -> void:
	var arr: Array[int] = []
	for v in board:
		arr.append(int(v))
	send_or_connect({
		"type": "submit_board",
		"board": arr,
	})

func call_number(num: int) -> void:
	send_or_connect({
		"type": "call_number",
		"number": num,
	})

func request_rematch() -> void:
	send_or_connect({"type": "request_rematch"})

func leave_room() -> void:
	if is_ws_connected():
		_send_raw({"type": "leave_room"})
	_pending_messages.clear()

func request_leaderboard(url: String = "") -> void:
	send_or_connect({"type": "get_leaderboard"}, url)

func _send_raw(payload: Dictionary) -> void:
	if _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws.send_text(JSON.stringify(payload))

func _process(delta: float) -> void:
	if _ws == null:
		return

	_ws.poll()
	var ready_state: int = _ws.get_ready_state()

	if ready_state == WebSocketPeer.STATE_CONNECTING:
		_connect_elapsed += delta
		if _connect_elapsed >= CONNECT_TIMEOUT_SECS:
			_ws.close()
			_ws = null
			_state = ConnState.DISCONNECTED
			_pending_messages.clear()
			connection_error.emit("Connection timed out (%s)" % _server_url)
		return

	if ready_state == WebSocketPeer.STATE_OPEN:
		if _state != ConnState.CONNECTED:
			_state = ConnState.CONNECTED
			_ping_elapsed = 0.0
			connected_to_server.emit()
			# Flush queued messages
			var queued: Array[Dictionary] = _pending_messages.duplicate()
			_pending_messages.clear()
			for msg in queued:
				_send_raw(msg)

		_ping_elapsed += delta
		if _ping_elapsed >= PING_INTERVAL_SECS:
			_ping_elapsed = 0.0
			_send_raw({"type": "ping"})

		while _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN and _ws.get_available_packet_count() > 0:
			var pkt: PackedByteArray = _ws.get_packet()
			var text: String = pkt.get_string_from_utf8()
			_handle_incoming_text(text)
		return

	if ready_state == WebSocketPeer.STATE_CLOSED:
		var was_connecting: bool = (_state == ConnState.CONNECTING)
		var code: int = _ws.get_close_code()
		var reason: String = _ws.get_close_reason()
		_ws = null
		_state = ConnState.DISCONNECTED
		_pending_messages.clear()
		if not _intentional_close:
			if was_connecting:
				connection_error.emit("Could not reach server at %s" % _server_url)
			else:
				var desc: String = reason if not reason.is_empty() else "Connection closed (code %d)" % code
				disconnected_from_server.emit(desc)
		_intentional_close = false

func _handle_incoming_text(text: String) -> void:
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return
	var msg: Dictionary = parsed
	var msg_type: String = str(msg.get("type", ""))

	match msg_type:
		"pong":
			pass
		"error":
			server_error.emit(str(msg.get("message", "Server error")))
		"room_created":
			room_created.emit(msg)
		"room_state":
			room_state_updated.emit(msg)
		"player_ready":
			player_ready_updated.emit(msg)
		"match_start":
			match_started.emit(msg)
		"number_called":
			number_called_received.emit(msg)
		"match_over":
			if msg.get("leaderboard") is Array and LeaderboardManager != null:
				LeaderboardManager.set_online_entries(msg["leaderboard"])
			match_over_received.emit(msg)
		"rematch_status":
			rematch_status_updated.emit(msg)
		"rematch_start":
			rematch_started.emit(msg)
		"opponent_disconnected":
			opponent_disconnected.emit(msg)
		"leaderboard_data":
			var entries: Array = msg["entries"] if msg.get("entries") is Array else []
			if LeaderboardManager != null:
				LeaderboardManager.set_online_entries(entries)
			leaderboard_received.emit(entries)
