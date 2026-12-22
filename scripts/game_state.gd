extends Node

const BINGO_LETTERS: Array[String] = ["B", "I", "N", "G", "O"]

const AVATAR_PATHS: Array[String] = [
	"res://assets/sprites/avatar_fox.png",
	"res://assets/sprites/avatar_cat.png",
	"res://assets/sprites/avatar_panda.png",
	"res://assets/sprites/avatar_owl.png",
	"res://assets/sprites/avatar_bunny.png",
	"res://assets/sprites/avatar_bear.png",
]

const AVATAR_NAMES: Array[String] = [
	"Fox", "Cat", "Panda", "Owl", "Bunny", "Bear"
]

const PLAYER_ACCENTS: Array[Color] = [
	Color(1.0, 0.42, 0.45, 1.0), # Player 1: Coral
	Color(0.20, 0.78, 0.88, 1.0), # Player 2: Sky-Teal
]

# All 12 possible winning lines on a 5x5 grid (indices 0..24)
const WINNING_LINES: Array = [
	# 5 Horizontal rows
	[0, 1, 2, 3, 4],
	[5, 6, 7, 8, 9],
	[10, 11, 12, 13, 14],
	[15, 16, 17, 18, 19],
	[20, 21, 22, 23, 24],
	# 5 Vertical columns
	[0, 5, 10, 15, 20],
	[1, 6, 11, 16, 21],
	[2, 7, 12, 17, 22],
	[3, 8, 13, 18, 23],
	[4, 9, 14, 19, 24],
	# 2 Diagonals
	[0, 6, 12, 18, 24],
	[4, 8, 12, 16, 20],
]

const TURN_TIMER_OPTIONS: Array[int] = [0, 10, 15, 20, 30]

var players: Array[Dictionary] = []
var called_numbers: Array[int] = []
var called_by: Array[int] = []
var current_turn: int = 0
var starting_player: int = 0
var match_active: bool = false
var winner_idx: int = -1
var win_reason: String = ""
var last_called_number: int = -1
var last_caller_idx: int = -1
var last_call_was_auto: bool = false
var turn_timer_seconds: int = 0
var _avatar_textures: Array[Texture2D] = []

# Online multiplayer state
var is_online: bool = false
var local_player_idx: int = 0
var online_room_code: String = ""
var online_opponent_connected: bool = true
var online_ready_flags: Array[bool] = [false, false]
var online_bingo_counts: Array[int] = [0, 0]

func _ready() -> void:
	for p in AVATAR_PATHS:
		var tex: Texture2D = load(p)
		_avatar_textures.append(tex)
	start_new_match()

func get_avatar_texture(avatar_idx: int) -> Texture2D:
	if _avatar_textures.is_empty():
		return null
	var idx: int = clampi(avatar_idx, 0, _avatar_textures.size() - 1)
	return _avatar_textures[idx]

func generate_random_board() -> Array[int]:
	var nums: Array[int] = []
	for n in range(1, 26):
		nums.append(n)
	nums.shuffle()
	return nums

func generate_sequential_board() -> Array[int]:
	var nums: Array[int] = []
	for n in range(1, 26):
		nums.append(n)
	return nums

func is_board_valid(board: Array) -> bool:
	if board.size() != 25:
		return false
	var seen: Dictionary = {}
	for val in board:
		if not (val is int):
			return false
		var n: int = val
		if n < 1 or n > 25 or seen.has(n):
			return false
		seen[n] = true
	return seen.size() == 25

func start_new_match() -> void:
	is_online = false
	local_player_idx = 0
	online_room_code = ""
	online_opponent_connected = true
	online_ready_flags = [false, false]
	online_bingo_counts = [0, 0]
	starting_player = 0
	players = [
		{
			"name": "Player 1",
			"avatar_idx": 0,
			"accent": PLAYER_ACCENTS[0],
			"board": generate_random_board(),
			"completed_lines": [] as Array[int],
		},
		{
			"name": "Player 2",
			"avatar_idx": 1,
			"accent": PLAYER_ACCENTS[1],
			"board": generate_random_board(),
			"completed_lines": [] as Array[int],
		},
	]
	_reset_match_runtime()

func prepare_rematch() -> void:
	# Preserve names and avatars, alternate starting player, deal fresh random starting boards
	starting_player = 1 - starting_player
	for i in range(2):
		players[i]["board"] = generate_random_board()
		players[i]["completed_lines"] = [] as Array[int]
	_reset_match_runtime()

func start_online_session(room_code: String, seat_idx: int, timer_secs: int, server_players: Array, start_player: int = 0) -> void:
	is_online = true
	online_room_code = room_code
	local_player_idx = clampi(seat_idx, 0, 1)
	turn_timer_seconds = timer_secs
	starting_player = clampi(start_player, 0, 1)
	online_opponent_connected = true
	online_ready_flags = [false, false]
	online_bingo_counts = [0, 0]

	players = [
		{
			"name": "Player 1",
			"avatar_idx": 0,
			"accent": PLAYER_ACCENTS[0],
			"board": generate_random_board(),
			"completed_lines": [] as Array[int],
		},
		{
			"name": "Player 2",
			"avatar_idx": 1,
			"accent": PLAYER_ACCENTS[1],
			"board": generate_random_board(),
			"completed_lines": [] as Array[int],
		},
	]
	update_online_players(server_players)
	_reset_match_runtime()

func update_online_players(server_players: Array) -> void:
	for i in range(mini(2, server_players.size())):
		var sp: Variant = server_players[i]
		if sp is Dictionary:
			var d: Dictionary = sp
			players[i]["name"] = str(d.get("name", "Player %d" % (i + 1)))
			players[i]["avatar_idx"] = clampi(int(d.get("avatar_idx", i)), 0, 5)
			online_ready_flags[i] = bool(d.get("ready", false))
			online_bingo_counts[i] = clampi(int(d.get("bingo_count", 0)), 0, 5)
			if i != local_player_idx:
				online_opponent_connected = bool(d.get("connected", true))

func begin_online_match(data: Dictionary) -> void:
	is_online = true
	if data.has("seat_idx"):
		local_player_idx = clampi(int(data["seat_idx"]), 0, 1)
	if data.has("turn_timer_seconds"):
		turn_timer_seconds = int(data["turn_timer_seconds"])
	if data.get("players") is Array:
		update_online_players(data["players"])
	starting_player = clampi(int(data.get("starting_player", 0)), 0, 1)
	called_numbers.clear()
	called_by.clear()
	for i in range(2):
		players[i]["completed_lines"] = [] as Array[int]
	online_bingo_counts = [0, 0]
	current_turn = clampi(int(data.get("current_turn", starting_player)), 0, 1)
	match_active = true
	winner_idx = -1
	win_reason = ""
	last_called_number = -1
	last_caller_idx = -1
	last_call_was_auto = false

func apply_online_call(data: Dictionary) -> void:
	var raw_called: Array = data["called_numbers"] if data.get("called_numbers") is Array else []
	called_numbers.clear()
	for v in raw_called:
		called_numbers.append(int(v))

	var raw_by: Array = data["called_by"] if data.get("called_by") is Array else []
	called_by.clear()
	for v in raw_by:
		called_by.append(int(v))

	last_called_number = int(data.get("number", -1))
	last_caller_idx = int(data.get("caller", -1))
	last_call_was_auto = bool(data.get("was_auto", false))

	var your_lines: Array[int] = []
	if data.get("your_completed_lines") is Array:
		for l in data["your_completed_lines"]:
			your_lines.append(int(l))
	players[local_player_idx]["completed_lines"] = your_lines

	if data.get("bingo_counts") is Array:
		var bc: Array = data["bingo_counts"]
		if bc.size() >= 2:
			online_bingo_counts[0] = clampi(int(bc[0]), 0, 5)
			online_bingo_counts[1] = clampi(int(bc[1]), 0, 5)

	var w: int = int(data.get("winner", -1))
	if w >= 0:
		winner_idx = w
		win_reason = str(data.get("win_reason", ""))
		match_active = false
	else:
		current_turn = clampi(int(data.get("next_turn", 1 - current_turn)), 0, 1)

func apply_online_match_over(data: Dictionary) -> void:
	winner_idx = int(data.get("winner", -1))
	win_reason = str(data.get("win_reason", ""))
	match_active = false

	if data.get("boards") is Array:
		var boards: Array = data["boards"]
		for i in range(mini(2, boards.size())):
			if boards[i] is Array:
				var b: Array[int] = []
				for v in boards[i]:
					b.append(int(v))
				players[i]["board"] = b

	if data.get("completed_lines") is Array:
		var all_lines: Array = data["completed_lines"]
		for i in range(mini(2, all_lines.size())):
			if all_lines[i] is Array:
				var cl: Array[int] = []
				for v in all_lines[i]:
					cl.append(int(v))
				players[i]["completed_lines"] = cl

	if data.get("bingo_counts") is Array:
		var bc: Array = data["bingo_counts"]
		if bc.size() >= 2:
			online_bingo_counts[0] = clampi(int(bc[0]), 0, 5)
			online_bingo_counts[1] = clampi(int(bc[1]), 0, 5)

func leave_online_mode() -> void:
	is_online = false
	online_room_code = ""
	online_opponent_connected = true
	online_ready_flags = [false, false]
	online_bingo_counts = [0, 0]

func _reset_match_runtime() -> void:
	called_numbers.clear()
	called_by.clear()
	current_turn = starting_player
	match_active = false
	winner_idx = -1
	win_reason = ""
	last_called_number = -1
	last_caller_idx = -1
	last_call_was_auto = false

func begin_match() -> bool:
	if not is_board_valid(players[0]["board"]) or not is_board_valid(players[1]["board"]):
		return false
	called_numbers.clear()
	called_by.clear()
	for i in range(2):
		players[i]["completed_lines"] = [] as Array[int]
	current_turn = starting_player
	match_active = true
	winner_idx = -1
	win_reason = ""
	last_called_number = -1
	last_caller_idx = -1
	last_call_was_auto = false
	return true

func is_turn_timer_enabled() -> bool:
	return turn_timer_seconds > 0

func get_uncalled_numbers() -> Array[int]:
	var uncalled: Array[int] = []
	for n in range(1, 26):
		if not called_numbers.has(n):
			uncalled.append(n)
	return uncalled

func pick_random_uncalled_number() -> int:
	var uncalled: Array[int] = get_uncalled_numbers()
	if uncalled.is_empty():
		return -1
	return uncalled[randi() % uncalled.size()]

func is_number_called(num: int) -> bool:
	return called_numbers.has(num)

func get_bingo_count(player_idx: int) -> int:
	if is_online and player_idx >= 0 and player_idx < online_bingo_counts.size():
		return mini(5, online_bingo_counts[player_idx])
	var lines: Array = players[player_idx]["completed_lines"]
	return mini(5, lines.size())

func is_cell_in_completed_line(player_idx: int, cell_idx: int) -> bool:
	var lines: Array = players[player_idx]["completed_lines"]
	for line_idx in lines:
		var line: Array = WINNING_LINES[line_idx]
		if line.has(cell_idx):
			return true
	return false

func call_number(num: int, was_auto: bool = false) -> Dictionary:
	if not match_active:
		return {"ok": false, "error": "Match is not active"}
	if num < 1 or num > 25:
		return {"ok": false, "error": "Number out of range"}
	if called_numbers.has(num):
		return {"ok": false, "error": "Number already called"}

	var caller: int = current_turn
	called_numbers.append(num)
	called_by.append(caller)
	last_called_number = num
	last_caller_idx = caller
	last_call_was_auto = was_auto

	var new_lines_per_player: Array = [[], []]
	for p_idx in range(2):
		var newly_completed: Array[int] = _update_completed_lines(p_idx)
		new_lines_per_player[p_idx] = newly_completed

	var p_active_count: int = players[caller]["completed_lines"].size()
	var other: int = 1 - caller
	var p_other_count: int = players[other]["completed_lines"].size()

	if p_active_count >= 5 and p_other_count >= 5:
		winner_idx = caller
		win_reason = "Simultaneous BINGO! %s called the winning number!" % players[caller]["name"]
		match_active = false
	elif p_active_count >= 5:
		winner_idx = caller
		win_reason = "%s completed 5 lines and spelled B-I-N-G-O!" % players[caller]["name"]
		match_active = false
	elif p_other_count >= 5:
		winner_idx = other
		win_reason = "%s completed B-I-N-G-O on #%d!" % [players[other]["name"], num]
		match_active = false

	return {
		"ok": true,
		"number": num,
		"caller": caller,
		"was_auto": was_auto,
		"new_lines": new_lines_per_player,
		"winner": winner_idx,
		"win_reason": win_reason,
	}

func advance_turn() -> void:
	if match_active:
		current_turn = 1 - current_turn

func _update_completed_lines(player_idx: int) -> Array[int]:
	var board: Array = players[player_idx]["board"]
	var existing: Array = players[player_idx]["completed_lines"]
	var newly_completed: Array[int] = []
	for line_idx in range(WINNING_LINES.size()):
		if existing.has(line_idx):
			continue
		var line: Array = WINNING_LINES[line_idx]
		var all_marked: bool = true
		for cell_idx in line:
			var val: int = board[cell_idx]
			if not called_numbers.has(val):
				all_marked = false
				break
		if all_marked:
			existing.append(line_idx)
			newly_completed.append(line_idx)
	return newly_completed
