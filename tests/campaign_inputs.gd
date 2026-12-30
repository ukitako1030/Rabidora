extends SceneTree

const ROOM := preload("res://scenes/power_hall.tscn")
const MAX_FRAMES := 3600
const MODES := ["pair", "luna", "athena"]
# Left, right, jump/up, use, transform, down. Athena's slash is a transform shortcut.
const KEYS := [
	[KEY_A, KEY_D, KEY_W, KEY_E, KEY_Q, KEY_S],
	[KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_ENTER, KEY_SLASH, KEY_DOWN],
]

var held_keys := {}
var axis_error := [Vector2.ZERO, Vector2.ZERO]
var failures := 0
var runs := 0
var journey := false

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	journey = "--journey" in OS.get_cmdline_user_args()
	var stages := range(1, 17)
	var wings := [27,28,29,30,31,36,37,38]
	if journey and "--wings" in OS.get_cmdline_user_args(): stages = wings
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage="):
			var stage := arg.trim_prefix("--stage=").to_int()
			if (stage < 1 or stage > 16) and not (journey and stage in wings):
				push_error("Choose a room from 1 to 16, or a corridor with --journey.")
				quit(2)
				return
			stages = [stage]
	for stage in stages:
		for mode in MODES.size():
			await _play(stage, mode)
	print("Campaign keyboard checks: %d passed, %d failed" % [runs - failures, failures])
	quit(int(failures > 0))

func _play(stage: int, mode: int) -> void:
	var game = ROOM.instantiate()
	if stage != 8:
		var base := "res://scripts/extra/extra" if stage>=12 else "res://scripts/chamber"
		if journey and stage<12:
			base = "res://scripts/journey/wind" if stage in [5,6] else "res://scripts/journey/workshop"
		if journey and stage>=27:
			base = "res://scripts/journey/corridor"
		game.set_script(load(base+".gd"))
		game.get_node("Machinery").set_script(load(base+"_art.gd"))
		game.stage = stage
	root.add_child(game)
	game.mode = mode
	game.last_mode = mode
	game.audio.set_muted(true)
	axis_error = [Vector2.ZERO, Vector2.ZERO]
	for frame in (8400 if stage>=27 else MAX_FRAMES):
		await physics_frame
		# Queue input outside the physics step so the game sees the next press edge.
		await process_frame
		if game.cleared:
			break
		var snapshot: Dictionary = game.read_state()
		for i in 2:
			if not game.is_auto(i):
				_apply_keys(i, game._guide(i, snapshot))
		Input.flush_buffered_events()
	_release_keys()
	runs += 1
	var label := "stage %d / %s" % [stage, MODES[mode]]
	if game.cleared:
		print("%s: clear (%.2fs, %d falls)" % [label, game.elapsed, game.attempts])
	else:
		failures += 1
		var state: Dictionary = game.read_state()
		push_error("%s: timed out (%.2fs, %d falls), players=%s, flags=%s, objective=%s" %
			[label, game.elapsed, game.attempts, state.players, state.get("flags", state.get("feed", "")),
			game.objective()])
		print("Recent events: ", game.event_log.slice(-8))
	game.queue_free()
	await process_frame

func _apply_keys(i: int, action: Dictionary) -> void:
	# Alternate key taps and released frames to approximate fractional analog input.
	var desired := Vector2(clampf(action.axis, -1.0, 1.0),
		clampf(action.get("vertical", 0.0), -1.0, 1.0))
	var accumulated: Vector2 = axis_error[i] + desired
	var digital := accumulated.round()
	if is_zero_approx(desired.x):
		digital.x = 0.0
		accumulated.x = 0.0
	if is_zero_approx(desired.y):
		digital.y = 0.0
		accumulated.y = 0.0
	axis_error[i] = accumulated - digital
	var key: Array = KEYS[i]
	_set_key(key[0], digital.x < 0.0)
	_set_key(key[1], digital.x > 0.0)
	_set_key(key[2], action.jump or digital.y < 0.0, action.jump)
	_set_key(key[3], action.use, action.use)
	var transform: bool = action.get("form", false)
	_set_key(key[4], transform, transform)
	_set_key(key[5], digital.y > 0.0)

func _set_key(code: Key, pressed: bool, tap := false) -> void:
	if tap and held_keys.has(code):
		_set_key(code, false)
	if pressed == held_keys.has(code):
		return
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	if pressed:
		held_keys[code] = true
	else:
		held_keys.erase(code)

func _release_keys() -> void:
	for code in held_keys.keys():
		_set_key(code, false)
	Input.flush_buffered_events()
