extends SceneTree

const ROOM := preload("res://scenes/power_hall.tscn")
const RULES := preload("res://scripts/extra/extra.gd")
const ART := preload("res://scripts/extra/extra_art.gd")

var game
var errors := 0

func _initialize() -> void:
	_run.call_deferred()

func _spawn(stage: int) -> void:
	game = ROOM.instantiate()
	game.set_script(RULES)
	game.get_node("Machinery").set_script(ART)
	game.stage = stage
	root.add_child(game)
	game.mode = game.Mode.WATCH
	game.audio.set_muted(true)

func _until(condition: Callable, limit: int) -> bool:
	for _frame in limit:
		await physics_frame
		if condition.call():
			return true
	return false

func _check(value: bool, reason: String) -> void:
	if not value:
		errors += 1
		push_error(reason)
		print("State: ", game.read_state())

func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)

func _run() -> void:
	_spawn(12)
	_check(await _until(func(): return game.decks.carriage.x >= 740.0, 300), "EX 01 carriage should depart")
	game.mode = game.Mode.PAIR
	_key(KEY_D, true)
	_check(await _until(func(): return game.players[0].respawn > 0.0, 110), "EX 01 Luna should fall when walking off the moving carriage")
	_key(KEY_D, false)
	game.mode = game.Mode.WATCH
	_check(await _until(func(): return game.carriage_returning, 45), "EX 01 carriage should recover the stranded rider")
	_check(await _until(func(): return game.carriage_running and game.players[0].position.x >= 928.0, 500), "EX 01 Luna should reboard and approach the memory")
	game.mode = game.Mode.PAIR
	_key(KEY_D, true)
	_key(KEY_W, true)
	await physics_frame
	await physics_frame
	_key(KEY_W, false)
	_check(await _until(func(): return game.signal_found, 30), "EX 01 a forward jump on the carriage should collect the memory")
	await _until(func(): return game.aboard(0, "carriage"), 50)
	_key(KEY_D, false)
	game.mode = game.Mode.WATCH
	_check(await _until(func(): return game.cleared, 780), "EX 01 should clear after the return ride")
	_check(game.attempts == 1, "EX 01 recovery should require only one fall")
	print("EX 01 return ride (%.2fs, %d falls)" % [game.elapsed, game.attempts])
	game.queue_free()
	await process_frame

	_spawn(14)
	_check(await _until(func(): return game.aboard(0, "pulse_east"), 480), "EX 03 Luna should board the second timed panel")
	game.mode = game.Mode.PAIR
	_check(await _until(func(): return game.players[0].respawn > 0.0, 300), "EX 03 the east pulse should expire")
	_check(await _until(func(): return game.players[0].grounded, 65), "EX 03 Luna should respawn")
	_check(game.aboard(0, "island"), "EX 03 Luna should return to the middle island")
	game.mode = game.Mode.WATCH
	_check(await _until(func(): return game.cleared, 540), "EX 03 should clear after rearming the east pulse")
	print("EX 03 east pulse recovery (%.2fs, %d falls)" % [game.elapsed, game.attempts])
	game.queue_free()
	await process_frame

	_spawn(16)
	_check(await _until(func(): return "roof" in game.flags, 360), "EX 05 Athena should reach the rooftop terminal")
	game.mode = game.Mode.PAIR
	_check(await _until(func(): return not game.players[1].cast, 30), "EX 05 Athena should finish using the rooftop terminal")
	_key(KEY_RIGHT, true)
	_key(KEY_UP, true)
	await physics_frame
	await physics_frame
	_key(KEY_UP, false)
	_check(await _until(func(): return game.signal_found, 37), "EX 05 rooftop jump should collect the memory")
	_key(KEY_RIGHT, false)
	game.mode = game.Mode.WATCH
	_check(await _until(func(): return game.cleared, 480), "EX 05 should clear after the optional rooftop detour")
	print("EX 05 rooftop memory route (%.2fs, %d falls)" % [game.elapsed, game.attempts])
	print("EX recovery: %d failed" % errors)
	quit(int(errors > 0))
