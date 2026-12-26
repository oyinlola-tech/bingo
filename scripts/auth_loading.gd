extends Control
## Shown before the security check and kept until navigation or failure.

var angle := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(true)

func _process(delta: float) -> void:
	angle = fmod(angle + delta * 4.5, TAU)
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.06, 0.07, 0.13, 0.78))
	var center := size * 0.5
	var box := Rect2(center - Vector2(132, 65), Vector2(264, 130))
	var style := UITheme.make_panel_style(Color("#20243a"), Color("#515a76"), 18, 2, 12, 12)
	draw_style_box(style, box)
	var ring := center - Vector2(0, 17)
	draw_arc(ring, 19, 0, TAU, 48, Color("#515a76"), 4, true)
	draw_arc(ring, 19, angle, angle + PI * 1.35, 32, UITheme.COL_GOLD, 4, true)
	var font := ThemeDB.fallback_font
	draw_string(font, center + Vector2(-120, 38), "Please wait…", HORIZONTAL_ALIGNMENT_CENTER, 240, 18, Color("#faf5e8"))
