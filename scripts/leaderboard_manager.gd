extends Node

signal local_leaderboard_changed()
signal online_leaderboard_changed()

const LOCAL_FILE_PATH := "user://leaderboard.json"
const PROFILE_FILE_PATH := "user://player_profile.json"
const STORAGE_KEY_LEADERBOARD := "bingo_local_leaderboard_v1"
const STORAGE_KEY_PROFILE := "bingo_player_profile_v1"

var _local_entries: Dictionary = {} # key: lowercase name -> Dictionary
var _online_entries: Array[Dictionary] = []
var _has_online_data: bool = false

var saved_player_name: String = "Player"
var saved_avatar_idx: int = 0
var saved_server_url: String = ""
var return_scene_path: String = "res://scenes/title_screen.tscn"

func _ready() -> void:
	_load_from_user_files()
	_hydrate_from_pillowfort_storage()

func _load_from_user_files() -> void:
	if FileAccess.file_exists(LOCAL_FILE_PATH):
		var f: FileAccess = FileAccess.open(LOCAL_FILE_PATH, FileAccess.READ)
		if f != null:
			var raw: String = f.get_as_text()
			f.close()
			var parsed: Variant = JSON.parse_string(raw)
			if parsed is Dictionary:
				_merge_local_dict(parsed)

	if FileAccess.file_exists(PROFILE_FILE_PATH):
		var pf: FileAccess = FileAccess.open(PROFILE_FILE_PATH, FileAccess.READ)
		if pf != null:
			var raw_p: String = pf.get_as_text()
			pf.close()
			var parsed_p: Variant = JSON.parse_string(raw_p)
			if parsed_p is Dictionary:
				_apply_profile_dict(parsed_p)

func _hydrate_from_pillowfort_storage() -> void:
	if PillowfortStorage == null or not PillowfortStorage.has_method("get_value"):
		return
	var lb_res: Dictionary = await PillowfortStorage.get_value(STORAGE_KEY_LEADERBOARD, null)
	if not is_inside_tree():
		return
	if bool(lb_res.get("ok", false)) and lb_res.get("data") is Dictionary:
		_merge_local_dict(lb_res["data"])
		local_leaderboard_changed.emit()

	var prof_res: Dictionary = await PillowfortStorage.get_value(STORAGE_KEY_PROFILE, null)
	if not is_inside_tree():
		return
	if bool(prof_res.get("ok", false)) and prof_res.get("data") is Dictionary:
		_apply_profile_dict(prof_res["data"])

func _merge_local_dict(raw: Dictionary) -> void:
	for k in raw.keys():
		var item: Variant = raw[k]
		if not (item is Dictionary):
			continue
		var d: Dictionary = item
		var clean_name: String = str(d.get("name", str(k))).strip_edges().substr(0, 16)
		if clean_name.is_empty():
			continue
		var key: String = clean_name.to_lower()
		var entry: Dictionary = {
			"name": clean_name,
			"avatar_idx": clampi(int(d.get("avatar_idx", 0)), 0, 5),
			"wins": maxi(0, int(d.get("wins", 0))),
			"games": maxi(0, int(d.get("games", 0))),
			"streak": maxi(0, int(d.get("streak", 0))),
			"best_streak": maxi(0, int(d.get("best_streak", 0))),
		}
		if _local_entries.has(key):
			var existing: Dictionary = _local_entries[key]
			if int(entry["games"]) >= int(existing["games"]):
				_local_entries[key] = entry
		else:
			_local_entries[key] = entry

func _apply_profile_dict(d: Dictionary) -> void:
	var n: String = str(d.get("name", "")).strip_edges().substr(0, 16)
	if not n.is_empty():
		saved_player_name = n
	saved_avatar_idx = clampi(int(d.get("avatar_idx", 0)), 0, 5)
	var url: String = str(d.get("server_url", "")).strip_edges()
	if not url.is_empty():
		saved_server_url = url

func save_profile(player_name: String, avatar_idx: int, server_url: String = "") -> void:
	var clean_name: String = player_name.strip_edges().substr(0, 16)
	if not clean_name.is_empty():
		saved_player_name = clean_name
	saved_avatar_idx = clampi(avatar_idx, 0, 5)
	if not server_url.is_empty():
		saved_server_url = server_url.strip_edges()

	var payload: Dictionary = {
		"name": saved_player_name,
		"avatar_idx": saved_avatar_idx,
		"server_url": saved_server_url,
	}
	var f: FileAccess = FileAccess.open(PROFILE_FILE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(payload))
		f.close()
	if PillowfortStorage != null and PillowfortStorage.has_method("set_value"):
		PillowfortStorage.set_value(STORAGE_KEY_PROFILE, payload)

func record_local_match(p1_name: String, p1_avatar: int, p2_name: String, p2_avatar: int, winner_idx: int) -> void:
	if winner_idx != 0 and winner_idx != 1:
		return
	_record_player_result(p1_name, p1_avatar, winner_idx == 0)
	_record_player_result(p2_name, p2_avatar, winner_idx == 1)
	_save_local_entries()
	local_leaderboard_changed.emit()

func _record_player_result(raw_name: String, avatar_idx: int, won: bool) -> void:
	var clean_name: String = raw_name.strip_edges().substr(0, 16)
	if clean_name.is_empty():
		return
	var key: String = clean_name.to_lower()
	if not _local_entries.has(key):
		_local_entries[key] = {
			"name": clean_name,
			"avatar_idx": clampi(avatar_idx, 0, 5),
			"wins": 0,
			"games": 0,
			"streak": 0,
			"best_streak": 0,
		}
	var entry: Dictionary = _local_entries[key]
	entry["name"] = clean_name
	entry["avatar_idx"] = clampi(avatar_idx, 0, 5)
	entry["games"] = int(entry["games"]) + 1
	if won:
		entry["wins"] = int(entry["wins"]) + 1
		entry["streak"] = int(entry["streak"]) + 1
		entry["best_streak"] = maxi(int(entry["best_streak"]), int(entry["streak"]))
	else:
		entry["streak"] = 0
	_local_entries[key] = entry

func _save_local_entries() -> void:
	var f: FileAccess = FileAccess.open(LOCAL_FILE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_local_entries, "  "))
		f.close()
	if PillowfortStorage != null and PillowfortStorage.has_method("set_value"):
		PillowfortStorage.set_value(STORAGE_KEY_LEADERBOARD, _local_entries)

func get_local_entries() -> Array[Dictionary]:
	var arr: Array[Dictionary] = []
	for k in _local_entries.keys():
		arr.append(_local_entries[k])
	arr.sort_custom(_sort_entries)
	return arr

func set_online_entries(raw_entries: Array) -> void:
	_online_entries.clear()
	for item in raw_entries:
		if item is Dictionary:
			var d: Dictionary = item
			_online_entries.append({
				"name": str(d.get("name", "Player")),
				"avatar_idx": clampi(int(d.get("avatar_idx", 0)), 0, 5),
				"wins": maxi(0, int(d.get("wins", 0))),
				"games": maxi(0, int(d.get("games", 0))),
				"streak": maxi(0, int(d.get("streak", 0))),
				"best_streak": maxi(0, int(d.get("best_streak", 0))),
			})
	_online_entries.sort_custom(_sort_entries)
	_has_online_data = true
	online_leaderboard_changed.emit()

func get_online_entries() -> Array[Dictionary]:
	return _online_entries.duplicate(true)

func has_online_data() -> bool:
	return _has_online_data

func _sort_entries(a: Dictionary, b: Dictionary) -> bool:
	var wa: int = int(a.get("wins", 0))
	var wb: int = int(b.get("wins", 0))
	if wa != wb:
		return wa > wb
	var bsa: int = int(a.get("best_streak", 0))
	var bsb: int = int(b.get("best_streak", 0))
	if bsa != bsb:
		return bsa > bsb
	var sa: int = int(a.get("streak", 0))
	var sb: int = int(b.get("streak", 0))
	if sa != sb:
		return sa > sb
	return int(a.get("games", 0)) < int(b.get("games", 0))
