extends ScrollContainer
## Scroll directly from touch events on web browsers whose touchscreen flag
## is not exposed to Godot's built-in ScrollContainer.

var _touch_index := -1
var _start_y := 0.0
var _start_scroll := 0
var _dragging := false

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		if event.pressed and _touch_index == -1:
			var local: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
			if Rect2(Vector2.ZERO, size).has_point(local):
				_touch_index = event.index
				_start_y = local.y
				_start_scroll = scroll_vertical
				_dragging = false
		elif not event.pressed and event.index == _touch_index:
			if _dragging:
				propagate_notification(Control.NOTIFICATION_SCROLL_END)
			_touch_index = -1
			_dragging = false
	elif event is InputEventScreenDrag and event.index == _touch_index:
		var local: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
		var distance := local.y - _start_y
		if not _dragging and absf(distance) >= 10.0:
			_dragging = true
			propagate_notification(Control.NOTIFICATION_SCROLL_BEGIN)
		if _dragging:
			scroll_vertical = roundi(_start_scroll - distance)
			get_viewport().set_input_as_handled()
