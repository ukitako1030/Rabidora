extends SceneTree

const Packed := preload("res://scenes/power_hall.tscn")
const WindArt := preload("res://scripts/journey/wind_art.gd")

class InputHarness extends "res://scripts/journey/wind.gd":
	var scripted := [false, false]
	var controls := [Controls.NOTHING, Controls.NOTHING]
	var select_far := false
	var pilot_targets := ["", ""]

	func _player_input(i: int, snapshot: Dictionary, dt: float) -> Dictionary:
		if not scripted[i]:
			return super._player_input(i, snapshot, dt)
		if not controls[i].is_empty():
			return controls[i]
		if players[i].respawn > 0:
			return Controls.NOTHING
		if not pilot_targets[i].is_empty():
			var active := journey_step(i, {"target":pilot_targets[i]})
			if not (active.has("error") or active.has("finished")):
				return active
			pilot_targets[i] = ""
		var choices := journey_options(i)
		if choices.is_empty():
			return _guide(i, snapshot) if stage == 5 else Controls.NOTHING
		pilot_targets[i] = choices[-1 if select_far else 0].target
		return journey_step(i, {"target":pilot_targets[i]})

var room
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func _load_room(stage: int, mode: int, use_tasks: Array, far := false) -> void:
	if is_instance_valid(room):
		room.audio.shutdown()
		room.queue_free()
		await process_frame
	room = Packed.instantiate()
	room.set_script(InputHarness)
	room.get_node("Machinery").set_script(WindArt)
	room.stage = stage
	room.mode = mode
	room.scripted = use_tasks
	room.controls = [{}, {}]
	room.select_far = far
	root.add_child(room)
	room.audio.set_muted(true)
	await physics_frame

func _until(predicate: Callable, limit: int) -> bool:
	for tick in limit:
		if predicate.call():
			return true
		await physics_frame
	return predicate.call()

func _check(condition: bool, name: String) -> void:
	if condition:
		print("ok ", name)
	else:
		failures += 1
		push_error(name + " | " + JSON.stringify(room.read_state()))

func _ordered_flags() -> bool:
	var sequence := ["trim_low", "trim_high", "relay_power", "brake", "ascend", "unlock"]
	var previous := -1
	for item in room.event_log:
		var n := sequence.find(item.event)
		if n >= 0:
			if n != previous + 1:
				return false
			previous = n
	return previous == sequence.size() - 1

func run() -> void:
	if "--verify" not in OS.get_cmdline_user_args():
		quit(1)
		return
	await _load_room(5, 3, [false, false])
	var initial_left: float = room.decks.crate.x
	_check(await _until(func(): return "valve" in room.flags and "release" in room.flags, 620),
		"both local partners prepare the same crate in parallel")
	room.scripted[1] = true
	room.controls[1] = room.Controls.NOTHING
	for n in 150:
		await physics_frame
	_check(room.decks.crate.x == initial_left, "one partner cannot push the crate alone")
	room.controls[1] = {}
	_check(await _until(func(): return room.cleared, 1050), "joint push opens the intake and both reach the exit")
	_check(room.decks.crate.x == room.WELL and is_equal_approx(room.decks.crate.y + room.decks.crate.h, 754.0),
		"the crate drops into the intake and remains seated")

	await _load_room(6, 3, [false, false])
	_check(not room.decks.lift_approach.enabled, "the lift approach stays closed before the intake is fixed")
	_check(await _until(func(): return "intake_fixed" in room.flags, 900), "Athena can reach and fix the nearer intake")
	room.scripted[0] = true
	room.controls[0] = {"axis":1.0, "jump":false, "use":false, "form":false, "vertical":0.0}
	_check(await _until(func(): return room.players[0].position.x >= 1230.0, 100),
		"Luna can step off the relay walk toward the lift approach")
	room.controls[0] = room.Controls.NOTHING
	_check(await _until(func(): return room.aboard(0, "lift_approach"), 60)
		and is_equal_approx(room.checkpoints[0].y, room.APPROACH - 4.0), "landing on the approach updates Luna's checkpoint")
	room.scripted[0] = false
	_check(await _until(func(): return room.cleared, 1800), "two local partners take the near perch and reach the summit")
	_check(room.route == "near" and not room.signal_found and _ordered_flags(), "near route keeps the shard optional and uses both roles")
	_check(room.decks.lift_approach.enabled, "fixing the intake opens the intermediate landing on the way to the lift")

	await _load_room(6, 3, [true, true], true)
	_check(await _until(func(): return room.cleared, 1800), "two target-driven pilots complete the far route")
	_check(room.route == "far" and "far_landing" in room.flags and room.signal_found, "far route uses its extra landing and recovers the shard")

	await _load_room(6, 1, [true, false], true)
	_check(await _until(func(): return room.cleared, 1800), "manual Luna's far control wins over the partner's near suggestion")
	_check(room.route == "far", "Athena's suggestion does not override Luna's switch")

	await _load_room(6, 2, [false, true], true)
	_check(await _until(func(): return "relay_power" in room.flags, 1050), "Luna follows the open blades before the player chooses a route")
	room.controls[1] = room.Controls.NOTHING
	for n in 190:
		await physics_frame
	_check(room.route.is_empty(), "local Luna waits for the player instead of committing a route")
	room.controls[1] = {"axis":0.0, "jump":false, "use":false, "form":true, "vertical":0.0}
	await physics_frame
	room.controls[1] = room.Controls.NOTHING
	_check(room.players[1].form and room.route_request.is_empty() and room.route.is_empty(),
		"turning into an owl to inspect the routes does not suggest or send power")
	room.controls[1] = {}
	_check(await _until(func(): return room.carriage == "rising" and room.decks.carriage.y < 670, 1050),
		"manual Athena names the far perch and the local partner powers it")
	var held_position: Vector2 = room.players[1].position
	var return_point: Vector2 = room.checkpoints[0]
	room.players[0].position = Vector2(1250, 871)
	room.players[0].grounded = false
	_check(await _until(func(): return room.players[0].respawn > 0, 8), "a fall enters individual recovery")
	_check(room.players[1].visible and absf(room.players[1].position.x - held_position.x) < 3.0, "recovery keeps the partner on the lift")
	_check(await _until(func(): return room.carriage == "returning", 40), "a missing passenger brings the lift back")
	_check(await _until(func(): return room.players[0].respawn <= 0, 40), "the fallen player returns")
	_check(room.players[0].position.distance_to(return_point) < 18.0, "recovery uses the last safe checkpoint")
	_check("intake_fixed" in room.flags and "brake" in room.flags and room.route == "far", "the wind route and brake survive the lift reset")
	_check(await _until(func(): return room.cleared, 1100), "both riders can reboard and finish after a fall")

	room.reset_level(false)
	_check(room.route.is_empty() and room.route_request.is_empty() and room.carriage == "docked"
		and not room.decks.blade_low.enabled and not room.decks.far_perch.enabled and not room.decks.lift_approach.enabled,
		"full restart resets routes, blades, lift and its approach")
	room.audio.shutdown()
	room.queue_free()
	await process_frame
	print("Wind journey verification failures: ", failures)
	quit(int(failures > 0))
