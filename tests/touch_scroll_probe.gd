extends Node
## Run with the touch_scroll_probe scene in headless Godot.

func _ready() -> void:
	var scroll := preload("res://scripts/touch_scroll.gd").new()
	scroll.size = Vector2(300,200)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var content := Control.new()
	content.custom_minimum_size = Vector2(260,1000)
	scroll.add_child(content)
	await get_tree().process_frame
	await get_tree().process_frame
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.pressed = true
	touch.position = scroll.get_global_transform_with_canvas() * Vector2(100,150)
	scroll._input(touch)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = scroll.get_global_transform_with_canvas() * Vector2(100,50)
	scroll._input(drag)
	var moved: bool = scroll.scroll_vertical > 50
	touch.pressed = false
	scroll._input(touch)
	if not moved:
		push_error("Touch drag did not scroll the content")
		get_tree().quit(1)
		return
	print("Touch scroll probe passed")
	get_tree().quit()
