extends Control

@onready var mute_btn: Button = %MuteBtn
@onready var online_duel_btn: Button = %OnlineDuelBtn
@onready var play_btn: Button = %PlayBtn
@onready var leaderboard_btn: Button = %LeaderboardBtn
@onready var how_to_btn: Button = %HowToBtn
@onready var bingo_row: HBoxContainer = %BingoRow
@onready var title_label: Label = %TitleLabel
@onready var subtitle_label: Label = %SubtitleLabel
@onready var hero_panel: PanelContainer = %HeroPanel
@onready var p1_preview: TextureRect = %P1Preview
@onready var p2_preview: TextureRect = %P2Preview
@onready var vs_star: TextureRect = %VsStar
@onready var how_to_overlay: ColorRect = %HowToOverlay
@onready var how_to_panel: PanelContainer = %HowToPanel
@onready var how_to_title: Label = %HowToTitle
@onready var how_to_body: RichTextLabel = %HowToBody
@onready var close_how_to_btn: Button = %CloseHowToBtn

var _tile_nodes: Array[PanelContainer] = []
var _time: float = 0.0

func _ready() -> void:
	theme = UITheme.get_theme()
	_scroll_center(hero_panel.get_parent() as CenterContainer, hero_panel, false)
	_scroll_center(how_to_panel.get_parent() as CenterContainer, how_to_panel, true)
	if PillowfortGamepad != null and PillowfortGamepad.has_method("clear_controls"):
		PillowfortGamepad.clear_controls()

	GameState.leave_online_mode()

	_setup_styles()
	_build_bingo_banner()
	_update_mute_label()
	var top_bar := mute_btn.get_parent()
	var mark := TextureRect.new()
	mark.texture = preload("res://assets/branding/bingo-logo.png")
	mark.custom_minimum_size = Vector2(40,40)
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(mark)
	top_bar.move_child(mark,0)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(spacer)
	top_bar.move_child(spacer,1)
	var profile_btn := Button.new()
	profile_btn.text = "Profile"
	UITheme.style_secondary_button(profile_btn, UITheme.COL_TEAL, 16)
	profile_btn.focus_mode = Control.FOCUS_ALL
	mute_btn.get_parent().add_child(profile_btn)
	mute_btn.get_parent().move_child(profile_btn, 2)
	profile_btn.pressed.connect(func():
		CloudApi.destination = "profile"
		get_tree().change_scene_to_file("res://scenes/cloud_hub.tscn")
	)

	online_duel_btn.pressed.connect(_on_online_duel_pressed)
	play_btn.pressed.connect(_on_play_pressed)
	leaderboard_btn.pressed.connect(_on_leaderboard_pressed)
	how_to_btn.pressed.connect(_on_how_to_pressed)
	close_how_to_btn.pressed.connect(_on_close_how_to_pressed)
	mute_btn.pressed.connect(_on_mute_pressed)
	AudioManager.mute_changed.connect(_on_mute_changed)

	how_to_overlay.visible = false
	get_viewport().size_changed.connect(_on_viewport_resized)
	_on_viewport_resized()
	if not CloudApi.entry_query_consumed and (not CloudApi.query_value("room").is_empty() or not CloudApi.query_value("flow").is_empty()):
		get_tree().change_scene_to_file.call_deferred("res://scenes/cloud_hub.tscn")

func _scroll_center(center: CenterContainer, content: Control, full_rect: bool) -> void:
	var parent := center.get_parent()
	var index := center.get_index()
	var scroll := preload("res://scripts/touch_scroll.gd").new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 10
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	parent.move_child(scroll, index)
	if full_rect:
		scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var inner := CenterContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(inner)
	content.reparent(inner, false)
	parent.remove_child(center)
	center.queue_free()

func _setup_styles() -> void:
	hero_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_PANEL, Color(0.55, 0.50, 0.80, 0.65), 24, 2, 28, 22))
	how_to_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_BG_PANEL_DARK, UITheme.COL_GOLD, 22, 3, 28, 24))

	title_label.add_theme_font_override("font", UITheme.get_display_font())
	title_label.add_theme_font_size_override("font_size", 46)
	title_label.add_theme_color_override("font_color", UITheme.COL_TEXT_LIGHT)
	title_label.add_theme_constant_override("outline_size", 5)
	title_label.add_theme_color_override("font_outline_color", Color(0.08, 0.06, 0.18, 0.95))

	subtitle_label.add_theme_font_override("font", UITheme.get_body_font())
	subtitle_label.add_theme_font_size_override("font_size", 18)
	subtitle_label.add_theme_color_override("font_color", UITheme.COL_TEXT_MUTED)

	how_to_title.add_theme_font_override("font", UITheme.get_display_font())
	how_to_title.add_theme_font_size_override("font_size", 30)
	how_to_title.add_theme_color_override("font_color", UITheme.COL_GOLD)

	how_to_body.add_theme_font_override("normal_font", UITheme.get_body_font())
	how_to_body.add_theme_font_override("bold_font", UITheme.get_display_font())
	how_to_body.add_theme_font_size_override("normal_font_size", 16)
	how_to_body.add_theme_font_size_override("bold_font_size", 17)
	how_to_body.add_theme_color_override("default_color", UITheme.COL_TEXT_LIGHT)
	how_to_body.text = (
		"[b]1. Arrange Your 5×5 Grid[/b]\n"
		+ "Each player builds their own secret 5×5 board using every number from 1 to 25 once. Shuffle randomly or swap tiles manually!\n\n"
		+ "[b]2. Take Turns Calling Numbers[/b]\n"
		+ "On your turn, pick any uncalled number (1–25). That number is marked on BOTH players' boards immediately.\n\n"
		+ "[b]3. Complete 5 Lines to Spell B-I-N-G-O[/b]\n"
		+ "There are 12 possible lines: 5 rows, 5 columns, and 2 diagonals. Each completed line stamps 1 letter of BINGO.\n\n"
		+ "[b]4. Online Duel or Pass & Play[/b]\n"
		+ "Play on separate devices with an invitation link or room code in Online Duel, or share one device with Pass & Play privacy screens!"
	)

	UITheme.style_primary_button(online_duel_btn, UITheme.COL_TEAL, UITheme.COL_TEAL_DARK, UITheme.COL_TEXT_DARK, 24)
	UITheme.style_primary_button(play_btn, UITheme.COL_GOLD, UITheme.COL_GOLD_DARK, UITheme.COL_TEXT_DARK, 24)
	UITheme.style_secondary_button(leaderboard_btn, UITheme.COL_GOLD, 18)
	UITheme.style_secondary_button(how_to_btn, UITheme.COL_TEAL, 18)
	UITheme.style_secondary_button(mute_btn, UITheme.COL_BORDER_SUBTLE, 16)
	UITheme.style_primary_button(close_how_to_btn, UITheme.COL_TEAL, UITheme.COL_TEAL_DARK, UITheme.COL_TEXT_DARK, 20)

	p1_preview.texture = GameState.get_avatar_texture(0)
	p2_preview.texture = GameState.get_avatar_texture(1)
	vs_star.texture = load("res://assets/sprites/stamp_star.png")

func _build_bingo_banner() -> void:
	for child in bingo_row.get_children():
		child.queue_free()
	_tile_nodes.clear()

	var colors: Array[Color] = [
		UITheme.COL_CORAL,
		UITheme.COL_GOLD,
		UITheme.COL_MINT,
		UITheme.COL_TEAL,
		Color(0.75, 0.50, 1.0, 1.0),
	]

	for i in range(5):
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(56, 56)
		panel.add_theme_stylebox_override("panel", UITheme.make_button_style(colors[i], colors[i].darkened(0.32), 14, 3, 4, 4, 4))
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var lbl := Label.new()
		lbl.text = GameState.BINGO_LETTERS[i]
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_override("font", UITheme.get_display_font())
		lbl.add_theme_font_size_override("font_size", 30)
		lbl.add_theme_color_override("font_color", UITheme.COL_TEXT_DARK)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(lbl)

		bingo_row.add_child(panel)
		_tile_nodes.append(panel)

func _process(delta: float) -> void:
	_time += delta
	for i in range(_tile_nodes.size()):
		var tile: PanelContainer = _tile_nodes[i]
		tile.position.y = sin(_time * 2.8 + float(i) * 0.7) * 4.5

func _on_viewport_resized() -> void:
	var vp: Vector2 = get_viewport_rect().size
	var narrow: bool = vp.x < 700.0
	title_label.add_theme_font_size_override("font_size", 36 if narrow else 46)
	hero_panel.custom_minimum_size.x = minf(vp.x - (56.0 if narrow else 40.0), 560.0)
	how_to_panel.custom_minimum_size.x = minf(vp.x - 48.0, 560.0)

func _on_online_duel_pressed() -> void:
	AudioManager.play_tap()
	get_tree().change_scene_to_file("res://scenes/cloud_hub.tscn")

func _on_play_pressed() -> void:
	AudioManager.play_tap()
	GameState.start_new_match()
	get_tree().change_scene_to_file("res://scenes/setup_screen.tscn")

func _on_leaderboard_pressed() -> void:
	AudioManager.play_tap()
	CloudApi.destination = "leaderboard"
	get_tree().change_scene_to_file("res://scenes/cloud_hub.tscn")

func _on_how_to_pressed() -> void:
	AudioManager.play_tap()
	how_to_overlay.visible = true

func _on_close_how_to_pressed() -> void:
	AudioManager.play_tap()
	how_to_overlay.visible = false

func _on_mute_pressed() -> void:
	AudioManager.toggle_mute()
	if not AudioManager.is_muted():
		AudioManager.play_tap()

func _on_mute_changed(_muted: bool) -> void:
	_update_mute_label()

func _update_mute_label() -> void:
	mute_btn.text = "Sound: OFF" if AudioManager.is_muted() else "Sound: ON"
