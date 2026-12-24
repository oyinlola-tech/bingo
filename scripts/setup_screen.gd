extends Control

@onready var back_btn: Button = %BackBtn
@onready var mute_btn: Button = %MuteBtn
@onready var step_badge: Label = %StepBadge
@onready var main_split: BoxContainer = %MainSplit
@onready var profile_panel: PanelContainer = %ProfilePanel
@onready var board_panel: PanelContainer = %BoardPanel
@onready var player_heading: Label = %PlayerHeading
@onready var local_profile_box: VBoxContainer = %LocalProfileBox
@onready var name_input: LineEdit = %NameInput
@onready var avatar_grid: GridContainer = %AvatarGrid
@onready var turn_timer_label: Label = %TurnTimerLabel
@onready var turn_timer_row: HBoxContainer = %TurnTimerRow
@onready var online_status_box: VBoxContainer = %OnlineStatusBox
@onready var online_room_info: Label = %OnlineRoomInfo
@onready var opponent_card: PanelContainer = %OpponentCard
@onready var opponent_avatar: TextureRect = %OpponentAvatar
@onready var opponent_name_label: Label = %OpponentNameLabel
@onready var opponent_ready_label: Label = %OpponentReadyLabel
@onready var mode_hint: Label = %ModeHint
@onready var board_grid: GridContainer = %BoardGrid
@onready var shuffle_btn: Button = %ShuffleBtn
@onready var place_mode_btn: Button = %PlaceModeBtn
@onready var undo_btn: Button = %UndoBtn
@onready var ready_btn: Button = %ReadyBtn

@onready var pass_overlay: ColorRect = %PassOverlay
@onready var pass_panel: PanelContainer = %PassPanel
@onready var pass_avatar: TextureRect = %PassAvatar
@onready var pass_title: Label = %PassTitle
@onready var pass_subtitle: Label = %PassSubtitle
@onready var pass_continue_btn: Button = %PassContinueBtn

@onready var disconnect_overlay: ColorRect = %DisconnectOverlay
@onready var disconnect_panel: PanelContainer = %DisconnectPanel
@onready var disconnect_title: Label = %DisconnectTitle
@onready var disconnect_sub: Label = %DisconnectSub
@onready var disconnect_ok_btn: Button = %DisconnectOkBtn

var _setup_player_idx: int = 0
var _working_board: Array[int] = []
var _selected_cell: int = -1
var _place_mode: bool = false
var _next_place_num: int = 1
var _place_history: Array[int] = []
var _online_board_locked: bool = false
var _start_button: Button

var _tile_buttons: Array[Button] = []
var _avatar_buttons: Array[Button] = []
var _timer_buttons: Array[Button] = []
var _mobile_name_callback: JavaScriptObject
var _mobile_board_tools: VBoxContainer
var _mobile_undo: Button
@onready var main_scroll: ScrollContainer = $HUDLayer/SafeMargin/RootVBox/MainScroll

func _ready() -> void:
	theme = UITheme.get_theme()
	if PillowfortGamepad != null and PillowfortGamepad.has_method("clear_controls"):
		PillowfortGamepad.clear_controls()

	_setup_static_styles()
	_build_avatar_picker()
	_build_turn_timer_picker()
	_build_board_grid()
	_build_mobile_board_tools()

	back_btn.pressed.connect(_on_back_pressed)
	mute_btn.pressed.connect(_on_mute_pressed)
	AudioManager.mute_changed.connect(_on_mute_changed)
	name_input.text_changed.connect(_on_name_changed)
	shuffle_btn.pressed.connect(_on_shuffle_pressed)
	place_mode_btn.pressed.connect(_on_place_mode_pressed)
	undo_btn.pressed.connect(_on_undo_pressed)
	ready_btn.pressed.connect(_on_ready_pressed)
	pass_continue_btn.pressed.connect(_on_pass_continue_pressed)
	disconnect_ok_btn.pressed.connect(_on_disconnect_ok_pressed)

	pass_overlay.visible = false
	disconnect_overlay.visible = false
	_update_mute_label()

	if GameState.is_online:
		_online_board_locked = bool(GameState.online_ready_flags[GameState.local_player_idx])
		if GameState.local_player_idx == 0:
			_start_button = Button.new()
			_start_button.text = "Start game"
			UITheme.style_primary_button(_start_button, UITheme.COL_MINT, UITheme.COL_MINT_DARK)
			ready_btn.get_parent().add_child(_start_button)
			_start_button.pressed.connect(func(): NetworkManager.start_room())
		back_btn.text = "< Leave Room"
		local_profile_box.visible = false
		online_status_box.visible = true
		NetworkManager.player_ready_updated.connect(_on_online_player_ready)
		NetworkManager.match_started.connect(_on_online_match_started)
		NetworkManager.opponent_disconnected.connect(_on_online_opponent_disconnected)
		NetworkManager.disconnected_from_server.connect(_on_online_server_disconnected)
		_load_player_setup(GameState.local_player_idx)
		if _online_board_locked and NetworkManager.state.get("board") is Array:
			_working_board.assign(NetworkManager.state.board)
			GameState.players[GameState.local_player_idx]["board"] = _working_board.duplicate()
			_refresh_board_ui()
		_refresh_online_status()
	else:
		back_btn.text = "< Title"
		local_profile_box.visible = true
		online_status_box.visible = false
		_load_player_setup(0)

	get_viewport().size_changed.connect(_on_viewport_resized)
	_on_viewport_resized()
	if MobileWebInput.is_active() and not GameState.is_online:
		name_input.virtual_keyboard_enabled = false
		_mobile_name_callback = JavaScriptBridge.create_callback(func(args: Array):
			if not args.is_empty():
				name_input.text = str(args[0])
				_on_name_changed(name_input.text)
		)
		MobileWebInput.bridge.create("display_name", "Display name", false, "nickname", _mobile_name_callback, 16)

func _process(_delta: float) -> void:
	if not _mobile_name_callback or not MobileWebInput.is_active():
		return
	var rect: Rect2 = name_input.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, name_input.size)
	var bounds: Rect2 = main_scroll.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, main_scroll.size)
	var clip := rect.intersection(bounds)
	var viewport := get_viewport_rect().size
	MobileWebInput.bridge.place("display_name", rect.position.x, rect.position.y, rect.size.x, rect.size.y,
		viewport.x, viewport.y, name_input.text, name_input.is_visible_in_tree() and clip.has_area(),
		(clip.position.x - rect.position.x) / maxf(rect.size.x, 1),
		(clip.position.y - rect.position.y) / maxf(rect.size.y, 1),
		(rect.end.x - clip.end.x) / maxf(rect.size.x, 1),
		(rect.end.y - clip.end.y) / maxf(rect.size.y, 1))

func _exit_tree() -> void:
	if _mobile_name_callback and MobileWebInput.is_active():
		MobileWebInput.bridge.clear()
		_mobile_name_callback = null
	if NetworkManager.player_ready_updated.is_connected(_on_online_player_ready):
		NetworkManager.player_ready_updated.disconnect(_on_online_player_ready)
	if NetworkManager.match_started.is_connected(_on_online_match_started):
		NetworkManager.match_started.disconnect(_on_online_match_started)
	if NetworkManager.opponent_disconnected.is_connected(_on_online_opponent_disconnected):
		NetworkManager.opponent_disconnected.disconnect(_on_online_opponent_disconnected)
	if NetworkManager.disconnected_from_server.is_connected(_on_online_server_disconnected):
		NetworkManager.disconnected_from_server.disconnect(_on_online_server_disconnected)

func _setup_static_styles() -> void:
	profile_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_PANEL, UITheme.COL_BORDER_SUBTLE, 20, 2, 20, 18))
	board_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_PANEL, UITheme.COL_BORDER_SUBTLE, 20, 2, 18, 18))
	pass_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_PANEL_DARK, UITheme.COL_GOLD, 24, 3, 32, 28))
	opponent_card.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_CARD, UITheme.COL_BORDER_SUBTLE, 14, 2, 12, 10))
	disconnect_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_PANEL_DARK, UITheme.COL_CORAL, 22, 3, 28, 24))

	step_badge.add_theme_font_override("font", UITheme.get_display_font())
	step_badge.add_theme_font_size_override("font_size", 24)
	step_badge.add_theme_color_override("font_color", UITheme.COL_GOLD)

	player_heading.add_theme_font_override("font", UITheme.get_display_font())
	player_heading.add_theme_font_size_override("font_size", 28)

	online_room_info.add_theme_font_override("font", UITheme.get_display_font())
	online_room_info.add_theme_font_size_override("font_size", 16)
	online_room_info.add_theme_color_override("font_color", UITheme.COL_GOLD)

	opponent_name_label.add_theme_font_override("font", UITheme.get_display_font())
	opponent_name_label.add_theme_font_size_override("font_size", 20)
	opponent_name_label.add_theme_color_override("font_color", UITheme.COL_TEXT_LIGHT)

	opponent_ready_label.add_theme_font_override("font", UITheme.get_body_font())
	opponent_ready_label.add_theme_font_size_override("font_size", 15)
	opponent_ready_label.add_theme_color_override("font_color", UITheme.COL_TEXT_MUTED)

	disconnect_title.add_theme_font_override("font", UITheme.get_display_font())
	disconnect_title.add_theme_font_size_override("font_size", 28)
	disconnect_title.add_theme_color_override("font_color", UITheme.COL_CORAL)

	disconnect_sub.add_theme_font_override("font", UITheme.get_body_font())
	disconnect_sub.add_theme_font_size_override("font_size", 17)
	disconnect_sub.add_theme_color_override("font_color", UITheme.COL_TEXT_LIGHT)

	mode_hint.add_theme_font_override("font", UITheme.get_body_font())
	mode_hint.add_theme_font_size_override("font_size", 15)
	mode_hint.add_theme_color_override("font_color", UITheme.COL_TEXT_MUTED)

	pass_title.add_theme_font_override("font", UITheme.get_display_font())
	pass_title.add_theme_font_size_override("font_size", 34)
	pass_title.add_theme_color_override("font_color", UITheme.COL_GOLD)

	pass_subtitle.add_theme_font_override("font", UITheme.get_body_font())
	pass_subtitle.add_theme_font_size_override("font_size", 18)
	pass_subtitle.add_theme_color_override("font_color", UITheme.COL_TEXT_LIGHT)

	UITheme.style_secondary_button(back_btn, UITheme.COL_BORDER_SUBTLE, 16)
	UITheme.style_secondary_button(mute_btn, UITheme.COL_BORDER_SUBTLE, 16)
	UITheme.style_secondary_button(shuffle_btn, UITheme.COL_TEAL, 17)
	UITheme.style_secondary_button(place_mode_btn, UITheme.COL_GOLD, 17)
	UITheme.style_secondary_button(undo_btn, UITheme.COL_CORAL, 17)
	UITheme.style_primary_button(ready_btn, UITheme.COL_MINT, UITheme.COL_MINT_DARK, UITheme.COL_TEXT_DARK, 22)
	UITheme.style_primary_button(pass_continue_btn, UITheme.COL_GOLD, UITheme.COL_GOLD_DARK, UITheme.COL_TEXT_DARK, 22)
	UITheme.style_primary_button(disconnect_ok_btn, UITheme.COL_GOLD, UITheme.COL_GOLD_DARK, UITheme.COL_TEXT_DARK, 20)

func _build_avatar_picker() -> void:
	for child in avatar_grid.get_children():
		child.queue_free()
	_avatar_buttons.clear()

	var avatar_dim: float = 72.0 if UITheme.is_touch() else 64.0
	for i in range(GameState.AVATAR_PATHS.size()):
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(avatar_dim, avatar_dim)
		btn.focus_mode = Control.FOCUS_NONE
		btn.icon = GameState.get_avatar_texture(i)
		btn.expand_icon = true
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.tooltip_text = GameState.AVATAR_NAMES[i]
		btn.pressed.connect(_on_avatar_selected.bind(i))
		avatar_grid.add_child(btn)
		_avatar_buttons.append(btn)

func _build_turn_timer_picker() -> void:
	for child in turn_timer_row.get_children():
		child.queue_free()
	_timer_buttons.clear()

	var btn_h: float = 48.0 if UITheme.is_touch() else 36.0
	for secs in GameState.TURN_TIMER_OPTIONS:
		var btn := Button.new()
		btn.text = "Off" if secs == 0 else "%ds" % secs
		btn.custom_minimum_size = Vector2(52, btn_h)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(_on_turn_timer_selected.bind(secs))
		turn_timer_row.add_child(btn)
		_timer_buttons.append(btn)

func _refresh_turn_timer_ui() -> void:
	if GameState.is_turn_timer_enabled():
		turn_timer_label.text = "Turn Timer: %ds per turn" % GameState.turn_timer_seconds
	else:
		turn_timer_label.text = "Turn Timer: Off"

	var fs: int = 18 if UITheme.is_touch() else 15
	for i in range(GameState.TURN_TIMER_OPTIONS.size()):
		var secs: int = GameState.TURN_TIMER_OPTIONS[i]
		var btn: Button = _timer_buttons[i]
		btn.add_theme_font_override("font", UITheme.get_display_font())
		btn.add_theme_font_size_override("font_size", fs)
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		if secs == GameState.turn_timer_seconds:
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

func _on_turn_timer_selected(secs: int) -> void:
	if GameState.turn_timer_seconds == secs:
		return
	AudioManager.play_tap()
	GameState.turn_timer_seconds = secs
	_refresh_turn_timer_ui()

func _build_board_grid() -> void:
	for child in board_grid.get_children():
		child.queue_free()
	_tile_buttons.clear()

	for i in range(25):
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(74, 74)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(_on_tile_pressed.bind(i))
		board_grid.add_child(btn)
		_tile_buttons.append(btn)

func _build_mobile_board_tools() -> void:
	_mobile_board_tools = VBoxContainer.new()
	_mobile_board_tools.visible = false
	board_grid.get_parent().add_child(_mobile_board_tools)
	_mobile_undo = Button.new()
	_mobile_undo.text = "Undo last placement"
	_mobile_undo.custom_minimum_size.y = 52
	UITheme.style_secondary_button(_mobile_undo)
	_mobile_board_tools.add_child(_mobile_undo)
	_mobile_undo.pressed.connect(_on_undo_pressed)
	var fill := Button.new()
	fill.text = "Fill remaining and return"
	fill.custom_minimum_size.y = 52
	UITheme.style_secondary_button(fill)
	_mobile_board_tools.add_child(fill)
	fill.pressed.connect(_on_place_mode_pressed)

func _sync_mobile_board_layout() -> void:
	if not is_instance_valid(_mobile_board_tools):
		return
	var viewport := get_viewport_rect().size
	var board_first := viewport.y > viewport.x and _place_mode
	_mobile_board_tools.visible = board_first
	_mobile_undo.disabled = _place_history.is_empty()
	var first: Control = board_panel if board_first else profile_panel
	if main_split.get_child(0) != first:
		main_split.move_child(first,0)
		main_scroll.set_deferred("scroll_vertical",0)

func _load_player_setup(p_idx: int) -> void:
	_setup_player_idx = p_idx
	var p: Dictionary = GameState.players[p_idx]
	var accent: Color = p["accent"]

	if GameState.is_online:
		step_badge.text = "ONLINE SETUP • ROOM %s" % GameState.online_room_code
		player_heading.text = "%s (You)" % String(p["name"])
	else:
		step_badge.text = "SETUP • PLAYER %d OF 2" % (p_idx + 1)
		player_heading.text = "Player %d Setup" % (p_idx + 1)
	player_heading.add_theme_color_override("font_color", accent)
	profile_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_PANEL, accent, 20, 2, 20, 16))
	board_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_PANEL, accent, 20, 2, 18, 18))

	name_input.text = String(p["name"])
	_working_board = []
	var existing: Array = p["board"]
	for v in existing:
		_working_board.append(int(v))
	if not GameState.is_board_valid(_working_board):
		_working_board = GameState.generate_random_board()

	_selected_cell = -1
	_place_mode = false
	_next_place_num = 1
	_place_history.clear()

	_refresh_avatar_highlights()
	_refresh_turn_timer_ui()
	_refresh_board_ui()

func _refresh_online_status() -> void:
	if not GameState.is_online:
		return
	var timer_str: String = "Off" if not GameState.is_turn_timer_enabled() else "%ds" % GameState.turn_timer_seconds
	online_room_info.text = "Room: %s • Turn Timer: %s" % [GameState.online_room_code, timer_str]

	var opp_idx: int = 1 - GameState.local_player_idx
	var opp: Dictionary = GameState.players[opp_idx]
	opponent_avatar.texture = GameState.get_avatar_texture(int(opp["avatar_idx"]))
	opponent_name_label.text = String(opp["name"])
	if is_instance_valid(_start_button):
		_start_button.visible = true
		_start_button.disabled = not (GameState.online_ready_flags[0] and GameState.online_ready_flags[1])
	var opp_ready: bool = GameState.online_ready_flags[opp_idx]
	if opp_ready:
		opponent_ready_label.text = "READY!"
		opponent_ready_label.add_theme_color_override("font_color", UITheme.COL_MINT)
		opponent_card.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_CARD, UITheme.COL_MINT, 14, 2, 12, 10))
	else:
		opponent_ready_label.text = "Arranging board..."
		opponent_ready_label.add_theme_color_override("font_color", UITheme.COL_GOLD)
		opponent_card.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_CARD, UITheme.COL_BORDER_SUBTLE, 14, 2, 12, 10))

func _refresh_avatar_highlights() -> void:
	var chosen: int = int(GameState.players[_setup_player_idx]["avatar_idx"])
	var accent: Color = GameState.players[_setup_player_idx]["accent"]
	for i in range(_avatar_buttons.size()):
		var btn: Button = _avatar_buttons[i]
		if i == chosen:
			var sb := UITheme.make_button_style(accent.darkened(0.35), UITheme.COL_GOLD, 16, 3, 6, 6, 3)
			btn.add_theme_stylebox_override("normal", sb)
			btn.add_theme_stylebox_override("hover", sb)
			btn.add_theme_stylebox_override("pressed", sb)
		else:
			var sb := UITheme.make_button_style(UITheme.COL_BG_CARD, UITheme.COL_BORDER_SUBTLE, 16, 2, 6, 6, 1)
			btn.add_theme_stylebox_override("normal", sb)
			btn.add_theme_stylebox_override("hover", UITheme.make_button_style(UITheme.COL_BG_CARD.lightened(0.12), UITheme.COL_GOLD, 16, 2, 6, 6, 2))
			btn.add_theme_stylebox_override("pressed", sb)

func _refresh_board_ui() -> void:
	_sync_mobile_board_layout()
	var accent: Color = GameState.players[_setup_player_idx]["accent"]
	var vp: Vector2 = get_viewport_rect().size
	var tile_fs: int = 22 if vp.x < 700.0 else 26

	for i in range(25):
		var btn: Button = _tile_buttons[i]
		var val: int = _working_board[i]
		btn.disabled = _online_board_locked
		if val <= 0:
			btn.text = "·"
			UITheme.style_grid_tile(btn, "empty", accent, tile_fs)
		elif i == _selected_cell:
			btn.text = str(val)
			UITheme.style_grid_tile(btn, "selected", accent, tile_fs)
		else:
			btn.text = str(val)
			UITheme.style_grid_tile(btn, "uncalled", accent, tile_fs)

	var valid: bool = GameState.is_board_valid(_working_board)
	shuffle_btn.disabled = _online_board_locked
	place_mode_btn.disabled = _online_board_locked
	undo_btn.visible = _place_mode and not _online_board_locked
	undo_btn.disabled = _place_history.is_empty()

	if GameState.is_online:
		if _online_board_locked:
			ready_btn.disabled = true
			ready_btn.text = "WAITING FOR OPPONENT..."
			mode_hint.text = "Board locked in. The host starts when both players are ready."
		else:
			ready_btn.disabled = not valid
			ready_btn.text = "READY - LOCK IN BOARD"
			_set_arrange_hint()
	else:
		ready_btn.disabled = not valid
		ready_btn.text = "READY - %s" % ("NEXT PLAYER" if _setup_player_idx == 0 else "START DUEL")
		_set_arrange_hint()

func _set_arrange_hint() -> void:
	if _place_mode:
		place_mode_btn.text = "Fill Remaining"
		if _next_place_num <= 25:
			mode_hint.text = "Manual Place Mode: Tap empty squares to place #%d (1 to 25)." % _next_place_num
		else:
			mode_hint.text = "All 25 numbers placed! Tap any two tiles to swap, or Confirm Ready."
	else:
		place_mode_btn.text = "Place 1-25"
		if _selected_cell >= 0:
			mode_hint.text = "Selected #%d — tap another tile to swap positions." % _working_board[_selected_cell]
		else:
			var verb: String = "Tap" if UITheme.is_touch() else "Click"
			mode_hint.text = "%s two tiles to swap numbers, Shuffle randomly, or Place 1-25." % verb

func _on_tile_pressed(idx: int) -> void:
	if _online_board_locked:
		return
	if _place_mode and _next_place_num <= 25:
		if _working_board[idx] == 0:
			_working_board[idx] = _next_place_num
			_place_history.append(idx)
			_next_place_num += 1
			AudioManager.play_tap()
			_pop_tile(_tile_buttons[idx])
			if _next_place_num > 25:
				_place_mode = false
			_refresh_board_ui()
		return

	# Swap mode
	if _selected_cell == -1:
		_selected_cell = idx
		AudioManager.play_tap()
	elif _selected_cell == idx:
		_selected_cell = -1
		AudioManager.play_tap()
	else:
		var tmp: int = _working_board[_selected_cell]
		_working_board[_selected_cell] = _working_board[idx]
		_working_board[idx] = tmp
		_pop_tile(_tile_buttons[_selected_cell])
		_pop_tile(_tile_buttons[idx])
		_selected_cell = -1
		AudioManager.play_swap()
	_refresh_board_ui()

func _pop_tile(btn: Button) -> void:
	btn.pivot_offset = btn.size * 0.5
	var tw: Tween = create_tween()
	tw.tween_property(btn, "scale", Vector2(1.12, 1.12), 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(btn, "scale", Vector2.ONE, 0.10)

func _on_shuffle_pressed() -> void:
	if _online_board_locked:
		return
	AudioManager.play_swap()
	_working_board = GameState.generate_random_board()
	_selected_cell = -1
	_place_mode = false
	_next_place_num = 1
	_place_history.clear()
	_refresh_board_ui()

func _on_place_mode_pressed() -> void:
	if _online_board_locked:
		return
	AudioManager.play_tap()
	if not _place_mode:
		_place_mode = true
		_selected_cell = -1
		_next_place_num = 1
		_place_history.clear()
		for i in range(25):
			_working_board[i] = 0
	else:
		# Fill remaining empty cells randomly
		var remaining: Array[int] = []
		for n in range(_next_place_num, 26):
			remaining.append(n)
		remaining.shuffle()
		var r_idx: int = 0
		for i in range(25):
			if _working_board[i] == 0 and r_idx < remaining.size():
				_working_board[i] = remaining[r_idx]
				r_idx += 1
		_place_mode = false
		_next_place_num = 26
	_refresh_board_ui()
func _on_undo_pressed() -> void:
	if _online_board_locked or _place_history.is_empty():
		return
	AudioManager.play_tap()
	var last_idx: int = _place_history.pop_back()
	_working_board[last_idx] = 0
	_next_place_num = maxi(1, _next_place_num - 1)
	_refresh_board_ui()

func _on_avatar_selected(avatar_idx: int) -> void:
	AudioManager.play_tap()
	GameState.players[_setup_player_idx]["avatar_idx"] = avatar_idx
	_refresh_avatar_highlights()

func _on_name_changed(new_text: String) -> void:
	var trimmed: String = new_text.strip_edges()
	if trimmed.is_empty():
		GameState.players[_setup_player_idx]["name"] = "Player %d" % (_setup_player_idx + 1)
	else:
		GameState.players[_setup_player_idx]["name"] = trimmed.substr(0, 16)

func _on_ready_pressed() -> void:
	if not GameState.is_board_valid(_working_board):
		return
	AudioManager.play_call()
	GameState.players[_setup_player_idx]["board"] = _working_board.duplicate()

	if GameState.is_online:
		_online_board_locked = true
		_selected_cell = -1
		_place_mode = false
		GameState.online_ready_flags[GameState.local_player_idx] = true
		NetworkManager.submit_board(_working_board)
		_refresh_board_ui()
		_refresh_online_status()
		return

	_on_name_changed(name_input.text)
	if _setup_player_idx == 0:
		# Show privacy pass screen before Player 2 setup
		pass_avatar.texture = GameState.get_avatar_texture(int(GameState.players[1]["avatar_idx"]))
		pass_title.text = "PASS TO PLAYER 2"
		pass_subtitle.text = "%s's board is locked and hidden!\nHand the device to Player 2 to arrange their grid." % GameState.players[0]["name"]
		pass_overlay.visible = true
	else:
		if GameState.begin_match():
			get_tree().change_scene_to_file("res://scenes/game_screen.tscn")

func _on_online_player_ready(data: Dictionary) -> void:
	if data.get("ready_flags") is Array:
		var flags: Array = data["ready_flags"]
		if flags.size() >= 2:
			GameState.online_ready_flags[0] = bool(flags[0])
			GameState.online_ready_flags[1] = bool(flags[1])
			if not GameState.online_ready_flags[GameState.local_player_idx] and _online_board_locked:
				_online_board_locked = false
				_refresh_board_ui()
	_refresh_online_status()

func _on_online_match_started(data: Dictionary) -> void:
	GameState.begin_online_match(data)
	get_tree().change_scene_to_file("res://scenes/game_screen.tscn")

func _on_online_opponent_disconnected(data: Dictionary) -> void:
	var opp_name: String = str(data.get("name", "Your opponent"))
	disconnect_title.text = "OPPONENT LEFT"
	disconnect_sub.text = "%s left the room." % opp_name
	disconnect_overlay.visible = true

func _on_online_server_disconnected(reason: String) -> void:
	disconnect_title.text = "CONNECTION LOST"
	disconnect_sub.text = "Disconnected from server: %s" % reason
	disconnect_overlay.visible = true

func _on_disconnect_ok_pressed() -> void:
	AudioManager.play_tap()
	GameState.leave_online_mode()
	get_tree().change_scene_to_file("res://scenes/cloud_hub.tscn")

func _on_pass_continue_pressed() -> void:
	AudioManager.play_tap()
	pass_overlay.visible = false
	_load_player_setup(1)

func _on_back_pressed() -> void:
	AudioManager.play_tap()
	if GameState.is_online:
		NetworkManager.leave_room()
		GameState.leave_online_mode()
		get_tree().change_scene_to_file("res://scenes/cloud_hub.tscn")
	else:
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
	main_split.vertical = portrait
	var tile_dim: float = clampf((vp.x - 160.0) / 5.6, 72.0, 124.0) if portrait else clampf((vp.y - 250.0) / 5.5, 62.0, 88.0)
	if UITheme.is_touch():
		tile_dim = maxf(tile_dim, 76.0)
	for btn in _tile_buttons:
		btn.custom_minimum_size = Vector2(tile_dim, tile_dim)
	profile_panel.custom_minimum_size.x = clampf(vp.x - 80.0, 340.0, 680.0) if portrait else 340.0
	pass_panel.custom_minimum_size.x = minf(vp.x - 48.0, 560.0)
	disconnect_panel.custom_minimum_size.x = minf(vp.x - 48.0, 480.0)
	_refresh_board_ui()
