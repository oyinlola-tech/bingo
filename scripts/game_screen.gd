extends Control

# Top bar & Players
@onready var p1_card: PanelContainer = %P1Card
@onready var p1_avatar: TextureRect = %P1Avatar
@onready var p1_name_label: Label = %P1NameLabel
@onready var p1_turn_pill: Label = %P1TurnPill
@onready var p1_bingo_row: HBoxContainer = %P1BingoRow

@onready var p2_card: PanelContainer = %P2Card
@onready var p2_avatar: TextureRect = %P2Avatar
@onready var p2_name_label: Label = %P2NameLabel
@onready var p2_turn_pill: Label = %P2TurnPill
@onready var p2_bingo_row: HBoxContainer = %P2BingoRow

@onready var mute_btn: Button = %MuteBtn
@onready var leave_btn: Button = %LeaveBtn

# Play area
@onready var play_split: BoxContainer = %PlaySplit
@onready var board_panel: PanelContainer = %BoardPanel
@onready var board_header_label: Label = %BoardHeaderLabel
@onready var turn_timer_panel: PanelContainer = %TurnTimerPanel
@onready var turn_timer_label: Label = %TurnTimerLabel
@onready var turn_timer_bar: ProgressBar = %TurnTimerBar
@onready var board_sub_label: Label = %BoardSubLabel
@onready var board_grid: GridContainer = %BoardGrid

# History sidebar
@onready var history_panel: PanelContainer = %HistoryPanel
@onready var last_called_panel: PanelContainer = %LastCalledPanel
@onready var last_called_num: Label = %LastCalledNum
@onready var last_called_meta: Label = %LastCalledMeta
@onready var history_count_label: Label = %HistoryCountLabel
@onready var history_flow: HFlowContainer = %HistoryFlow

# Overlays
@onready var countdown_overlay: ColorRect = %CountdownOverlay
@onready var countdown_label: Label = %CountdownLabel
@onready var countdown_sub: Label = %CountdownSub

@onready var pass_overlay: ColorRect = %PassOverlay
@onready var pass_panel: PanelContainer = %PassPanel
@onready var pass_last_call_badge: Label = %PassLastCallBadge
@onready var pass_avatar: TextureRect = %PassAvatar
@onready var pass_title: Label = %PassTitle
@onready var pass_subtitle: Label = %PassSubtitle
@onready var pass_ready_btn: Button = %PassReadyBtn

@onready var timeout_toast: Control = %TimeoutToast
@onready var timeout_toast_panel: PanelContainer = %TimeoutToastPanel
@onready var timeout_toast_label: Label = %TimeoutToastLabel

@onready var stamp_overlay: Control = %StampOverlay
@onready var stamp_panel: PanelContainer = %StampPanel
@onready var stamp_letter_label: Label = %StampLetterLabel
@onready var stamp_sub_label: Label = %StampSubLabel
@onready var stamp_particles: CPUParticles2D = %StampParticles

@onready var victory_overlay: ColorRect = %VictoryOverlay
@onready var victory_panel: PanelContainer = %VictoryPanel
@onready var trophy_rect: TextureRect = %TrophyRect
@onready var winner_avatar: TextureRect = %WinnerAvatar
@onready var winner_title: Label = %WinnerTitle
@onready var winner_reason: Label = %WinnerReason
@onready var reveal_p1_label: Label = %RevealP1Label
@onready var reveal_p1_grid: GridContainer = %RevealP1Grid
@onready var reveal_p2_label: Label = %RevealP2Label
@onready var reveal_p2_grid: GridContainer = %RevealP2Grid
@onready var rematch_status_label: Label = %RematchStatusLabel
@onready var rematch_btn: Button = %RematchBtn
@onready var victory_leaderboard_btn: Button = %VictoryLeaderboardBtn
@onready var new_match_btn: Button = %NewMatchBtn
@onready var victory_particles: CPUParticles2D = %VictoryParticles

@onready var leave_overlay: ColorRect = %LeaveOverlay
@onready var leave_panel: PanelContainer = %LeavePanel
@onready var leave_confirm_btn: Button = %LeaveConfirmBtn
@onready var leave_cancel_btn: Button = %LeaveCancelBtn

@onready var disconnect_overlay: ColorRect = %DisconnectOverlay
@onready var disconnect_panel: PanelContainer = %DisconnectPanel
@onready var disconnect_title: Label = %DisconnectTitle
@onready var disconnect_sub: Label = %DisconnectSub
@onready var disconnect_ok_btn: Button = %DisconnectOkBtn

var _tile_buttons: Array[Button] = []
var _tile_stars: Array[TextureRect] = []
var _bingo_badges: Array = [[], []] # 2 arrays of 5 PanelContainers
var _input_locked: bool = true
var _star_tex: Texture2D
var _trophy_time: float = 0.0
var _rematch_requested: bool = false
var _match_recorded: bool = false

var _turn_timer_running: bool = false
var _turn_time_remaining: float = 0.0
var _last_timer_second: int = -1
var _timer_urgent_active: bool = false
var _timer_style_normal: StyleBoxFlat
var _timer_style_urgent: StyleBoxFlat
var _timer_bar_bg: StyleBoxFlat
var _timer_bar_fill_normal: StyleBoxFlat
var _timer_bar_fill_urgent: StyleBoxFlat
var _toast_tween: Tween = null

func _ready() -> void:
	theme = UITheme.get_theme()
	if PillowfortGamepad != null and PillowfortGamepad.has_method("clear_controls"):
		PillowfortGamepad.clear_controls()

	# Ensure valid match state if scene is opened directly in editor
	if not GameState.is_online and not GameState.match_active and GameState.winner_idx == -1:
		GameState.begin_match()

	_star_tex = load("res://assets/sprites/stamp_star.png")
	_rematch_requested = false
	_match_recorded = false

	_setup_styles()
	_build_bingo_badges()
	_build_board_tiles()
	_update_mute_label()

	mute_btn.pressed.connect(_on_mute_pressed)
	AudioManager.mute_changed.connect(_on_mute_changed)
	leave_btn.pressed.connect(_on_leave_pressed)
	leave_confirm_btn.pressed.connect(_on_leave_confirm)
	leave_cancel_btn.pressed.connect(_on_leave_cancel)
	pass_ready_btn.pressed.connect(_on_pass_ready_pressed)
	rematch_btn.pressed.connect(_on_rematch_pressed)
	victory_leaderboard_btn.pressed.connect(_on_victory_leaderboard_pressed)
	new_match_btn.pressed.connect(_on_new_match_pressed)
	disconnect_ok_btn.pressed.connect(_on_disconnect_ok_pressed)

	if GameState.is_online:
		new_match_btn.text = "LEAVE ROOM"
		NetworkManager.presence_updated.connect(_on_presence_updated)
		NetworkManager.number_called_received.connect(_on_online_number_called)
		NetworkManager.match_over_received.connect(_on_online_match_over)
		NetworkManager.rematch_status_updated.connect(_on_online_rematch_status)
		NetworkManager.rematch_started.connect(_on_online_rematch_started)
		NetworkManager.opponent_disconnected.connect(_on_online_opponent_disconnected)
		NetworkManager.disconnected_from_server.connect(_on_online_server_disconnected)
		NetworkManager.server_error.connect(_on_online_server_error)
	else:
		new_match_btn.text = "NEW MATCH"

	countdown_overlay.visible = false
	pass_overlay.visible = false
	timeout_toast.visible = false
	stamp_overlay.visible = false
	victory_overlay.visible = false
	leave_overlay.visible = false
	disconnect_overlay.visible = false
	rematch_status_label.visible = false

	get_viewport().size_changed.connect(_on_viewport_resized)
	_on_viewport_resized()

	_reset_turn_timer()
	_refresh_all_ui()
	_run_start_countdown()

func _exit_tree() -> void:
	if NetworkManager.presence_updated.is_connected(_on_presence_updated):
		NetworkManager.presence_updated.disconnect(_on_presence_updated)
	if NetworkManager.number_called_received.is_connected(_on_online_number_called):
		NetworkManager.number_called_received.disconnect(_on_online_number_called)
	if NetworkManager.match_over_received.is_connected(_on_online_match_over):
		NetworkManager.match_over_received.disconnect(_on_online_match_over)
	if NetworkManager.rematch_status_updated.is_connected(_on_online_rematch_status):
		NetworkManager.rematch_status_updated.disconnect(_on_online_rematch_status)
	if NetworkManager.rematch_started.is_connected(_on_online_rematch_started):
		NetworkManager.rematch_started.disconnect(_on_online_rematch_started)
	if NetworkManager.opponent_disconnected.is_connected(_on_online_opponent_disconnected):
		NetworkManager.opponent_disconnected.disconnect(_on_online_opponent_disconnected)
	if NetworkManager.disconnected_from_server.is_connected(_on_online_server_disconnected):
		NetworkManager.disconnected_from_server.disconnect(_on_online_server_disconnected)
	if NetworkManager.server_error.is_connected(_on_online_server_error):
		NetworkManager.server_error.disconnect(_on_online_server_error)

func _setup_styles() -> void:
	board_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_PANEL, UITheme.COL_BORDER_SUBTLE, 20, 2, 16, 14))
	history_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_PANEL, UITheme.COL_BORDER_SUBTLE, 20, 2, 16, 14))
	last_called_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_CARD, UITheme.COL_GOLD, 16, 2, 14, 10))
	pass_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_PANEL_DARK, UITheme.COL_GOLD, 24, 3, 30, 26))
	stamp_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_PANEL_DARK, UITheme.COL_GOLD, 24, 4, 36, 24))
	victory_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_PANEL_DARK, UITheme.COL_GOLD, 24, 3, 28, 22))
	leave_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_PANEL_DARK, UITheme.COL_CORAL, 20, 3, 26, 22))
	disconnect_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_PANEL_DARK, UITheme.COL_CORAL, 22, 3, 28, 24))

	rematch_status_label.add_theme_font_override("font", UITheme.get_display_font())
	rematch_status_label.add_theme_font_size_override("font_size", 17)
	rematch_status_label.add_theme_color_override("font_color", UITheme.COL_GOLD)

	disconnect_title.add_theme_font_override("font", UITheme.get_display_font())
	disconnect_title.add_theme_font_size_override("font_size", 28)
	disconnect_title.add_theme_color_override("font_color", UITheme.COL_CORAL)

	disconnect_sub.add_theme_font_override("font", UITheme.get_body_font())
	disconnect_sub.add_theme_font_size_override("font_size", 17)
	disconnect_sub.add_theme_color_override("font_color", UITheme.COL_TEXT_LIGHT)

	p1_name_label.add_theme_font_override("font", UITheme.get_display_font())
	p1_name_label.add_theme_font_size_override("font_size", 20)
	p2_name_label.add_theme_font_override("font", UITheme.get_display_font())
	p2_name_label.add_theme_font_size_override("font_size", 20)

	p1_turn_pill.add_theme_font_override("font", UITheme.get_display_font())
	p1_turn_pill.add_theme_font_size_override("font_size", 13)
	p2_turn_pill.add_theme_font_override("font", UITheme.get_display_font())
	p2_turn_pill.add_theme_font_size_override("font_size", 13)

	board_header_label.add_theme_font_override("font", UITheme.get_display_font())
	board_header_label.add_theme_font_size_override("font_size", 24)
	board_sub_label.add_theme_font_override("font", UITheme.get_body_font())
	board_sub_label.add_theme_font_size_override("font_size", 15)
	board_sub_label.add_theme_color_override("font_color", UITheme.COL_TEXT_MUTED)

	_timer_style_normal = UITheme.make_panel_style(UITheme.COL_BG_CARD, UITheme.COL_GOLD, 12, 2, 12, 6)
	_timer_style_urgent = UITheme.make_panel_style(Color(0.32, 0.10, 0.16, 0.96), UITheme.COL_CORAL, 12, 2, 12, 6)
	_timer_bar_bg = StyleBoxFlat.new()
	_timer_bar_bg.bg_color = Color(0.10, 0.11, 0.20, 0.95)
	_timer_bar_bg.set_corner_radius_all(3)
	_timer_bar_fill_normal = StyleBoxFlat.new()
	_timer_bar_fill_normal.bg_color = UITheme.COL_GOLD
	_timer_bar_fill_normal.set_corner_radius_all(3)
	_timer_bar_fill_urgent = StyleBoxFlat.new()
	_timer_bar_fill_urgent.bg_color = UITheme.COL_CORAL
	_timer_bar_fill_urgent.set_corner_radius_all(3)

	turn_timer_panel.add_theme_stylebox_override("panel", _timer_style_normal)
	turn_timer_label.add_theme_font_override("font", UITheme.get_display_font())
	turn_timer_label.add_theme_font_size_override("font_size", 22 if UITheme.is_touch() else 19)
	turn_timer_label.add_theme_color_override("font_color", UITheme.COL_GOLD)
	turn_timer_bar.add_theme_stylebox_override("background", _timer_bar_bg)
	turn_timer_bar.add_theme_stylebox_override("fill", _timer_bar_fill_normal)

	timeout_toast_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_PANEL_DARK, UITheme.COL_CORAL, 16, 3, 22, 10))
	timeout_toast_label.add_theme_font_override("font", UITheme.get_display_font())
	timeout_toast_label.add_theme_font_size_override("font_size", 22 if UITheme.is_touch() else 19)
	timeout_toast_label.add_theme_color_override("font_color", UITheme.COL_GOLD)

	last_called_num.add_theme_font_override("font", UITheme.get_display_font())
	last_called_num.add_theme_font_size_override("font_size", 42)
	last_called_num.add_theme_color_override("font_color", UITheme.COL_GOLD)
	last_called_meta.add_theme_font_override("font", UITheme.get_body_font())
	last_called_meta.add_theme_font_size_override("font_size", 14)
	last_called_meta.add_theme_color_override("font_color", UITheme.COL_TEXT_MUTED)

	history_count_label.add_theme_font_override("font", UITheme.get_display_font())
	history_count_label.add_theme_font_size_override("font_size", 18)
	history_count_label.add_theme_color_override("font_color", UITheme.COL_TEXT_LIGHT)

	countdown_label.add_theme_font_override("font", UITheme.get_display_font())
	countdown_label.add_theme_font_size_override("font_size", 120)
	countdown_label.add_theme_color_override("font_color", UITheme.COL_GOLD)
	countdown_label.add_theme_constant_override("outline_size", 8)
	countdown_label.add_theme_color_override("font_outline_color", Color(0.08, 0.06, 0.18, 0.95))

	countdown_sub.add_theme_font_override("font", UITheme.get_display_font())
	countdown_sub.add_theme_font_size_override("font_size", 26)
	countdown_sub.add_theme_color_override("font_color", UITheme.COL_TEXT_LIGHT)

	pass_last_call_badge.add_theme_font_override("font", UITheme.get_display_font())
	pass_last_call_badge.add_theme_font_size_override("font_size", 20)
	pass_last_call_badge.add_theme_color_override("font_color", UITheme.COL_MINT)

	pass_title.add_theme_font_override("font", UITheme.get_display_font())
	pass_title.add_theme_font_size_override("font_size", 32)
	pass_title.add_theme_color_override("font_color", UITheme.COL_GOLD)

	pass_subtitle.add_theme_font_override("font", UITheme.get_body_font())
	pass_subtitle.add_theme_font_size_override("font_size", 17)
	pass_subtitle.add_theme_color_override("font_color", UITheme.COL_TEXT_MUTED)

	stamp_letter_label.add_theme_font_override("font", UITheme.get_display_font())
	stamp_letter_label.add_theme_font_size_override("font_size", 84)
	stamp_letter_label.add_theme_color_override("font_color", UITheme.COL_GOLD)
	stamp_letter_label.add_theme_constant_override("outline_size", 6)
	stamp_letter_label.add_theme_color_override("font_outline_color", Color(0.10, 0.08, 0.20, 0.95))

	stamp_sub_label.add_theme_font_override("font", UITheme.get_display_font())
	stamp_sub_label.add_theme_font_size_override("font_size", 22)
	stamp_sub_label.add_theme_color_override("font_color", UITheme.COL_TEXT_LIGHT)

	winner_title.add_theme_font_override("font", UITheme.get_display_font())
	winner_title.add_theme_font_size_override("font_size", 36)
	winner_title.add_theme_color_override("font_color", UITheme.COL_GOLD)

	winner_reason.add_theme_font_override("font", UITheme.get_body_font())
	winner_reason.add_theme_font_size_override("font_size", 17)
	winner_reason.add_theme_color_override("font_color", UITheme.COL_TEXT_LIGHT)

	reveal_p1_label.add_theme_font_override("font", UITheme.get_display_font())
	reveal_p1_label.add_theme_font_size_override("font_size", 16)
	reveal_p2_label.add_theme_font_override("font", UITheme.get_display_font())
	reveal_p2_label.add_theme_font_size_override("font_size", 16)

	trophy_rect.texture = load("res://assets/sprites/trophy.png")
	stamp_particles.texture = _star_tex
	victory_particles.texture = _star_tex

	UITheme.style_secondary_button(mute_btn, UITheme.COL_BORDER_SUBTLE, 15)
	UITheme.style_secondary_button(leave_btn, UITheme.COL_CORAL, 15)
	UITheme.style_primary_button(pass_ready_btn, UITheme.COL_GOLD, UITheme.COL_GOLD_DARK, UITheme.COL_TEXT_DARK, 22)
	UITheme.style_primary_button(rematch_btn, UITheme.COL_MINT, UITheme.COL_MINT_DARK, UITheme.COL_TEXT_DARK, 19)
	UITheme.style_secondary_button(victory_leaderboard_btn, UITheme.COL_GOLD, 17)
	UITheme.style_secondary_button(new_match_btn, UITheme.COL_TEAL, 17)
	UITheme.style_primary_button(leave_confirm_btn, UITheme.COL_CORAL, UITheme.COL_CORAL_DARK, UITheme.COL_TEXT_LIGHT, 19)
	UITheme.style_secondary_button(leave_cancel_btn, UITheme.COL_BORDER_SUBTLE, 18)
	UITheme.style_primary_button(disconnect_ok_btn, UITheme.COL_GOLD, UITheme.COL_GOLD_DARK, UITheme.COL_TEXT_DARK, 20)

func _build_bingo_badges() -> void:
	var rows: Array[HBoxContainer] = [p1_bingo_row, p2_bingo_row]
	for p_idx in range(2):
		for child in rows[p_idx].get_children():
			child.queue_free()
		_bingo_badges[p_idx] = []
		for i in range(5):
			var pc := PanelContainer.new()
			pc.custom_minimum_size = Vector2(32, 32)
			pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var lbl := Label.new()
			lbl.text = GameState.BINGO_LETTERS[i]
			lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			lbl.add_theme_font_override("font", UITheme.get_display_font())
			lbl.add_theme_font_size_override("font_size", 18)
			lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pc.add_child(lbl)
			rows[p_idx].add_child(pc)
			_bingo_badges[p_idx].append(pc)

func _build_board_tiles() -> void:
	for child in board_grid.get_children():
		child.queue_free()
	_tile_buttons.clear()
	_tile_stars.clear()

	for i in range(25):
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(76, 76)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(_on_board_tile_pressed.bind(i))

		var star := TextureRect.new()
		star.texture = _star_tex
		star.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		star.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		star.custom_minimum_size = Vector2(18, 18)
		star.size = Vector2(18, 18)
		star.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		star.offset_left = -22
		star.offset_top = 4
		star.offset_right = -4
		star.offset_bottom = 22
		star.mouse_filter = Control.MOUSE_FILTER_IGNORE
		star.visible = false
		btn.add_child(star)

		board_grid.add_child(btn)
		_tile_buttons.append(btn)
		_tile_stars.append(star)

func _process(delta: float) -> void:
	if victory_overlay.visible:
		_trophy_time += delta
		trophy_rect.pivot_offset = trophy_rect.size * 0.5
		trophy_rect.rotation = sin(_trophy_time * 2.4) * 0.06
		var s: float = 1.0 + sin(_trophy_time * 3.2) * 0.04
		trophy_rect.scale = Vector2(s, s)

	if _can_tick_turn_timer():
		_turn_time_remaining = maxf(0.0, _turn_time_remaining - delta)
		var display_secs: int = ceili(_turn_time_remaining)
		if display_secs != _last_timer_second:
			_last_timer_second = display_secs
			if display_secs > 0 and display_secs <= 5:
				AudioManager.play_timer_tick(display_secs <= 3)
				_pulse_timer_panel()
		_refresh_turn_timer_ui()
		if _turn_time_remaining <= 0.0:
			_handle_turn_timeout()

func _can_tick_turn_timer() -> bool:
	if not _turn_timer_running or not GameState.is_turn_timer_enabled():
		return false
	if not GameState.match_active:
		return false
	if not GameState.is_online and _input_locked:
		return false
	if get_tree().paused:
		return false
	if countdown_overlay.visible or pass_overlay.visible or victory_overlay.visible or leave_overlay.visible or stamp_overlay.visible or disconnect_overlay.visible:
		return false
	return true

func _reset_turn_timer() -> void:
	_turn_timer_running = false
	_turn_time_remaining = float(GameState.turn_timer_seconds)
	_last_timer_second = GameState.turn_timer_seconds
	_timer_urgent_active = false
	_refresh_turn_timer_ui(true)

func _start_turn_timer() -> void:
	if not GameState.is_turn_timer_enabled():
		_turn_timer_running = false
		_refresh_turn_timer_ui(true)
		return
	_turn_time_remaining = float(GameState.turn_timer_seconds)
	_last_timer_second = GameState.turn_timer_seconds
	_timer_urgent_active = false
	_turn_timer_running = true
	_refresh_turn_timer_ui(true)

func _stop_turn_timer() -> void:
	_turn_timer_running = false

func _refresh_turn_timer_ui(force_style: bool = false) -> void:
	var enabled: bool = GameState.is_turn_timer_enabled()
	turn_timer_panel.visible = enabled
	board_header_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if enabled else HORIZONTAL_ALIGNMENT_CENTER
	if not enabled:
		return

	var total: float = maxf(1.0, float(GameState.turn_timer_seconds))
	var display_secs: int = maxi(0, ceili(_turn_time_remaining))
	turn_timer_label.text = "TIME %ds" % display_secs
	turn_timer_bar.value = clampf(_turn_time_remaining / total, 0.0, 1.0)

	var urgent: bool = display_secs <= 5
	if force_style or urgent != _timer_urgent_active:
		_timer_urgent_active = urgent
		turn_timer_panel.add_theme_stylebox_override("panel", _timer_style_urgent if urgent else _timer_style_normal)
		turn_timer_label.add_theme_color_override("font_color", UITheme.COL_CORAL if urgent else UITheme.COL_GOLD)
		turn_timer_bar.add_theme_stylebox_override("fill", _timer_bar_fill_urgent if urgent else _timer_bar_fill_normal)

func _pulse_timer_panel() -> void:
	if not turn_timer_panel.visible:
		return
	turn_timer_panel.pivot_offset = turn_timer_panel.size * 0.5
	var tw: Tween = create_tween()
	tw.tween_property(turn_timer_panel, "scale", Vector2(1.09, 1.09), 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(turn_timer_panel, "scale", Vector2.ONE, 0.14)

func _show_timeout_toast(auto_num: int) -> void:
	if _toast_tween != null and _toast_tween.is_running():
		_toast_tween.kill()
	timeout_toast_label.text = "TIME'S UP! Auto-picked #%d" % auto_num
	timeout_toast.visible = true
	timeout_toast_panel.pivot_offset = timeout_toast_panel.size * 0.5
	timeout_toast_panel.scale = Vector2(0.85, 0.85)
	timeout_toast_panel.modulate.a = 0.0

	_toast_tween = create_tween()
	_toast_tween.set_parallel(true)
	_toast_tween.tween_property(timeout_toast_panel, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_toast_tween.tween_property(timeout_toast_panel, "modulate:a", 1.0, 0.14)
	_toast_tween.set_parallel(false)
	_toast_tween.tween_interval(1.15)
	_toast_tween.tween_property(timeout_toast_panel, "modulate:a", 0.0, 0.25)
	_toast_tween.tween_callback(_hide_timeout_toast)

func _hide_timeout_toast() -> void:
	if is_instance_valid(timeout_toast):
		timeout_toast.visible = false

func _handle_turn_timeout() -> void:
	if GameState.is_online:
		# Server is authoritative for online turn timer; stop ticking and await broadcast
		_stop_turn_timer()
		return
	if _input_locked or not GameState.match_active:
		return
	_stop_turn_timer()
	var auto_num: int = GameState.pick_random_uncalled_number()
	if auto_num < 0:
		return
	var active: int = GameState.current_turn
	var board: Array = GameState.players[active]["board"]
	var cell_idx: int = board.find(auto_num)
	if cell_idx < 0:
		return
	_show_timeout_toast(auto_num)
	_execute_turn_call(cell_idx, true)

func _run_start_countdown() -> void:
	_input_locked = true
	_reset_turn_timer()
	countdown_overlay.visible = true
	var first_name: String = String(GameState.players[GameState.current_turn]["name"])
	if GameState.is_online:
		if GameState.current_turn == GameState.local_player_idx:
			countdown_sub.text = "You call first!"
		else:
			countdown_sub.text = "%s calls first!" % first_name
	else:
		countdown_sub.text = "%s calls first!" % first_name

	var steps: Array[String] = ["3", "2", "1", "GO!"]
	for s in steps:
		if not is_inside_tree():
			return
		countdown_label.text = s
		countdown_label.pivot_offset = countdown_label.size * 0.5
		countdown_label.scale = Vector2(1.5, 1.5)
		if s == "GO!":
			AudioManager.play_go()
		else:
			AudioManager.play_countdown()
		var tw: Tween = create_tween()
		tw.tween_property(countdown_label, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		await get_tree().create_timer(0.60 if s != "GO!" else 0.50).timeout
		if not is_inside_tree():
			return

	countdown_overlay.visible = false
	if GameState.is_online:
		# No pass-the-device overlay in Online mode
		_input_locked = (GameState.current_turn != GameState.local_player_idx)
		_refresh_all_ui()
		_start_turn_timer()
	else:
		_show_pass_overlay(true)

func _show_pass_overlay(is_first_turn: bool = false) -> void:
	_input_locked = true
	_reset_turn_timer()
	_hide_timeout_toast()
	var active: int = GameState.current_turn
	var p: Dictionary = GameState.players[active]
	var accent: Color = p["accent"]

	pass_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_PANEL_DARK, accent, 24, 3, 30, 26))
	pass_avatar.texture = GameState.get_avatar_texture(int(p["avatar_idx"]))
	pass_title.text = "PASS TO %s" % String(p["name"]).to_upper()
	pass_title.add_theme_color_override("font_color", accent)

	if is_first_turn or GameState.last_called_number < 0:
		pass_last_call_badge.visible = false
		pass_subtitle.text = "Boards are hidden so no one can peek.\nReady for the first turn?"
	else:
		pass_last_call_badge.visible = true
		var caller_name: String = String(GameState.players[GameState.last_caller_idx]["name"])
		if GameState.last_call_was_auto:
			pass_last_call_badge.text = "TIME'S UP! Auto-picked #%d for %s" % [GameState.last_called_number, caller_name]
			pass_last_call_badge.add_theme_color_override("font_color", UITheme.COL_CORAL)
		else:
			pass_last_call_badge.text = "%s called #%d!" % [caller_name, GameState.last_called_number]
			pass_last_call_badge.add_theme_color_override("font_color", UITheme.COL_MINT)
		pass_subtitle.text = "#%d has been marked on both boards.\nHand the device to %s!" % [GameState.last_called_number, p["name"]]

	pass_ready_btn.text = "SHOW %s'S BOARD" % String(p["name"]).to_upper()
	pass_overlay.visible = true

func _on_pass_ready_pressed() -> void:
	AudioManager.play_tap()
	pass_overlay.visible = false
	_refresh_all_ui()
	_input_locked = false
	_start_turn_timer()

func _refresh_all_ui() -> void:
	_refresh_player_cards()
	_refresh_active_board()
	_refresh_history()

func _refresh_player_cards() -> void:
	var cards: Array[PanelContainer] = [p1_card, p2_card]
	var avatars: Array[TextureRect] = [p1_avatar, p2_avatar]
	var names: Array[Label] = [p1_name_label, p2_name_label]
	var pills: Array[Label] = [p1_turn_pill, p2_turn_pill]

	for i in range(2):
		var p: Dictionary = GameState.players[i]
		var accent: Color = p["accent"]
		var is_active: bool = (i == GameState.current_turn and GameState.match_active)
		var border_col: Color = accent if is_active else UITheme.COL_BORDER_SUBTLE
		var border_w: int = 3 if is_active else 2
		var bg_col: Color = UITheme.COL_BG_CARD if is_active else UITheme.COL_BG_PANEL
		cards[i].add_theme_stylebox_override("panel", UITheme.make_panel_style(bg_col, border_col, 16, border_w, 12, 10))
		avatars[i].texture = GameState.get_avatar_texture(int(p["avatar_idx"]))

		var display_name: String = String(p["name"])
		if GameState.is_online and i == GameState.local_player_idx:
			display_name += " (You)"
		names[i].text = display_name
		names[i].add_theme_color_override("font_color", accent if is_active else UITheme.COL_TEXT_LIGHT)

		if GameState.is_online:
			var is_opp: bool = (i != GameState.local_player_idx)
			if is_opp and not GameState.online_opponent_connected:
				pills[i].text = "OFFLINE"
				pills[i].add_theme_color_override("font_color", UITheme.COL_CORAL)
			elif is_active:
				pills[i].text = "YOUR TURN" if not is_opp else "CALLING..."
				pills[i].add_theme_color_override("font_color", UITheme.COL_GOLD)
			else:
				pills[i].text = "ONLINE"
				pills[i].add_theme_color_override("font_color", UITheme.COL_MINT)
		else:
			pills[i].text = "YOUR TURN" if is_active else "WAITING"
			pills[i].add_theme_color_override("font_color", UITheme.COL_GOLD if is_active else UITheme.COL_TEXT_MUTED)

		var count: int = GameState.get_bingo_count(i)
		var badges: Array = _bingo_badges[i]
		for b_idx in range(5):
			var pc: PanelContainer = badges[b_idx]
			var lit: bool = b_idx < count
			pc.add_theme_stylebox_override("panel", UITheme.make_bingo_letter_style(lit, accent))
			var lbl: Label = pc.get_child(0)
			lbl.add_theme_color_override("font_color", UITheme.COL_TEXT_DARK if lit else Color(0.50, 0.54, 0.70, 0.65))

func _refresh_active_board() -> void:
	var view_idx: int = GameState.local_player_idx if GameState.is_online else GameState.current_turn
	var p: Dictionary = GameState.players[view_idx]
	var accent: Color = p["accent"]
	var board: Array = p["board"]
	var can_call_now: bool = GameState.match_active and (not GameState.is_online or (GameState.current_turn == GameState.local_player_idx and not _input_locked))

	board_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_PANEL, accent, 20, 2, 16, 14))
	if GameState.is_online:
		board_header_label.text = "%s's Board • Room %s" % [String(p["name"]), GameState.online_room_code]
	else:
		board_header_label.text = "%s's Board" % String(p["name"])
	board_header_label.add_theme_color_override("font_color", accent)
	_refresh_turn_timer_ui()

	var verb: String = "Tap" if UITheme.is_touch() else "Click"
	if GameState.is_online:
		if GameState.current_turn == GameState.local_player_idx and GameState.match_active:
			board_sub_label.text = "Your turn! %s any cream number to call it on both boards." % verb
			board_sub_label.add_theme_color_override("font_color", UITheme.COL_GOLD)
		else:
			var opp_name: String = String(GameState.players[1 - GameState.local_player_idx]["name"])
			board_sub_label.text = "Waiting for %s to call a number..." % opp_name
			board_sub_label.add_theme_color_override("font_color", UITheme.COL_TEXT_MUTED)
	else:
		board_sub_label.text = "%s any cream number to call it on both boards!" % verb
		board_sub_label.add_theme_color_override("font_color", UITheme.COL_TEXT_MUTED)

	var vp: Vector2 = get_viewport_rect().size
	var tile_fs: int = 22 if vp.x < 700.0 else 28

	for i in range(25):
		var btn: Button = _tile_buttons[i]
		var star: TextureRect = _tile_stars[i]
		var val: int = int(board[i])
		btn.text = str(val)

		var is_called: bool = GameState.is_number_called(val)
		var is_win_cell: bool = GameState.is_cell_in_completed_line(view_idx, i)

		if is_win_cell:
			UITheme.style_grid_tile(btn, "winning", accent, tile_fs)
			btn.disabled = true
			star.visible = true
		elif is_called:
			UITheme.style_grid_tile(btn, "called", accent, tile_fs)
			btn.disabled = true
			star.visible = true
		else:
			UITheme.style_grid_tile(btn, "uncalled", accent, tile_fs)
			btn.disabled = not can_call_now
			star.visible = false

func _refresh_history() -> void:
	var count: int = GameState.called_numbers.size()
	history_count_label.text = "Called History (%d / 25)" % count

	if GameState.last_called_number > 0:
		last_called_num.text = "#%d" % GameState.last_called_number
		var caller_name: String = String(GameState.players[GameState.last_caller_idx]["name"])
		if GameState.last_call_was_auto:
			last_called_meta.text = "Auto-picked for %s" % caller_name
		else:
			last_called_meta.text = "Last called by %s" % caller_name
	else:
		last_called_num.text = "—"
		last_called_meta.text = "No numbers called yet"

	for child in history_flow.get_children():
		child.queue_free()

	for i in range(count - 1, -1, -1):
		var num: int = GameState.called_numbers[i]
		var caller: int = GameState.called_by[i]
		var accent: Color = GameState.players[caller]["accent"]
		var pill := PanelContainer.new()
		pill.custom_minimum_size = Vector2(44, 34)
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.add_theme_stylebox_override("panel", UITheme.make_button_style(accent.darkened(0.32), accent, 10, 2, 6, 3, 1))
		var lbl := Label.new()
		lbl.text = str(num)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_override("font", UITheme.get_display_font())
		lbl.add_theme_font_size_override("font_size", 16)
		lbl.add_theme_color_override("font_color", UITheme.COL_TEXT_LIGHT)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.add_child(lbl)
		history_flow.add_child(pill)

func _on_board_tile_pressed(cell_idx: int) -> void:
	if GameState.is_online:
		if _input_locked or not GameState.match_active:
			return
		if GameState.current_turn != GameState.local_player_idx:
			return
		var board: Array = GameState.players[GameState.local_player_idx]["board"]
		var num: int = int(board[cell_idx])
		if GameState.is_number_called(num):
			return
		_input_locked = true
		_refresh_active_board()
		NetworkManager.call_number(num)
		return
	_execute_turn_call(cell_idx, false)

func _execute_turn_call(cell_idx: int, was_auto: bool) -> void:
	if _input_locked or not GameState.match_active:
		return
	var active: int = GameState.current_turn
	var board: Array = GameState.players[active]["board"]
	var num: int = int(board[cell_idx])
	if GameState.is_number_called(num):
		return

	_stop_turn_timer()
	_input_locked = true
	var res: Dictionary = GameState.call_number(num, was_auto)
	if not bool(res.get("ok", false)):
		_input_locked = false
		return

	AudioManager.play_call()
	_refresh_all_ui()
	_pop_tile(_tile_buttons[cell_idx])

	var new_lines_all: Array = res["new_lines"]
	var active_new_lines: Array = new_lines_all[active]
	var winner: int = int(res["winner"])

	if active_new_lines.size() > 0:
		await _play_line_stamp_animation(active, active_new_lines.size())
		if not is_inside_tree():
			return

	if winner >= 0:
		await get_tree().create_timer(0.45).timeout
		if not is_inside_tree():
			return
		_show_victory_overlay(winner, String(res["win_reason"]))
		return

	# Pause briefly so player sees their marked tile (and timeout toast if auto-picked), then pass device
	await get_tree().create_timer(1.10 if was_auto else 0.65).timeout
	if not is_inside_tree():
		return
	GameState.advance_turn()
	_show_pass_overlay(false)

func _on_online_number_called(data: Dictionary) -> void:
	_stop_turn_timer()
	GameState.apply_online_call(data)

	var num: int = int(data.get("number", -1))
	var was_auto: bool = bool(data.get("was_auto", false))
	var winner: int = int(data.get("winner", -1))
	var your_new_lines: Array = data["your_new_lines"] if data.get("your_new_lines") is Array else []

	AudioManager.play_call()
	if was_auto:
		_show_timeout_toast(num)

	# Lock briefly during animations if needed, else unlock if it's now our turn
	_input_locked = true
	_refresh_all_ui()

	var my_board: Array = GameState.players[GameState.local_player_idx]["board"]
	var cell_idx: int = my_board.find(num)
	if cell_idx >= 0 and cell_idx < _tile_buttons.size():
		_pop_tile(_tile_buttons[cell_idx])

	if your_new_lines.size() > 0:
		await _play_line_stamp_animation(GameState.local_player_idx, your_new_lines.size())
		if not is_inside_tree():
			return

	if winner < 0 and GameState.match_active:
		_input_locked = (GameState.current_turn != GameState.local_player_idx)
		_refresh_all_ui()
		_start_turn_timer()

func _on_online_match_over(data: Dictionary) -> void:
	_stop_turn_timer()
	GameState.apply_online_match_over(data)
	# Wait briefly if a line stamp animation is currently playing
	if stamp_overlay.visible:
		await get_tree().create_timer(0.6).timeout
		if not is_inside_tree():
			return
	_show_victory_overlay(GameState.winner_idx, GameState.win_reason)

func _on_online_rematch_status(data: Dictionary) -> void:
	if not victory_overlay.visible:
		return
	var votes: Array = data["votes"] if data.get("votes") is Array else [false, false]
	if votes.size() < 2:
		return
	var opp_idx: int = 1 - GameState.local_player_idx
	var opp_wants: bool = bool(votes[opp_idx])
	var i_want: bool = bool(votes[GameState.local_player_idx])
	rematch_status_label.visible = true
	if i_want and not opp_wants:
		rematch_status_label.text = "Waiting for %s to accept rematch..." % String(GameState.players[opp_idx]["name"])
		rematch_status_label.add_theme_color_override("font_color", UITheme.COL_GOLD)
	elif opp_wants and not i_want:
		rematch_status_label.text = "%s wants a rematch! Tap REMATCH to play again." % String(GameState.players[opp_idx]["name"])
		rematch_status_label.add_theme_color_override("font_color", UITheme.COL_MINT)

func _on_online_rematch_started(data: Dictionary) -> void:
	var code: String = str(data.get("code", GameState.online_room_code))
	var seat_idx: int = int(data.get("seat_idx", GameState.local_player_idx))
	var timer_secs: int = int(data.get("turn_timer_seconds", GameState.turn_timer_seconds))
	var start_p: int = int(data.get("starting_player", 0))
	var srv_players: Array = data["players"] if data.get("players") is Array else []
	GameState.start_online_session(code, seat_idx, timer_secs, srv_players, start_p)
	get_tree().change_scene_to_file("res://scenes/setup_screen.tscn")

func _on_online_opponent_disconnected(data: Dictionary) -> void:
	GameState.online_opponent_connected = false
	_stop_turn_timer()
	_refresh_player_cards()
	var opp_name: String = str(data.get("name", "Your opponent"))
	if victory_overlay.visible:
		rematch_btn.disabled = true
		rematch_status_label.visible = true
		rematch_status_label.text = "%s left the room." % opp_name
		rematch_status_label.add_theme_color_override("font_color", UITheme.COL_CORAL)
		return
	disconnect_title.text = "OPPONENT DISCONNECTED"
	disconnect_sub.text = "%s left the match." % opp_name
	disconnect_overlay.visible = true

func _on_online_server_disconnected(reason: String) -> void:
	_stop_turn_timer()
	if victory_overlay.visible:
		rematch_btn.disabled = true
		rematch_status_label.visible = true
		rematch_status_label.text = "Disconnected from server."
		rematch_status_label.add_theme_color_override("font_color", UITheme.COL_CORAL)
		return
	disconnect_title.text = "CONNECTION LOST"
	disconnect_sub.text = "Disconnected from server: %s" % reason
	disconnect_overlay.visible = true

func _on_online_server_error(_message: String) -> void:
	# Re-unlock if it's still our turn after a rejected move
	if GameState.is_online and GameState.match_active and GameState.current_turn == GameState.local_player_idx:
		_input_locked = false
		_refresh_active_board()

func _pop_tile(btn: Button) -> void:
	btn.pivot_offset = btn.size * 0.5
	var tw: Tween = create_tween()
	tw.tween_property(btn, "scale", Vector2(1.18, 1.18), 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(btn, "scale", Vector2.ONE, 0.14)

func _play_line_stamp_animation(player_idx: int, newly_earned: int) -> void:
	var total: int = GameState.get_bingo_count(player_idx)
	var start_idx: int = clampi(total - newly_earned, 0, 4)
	var letters_str: String = ""
	for i in range(start_idx, mini(5, start_idx + newly_earned)):
		if not letters_str.is_empty():
			letters_str += " • "
		letters_str += GameState.BINGO_LETTERS[i]

	stamp_letter_label.text = letters_str
	stamp_sub_label.text = "LINE COMPLETE! +%d %s" % [newly_earned, "LETTER" if newly_earned == 1 else "LETTERS"]
	stamp_overlay.visible = true
	stamp_panel.pivot_offset = stamp_panel.size * 0.5
	stamp_panel.scale = Vector2(2.0, 2.0)
	stamp_panel.modulate.a = 0.0

	AudioManager.play_line()
	stamp_particles.position = get_viewport_rect().size * 0.5
	stamp_particles.restart()
	stamp_particles.emitting = true

	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_property(stamp_panel, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(stamp_panel, "modulate:a", 1.0, 0.15)
	await get_tree().create_timer(1.15).timeout
	if not is_inside_tree():
		return

	var tw_out: Tween = create_tween()
	tw_out.tween_property(stamp_panel, "modulate:a", 0.0, 0.22)
	await tw_out.finished
	if not is_inside_tree():
		return
	stamp_overlay.visible = false

func _show_victory_overlay(winner: int, reason: String) -> void:
	_stop_turn_timer()
	_hide_timeout_toast()
	_input_locked = true
	AudioManager.play_victory()

	if not GameState.is_online and not _match_recorded and LeaderboardManager != null and winner >= 0:
		_match_recorded = true
		LeaderboardManager.record_local_match(
			String(GameState.players[0]["name"]),
			int(GameState.players[0]["avatar_idx"]),
			String(GameState.players[1]["name"]),
			int(GameState.players[1]["avatar_idx"]),
			winner
		)

	var p: Dictionary = GameState.players[winner]
	winner_avatar.texture = GameState.get_avatar_texture(int(p["avatar_idx"]))
	winner_title.text = "%s WINS!" % String(p["name"]).to_upper()
	winner_reason.text = reason

	if GameState.is_online:
		if GameState.local_player_idx == 0:
			_populate_mini_board(0, reveal_p1_label, reveal_p1_grid)
			reveal_p2_grid.visible = false
			reveal_p2_label.text = "Opponent board is private"
		else:
			_populate_mini_board(1, reveal_p2_label, reveal_p2_grid)
			reveal_p1_grid.visible = false
			reveal_p1_label.text = "Opponent board is private"
	else:
		_populate_mini_board(0, reveal_p1_label, reveal_p1_grid)
		_populate_mini_board(1, reveal_p2_label, reveal_p2_grid)

	rematch_btn.disabled = false
	rematch_btn.text = "REMATCH"
	rematch_status_label.visible = false

	victory_overlay.visible = true
	victory_panel.pivot_offset = victory_panel.size * 0.5
	victory_panel.scale = Vector2(0.82, 0.82)
	var tw: Tween = create_tween()
	tw.tween_property(victory_panel, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	victory_particles.position = Vector2(get_viewport_rect().size.x * 0.5, 40.0)
	victory_particles.restart()
	victory_particles.emitting = true

func _populate_mini_board(player_idx: int, header: Label, grid: GridContainer) -> void:
	var p: Dictionary = GameState.players[player_idx]
	var accent: Color = p["accent"]
	var count: int = GameState.get_bingo_count(player_idx)
	var progress_str: String = ""
	for i in range(5):
		progress_str += GameState.BINGO_LETTERS[i] if i < count else "·"
	header.text = "%s (%s)" % [String(p["name"]), progress_str]
	header.add_theme_color_override("font_color", accent)

	for child in grid.get_children():
		child.queue_free()

	var board: Array = p["board"]
	for i in range(25):
		var val: int = int(board[i])
		var cell := PanelContainer.new()
		cell.custom_minimum_size = Vector2(30, 26)
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var is_win: bool = GameState.is_cell_in_completed_line(player_idx, i)
		var is_called: bool = GameState.is_number_called(val)
		var bg: Color = UITheme.COL_GOLD if is_win else (accent if is_called else Color(0.20, 0.22, 0.34, 0.9))
		var txt_col: Color = UITheme.COL_TEXT_DARK if is_win else UITheme.COL_TEXT_LIGHT
		cell.add_theme_stylebox_override("panel", UITheme.make_button_style(bg, bg.darkened(0.25), 6, 1, 2, 1, 0))
		var lbl := Label.new()
		lbl.text = str(val)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_override("font", UITheme.get_display_font())
		lbl.add_theme_font_size_override("font_size", 13)
		lbl.add_theme_color_override("font_color", txt_col)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(lbl)
		grid.add_child(cell)

func _on_rematch_pressed() -> void:
	AudioManager.play_tap()
	if GameState.is_online:
		if _rematch_requested:
			return
		_rematch_requested = true
		rematch_btn.disabled = true
		rematch_btn.text = "WAITING..."
		rematch_status_label.visible = true
		rematch_status_label.text = "Waiting for opponent to accept rematch..."
		rematch_status_label.add_theme_color_override("font_color", UITheme.COL_GOLD)
		NetworkManager.request_rematch()
		return
	GameState.prepare_rematch()
	get_tree().change_scene_to_file("res://scenes/setup_screen.tscn")

func _on_victory_leaderboard_pressed() -> void:
	AudioManager.play_tap()
	if GameState.is_online:
		NetworkManager.leave_room()
		GameState.leave_online_mode()
		CloudApi.destination = "leaderboard"
		get_tree().change_scene_to_file("res://scenes/cloud_hub.tscn")
		return
	LeaderboardManager.return_scene_path = "res://scenes/title_screen.tscn"
	get_tree().change_scene_to_file("res://scenes/leaderboard_screen.tscn")

func _on_new_match_pressed() -> void:
	AudioManager.play_tap()
	if GameState.is_online:
		NetworkManager.leave_room()
		GameState.leave_online_mode()
		get_tree().change_scene_to_file("res://scenes/cloud_hub.tscn")
		return
	GameState.start_new_match()
	get_tree().change_scene_to_file("res://scenes/title_screen.tscn")

func _on_leave_pressed() -> void:
	AudioManager.play_tap()
	leave_overlay.visible = true

func _on_leave_confirm() -> void:
	AudioManager.play_tap()
	if GameState.is_online:
		NetworkManager.leave_room()
		GameState.leave_online_mode()
		get_tree().change_scene_to_file("res://scenes/cloud_hub.tscn")
		return
	GameState.start_new_match()
	get_tree().change_scene_to_file("res://scenes/title_screen.tscn")

func _on_leave_cancel() -> void:
	AudioManager.play_tap()
	leave_overlay.visible = false

func _on_disconnect_ok_pressed() -> void:
	AudioManager.play_tap()
	GameState.leave_online_mode()
	get_tree().change_scene_to_file("res://scenes/cloud_hub.tscn")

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
	play_split.vertical = portrait
	var tile_dim: float = clampf((vp.x - 160.0) / 5.6, 72.0, 124.0) if portrait else clampf((vp.y - 260.0) / 5.5, 62.0, 88.0)
	if UITheme.is_touch():
		tile_dim = maxf(tile_dim, 76.0)
	for btn in _tile_buttons:
		btn.custom_minimum_size = Vector2(tile_dim, tile_dim)
	history_panel.custom_minimum_size.x = clampf(vp.x - 80.0, 340.0, 680.0) if portrait else clampf(vp.x * 0.28, 260.0, 350.0)
	pass_panel.custom_minimum_size.x = minf(vp.x - 48.0, 560.0)
	victory_panel.custom_minimum_size.x = minf(vp.x - 40.0, 640.0)
	disconnect_panel.custom_minimum_size.x = minf(vp.x - 48.0, 480.0)
	_refresh_active_board()


func _on_presence_updated(connected: bool) -> void:
	GameState.online_opponent_connected = connected
	if is_inside_tree():
		_refresh_all_ui()
