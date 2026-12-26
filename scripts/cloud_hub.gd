extends Control
## Account and online navigation use the same Godot theme as the duel scenes.

const PENDING := "user://pending_invite.txt"
var panel: VBoxContainer
var notice: Label
var fields: Dictionary = {}
var page := ""
var signed_in := false
var pending_code := ""
var busy := false
var offset := 0
var verification_token := ""
var verification_purpose := ""
var _refresh_elapsed := 0.0
var _leaderboard_loading := false
var leaderboard_signature := ""
var forgot_button: Button
var mobile_inputs: JavaScriptObject
var mobile_callbacks: Dictionary = {}
var mobile_elapsed := 0.0
var page_scroll: ScrollContainer
var auth_loading: CanvasLayer

func _ready() -> void:
	theme = UITheme.get_theme()
	if OS.has_feature("web"):
		var bridge: JavaScriptObject = JavaScriptBridge.get_interface("window").bingoInputs
		if bridge and bridge.enabled():
			mobile_inputs = bridge
	pending_code = CloudApi.query_value("room").to_upper()
	CloudApi.entry_query_consumed = true
	if not _valid_code(pending_code):
		pending_code = ""
		if FileAccess.file_exists(PENDING):
			pending_code = FileAccess.get_file_as_string(PENDING).strip_edges()
	if _valid_code(pending_code):
		var f := FileAccess.open(PENDING, FileAccess.WRITE)
		if f: f.store_string(pending_code)
	var flow := CloudApi.query_value("flow")
	if flow == "verify":
		verification_token = CloudApi.query_value("token_hash")
		verification_purpose = CloudApi.query_value("purpose")
		if OS.has_feature("web"):
			JavaScriptBridge.eval("history.replaceState(null, '', '/')")
		_verification()
		return
	_build("Connecting")
	var result := await CloudApi.session()
	signed_in = not result.has("error")
	if signed_in and bool(result.get("recovery", false)):
		_show_password("reset")
	elif signed_in:
		if CloudApi.destination.is_empty():
			_play()
		else:
			_home()
	elif int(result.get("status", 0)) != 401:
		_build("Connection unavailable")
		_label("We could not restore your session. Please retry.")
		_button("Retry", func(): get_tree().reload_current_scene(), true)
		_button("Back to title", _title)
	else:
		_auth("login")
		if CloudApi.query_value("flow") == "invalid":
			notice.text = "This link is invalid or expired."
		elif CloudApi.query_value("flow") == "verified":
			notice.text = "Email verified. Please sign in."

func _verification() -> void:
	_build("Verify account link")
	_label("Confirm to continue securely.")
	_button("Confirm link", func():
		if busy: return
		busy = true
		var result := await CloudApi.request_api("confirm", {"token_hash": verification_token, "purpose": verification_purpose})
		busy = false
		if result.has("error"):
			_message(result.error)
			return
		verification_token = ""
		signed_in = true
		if bool(result.get("recovery", false)):
			_show_password("reset")
		else:
			_play()
			_message("Email verified.")
	, true)
	_button("Back to sign in", _auth.bind("login"))

func _valid_code(code: String) -> bool:
	if code.length() != 12: return false
	for c in code:
		if not c in "0123456789ABCDEF": return false
	return true

func _build(title: String) -> void:
	page = title
	if mobile_inputs:
		mobile_inputs.clear()
		mobile_callbacks.clear()
	fields.clear()
	for child in get_children():
		if child.name != "Background":
			child.hide()
			child.queue_free()
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var portrait := size.y > size.x
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 20 if portrait else 18)
	var scroll := preload("res://scripts/touch_scroll.gd").new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 10
	page_scroll = scroll
	margin.add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var card := PanelContainer.new()
	var max_width := 880.0 if title == "Global leaderboard" else 560.0
	card.custom_minimum_size.x = minf(max_width, maxf(260, size.x - (56 if portrait else 56)))
	card.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color("#20243a"), Color("#515a76"), 20, 2, 16 if portrait else 22, 18))
	center.add_child(card)
	panel = VBoxContainer.new()
	panel.add_theme_constant_override("separation", 16 if portrait else 12)
	card.add_child(panel)
	var banner := HBoxContainer.new()
	banner.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(banner)
	for i in range(5):
		var l := Label.new()
		l.text = "BINGO"[i]
		l.add_theme_font_override("font", UITheme.get_display_font())
		l.add_theme_font_size_override("font_size", 26)
		l.add_theme_color_override("font_color", [UITheme.COL_CORAL,UITheme.COL_GOLD,UITheme.COL_GOLD,UITheme.COL_TEAL,UITheme.COL_GOLD][i])
		banner.add_child(l)
	var heading := _label(title, true)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice = _label("")
	notice.add_theme_color_override("font_color", UITheme.COL_GOLD)
	notice.visible = false

func _label(value: String, display: bool = false) -> Label:
	var l := Label.new()
	l.text = value
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if display:
		l.add_theme_font_override("font", UITheme.get_display_font())
		l.add_theme_font_size_override("font_size", 30)
		l.add_theme_color_override("font_color", UITheme.COL_GOLD)
	panel.add_child(l)
	return l

func _message(value: String) -> void:
	notice.text = value
	notice.visible = not value.is_empty()

func _field(key: String, hint: String, private_field: bool = false) -> void:
	var edit := LineEdit.new()
	edit.placeholder_text = hint
	edit.secret = private_field
	edit.custom_minimum_size.y = 54 if size.y > size.x else 48
	if private_field:
		edit.caret_blink = false
	panel.add_child(edit)
	fields[key] = edit
	if mobile_inputs:
		edit.virtual_keyboard_enabled = false
		var callback := JavaScriptBridge.create_callback(func(args: Array):
			if is_instance_valid(edit) and not args.is_empty():
				edit.text = str(args[0])
		)
		mobile_callbacks[key] = callback
		var autocomplete := "off"
		if key == "email": autocomplete = "email"
		elif key == "username": autocomplete = "username"
		elif key == "identifier": autocomplete = "username"
		elif private_field: autocomplete = "current-password" if key == "current" or page == "Sign in" else "new-password"
		mobile_inputs.create(key, hint, private_field, autocomplete, callback)

func _value(key: String) -> String:
	return str(fields[key].text) if fields.has(key) else ""

func _button(label: String, callback: Callable, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size.y = 54 if size.y > size.x else 48
	if primary:
		UITheme.style_primary_button(b, UITheme.COL_GOLD, UITheme.COL_GOLD_DARK, UITheme.COL_TEXT_DARK, 18)
	else:
		UITheme.style_secondary_button(b)
	b.focus_mode = Control.FOCUS_ALL
	panel.add_child(b)
	b.pressed.connect(callback)
	return b

func _auth(mode: String) -> void:
	_build("Create account" if mode == "register" else "Sign in")
	if mode == "register":
		_field("username", "Username (3–16 letters, digits or _)")
		_field("email", "Email address")
	else:
		_field("identifier", "Email or username")
	_field("password", "Password (12+ characters)", true)
	if mode == "register": _field("confirm", "Confirm password", true)
	_button("Register" if mode == "register" else "Sign in", _submit_auth.bind(mode), true)
	_button("Sign in" if mode == "register" else "Create account", _auth.bind("login" if mode == "register" else "register"))
	if mode == "login":
		forgot_button = _button("Forgot password", _forgot)
		forgot_button.hide()
	_button("Back to title", _title)

func _show_auth_loading() -> void:
	auth_loading = CanvasLayer.new()
	auth_loading.layer = 100
	add_child(auth_loading)
	var overlay := preload("res://scripts/auth_loading.gd").new()
	auth_loading.add_child(overlay)

func _hide_auth_loading() -> void:
	if is_instance_valid(auth_loading):
		auth_loading.queue_free()
		auth_loading = null
	busy = false

func _submit_auth(mode: String) -> void:
	if busy: return
	busy = true
	var address := _value("email")
	var data := {"password": _value("password")}
	if mode == "register":
		data.merge({"username": _value("username"), "email": address, "confirm": _value("confirm")})
	else:
		data["identifier"] = _value("identifier")
	_show_auth_loading()
	# Give the canvas a frame before opening the browser security dialog.
	await RenderingServer.frame_post_draw
	var result := await CloudApi.request_api(mode, data)
	if result.has("error"):
		_hide_auth_loading()
		_message(result.error)
		if mode == "login" and page == "Sign in" and str(result.error) == "Invalid credentials" and is_instance_valid(forgot_button):
			forgot_button.show()
	elif mode == "register":
		_code_entry("signup", address)
		_hide_auth_loading()
		_message("Check your inbox and spam folder for the verification code.")
	else:
		var session := await CloudApi.session()
		if session.has("error"):
			_hide_auth_loading()
			_message(session.error)
			return
		signed_in = true
		_play()
		_hide_auth_loading()

func _code_entry(purpose: String, address: String) -> void:
	_build("Verify email" if purpose == "signup" else "Reset password")
	_label("Enter the code from your Bingo email.")
	_field("email", "Email address")
	fields["email"].text = address
	_field("otp", "Email verification code")
	_button("Confirm code", func():
		if busy: return
		busy = true
		var result := await CloudApi.request_api("confirm", {
			"email": _value("email"), "otp": _value("otp").strip_edges(), "purpose": purpose
		})
		busy = false
		if result.has("error"):
			_message(result.error)
			return
		signed_in = true
		if purpose == "recovery":
			_show_password("reset")
		else:
			_home()
			_message("Email verified.")
	, true)
	_button("Send a new code", func():
		if busy: return
		var email_address := _value("email")
		busy = true
		var result := await CloudApi.request_api("resend" if purpose == "signup" else "forgot", {"email": email_address})
		busy = false
		_message(str(result.get("error", result.get("message", "Check your inbox and spam folder."))))
	, false)
	_button("Back to sign in", _auth.bind("login"))

func _forgot() -> void:
	_build("Forgot password")
	_field("email", "Email address")
	_button("Send reset code", func():
		if busy: return
		var address := _value("email")
		busy = true
		var result := await CloudApi.request_api("forgot", {"email": address})
		busy = false
		if result.has("error"):
			_message(result.error)
		else:
			_code_entry("recovery", address)
			_message("If the account exists, a reset code was sent. Check your inbox and spam folder.")
	, true)
	_button("Back to sign in", _auth.bind("login"))

func _show_password(mode: String) -> void:
	_build("Reset password" if mode == "reset" else "Change password")
	if mode == "password": _field("current", "Current password", true)
	_field("password", "New password", true)
	_field("confirm", "Confirm new password", true)
	_button("Save password", func():
		if busy: return
		busy = true
		var data := {"password": _value("password"), "confirm": _value("confirm")}
		if mode == "password": data["current"] = _value("current")
		var result := await CloudApi.request_api(mode, data)
		busy = false
		if result.has("error"):
			_message(result.error)
		else:
			_home()
			_message("Password changed.")
	, true)
	_button("Back", _home)

func _play() -> void:
	_build("Play online")
	_label("Invite a friend to a private room, or join with their code.")
	if _valid_code(pending_code):
		_button("Join invited room", _join_pending, true)
	_button("Create invitation", _create, true)
	_button("Join with code", _join)
	if not NetworkManager.room_id.is_empty():
		_button("Resume current room", _resume_active)
	elif FileAccess.file_exists("user://active_room.txt"):
		_button("Resume last room", _resume)
	_button("Profile & settings", _profile)
	_button("Global leaderboard", _leaderboard.bind(0))
	_button("Game history", _history.bind(0))
	_button("Sign out", _logout)
	_button("Back to title", _title)

func _home() -> void:
	if CloudApi.destination == "profile":
		CloudApi.destination = ""
		_profile()
		return
	if CloudApi.destination == "leaderboard":
		CloudApi.destination = ""
		_leaderboard(0)
		return
	_build("Online Duel")
	var result := await CloudApi.profile()
	if result.has("error"):
		_auth("login")
		_message(result.error)
		return
	var p: Dictionary = result.data
	_avatar(int(p.avatar_idx), 64)
	_label("Welcome, %s" % p.username, true)
	_label("%d wins · Rank #%d" % [int(p.wins), int(p.rank)])
	if _valid_code(pending_code):
		_button("Join invited room", _join_pending, true)
	if not NetworkManager.room_id.is_empty():
		_button("Resume current room", _resume_active)
	elif FileAccess.file_exists("user://active_room.txt"):
		_button("Resume last room", _resume)
	_label("Play")
	_button("Create room", _create, true)
	_button("Join room", _join)
	_label("Your account")
	_button("Profile & settings", _profile)
	_button("Global leaderboard", _leaderboard.bind(0))
	_button("Game history", _history.bind(0))
	_button("Sign out", _logout)
	_button("Back to title", _title)

func _avatar(idx: int, dim: float) -> void:
	var icon := TextureRect.new()
	icon.texture = GameState.get_avatar_texture(idx)
	icon.custom_minimum_size = Vector2(dim, dim)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.add_child(icon)

func _create() -> void:
	_build("Create room")
	_field("minutes", "Expiration in minutes (5–1440)")
	fields.minutes.text = "60"
	_button("Create private room", func():
		if busy: return
		busy = true
		var minutes := int(_value("minutes"))
		if minutes < 5 or minutes > 1440:
			busy = false
			_message("Choose 5–1440 minutes.")
			return
		var result := await CloudApi.room("create", {"minutes": minutes})
		busy = false
		if result.has("error"): _message(result.error)
		else:
			NetworkManager._attach(result.data)
			_waiting()
	, true)
	_button("Back", _home)

func _waiting() -> void:
	_build("Waiting room")
	var code := str(NetworkManager.state.get("code", ""))
	_label("Room code: " + code, true)
	_button("Copy invitation link", func():
		DisplayServer.clipboard_set(CloudApi.invitation(code))
		_message("Invitation link copied.")
	)
	_label("Waiting for your opponent to join.")
	_button("Refresh", func(): NetworkManager._refresh())
	_button("Cancel room", func():
		NetworkManager.leave_room()
		_home()
	)
	if not NetworkManager.room_state_updated.is_connected(_enter_setup):
		NetworkManager.room_state_updated.connect(_enter_setup)
	NetworkManager._refresh()

func _exit_tree() -> void:
	if mobile_inputs:
		mobile_inputs.clear()
		mobile_callbacks.clear()
	if NetworkManager.room_state_updated.is_connected(_enter_setup):
		NetworkManager.room_state_updated.disconnect(_enter_setup)

func _enter_setup(data: Dictionary) -> void:
	if NetworkManager.room_state_updated.is_connected(_enter_setup):
		NetworkManager.room_state_updated.disconnect(_enter_setup)
	GameState.start_online_session(str(data.code), int(data.seat_idx), 0, data.players, 0)
	if NetworkManager.state.get("board") is Array:
		GameState.players[int(data.seat_idx)]["board"] = NetworkManager.state.board
	get_tree().change_scene_to_file("res://scenes/setup_screen.tscn")

func _join() -> void:
	_build("Join room")
	_field("code", "12-character invitation code")
	_button("Join", func(): _join_code(_value("code").strip_edges().to_upper()), true)
	_button("Back", _home)

func _join_pending() -> void:
	_join_code(pending_code)

func _join_code(code: String) -> void:
	if busy: return
	if not _valid_code(code):
		_message("Enter a valid 12-character code.")
		return
	busy = true
	var result := await CloudApi.room("join", {"code": code})
	busy = false
	if result.has("error"):
		_message(result.error)
		return
	pending_code = ""
	if FileAccess.file_exists(PENDING): DirAccess.remove_absolute(PENDING)
	NetworkManager._attach(result.data)
	if result.data.players.size() == 2:
		_enter_setup(result.data)
	else:
		_waiting()

func _resume_active() -> void:
	_restore(NetworkManager.room_id)

func _resume() -> void:
	_restore(FileAccess.get_file_as_string("user://active_room.txt").strip_edges())

func _restore(id: String) -> void:
	var result := await CloudApi.room("snapshot", {"id": id})
	if result.has("error"):
		_message(result.error)
		return
	var s: Dictionary = result.data
	NetworkManager._attach(s)
	if s.phase == "playing":
		GameState.start_online_session(str(s.code), int(s.seat_idx), 0, s.players, 0)
		GameState.players[int(s.seat_idx)]["board"] = s.board
		GameState.begin_online_match(s)
		GameState.apply_online_call({"called_numbers": s.called_numbers, "called_by": s.called_by,
			"number": int(s.called_numbers[-1]) if not s.called_numbers.is_empty() else -1,
			"caller": int(s.called_by[-1]) if not s.called_by.is_empty() else -1,
			"your_completed_lines": s.your_completed_lines,
			"bingo_counts": [s.players[0].bingo_count, s.players[1].bingo_count], "next_turn": s.current_turn})
		get_tree().change_scene_to_file("res://scenes/game_screen.tscn")
	elif s.phase in ["waiting", "ready"]:
		if s.players.size() == 2:
			_enter_setup(s)
		else:
			_waiting()
	elif s.phase == "completed":
		_message("This match has completed. View it in game history.")
		NetworkManager.disconnect_from_server()
	else:
		_message("This room is no longer available.")
		NetworkManager.disconnect_from_server()

func _profile() -> void:
	_build("Player profile")
	var result := await CloudApi.profile()
	if result.has("error"):
		_message(result.error)
		return
	var p: Dictionary = result.data
	_avatar(int(p.avatar_idx), 80)
	_label(str(p.username), true)
	var games := int(p.games)
	var rate := 0.0 if games == 0 else 100.0 * int(p.wins) / games
	_label("Joined %s" % str(p.created_at).substr(0, 10))
	_label("%d ranked games · %d wins · %d losses" % [games, int(p.wins), games-int(p.wins)])
	_label("%d total completed games" % int(p.get("completed_games", games)))
	_label("Ranked play unlocks 24 hours after email verification. Each pair can rank once per 24 hours.")
	_label("%.1f%% win rate · Streak %d · Best %d · Rank #%d" % [rate, int(p.streak), int(p.best_streak), int(p.rank)])
	_label("Choose your avatar")
	var row := HBoxContainer.new()
	panel.add_child(row)
	for i in range(6):
		var b := Button.new()
		b.icon = GameState.get_avatar_texture(i)
		b.expand_icon = true
		b.custom_minimum_size = Vector2(38, 46)
		row.add_child(b)
		b.pressed.connect(_save_avatar.bind(i))
	_button("Change password", _show_password.bind("password"))
	_button("Back", _home)

func _save_avatar(i: int) -> void:
	var result := await CloudApi.set_avatar(i)
	if result.has("error"): _message(result.error)
	else:
		_profile()
		_message("Avatar saved.")

func _leaderboard(start: int, preserve_scroll: bool = false) -> void:
	var result: Dictionary
	if preserve_scroll:
		result = await CloudApi.leaderboard(start)
		if page != "Global leaderboard" or start != offset or result.has("error"):
			return
		if JSON.stringify(result) == leaderboard_signature:
			return
	var previous_scroll := page_scroll.scroll_vertical if preserve_scroll and is_instance_valid(page_scroll) else 0
	offset = start
	_build("Global leaderboard")
	_label("Ranked online matches · Wins determine rank")
	_button("Back to menu", _home)
	if not preserve_scroll:
		result = await CloudApi.leaderboard(start)
	if page != "Global leaderboard": return
	leaderboard_signature = JSON.stringify(result)
	if result.has("error"):
		_message(result.error)
	else:
		if result.data.is_empty():
			_label("No ranked players yet.")
		for p in result.data:
			_leaderboard_row(p)
		if start > 0: _button("Previous", _leaderboard.bind(maxi(0,start-25)))
		if result.data.size() == 25: _button("Next", _leaderboard.bind(start+25))
	if preserve_scroll and is_instance_valid(page_scroll):
		page_scroll.set_deferred("scroll_vertical", previous_scroll)

func _leaderboard_row(p: Dictionary) -> void:
	var compact := size.x < 700
	var rank := int(p.rank)
	var card := PanelContainer.new()
	var border := UITheme.COL_GOLD if rank <= 3 else Color("#515a76")
	card.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color("#292e46"), border, 12, 1, 10, 9))
	panel.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10 if compact else 18)
	card.add_child(row)
	var place := Label.new()
	place.text = "#%d" % rank
	place.custom_minimum_size.x = 42 if compact else 64
	place.add_theme_color_override("font_color", border if rank <= 3 else UITheme.COL_TEXT_MUTED)
	place.add_theme_font_size_override("font_size", 17 if compact else 22)
	row.add_child(place)
	var icon := TextureRect.new()
	icon.texture = GameState.get_avatar_texture(int(p.avatar_idx))
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2.ONE * (40 if compact else 54)
	row.add_child(icon)
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_theme_constant_override("separation", 3)
	row.add_child(details)
	var name_label := Label.new()
	name_label.text = str(p.name)
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.add_theme_font_size_override("font_size", 19 if compact else 23)
	details.add_child(name_label)
	var stats := Label.new()
	var rate := 0.0 if int(p.games) == 0 else 100.0 * int(p.wins) / int(p.games)
	stats.text = "%d wins · %d games · %.0f%% · Streak %d" % [int(p.wins), int(p.games), rate, int(p.streak)]
	stats.add_theme_font_size_override("font_size", 14 if compact else 17)
	stats.add_theme_color_override("font_color", UITheme.COL_TEXT_MUTED)
	stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(stats)

func _history(start: int) -> void:
	_build("Game history")
	var result := await CloudApi.history(start)
	if result.has("error"):
		_message(result.error)
	else:
		for p in result.data:
			_label("%s vs %s · %s · %s" % ["Win" if p.won else "Loss", p.opponent, "Ranked" if p.get("ranked", true) else "Casual", str(p.completed_at).substr(0,10)])
		if start > 0: _button("Previous", _history.bind(maxi(0,start-25)))
		if result.data.size() == 25: _button("Next", _history.bind(start+25))
	_button("Back", _home)

func _logout() -> void:
	var result := await CloudApi.request_api("logout")
	if result.has("error"):
		_message(result.error)
		return
	NetworkManager.disconnect_from_server()
	CloudApi.realtime_token = ""
	signed_in = false
	_auth("login")

func _title() -> void:
	get_tree().change_scene_to_file("res://scenes/title_screen.tscn")


func _process(delta: float) -> void:
	if mobile_inputs:
		mobile_elapsed += delta
		if mobile_elapsed >= 0.05:
			mobile_elapsed = 0.0
			var viewport_size := get_viewport_rect().size
			for key in fields:
				var edit: LineEdit = fields[key]
				var rect: Rect2 = edit.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, edit.size)
				var clip: Rect2 = rect
				if is_instance_valid(page_scroll):
					var bounds: Rect2 = page_scroll.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, page_scroll.size)
					clip = rect.intersection(bounds)
				mobile_inputs.place(key, rect.position.x, rect.position.y, rect.size.x, rect.size.y,
					viewport_size.x, viewport_size.y, edit.text, edit.is_visible_in_tree() and clip.has_area() and not is_instance_valid(auth_loading),
					(clip.position.x - rect.position.x) / maxf(rect.size.x, 1),
					(clip.position.y - rect.position.y) / maxf(rect.size.y, 1),
					(rect.end.x - clip.end.x) / maxf(rect.size.x, 1),
					(rect.end.y - clip.end.y) / maxf(rect.size.y, 1))
	if page != "Global leaderboard":
		_refresh_elapsed = 0
		return
	_refresh_elapsed += delta
	if _refresh_elapsed >= 20 and not _leaderboard_loading:
		_refresh_elapsed = 0
		_leaderboard_loading = true
		await _leaderboard(offset, true)
		_leaderboard_loading = false
