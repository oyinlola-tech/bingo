extends Control

@onready var back_btn: Button = %BackBtn
@onready var title_label: Label = %TitleLabel
@onready var refresh_btn: Button = %RefreshBtn
@onready var mute_btn: Button = %MuteBtn
@onready var board_panel: PanelContainer = %BoardPanel
@onready var online_tab_btn: Button = %OnlineTabBtn
@onready var local_tab_btn: Button = %LocalTabBtn
@onready var source_label: Label = %SourceLabel
@onready var col_rank: Label = %ColRank
@onready var col_player: Label = %ColPlayer
@onready var col_wins: Label = %ColWins
@onready var col_games: Label = %ColGames
@onready var col_streak: Label = %ColStreak
@onready var entries_vbox: VBoxContainer = %EntriesVBox

var _showing_online: bool = false
var _status_note: String = ""

func _ready() -> void:
	theme = UITheme.get_theme()
	if PillowfortGamepad != null and PillowfortGamepad.has_method("clear_controls"):
		PillowfortGamepad.clear_controls()

	_setup_styles()
	_update_mute_label()

	back_btn.pressed.connect(_on_back_pressed)
	refresh_btn.pressed.connect(_on_refresh_pressed)
	mute_btn.pressed.connect(_on_mute_pressed)
	AudioManager.mute_changed.connect(_on_mute_changed)
	online_tab_btn.pressed.connect(_on_online_tab_pressed)
	local_tab_btn.pressed.connect(_on_local_tab_pressed)

	NetworkManager.leaderboard_received.connect(_on_leaderboard_received)
	NetworkManager.connection_error.connect(_on_connection_error)
	LeaderboardManager.local_leaderboard_changed.connect(_rebuild_list)

	_showing_online = false
	_status_note = "Local stats saved on this device"

	_refresh_tab_styles()
	_rebuild_list()

	get_viewport().size_changed.connect(_on_viewport_resized)
	_on_viewport_resized()

func _exit_tree() -> void:
	if NetworkManager.leaderboard_received.is_connected(_on_leaderboard_received):
		NetworkManager.leaderboard_received.disconnect(_on_leaderboard_received)
	if NetworkManager.connection_error.is_connected(_on_connection_error):
		NetworkManager.connection_error.disconnect(_on_connection_error)
	if LeaderboardManager.local_leaderboard_changed.is_connected(_rebuild_list):
		LeaderboardManager.local_leaderboard_changed.disconnect(_rebuild_list)

func _setup_styles() -> void:
	board_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_PANEL, UITheme.COL_GOLD, 22, 2, 20, 18))

	title_label.add_theme_font_override("font", UITheme.get_display_font())
	title_label.add_theme_font_size_override("font_size", 28)
	title_label.add_theme_color_override("font_color", UITheme.COL_GOLD)

	source_label.add_theme_font_override("font", UITheme.get_body_font())
	source_label.add_theme_font_size_override("font_size", 14)
	source_label.add_theme_color_override("font_color", UITheme.COL_TEXT_MUTED)

	for col_lbl in [col_rank, col_player, col_wins, col_games, col_streak]:
		col_lbl.add_theme_font_override("font", UITheme.get_display_font())
		col_lbl.add_theme_font_size_override("font_size", 14)
		col_lbl.add_theme_color_override("font_color", UITheme.COL_TEXT_MUTED)

	UITheme.style_secondary_button(back_btn, UITheme.COL_BORDER_SUBTLE, 16)
	UITheme.style_secondary_button(refresh_btn, UITheme.COL_TEAL, 16)
	UITheme.style_secondary_button(mute_btn, UITheme.COL_BORDER_SUBTLE, 16)

func _refresh_tab_styles() -> void:
	if _showing_online:
		UITheme.style_primary_button(online_tab_btn, UITheme.COL_GOLD, UITheme.COL_GOLD_DARK, UITheme.COL_TEXT_DARK, 18)
		UITheme.style_secondary_button(local_tab_btn, UITheme.COL_BORDER_SUBTLE, 17)
	else:
		UITheme.style_secondary_button(online_tab_btn, UITheme.COL_BORDER_SUBTLE, 17)
		UITheme.style_primary_button(local_tab_btn, UITheme.COL_GOLD, UITheme.COL_GOLD_DARK, UITheme.COL_TEXT_DARK, 18)

func _rebuild_list() -> void:
	for child in entries_vbox.get_children():
		child.queue_free()

	var entries: Array[Dictionary] = LeaderboardManager.get_online_entries() if _showing_online else LeaderboardManager.get_local_entries()
	source_label.text = _status_note

	if entries.is_empty():
		var empty_panel := PanelContainer.new()
		empty_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_CARD, UITheme.COL_BORDER_SUBTLE, 14, 1, 18, 22))
		var lbl := Label.new()
		if _showing_online:
			lbl.text = "No online leaderboard entries yet.\nPlay an Online Duel or tap Refresh to fetch from the server!"
		else:
			lbl.text = "No local matches recorded yet.\nFinish a Pass & Play or Online match to see stats here!"
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_override("font", UITheme.get_body_font())
		lbl.add_theme_font_size_override("font_size", 16)
		lbl.add_theme_color_override("font_color", UITheme.COL_TEXT_MUTED)
		empty_panel.add_child(lbl)
		entries_vbox.add_child(empty_panel)
		return

	for i in range(entries.size()):
		var e: Dictionary = entries[i]
		var rank: int = i + 1
		var row_panel := PanelContainer.new()
		var border_col: Color = UITheme.COL_BORDER_SUBTLE
		var rank_col: Color = UITheme.COL_TEXT_MUTED
		if rank == 1:
			border_col = UITheme.COL_GOLD
			rank_col = UITheme.COL_GOLD
		elif rank == 2:
			border_col = Color(0.80, 0.85, 0.94, 0.9)
			rank_col = Color(0.85, 0.90, 0.98, 1.0)
		elif rank == 3:
			border_col = Color(0.86, 0.56, 0.34, 0.9)
			rank_col = Color(0.92, 0.62, 0.38, 1.0)

		row_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_CARD, border_col, 14, 2 if rank <= 3 else 1, 12, 8))

		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 10)
		row_panel.add_child(hbox)

		var rank_lbl := Label.new()
		rank_lbl.custom_minimum_size = Vector2(46, 0)
		rank_lbl.text = "#%d" % rank
		rank_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rank_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		rank_lbl.add_theme_font_override("font", UITheme.get_display_font())
		rank_lbl.add_theme_font_size_override("font_size", 20 if rank <= 3 else 17)
		rank_lbl.add_theme_color_override("font_color", rank_col)
		hbox.add_child(rank_lbl)

		var avatar := TextureRect.new()
		avatar.texture = GameState.get_avatar_texture(int(e.get("avatar_idx", 0)))
		avatar.custom_minimum_size = Vector2(40, 40)
		avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hbox.add_child(avatar)

		var name_lbl := Label.new()
		name_lbl.text = str(e.get("name", "Player"))
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_lbl.add_theme_font_override("font", UITheme.get_display_font())
		name_lbl.add_theme_font_size_override("font_size", 19)
		name_lbl.add_theme_color_override("font_color", UITheme.COL_TEXT_LIGHT)
		hbox.add_child(name_lbl)

		var wins_lbl := Label.new()
		wins_lbl.custom_minimum_size = Vector2(70, 0)
		wins_lbl.text = str(int(e.get("wins", 0)))
		wins_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		wins_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		wins_lbl.add_theme_font_override("font", UITheme.get_display_font())
		wins_lbl.add_theme_font_size_override("font_size", 19)
		wins_lbl.add_theme_color_override("font_color", UITheme.COL_MINT)
		hbox.add_child(wins_lbl)

		var games_lbl := Label.new()
		games_lbl.custom_minimum_size = Vector2(74, 0)
		games_lbl.text = str(int(e.get("games", 0)))
		games_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		games_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		games_lbl.add_theme_font_override("font", UITheme.get_body_font())
		games_lbl.add_theme_font_size_override("font_size", 17)
		games_lbl.add_theme_color_override("font_color", UITheme.COL_TEXT_MUTED)
		hbox.add_child(games_lbl)

		var streak: int = int(e.get("streak", 0))
		var best: int = int(e.get("best_streak", streak))
		var streak_lbl := Label.new()
		streak_lbl.custom_minimum_size = Vector2(80, 0)
		streak_lbl.text = "%d (★%d)" % [streak, best] if best > streak else str(streak)
		streak_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		streak_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		streak_lbl.add_theme_font_override("font", UITheme.get_display_font())
		streak_lbl.add_theme_font_size_override("font_size", 16)
		streak_lbl.add_theme_color_override("font_color", UITheme.COL_GOLD if streak > 0 else UITheme.COL_TEXT_MUTED)
		hbox.add_child(streak_lbl)

		entries_vbox.add_child(row_panel)

func _on_online_tab_pressed() -> void:
	AudioManager.play_tap()
	CloudApi.destination = "leaderboard"
	get_tree().change_scene_to_file("res://scenes/cloud_hub.tscn")

func _on_local_tab_pressed() -> void:
	AudioManager.play_tap()
	_showing_online = false
	_status_note = "Local stats saved on this device"
	_refresh_tab_styles()
	_rebuild_list()

func _on_refresh_pressed() -> void:
	AudioManager.play_tap()
	if _showing_online:
		_status_note = "Refreshing from %s..." % NetworkManager.get_server_url()
		source_label.text = _status_note
		NetworkManager.request_leaderboard()
	else:
		_status_note = "Local stats saved on this device"
		_rebuild_list()

func _on_leaderboard_received(_entries: Array) -> void:
	if _showing_online:
		_status_note = "Live from %s" % NetworkManager.get_server_url()
		_rebuild_list()

func _on_connection_error(message: String) -> void:
	if _showing_online:
		_status_note = "Server unreachable (%s) — switch to Local Stats or check Server Settings" % message
		_rebuild_list()

func _on_back_pressed() -> void:
	AudioManager.play_tap()
	var target: String = LeaderboardManager.return_scene_path
	if target.is_empty() or not ResourceLoader.exists(target):
		target = "res://scenes/title_screen.tscn"
	LeaderboardManager.return_scene_path = "res://scenes/title_screen.tscn"
	get_tree().change_scene_to_file(target)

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
	board_panel.custom_minimum_size.x = minf(vp.x - 40.0, 760.0)
	board_panel.custom_minimum_size.y = clampf(vp.y - 120.0, 360.0, 620.0)
