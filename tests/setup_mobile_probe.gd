extends Node
## Verify manual placement is reachable without scrolling on portrait screens.

func _ready() -> void:
	get_window().size = Vector2i(440,780)
	get_window().content_scale_size = Vector2i(440,780)
	GameState.start_new_match()
	var setup := preload("res://scenes/setup_screen.tscn").instantiate()
	add_child(setup)
	await get_tree().process_frame
	await get_tree().process_frame
	setup._on_place_mode_pressed()
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	var viewport_width := get_viewport().get_visible_rect().size.x
	for control: Control in [setup.back_btn,setup.mute_btn,setup.board_panel]:
		var rect: Rect2 = control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO,control.size)
		print("EDGE ",control.name," ",rect," viewport ",viewport_width)
		if rect.position.x < 16 or rect.end.x > viewport_width - 16:
			push_error("Mobile control is too close to the edge: %s %s / %s" % [control.name,rect,viewport_width])
			get_tree().quit(1)
			return
	var ok: bool = setup.main_split.get_child(0) == setup.board_panel
	ok = ok and setup._mobile_board_tools.visible and setup.main_scroll.scroll_vertical == 0
	if not ok:
		push_error("Portrait placement did not show the board first")
		get_tree().quit(1)
		return
	print("Portrait placement probe passed")
	get_tree().quit()
