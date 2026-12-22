extends Node

signal mute_changed(muted: bool)

var _bgm_player: AudioStreamPlayer
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_idx: int = 0
var _muted: bool = false
var _bgm_started: bool = false

var _streams: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.volume_db = -11.0
	add_child(_bgm_player)

	for i in range(6):
		var p := AudioStreamPlayer.new()
		p.volume_db = -3.0
		add_child(p)
		_sfx_players.append(p)

	var bgm_res: Resource = load("res://assets/audio/bgm_lounge.ogg")
	if bgm_res is AudioStreamOggVorbis:
		bgm_res.loop = true
		_bgm_player.stream = bgm_res
	elif bgm_res is AudioStream:
		_bgm_player.stream = bgm_res

	_streams["tap"] = load("res://assets/audio/sfx_tap.wav")
	_streams["swap"] = load("res://assets/audio/sfx_swap.wav")
	_streams["call"] = load("res://assets/audio/sfx_call.wav")
	_streams["countdown"] = load("res://assets/audio/sfx_countdown.wav")
	_streams["go"] = load("res://assets/audio/sfx_go.wav")
	_streams["line"] = load("res://assets/audio/sfx_line.wav")
	_streams["victory"] = load("res://assets/audio/sfx_victory.wav")

	_deferred_start_bgm()

func _deferred_start_bgm() -> void:
	await get_tree().process_frame
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if not is_inside_tree():
		return
	_try_start_bgm()

func _input(event: InputEvent) -> void:
	if _muted:
		return
	if event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey:
		if event.is_pressed():
			_try_start_bgm()

func _try_start_bgm() -> void:
	if _muted or _bgm_player == null or _bgm_player.stream == null:
		return
	if not _bgm_player.playing:
		_bgm_player.play()
		_bgm_started = true

func toggle_mute() -> void:
	_muted = not _muted
	if _muted:
		_bgm_player.stop()
	else:
		_try_start_bgm()
	mute_changed.emit(_muted)

func is_muted() -> bool:
	return _muted

func play_sfx(key: String, pitch_jitter: float = 0.0) -> void:
	if _muted:
		return
	_try_start_bgm()
	var stream: Variant = _streams.get(key, null)
	if stream == null or not (stream is AudioStream):
		return
	var p: AudioStreamPlayer = _sfx_players[_sfx_idx]
	_sfx_idx = (_sfx_idx + 1) % _sfx_players.size()
	p.stream = stream
	p.volume_db = -3.0
	if pitch_jitter > 0.0:
		p.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	else:
		p.pitch_scale = 1.0
	p.play()

func play_tap() -> void:
	play_sfx("tap", 0.04)

func play_swap() -> void:
	play_sfx("swap", 0.05)

func play_call() -> void:
	play_sfx("call", 0.03)

func play_countdown() -> void:
	play_sfx("countdown", 0.0)

func play_go() -> void:
	play_sfx("go", 0.0)

func play_line() -> void:
	play_sfx("line", 0.0)

func play_victory() -> void:
	play_sfx("victory", 0.0)

func play_timer_tick(urgent: bool = false) -> void:
	if _muted:
		return
	_try_start_bgm()
	var stream: Variant = _streams.get("countdown", null)
	if stream == null or not (stream is AudioStream):
		return
	var p: AudioStreamPlayer = _sfx_players[_sfx_idx]
	_sfx_idx = (_sfx_idx + 1) % _sfx_players.size()
	p.stream = stream
	p.volume_db = -8.0 if urgent else -11.0
	p.pitch_scale = 1.25 if urgent else 1.05
	p.play()
