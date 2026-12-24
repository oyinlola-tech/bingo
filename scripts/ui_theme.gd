class_name UITheme
extends RefCounted

# Palette
const COL_BG_PANEL := Color(0.11, 0.12, 0.22, 0.92)
const COL_BG_PANEL_DARK := Color(0.08, 0.09, 0.17, 0.96)
const COL_BG_CARD := Color(0.16, 0.18, 0.31, 0.95)
const COL_BORDER_SUBTLE := Color(0.35, 0.38, 0.58, 0.55)
const COL_GOLD := Color(1.0, 0.80, 0.24, 1.0)
const COL_GOLD_DARK := Color(0.76, 0.50, 0.08, 1.0)
const COL_CORAL := Color(1.0, 0.42, 0.45, 1.0)
const COL_CORAL_DARK := Color(0.76, 0.22, 0.28, 1.0)
const COL_TEAL := Color(0.20, 0.78, 0.88, 1.0)
const COL_TEAL_DARK := Color(0.10, 0.52, 0.64, 1.0)
const COL_MINT := Color(0.24, 0.85, 0.58, 1.0)
const COL_MINT_DARK := Color(0.12, 0.58, 0.38, 1.0)
const COL_CREAM := Color(0.98, 0.96, 0.91, 1.0)
const COL_CREAM_HOVER := Color(1.0, 0.98, 0.94, 1.0)
const COL_TEXT_DARK := Color(0.14, 0.15, 0.26, 1.0)
const COL_TEXT_LIGHT := Color(0.97, 0.97, 1.0, 1.0)
const COL_TEXT_MUTED := Color(0.74, 0.77, 0.90, 1.0)

static var _display_font: FontVariation = null
static var _body_font: FontVariation = null
static var _shared_theme: Theme = null

static func get_display_font() -> FontVariation:
	if _display_font == null:
		_display_font = _make_font("res://assets/fonts/LilitaOne-Regular.ttf")
	return _display_font

static func get_body_font() -> FontVariation:
	if _body_font == null:
		_body_font = _make_font("res://assets/fonts/VarelaRound-Regular.ttf")
	return _body_font

static func _make_font(ttf_path: String) -> FontVariation:
	var fv := FontVariation.new()
	fv.base_font = load(ttf_path)
	fv.fallbacks = [
		load("res://assets/fonts/NotoSansSymbols2-Regular.ttf"),
		load("res://assets/fonts/NotoEmoji-Regular.ttf"),
	]
	return fv

static func is_touch() -> bool:
	return DisplayServer.is_touchscreen_available() or OS.has_feature("web_android") or OS.has_feature("web_ios")

# Reserve space for the outer gutter, panel padding, scrollbar and tile gaps.
static func portrait_board_tile(viewport_width: float, panel_padding: float) -> float:
	return clampf(floorf((viewport_width - 40.0 - 16.0 - 2.0 * panel_padding - 32.0) / 5.0), 40.0, 124.0)

static func make_panel_style(bg: Color = COL_BG_PANEL, border: Color = COL_BORDER_SUBTLE, radius: int = 18, border_w: int = 2, pad_x: int = 16, pad_y: int = 14) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.28)
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0, 4)
	return sb

static func make_button_style(bg: Color, border: Color, radius: int = 14, border_w: int = 2, pad_x: int = 18, pad_y: int = 10, shadow_y: int = 4) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.30)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0, shadow_y)
	return sb

static func style_primary_button(btn: Button, bg: Color = COL_GOLD, border: Color = COL_GOLD_DARK, text_col: Color = COL_TEXT_DARK, font_size: int = 22) -> void:
	var fs: int = maxi(font_size, 26) if is_touch() else font_size
	btn.add_theme_font_override("font", get_display_font())
	btn.add_theme_font_size_override("font_size", fs)
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", text_col)
	btn.add_theme_color_override("font_pressed_color", text_col)
	btn.add_theme_color_override("font_disabled_color", Color(0.65, 0.67, 0.75, 0.7))
	btn.add_theme_stylebox_override("normal", make_button_style(bg, border, 16, 3, 22, 12, 4))
	btn.add_theme_stylebox_override("hover", make_button_style(bg.lightened(0.08), border, 16, 3, 22, 12, 5))
	btn.add_theme_stylebox_override("pressed", make_button_style(bg.darkened(0.10), border, 16, 3, 22, 12, 1))
	btn.add_theme_stylebox_override("disabled", make_button_style(Color(0.24, 0.26, 0.36, 0.7), Color(0.32, 0.34, 0.46, 0.5), 16, 2, 22, 12, 0))
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.focus_mode = Control.FOCUS_NONE
	if is_touch() and btn.custom_minimum_size.y < 64:
		btn.custom_minimum_size.y = 64

static func style_secondary_button(btn: Button, accent: Color = COL_BORDER_SUBTLE, font_size: int = 17) -> void:
	var fs: int = maxi(font_size, 22) if is_touch() else font_size
	btn.add_theme_font_override("font", get_display_font())
	btn.add_theme_font_size_override("font_size", fs)
	btn.add_theme_color_override("font_color", COL_TEXT_LIGHT)
	btn.add_theme_color_override("font_hover_color", COL_GOLD)
	btn.add_theme_color_override("font_pressed_color", COL_GOLD)
	btn.add_theme_color_override("font_disabled_color", Color(0.55, 0.58, 0.70, 0.6))
	btn.add_theme_stylebox_override("normal", make_button_style(COL_BG_CARD, accent, 12, 2, 14, 9, 2))
	btn.add_theme_stylebox_override("hover", make_button_style(COL_BG_CARD.lightened(0.10), COL_GOLD, 12, 2, 14, 9, 3))
	btn.add_theme_stylebox_override("pressed", make_button_style(COL_BG_CARD.darkened(0.08), COL_GOLD, 12, 2, 14, 9, 0))
	btn.add_theme_stylebox_override("disabled", make_button_style(Color(0.14, 0.16, 0.25, 0.6), Color(0.25, 0.27, 0.38, 0.4), 12, 2, 14, 9, 0))
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.focus_mode = Control.FOCUS_NONE

static func style_grid_tile(btn: Button, state: String, accent: Color = COL_CORAL, font_size: int = 26) -> void:
	# state: "uncalled", "selected", "called", "winning", "empty"
	btn.add_theme_font_override("font", get_display_font())
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.focus_mode = Control.FOCUS_NONE
	match state:
		"empty":
			btn.add_theme_color_override("font_color", COL_TEXT_MUTED)
			btn.add_theme_color_override("font_hover_color", COL_GOLD)
			btn.add_theme_stylebox_override("normal", make_button_style(Color(0.15, 0.17, 0.29, 0.75), Color(0.42, 0.46, 0.68, 0.65), 12, 2, 4, 4, 2))
			btn.add_theme_stylebox_override("hover", make_button_style(Color(0.22, 0.25, 0.40, 0.90), COL_GOLD, 12, 2, 4, 4, 3))
			btn.add_theme_stylebox_override("pressed", make_button_style(Color(0.18, 0.20, 0.34, 0.90), COL_GOLD, 12, 2, 4, 4, 0))
		"selected":
			btn.add_theme_color_override("font_color", COL_TEXT_DARK)
			btn.add_theme_color_override("font_hover_color", COL_TEXT_DARK)
			btn.add_theme_stylebox_override("normal", make_button_style(COL_GOLD, Color(1.0, 0.97, 0.82, 1.0), 12, 3, 4, 4, 4))
			btn.add_theme_stylebox_override("hover", make_button_style(COL_GOLD.lightened(0.08), Color(1.0, 0.98, 0.88, 1.0), 12, 3, 4, 4, 4))
			btn.add_theme_stylebox_override("pressed", make_button_style(COL_GOLD.darkened(0.08), Color.WHITE, 12, 3, 4, 4, 1))
		"called":
			btn.add_theme_color_override("font_color", COL_TEXT_LIGHT)
			btn.add_theme_color_override("font_disabled_color", COL_TEXT_LIGHT)
			var sb := make_button_style(accent, accent.darkened(0.28), 12, 3, 4, 4, 1)
			btn.add_theme_stylebox_override("normal", sb)
			btn.add_theme_stylebox_override("hover", sb)
			btn.add_theme_stylebox_override("pressed", sb)
			btn.add_theme_stylebox_override("disabled", sb)
		"winning":
			btn.add_theme_color_override("font_color", COL_TEXT_DARK)
			btn.add_theme_color_override("font_disabled_color", COL_TEXT_DARK)
			var sb := make_button_style(COL_GOLD, Color(1.0, 0.96, 0.72, 1.0), 12, 3, 4, 4, 3)
			btn.add_theme_stylebox_override("normal", sb)
			btn.add_theme_stylebox_override("hover", sb)
			btn.add_theme_stylebox_override("pressed", sb)
			btn.add_theme_stylebox_override("disabled", sb)
		_: # "uncalled"
			btn.add_theme_color_override("font_color", COL_TEXT_DARK)
			btn.add_theme_color_override("font_hover_color", COL_TEXT_DARK)
			btn.add_theme_color_override("font_pressed_color", COL_TEXT_DARK)
			btn.add_theme_color_override("font_disabled_color", Color(0.42, 0.44, 0.52, 0.85))
			btn.add_theme_stylebox_override("normal", make_button_style(COL_CREAM, Color(0.76, 0.74, 0.82, 1.0), 12, 2, 4, 4, 3))
			btn.add_theme_stylebox_override("hover", make_button_style(COL_CREAM_HOVER, COL_GOLD, 12, 3, 4, 4, 4))
			btn.add_theme_stylebox_override("pressed", make_button_style(Color(0.92, 0.88, 0.78, 1.0), COL_GOLD_DARK, 12, 3, 4, 4, 1))
			btn.add_theme_stylebox_override("disabled", make_button_style(Color(0.84, 0.83, 0.82, 0.85), Color(0.65, 0.64, 0.70, 0.7), 12, 2, 4, 4, 1))

static func make_bingo_letter_style(lit: bool, accent: Color) -> StyleBoxFlat:
	if lit:
		return make_button_style(COL_GOLD, accent, 10, 2, 4, 2, 2)
	return make_button_style(Color(0.14, 0.16, 0.26, 0.85), Color(0.32, 0.35, 0.50, 0.55), 10, 2, 4, 2, 0)

static func get_theme() -> Theme:
	if _shared_theme != null:
		return _shared_theme
	var t := Theme.new()
	t.default_font = get_body_font()
	t.default_font_size = 20 if is_touch() else 16
	t.set_color("font_color", "Label", COL_TEXT_LIGHT)
	t.set_stylebox("panel", "PanelContainer", make_panel_style())
	var le_normal := make_button_style(Color(0.10, 0.11, 0.20, 0.95), COL_BORDER_SUBTLE, 12, 2, 14, 10, 0)
	var le_focus := make_button_style(Color(0.12, 0.14, 0.25, 0.98), COL_GOLD, 12, 2, 14, 10, 0)
	t.set_stylebox("normal", "LineEdit", le_normal)
	t.set_stylebox("focus", "LineEdit", le_focus)
	t.set_color("font_color", "LineEdit", COL_TEXT_LIGHT)
	t.set_color("font_placeholder_color", "LineEdit", COL_TEXT_MUTED)
	t.set_font("font", "LineEdit", get_body_font())
	t.set_font_size("font_size", "LineEdit", 22 if is_touch() else 18)
	_shared_theme = t
	return _shared_theme
