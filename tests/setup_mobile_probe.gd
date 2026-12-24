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
	var ok: bool = setup.main_split.get_child(0) == setup.board_panel
	ok = ok and setup._mobile_board_tools.visible and setup.main_scroll.scroll_vertical == 0
	if not ok:
		push_error("Portrait placement did not show the board first")
		get_tree().quit(1)
		return
	print("Portrait placement probe passed")
	get_tree().quit()
