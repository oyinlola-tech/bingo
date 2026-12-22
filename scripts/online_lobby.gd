extends Control

@onready var back_btn: Button = %BackBtn
@onready var title_badge: Label = %TitleBadge
@onready var mute_btn: Button = %MuteBtn
@onready var status_bar: PanelContainer = %StatusBar
@onready var status_label: Label = %StatusLabel
@onready var server_toggle_btn: Button = %ServerToggleBtn
@onready var server_settings_panel: PanelContainer = %ServerSettingsPanel
@onready var server_help_label: Label = %ServerHelpLabel
@onready var server_url_input: LineEdit = %ServerUrlInput
@onready var reset_url_btn: Button = %ResetUrlBtn
@onready var test_connect_btn: Button = %TestConnectBtn

@onready var lobby_split: BoxContainer = %LobbySplit
@onready var profile_panel: PanelContainer = %ProfilePanel
@onready var profile_heading: Label = %ProfileHeading
@onready var name_input: LineEdit = %NameInput
@onready var avatar_grid: GridContainer = %AvatarGrid

@onready var room_panel: PanelContainer = %RoomPanel
@onready var create_heading: Label = %CreateHeading
@onready var timer_label: Label = %TimerLabel
@onready var timer_row: HBoxContainer = %TimerRow
@onready var create_room_btn: Button = %CreateRoomBtn
@onready var join_heading: Label = %JoinHeading
@onready var room_code_input: LineEdit = %RoomCodeInput
@onready var join_room_btn: Button = %JoinRoomBtn
@onready var error_label: Label = %ErrorLabel

@onready var waiting_panel: PanelContainer = %WaitingPanel
@onready var waiting_title: Label = %WaitingTitle
@onready var waiting_sub: Label = %WaitingSub
@onready var code_box: PanelContainer = %CodeBox
@onready var big_code_label: Label = %BigCodeLabel
@onready var copy_code_btn: Button = %CopyCodeBtn
@onready var waiting_timer_label: Label = %WaitingTimerLabel
@onready var waiting_spinner_label: Label = %WaitingSpinnerLabel
@onready var cancel_room_btn: Button = %CancelRoomBtn

var _avatar_idx: int = 0
var _selected_timer: int = 0
var _avatar_buttons: Array[Button] = []
var _timer_buttons: Array[Button] = []
var _current_room_code: String = ""
var _wait_dots_time: float = 0.0

func _ready() -> void:
	theme = UITheme.get_theme()
	if PillowfortGamepad != null and PillowfortGamepad.has_method("clear_controls"):
		PillowfortGamepad.clear_controls()

	_avatar_idx = LeaderboardManager.saved_avatar_idx
	name_input.text = LeaderboardManager.saved_player_name
	server_url_input.text = NetworkManager.get_server_url()
	_selected_timer = GameState.turn_timer_seconds

	_setup_styles()
	_build_avatar_picker()
	_build_timer_picker()
	_refresh_avatar_highlights()
	_refresh_timer_ui()
	_update_mute_label()
	_refresh_connection_status()

	back_btn.pressed.connect(_on_back_pressed)
	mute_btn.pressed.connect(_on_mute_pressed)
	AudioManager.mute_changed.connect(_on_mute_changed)
	server_toggle_btn.pressed.connect(_on_server_toggle_pressed)
	reset_url_btn.pressed.connect(_on_reset_url_pressed)
	test_connect_btn.pressed.connect(_on_test_connect_pressed)
	create_room_btn.pressed.connect(_on_create_room_pressed)
	join_room_btn.pressed.connect(_on_join_room_pressed)
	room_code_input.text_changed.connect(_on_room_code_changed)
	room_code_input.text_submitted.connect(func(_t: String) -> void: _on_join_room_pressed())
	copy_code_btn.pressed.connect(_on_copy_code_pressed)
	cancel_room_btn.pressed.connect(_on_cancel_room_pressed)

	NetworkManager.connected_to_server.connect(_on_ws_connected)
	NetworkManager.disconnected_from_server.connect(_on_ws_disconnected)
	NetworkManager.connection_error.connect(_on_ws_error)
	NetworkManager.server_error.connect(_on_ws_error)
	NetworkManager.room_created.connect(_on_room_created)
	NetworkManager.room_state_updated.connect(_on_room_state_updated)

	waiting_panel.visible = false
	lobby_split.visible = true
	error_label.visible = false

	get_viewport().size_changed.connect(_on_viewport_resized)
	_on_viewport_resized()

func _exit_tree() -> void:
	if NetworkManager.connected_to_server.is_connected(_on_ws_connected):
		NetworkManager.connected_to_server.disconnect(_on_ws_connected)
	if NetworkManager.disconnected_from_server.is_connected(_on_ws_disconnected):
		NetworkManager.disconnected_from_server.disconnect(_on_ws_disconnected)
	if NetworkManager.connection_error.is_connected(_on_ws_error):
		NetworkManager.connection_error.disconnect(_on_ws_error)
	if NetworkManager.server_error.is_connected(_on_ws_error):
		NetworkManager.server_error.disconnect(_on_ws_error)
	if NetworkManager.room_created.is_connected(_on_room_created):
		NetworkManager.room_created.disconnect(_on_room_created)
	if NetworkManager.room_state_updated.is_connected(_on_room_state_updated):
		NetworkManager.room_state_updated.disconnect(_on_room_state_updated)

func _process(delta: float) -> void:
	if waiting_panel.visible:
		_wait_dots_time += delta
		var dots: int = (int(_wait_dots_time * 2.0) % 3) + 1
		waiting_spinner_label.text = "Waiting for Player 2 to join" + ".".repeat(dots)

func _setup_styles() -> void:
	status_bar.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_PANEL, UITheme.COL_BORDER_SUBTLE, 14, 2, 14, 10))
	server_settings_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_PANEL_DARK, UITheme.COL_TEAL, 14, 2, 16, 12))
	profile_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_PANEL, UITheme.COL_CORAL, 20, 2, 20, 18))
	room_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_PANEL, UITheme.COL_TEAL, 20, 2, 20, 18))
	waiting_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_PANEL_DARK, UITheme.COL_GOLD, 24, 3, 28, 24))
	code_box.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_CARD, UITheme.COL_GOLD, 16, 2, 22, 12))

	title_badge.add_theme_font_override("font", UITheme.get_display_font())
	title_badge.add_theme_font_size_override("font_size", 24)
	title_badge.add_theme_color_override("font_color", UITheme.COL_GOLD)

	status_label.add_theme_font_override("font", UITheme.get_body_font())
	status_label.add_theme_font_size_override("font_size", 15)

	server_help_label.add_theme_font_override("font", UITheme.get_body_font())
	server_help_label.add_theme_font_size_override("font_size", 14)
	server_help_label.add_theme_color_override("font_color", UITheme.COL_TEXT_MUTED)

	profile_heading.add_theme_font_override("font", UITheme.get_display_font())
	profile_heading.add_theme_font_size_override("font_size", 24)
	profile_heading.add_theme_color_override("font_color", UITheme.COL_CORAL)

	create_heading.add_theme_font_override("font", UITheme.get_display_font())
	create_heading.add_theme_font_size_override("font_size", 22)
	create_heading.add_theme_color_override("font_color", UITheme.COL_GOLD)

	join_heading.add_theme_font_override("font", UITheme.get_display_font())
	join_heading.add_theme_font_size_override("font_size", 22)
	join_heading.add_theme_color_override("font_color", UITheme.COL_TEAL)

	error_label.add_theme_font_override("font", UITheme.get_body_font())
	error_label.add_theme_font_size_override("font_size", 15)
	error_label.add_theme_color_override("font_color", UITheme.COL_CORAL)

	waiting_title.add_theme_font_override("font", UITheme.get_display_font())
	waiting_title.add_theme_font_size_override("font_size", 30)
	waiting_title.add_theme_color_override("font_color", UITheme.COL_GOLD)

	waiting_sub.add_theme_font_override("font", UITheme.get_body_font())
	waiting_sub.add_theme_font_size_override("font_size", 16)
	waiting_sub.add_theme_color_override("font_color", UITheme.COL_TEXT_MUTED)

	big_code_label.add_theme_font_override("font", UITheme.get_display_font())
	big_code_label.add_theme_font_size_override("font_size", 46)
	big_code_label.add_theme_color_override("font_color", UITheme.COL_GOLD)

	waiting_timer_label.add_theme_font_override("font", UITheme.get_display_font())
	waiting_timer_label.add_theme_font_size_override("font_size", 17)
	waiting_timer_label.add_theme_color_override("font_color", UITheme.COL_TEAL)

	waiting_spinner_label.add_theme_font_override("font", UITheme.get_display_font())
	waiting_spinner_label.add_theme_font_size_override("font_size", 20)
	waiting_spinner_label.add_theme_color_override("font_color", UITheme.COL_MINT)

	UITheme.style_secondary_button(back_btn, UITheme.COL_BORDER_SUBTLE, 16)
	UITheme.style_secondary_button(mute_btn, UITheme.COL_BORDER_SUBTLE, 16)
	UITheme.style_secondary_button(server_toggle_btn, UITheme.COL_TEAL, 15)
	UITheme.style_secondary_button(reset_url_btn, UITheme.COL_BORDER_SUBTLE, 15)
	UITheme.style_secondary_button(test_connect_btn, UITheme.COL_MINT, 15)
	UITheme.style_primary_button(create_room_btn, UITheme.COL_GOLD, UITheme.COL_GOLD_DARK, UITheme.COL_TEXT_DARK, 22)
	UITheme.style_primary_button(join_room_btn, UITheme.COL_TEAL, UITheme.COL_TEAL_DARK, UITheme.COL_TEXT_DARK, 20)
	UITheme.style_secondary_button(copy_code_btn, UITheme.COL_GOLD, 16)
	UITheme.style_secondary_button(cancel_room_btn, UITheme.COL_CORAL, 17)

func _build_avatar_picker() -> void:
	for child in avatar_grid.get_children():
		child.queue_free()
	_avatar_buttons.clear()

	var dim: float = 72.0 if UITheme.is_touch() else 64.0
	for i in range(GameState.AVATAR_PATHS.size()):
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(dim, dim)
		btn.focus_mode = Control.FOCUS_NONE
		btn.icon = GameState.get_avatar_texture(i)
		btn.expand_icon = true
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.tooltip_text = GameState.AVATAR_NAMES[i]
		btn.pressed.connect(_on_avatar_selected.bind(i))
		avatar_grid.add_child(btn)
		_avatar_buttons.append(btn)

func _refresh_avatar_highlights() -> void:
	for i in range(_avatar_buttons.size()):
		var btn: Button = _avatar_buttons[i]
		if i == _avatar_idx:
			var sb := UITheme.make_button_style(UITheme.COL_CORAL.darkened(0.35), UITheme.COL_GOLD, 16, 3, 6, 6, 3)
			btn.add_theme_stylebox_override("normal", sb)
			btn.add_theme_stylebox_override("hover", sb)
			btn.add_theme_stylebox_override("pressed", sb)
		else:
			var sb := UITheme.make_button_style(UITheme.COL_BG_CARD, UITheme.COL_BORDER_SUBTLE, 16, 2, 6, 6, 1)
			btn.add_theme_stylebox_override("normal", sb)
			btn.add_theme_stylebox_override("hover", UITheme.make_button_style(UITheme.COL_BG_CARD.lightened(0.12), UITheme.COL_GOLD, 16, 2, 6, 6, 2))
			btn.add_theme_stylebox_override("pressed", sb)

func _build_timer_picker() -> void:
	for child in timer_row.get_children():
		child.queue_free()
	_timer_buttons.clear()

	var btn_h: float = 48.0 if UITheme.is_touch() else 36.0
	for secs in GameState.TURN_TIMER_OPTIONS:
		var btn := Button.new()
		btn.text = "Off" if secs == 0 else "%ds" % secs
		btn.custom_minimum_size = Vector2(52, btn_h)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(_on_timer_selected.bind(secs))
		timer_row.add_child(btn)
		_timer_buttons.append(btn)

func _refresh_timer_ui() -> void:
	timer_label.text = "Turn Timer: Off" if _selected_timer <= 0 else "Turn Timer: %ds per turn" % _selected_timer
	var fs: int = 18 if UITheme.is_touch() else 15
	for i in range(GameState.TURN_TIMER_OPTIONS.size()):
		var secs: int = GameState.TURN_TIMER_OPTIONS[i]
		var btn: Button = _timer_buttons[i]
		btn.add_theme_font_override("font", UITheme.get_display_font())
		btn.add_theme_font_size_override("font_size", fs)
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		if secs == _selected_timer:
			btn.add_theme_color_override("font_color", UITheme.COL_TEXT_DARK)
			btn.add_theme_color_override("font_hover_color", UITheme.COL_TEXT_DARK)
			btn.add_theme_color_override("font_pressed_color", UITheme.COL_TEXT_DARK)
			var sb := UITheme.make_button_style(UITheme.COL_GOLD, UITheme.COL_GOLD_DARK, 10, 2, 6, 4, 2)
			btn.add_theme_stylebox_override("normal", sb)
			btn.add_theme_stylebox_override("hover", UITheme.make_button_style(UITheme.COL_GOLD.lightened(0.08), UITheme.COL_GOLD_DARK, 10, 2, 6, 4, 2))
			btn.add_theme_stylebox_override("pressed", sb)
		else:
			btn.add_theme_color_override("font_color", UITheme.COL_TEXT_LIGHT)
			btn.add_theme_color_override("font_hover_color", UITheme.COL_GOLD)
			btn.add_theme_color_override("font_pressed_color", UITheme.COL_GOLD)
			var sb := UITheme.make_button_style(UITheme.COL_BG_CARD, UITheme.COL_BORDER_SUBTLE, 10, 2, 6, 4, 1)
			btn.add_theme_stylebox_override("normal", sb)
			btn.add_theme_stylebox_override("hover", UITheme.make_button_style(UITheme.COL_BG_CARD.lightened(0.12), UITheme.COL_GOLD, 10, 2, 6, 4, 2))
			btn.add_theme_stylebox_override("pressed", sb)

func _refresh_connection_status() -> void:
	var url: String = server_url_input.text.strip_edges()
	if url.is_empty():
		url = NetworkManager.get_server_url()
	if NetworkManager.is_ws_connected():
		status_label.text = "Connected • %s" % NetworkManager.get_server_url()
		status_label.add_theme_color_override("font_color", UITheme.COL_MINT)
	elif NetworkManager.is_ws_connecting():
		status_label.text = "Connecting to %s..." % NetworkManager.get_server_url()
		status_label.add_theme_color_override("font_color", UITheme.COL_GOLD)
	else:
		status_label.text = "Not connected • %s" % url
		status_label.add_theme_color_override("font_color", UITheme.COL_TEXT_MUTED)

func _show_error(msg: String) -> void:
	error_label.text = msg
	error_label.visible = not msg.is_empty()

func _get_clean_name() -> String:
	var n: String = name_input.text.strip_edges().substr(0, 16)
	return "Player" if n.is_empty() else n

func _get_target_url() -> String:
	var u: String = server_url_input.text.strip_edges()
	if u.is_empty():
		u = NetworkManager.get_default_server_url()
		server_url_input.text = u
	return u

func _on_avatar_selected(idx: int) -> void:
	AudioManager.play_tap()
	_avatar_idx = idx
	_refresh_avatar_highlights()

func _on_timer_selected(secs: int) -> void:
	if _selected_timer == secs:
		return
	AudioManager.play_tap()
	_selected_timer = secs
	_refresh_timer_ui()

func _on_room_code_changed(new_text: String) -> void:
	var upper: String = new_text.to_upper()
	if upper != new_text:
		var caret: int = room_code_input.caret_column
		room_code_input.text = upper
		room_code_input.caret_column = mini(caret, upper.length())

func _on_server_toggle_pressed() -> void:
	AudioManager.play_tap()
	server_settings_panel.visible = not server_settings_panel.visible

func _on_reset_url_pressed() -> void:
	AudioManager.play_tap()
	var def_url: String = NetworkManager.get_default_server_url()
	server_url_input.text = def_url
	NetworkManager.set_server_url(def_url)
	_refresh_connection_status()

func _on_test_connect_pressed() -> void:
	AudioManager.play_tap()
	_show_error("")
	var url: String = _get_target_url()
	LeaderboardManager.save_profile(_get_clean_name(), _avatar_idx, url)
	NetworkManager.connect_to_server(url)
	_refresh_connection_status()

func _on_create_room_pressed() -> void:
	AudioManager.play_call()
	_show_error("")
	var pname: String = _get_clean_name()
	var url: String = _get_target_url()
	LeaderboardManager.save_profile(pname, _avatar_idx, url)
	create_room_btn.disabled = true
	join_room_btn.disabled = true
	NetworkManager.create_room(pname, _avatar_idx, _selected_timer, url)
	_refresh_connection_status()

func _on_join_room_pressed() -> void:
	var code: String = room_code_input.text.strip_edges().to_upper()
	if code.length() < 4:
		AudioManager.play_tap()
		_show_error("Please enter a valid 4-character room code.")
		return
	AudioManager.play_call()
	_show_error("")
	var pname: String = _get_clean_name()
	var url: String = _get_target_url()
	LeaderboardManager.save_profile(pname, _avatar_idx, url)
	create_room_btn.disabled = true
	join_room_btn.disabled = true
	NetworkManager.join_room(code, pname, _avatar_idx, url)
	_refresh_connection_status()

func _on_room_created(data: Dictionary) -> void:
	create_room_btn.disabled = false
	join_room_btn.disabled = false
	_current_room_code = str(data.get("code", ""))
	var t_secs: int = int(data.get("turn_timer_seconds", 0))
	big_code_label.text = _current_room_code
	waiting_timer_label.text = "Turn Timer: Off" if t_secs <= 0 else "Turn Timer: %ds per turn" % t_secs
	copy_code_btn.text = "Copy"
	lobby_split.visible = false
	waiting_panel.visible = true
	_refresh_connection_status()

func _on_room_state_updated(data: Dictionary) -> void:
	var phase: String = str(data.get("phase", ""))
	if phase == "setup":
		var code: String = str(data.get("code", _current_room_code))
		var seat_idx: int = int(data.get("seat_idx", 0))
		var timer_secs: int = int(data.get("turn_timer_seconds", 0))
		var start_p: int = int(data.get("starting_player", 0))
		var srv_players: Array = data["players"] if data.get("players") is Array else []
		GameState.start_online_session(code, seat_idx, timer_secs, srv_players, start_p)
		AudioManager.play_go()
		get_tree().change_scene_to_file("res://scenes/setup_screen.tscn")

func _on_copy_code_pressed() -> void:
	AudioManager.play_tap()
	if not _current_room_code.is_empty():
		DisplayServer.clipboard_set(_current_room_code)
		copy_code_btn.text = "Copied!"

func _on_cancel_room_pressed() -> void:
	AudioManager.play_tap()
	NetworkManager.leave_room()
	_current_room_code = ""
	waiting_panel.visible = false
	lobby_split.visible = true
	create_room_btn.disabled = false
	join_room_btn.disabled = false

func _on_ws_connected() -> void:
	_refresh_connection_status()

func _on_ws_disconnected(reason: String) -> void:
	create_room_btn.disabled = false
	join_room_btn.disabled = false
	waiting_panel.visible = false
	lobby_split.visible = true
	_refresh_connection_status()
	if not reason.is_empty() and reason != "Disconnected":
		_show_error("Disconnected: %s" % reason)

func _on_ws_error(message: String) -> void:
	create_room_btn.disabled = false
	join_room_btn.disabled = false
	_refresh_connection_status()
	_show_error(message)

func _on_back_pressed() -> void:
	AudioManager.play_tap()
	if not _current_room_code.is_empty():
		NetworkManager.leave_room()
	GameState.leave_online_mode()
	get_tree().change_scene_to_file("res://scenes/title_screen.tscn")

func _on_mute_pressed() -> void:
	AudioManager.toggle_mute()
	if not AudioManager.is_muted():
		AudioManager.play_tap()

func _on_mute_changed(_muted: bool) -> void:
	_update_mute_label()

func _update_mute_label() -> void:
	mute_btn.text = "Sound: OFF" if AudioManager.is_muted() else "Sound: ON"

func _on_viewport_resized() -> void:
	var vp: Vector2 = get_viewport_rect().size
	var portrait: bool = vp.y > vp.x
	lobby_split.vertical = portrait
	var panel_w: float = clampf(vp.x - 56.0, 320.0, 520.0) if portrait else clampf(vp.x * 0.42, 340.0, 440.0)
	profile_panel.custom_minimum_size.x = panel_w
	room_panel.custom_minimum_size.x = panel_w
	waiting_panel.custom_minimum_size.x = minf(vp.x - 48.0, 520.0)
