extends Node

# The lobby retains the music decks across scene changes. Each room owns
# its transient voices and the sustained electrical loop.
const TRACKS := [
	"title", "stage_a", "balance", "stage_c", "stage_b", "moon", "flight",
	"signal_line", "stage_c", "skylight", "core", "ending",
	"rails", "rails", "clockwork", "signal_line", "skylight",
	"relay", "relay", "relay", "relay", "relay", "atlas_repair",
	"rails", "clockwork", "flight", "atlas_repair",
]
const CUES := [
	"jump","land","power","hack","switch","lift","door","fall","restart","clear",
	"ui","plate","transform","revert","fly","denied","ending","select","owl","step","link",
	"signal","warning","ray","pandora",
]
const VOICES := 12
const CROSSFADE := 0.65
const GAIN := {"door":-1.5,"fly":-3.0,"land":-1.5,"step":-1.5,"clear":1.0}
var _sounds := {}
var _voices: Array[AudioStreamPlayer] = []
var _recent := {}
var _next := 0
var _clock := 0.0
var _muted := false
var _music_enabled := true
var _decks: Array[AudioStreamPlayer] = []
var _fade := [0.0, 0.0]
var _front := -1
var _music_stage := -1
var _music_path := ""
var _music_gain := 0.0
var _sfx_gain := 0.0
var _duck_db := 0.0
var _duck_target := 0.0
var _hum: AudioStreamPlayer
var _charging := false
var _hum_level := 0.0

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	for key in CUES:
		_sounds[key] = load("res://audio/sfx/%s.wav" % key)
	for i in VOICES:
		_voices.append(_make_voice())
	for i in 2:
		_decks.append(_make_voice())
	_hum = _make_voice()
	_hum.stream = load("res://audio/sfx/current.wav")
	set_levels(80,80)
	if _music_stage >= 0:
		music(_music_stage)

func _make_voice() -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.volume_db = -80.0
	add_child(player)
	return player

func set_levels(bgm: int, sfx: int) -> void:
	# A gradual perceptual volume curve, with a true zero at the bottom.
	_music_gain = pow(clampi(bgm,0,100)/100.0, 1.65) * 0.54
	_sfx_gain = pow(clampi(sfx,0,100)/100.0, 1.65) * 0.86
	for voice in _voices:
		voice.volume_linear = _sfx_gain * float(voice.get_meta("trim",1.0))
		if _sfx_gain == 0:
			voice.stop()
	_apply_music()

func cue(key: String, pitch := 1.0) -> void:
	if _muted or _sfx_gain <= 0.0 or not _sounds.has(key):
		return
	# Avoid summing identical wavefronts for a simultaneous jump/landing.
	var gap := 0.27 if key == "denied" else 0.05
	if _clock - float(_recent.get(key,-1.0)) < gap:
		return
	_recent[key] = _clock
	for i in VOICES:
		if not _voices[(_next+i)%VOICES].playing:
			_next = (_next+i)%VOICES
			break
	var voice := _voices[_next]
	_next = (_next+1) % VOICES
	var trim := db_to_linear(float(GAIN.get(key,0.0)))
	voice.set_meta("trim",trim)
	voice.volume_linear = _sfx_gain * trim
	voice.pitch_scale = pitch
	voice.stream = _sounds[key]
	voice.play()

func audition(key: String) -> float:
	reset_cues()
	if _muted or _sfx_gain <= 0 or _voices.is_empty():
		return 0.0
	if key == "current" and not _sounds.has(key):
		# Play exactly one period. Keep the in-game loop resource untouched.
		var single := _hum.stream.duplicate() as AudioStreamWAV
		single.loop_mode = AudioStreamWAV.LOOP_DISABLED
		_sounds[key] = single
	if not _sounds.has(key):
		return 0.0
	cue(key)
	return _sounds[key].get_length()

func timeline() -> Vector2:
	if _front < 0:
		return Vector2.ZERO
	var deck := _decks[_front]
	return Vector2(deck.get_playback_position(),deck.stream.get_length())

func music(stage: int, restart := false) -> void:
	if stage < 0 or stage >= TRACKS.size():
		return
	_music_stage = stage
	if _decks.is_empty():
		return
	var path := "res://audio/%s.ogg" % TRACKS[stage]
	if path == _music_path:
		if restart:
			_decks[_front].seek(0.0)
		return
	var track := load(path) as AudioStreamOggVorbis
	if track == null:
		push_error("BGM missing: "+path)
		return
	track.loop = true
	_music_path = path
	_front = (_front+1)%2
	var voice := _decks[_front]
	voice.stop()
	voice.stream = track
	_fade[_front] = 0.0
	voice.volume_db = -80.0
	voice.play()
	voice.stream_paused = not _music_enabled or _muted

func set_music_enabled(value: bool) -> void:
	_music_enabled = value
	for deck in _decks:
		deck.stream_paused = not value or _muted

func set_muted(value: bool) -> void:
	_muted = value
	set_music_enabled(_music_enabled)
	if value:
		for player in _voices:
			player.stop()
		if _hum:
			_hum.stop()
			_hum_level = 0.0

func set_current(enabled: bool) -> void:
	_charging = enabled

func duck(speech: bool, accent: bool) -> void:
	_duck_target = -6.0 if speech else (-2.4 if accent else 0.0)

func _apply_music() -> void:
	for i in _decks.size():
		var deck := _decks[i]
		if deck.stream:
			deck.volume_linear = _music_gain * sin(float(_fade[i])*PI*0.5) * db_to_linear(_duck_db)

func _process(dt: float) -> void:
	_clock += dt
	if _front >= 0 and not _muted and _music_enabled:
		_duck_db = move_toward(_duck_db,_duck_target,dt*(29.0 if _duck_target < _duck_db else 7.5))
		for i in 2:
			_fade[i] = move_toward(_fade[i], 1.0 if i == _front else 0.0, dt/CROSSFADE)
			if i != _front and _fade[i] == 0.0 and _decks[i].stream:
				_decks[i].stop()
				_decks[i].stream = null
		_apply_music()
	if not _charging and _hum_level <= 0:
		return
	var live: bool = _charging and not _muted and _sfx_gain > 0 and get_parent().is_physics_processing() and not get_parent().ui_paused
	_hum_level = move_toward(_hum_level,1.0 if live else 0.0,dt * (3.1 if live else 9.0))
	_hum.volume_linear = _hum_level * _sfx_gain
	if live and not _hum.playing:
		_hum.play()
	elif _hum_level <= 0.0:
		_hum.stop()

func reset_cues() -> void:
	_recent.clear()
	_charging = false
	_hum_level = 0
	if _hum:
		_hum.stop()
	for voice in _voices:
		voice.stop()

func shutdown() -> void:
	_muted = true
	reset_cues()
	for player in _decks + _voices:
		player.stop()
		player.stream = null
	if _hum:
		_hum.stream = null

func _exit_tree() -> void:
	shutdown()
