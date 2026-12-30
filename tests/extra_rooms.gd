extends SceneTree

const ROOM := preload("res://scenes/power_hall.tscn")
const RULES := preload("res://scripts/extra/extra.gd")
const ART := preload("res://scripts/extra/extra_art.gd")
const MAX_FRAMES := 2100
const MODES := ["pair", "luna", "athena", "watch"]
const KEYS := [
	[KEY_A, KEY_D, KEY_W, KEY_E, KEY_Q, KEY_S],
	[KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_ENTER, KEY_SLASH, KEY_DOWN],
]
const REQUIRED := {
	12: ["drive", "pilot", "depart", "docked", "unlock", "clear"],
	13: ["relay", "hold_down", "weight", "unlock", "clear"],
	14: ["supply", "clock_west", "clock_east", "unlock", "clear"],
	15: ["west_hold_down", "west_lock", "east_hold_down", "east_lock", "unlock", "clear"],
	16: ["roof", "valve", "lift_power", "launch", "unlock", "clear"],
}

var pressed_keys := {}
var remainder := [Vector2.ZERO, Vector2.ZERO]
var failures := 0
var runs := 0
var trace := false
var capture := false
var captured := false

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var stages := range(12, 17)
	var modes := range(MODES.size())
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage="):
			stages = [arg.trim_prefix("--stage=").to_int()]
		elif arg.begins_with("--mode="):
			modes = [MODES.find(arg.trim_prefix("--mode="))]
		elif arg == "--trace":
			trace = true
		elif arg == "--capture":
			capture = DisplayServer.get_name() != "headless"
	for stage in stages:
		for mode in modes:
			if not REQUIRED.has(stage) or mode < 0:
				push_error("Use stage 12..16 and mode pair, luna, athena or watch.")
				quit(2)
				return
			await _play(stage, mode)
	print("EX rooms: %d passed, %d failed" % [runs - failures, failures])
	quit(int(failures > 0))

func _play(stage: int, mode: int) -> void:
	var game = ROOM.instantiate()
	game.set_script(RULES)
	game.get_node("Machinery").set_script(ART)
	game.stage = stage
	root.add_child(game)
	game.mode = mode
	game.last_mode = mode
	game.audio.set_muted(true)
	remainder = [Vector2.ZERO, Vector2.ZERO]
	captured = false
	for frame in MAX_FRAMES:
		await physics_frame
		await process_frame
		if game.cleared:
			break
		var snapshot: Dictionary = game.read_state()
		if trace and frame % 45 == 0:
			print(stage, " frame=", frame, " L=", game.players[0].position.round(), " A=", game.players[1].position.round(), " flags=", snapshot.flags, " machine=", snapshot.machinery)
		for i in 2:
			if not game.is_auto(i):
				_apply_keys(i, game._guide(i, snapshot))
		Input.flush_buffered_events()
		if capture and not captured and mode == 3 and _mechanism_visible(game):
			await RenderingServer.frame_post_draw
			var path := OS.get_environment("TEMP").path_join("rabidora-ex-%02d.png" % (stage - 11))
			var result := root.get_texture().get_image().save_png(path)
			print("Capture ", path, " result=", result)
			captured = true
	for code in pressed_keys.keys():
		_set_key(code, false)
	Input.flush_buffered_events()
	runs += 1
	var label := "EX %02d / %s" % [stage - 11, MODES[mode]]
	var actual: Array = game.event_log.map(func(event): return event.event)
	var wanted: Array = REQUIRED[stage]
	if stage == 12 and actual.find("pilot") < actual.find("drive"):
		wanted = ["pilot", "drive", "depart", "docked", "unlock", "clear"]
	var event_index := 0
	for event in actual:
		if event_index < wanted.size() and event == wanted[event_index]:
			event_index += 1
	var valid: bool = game.cleared and game.attempts == 0 and event_index == wanted.size()
	if valid:
		print("%s clear (%.2fs, %d falls)" % [label, game.elapsed, game.attempts])
	else:
		failures += 1
		var state: Dictionary = game.read_state()
		push_error("%s failed (%.2fs, %d falls), players=%s, flags=%s, objective=%s" %
			[label, game.elapsed, game.attempts, state.players, state.flags, game.objective()])
		print("Events: ", game.event_log)
	game.reset_level(false)
	var reset: Dictionary = game.read_state()
	if not reset.flags.is_empty() or reset.door != 0 or reset.cleared:
		push_error(label + " did not reset its progression")
		if valid:
			failures += 1
	game.queue_free()
	await process_frame

func _mechanism_visible(game) -> bool:
	match game.stage:
		12: return game.decks.carriage.x > 734.0
		13: return game.push[0] and game.decks.crate.x > 764.0
		14: return game.aboard(0, "pulse_west")
		15: return game.aboard(0, "hall") and game.players[0].position.x > 947.0 and game.players[0].position.x < 980.0
		16: return "launch" in game.flags and game.decks.ascender.y < 529.0
	return false

func _apply_keys(i: int, action: Dictionary) -> void:
	var desired := Vector2(action.axis, action.get("vertical", 0.0))
	var accumulated: Vector2 = remainder[i] + desired
	var digital := accumulated.round()
	if is_zero_approx(desired.x):
		digital.x = 0.0
		accumulated.x = 0.0
	if is_zero_approx(desired.y):
		digital.y = 0.0
		accumulated.y = 0.0
	remainder[i] = accumulated - digital
	var layout: Array = KEYS[i]
	_set_key(layout[0], digital.x < 0.0)
	_set_key(layout[1], digital.x > 0.0)
	_set_key(layout[2], action.jump or digital.y < 0.0, action.jump)
	_set_key(layout[3], action.use, action.use)
	_set_key(layout[4], action.form, action.form)
	_set_key(layout[5], digital.y > 0.0)

func _set_key(code: Key, pressed: bool, tap := false) -> void:
	if tap and pressed_keys.has(code):
		_set_key(code, false)
	if pressed == pressed_keys.has(code):
		return
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	if pressed:
		pressed_keys[code] = true
	else:
		pressed_keys.erase(code)
