extends Node
## Same-origin requests use the browser's HttpOnly session cookie on web.
## Native development retains the encrypted cookie in memory only.

signal challenge_completed(token: String)
var _challenge_callback: JavaScriptObject
var _challenge_active := false
var entry_query_consumed := false
var destination := ""
var native_cookie := ""
var token_expires := 0
var realtime_token := ""
var realtime_url := ""
var public_key := ""
var local_database := false

func _ready() -> void:
	if OS.has_feature("web"):
		get_window().size_changed.connect(_resize_canvas)
		_resize_canvas.call_deferred()

func _resize_canvas() -> void:
	var window := get_window()
	var portrait := window.size.y > window.size.x
	var target := Vector2i(440, 780) if portrait else Vector2i(1280, 720)
	if window.content_scale_size != target:
		window.content_scale_size = target

func origin() -> String:
	if OS.has_feature("web"):
		var location: JavaScriptObject = JavaScriptBridge.get_interface("window").location
		return str(location.origin)
	return str(ProjectSettings.get_setting("bingo/api_origin", "http://localhost:3000"))

func _security_challenge() -> String:
	if _challenge_active:
		return ""
	_challenge_active = true
	var http := HTTPRequest.new()
	add_child(http)
	http.timeout = 15
	if http.request(origin() + "/api/challenge") != OK:
		http.queue_free()
		_challenge_active = false
		return ""
	var response: Array = await http.request_completed
	http.queue_free()
	var json := JSON.new()
	if response[1] != 200 or json.parse((response[3] as PackedByteArray).get_string_from_utf8()) != OK or not json.data is Dictionary:
		_challenge_active = false
		return ""
	if json.data.get("enabled", true) == false:
		_challenge_active = false
		return "__disabled__"
	if not OS.has_feature("web"):
		_challenge_active = false
		return ""
	var key := str(json.data.get("site_key", ""))
	if key.is_empty():
		_challenge_active = false
		return ""
	_challenge_callback = JavaScriptBridge.create_callback(func(args: Array):
		challenge_completed.emit(str(args[0]) if not args.is_empty() else "")
	)
	var win: JavaScriptObject = JavaScriptBridge.get_interface("window")
	win.bingoChallenge(key, _challenge_callback)
	var token: String = await challenge_completed
	_challenge_callback = null
	_challenge_active = false
	return token

func request_api(action: String, fields: Dictionary = {}) -> Dictionary:
	var captcha := ""
	if action in ["register", "login", "forgot", "resend"]:
		captcha = await _security_challenge()
		if captcha.is_empty():
			return {"error": "Security check cancelled or unavailable."}
	var http := HTTPRequest.new()
	add_child(http)
	http.timeout = 60 if action in ["register", "resend", "forgot"] else 20
	var headers := PackedStringArray(["Content-Type: application/json"])
	if not OS.has_feature("web"):
		headers.append("Origin: " + origin())
		if not native_cookie.is_empty():
			headers.append("Cookie: " + native_cookie)
	var payload := fields.duplicate()
	payload["action"] = action
	if not captcha.is_empty() and captcha != "__disabled__": payload["captcha"] = captcha
	var err := http.request(origin() + "/api/index", headers, HTTPClient.METHOD_POST, JSON.stringify(payload))
	if err != OK:
		http.queue_free()
		return {"error": "Could not send request"}
	var response: Array = await http.request_completed
	http.queue_free()
	if not OS.has_feature("web"):
		for header in response[2]:
			if str(header).to_lower().begins_with("set-cookie:"):
				native_cookie = str(header).split(":", true, 1)[1].strip_edges().split(";")[0]
	if response[0] != HTTPRequest.RESULT_SUCCESS:
		return {"error": "Connection unavailable. Please retry."}
	var json := JSON.new()
	if json.parse((response[3] as PackedByteArray).get_string_from_utf8()) != OK:
		return {"error": "Invalid server response"}
	var parsed: Variant = json.data
	if not parsed is Dictionary:
		return {"error": "Invalid server response"}
	if response[1] < 200 or response[1] >= 300:
		return {"error": str(parsed.get("error", "Request failed")), "status": response[1]}
	if parsed.has("local"):
		local_database = bool(parsed["local"])
	if parsed.has("realtime_token"):
		realtime_token = str(parsed["realtime_token"])
		token_expires = int(parsed.get("expires", 0))
	if parsed.has("realtime_url"):
		realtime_url = str(parsed["realtime_url"])
		public_key = str(parsed["public_key"])
	return parsed

func session() -> Dictionary:
	return await request_api("session")

func room(operation: String, fields: Dictionary) -> Dictionary:
	return await request_api("room", {"operation": operation, "room": fields})

func profile() -> Dictionary:
	return await request_api("profile")

func set_avatar(idx: int) -> Dictionary:
	return await request_api("avatar", {"avatar": idx})

func leaderboard(offset: int = 0) -> Dictionary:
	return await request_api("leaderboard", {"offset": offset})

func history(offset: int = 0) -> Dictionary:
	return await request_api("history", {"offset": offset})

func invitation(code: String) -> String:
	return origin() + "/?room=" + code.uri_encode()

func query_value(key: String) -> String:
	if not OS.has_feature("web"):
		return ""
	var search := str(JavaScriptBridge.get_interface("window").location.search)
	for pair in search.trim_prefix("?").split("&"):
		var parts := pair.split("=", true, 1)
		if parts.size() == 2 and parts[0].uri_decode() == key:
			return parts[1].uri_decode()
	return ""
