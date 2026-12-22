extends Node

func _ready() -> void:
	GameState.start_online_session("ABCDEF123456", 0, 0, [
		{"name":"Alpha","avatar_idx":0,"ready":true},
		{"name":"Bravo","avatar_idx":1,"ready":true}
	])
	GameState.begin_online_match({"current_turn":0})
	GameState.apply_online_call({"called_numbers":[12,4], "called_by":[0,1],
		"number":4,"caller":1,"next_turn":0,"your_completed_lines":[],"bingo_counts":[0,0]})
	if GameState.called_numbers.size() != 2 or GameState.called_by.size() != 2 or GameState.current_turn != 0:
		push_error("Client state restoration failed")
		get_tree().quit(1)
		return
	GameState.apply_online_match_over({"winner":1,"win_reason":"Opponent disconnected","bingo_counts":[0,0]})
	if GameState.match_active or GameState.winner_idx != 1:
		push_error("Client completion failed")
		get_tree().quit(1)
		return
	print("Client state tests passed")
	get_tree().quit()
