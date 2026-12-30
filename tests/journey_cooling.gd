extends "res://tests/extra_rooms.gd"

const Cooling := preload("res://scripts/journey/cooling.gd")
const CoolingArt := preload("res://scripts/journey/cooling_art.gd")
const Tasks := preload("res://scripts/link/tasks.gd")
const MILESTONES := {
	23:["belt_power", "belt_relay", "cylinder_arrived", "belt_lock", "clear"],
	24:["intake", "press_raise", "press_lock", "return_power", "return_aboard", "press_docked", "clear"],
	25:["crack_slag_0", "island_feed", "finish_anchor", "coolant", "echo_east", "echo_middle", "echo_west", "clear"],
	26:["steam_warning", "steam_fire", "purge_warning", "core_relay", "relay_hold", "relay_open", "relay_checkpoint",
		"relay_open", "relay_checkpoint", "relay_handoff", "relay_hold", "relay_open", "relay_checkpoint", "relay_open",
		"relay_checkpoint", "relay_complete", "pandora_link", "core_motif", "core_ride", "core_docked", "clear"],
}

var seed_value := 405

func _run() -> void:
	var stages := range(23, 27)
	var modes := range(MODES.size())
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage="):
			stages = [arg.trim_prefix("--stage=").to_int()]
		elif arg.begins_with("--mode="):
			modes = [MODES.find(arg.trim_prefix("--mode="))]
		elif arg.begins_with("--seed="):
			seed_value = arg.trim_prefix("--seed=").to_int()
		elif arg == "--trace":
			trace = true
		elif arg == "--capture":
			capture = DisplayServer.get_name() != "headless"
	for stage in stages:
		for mode in modes:
			if not MILESTONES.has(stage) or mode < 0:
				push_error("Use stage 23..26 and mode pair, luna, athena or watch.")
				quit(2)
				return
			await _play(stage, mode)
	if 24 in stages:
		await _return_recovery()
	if 25 in stages:
		await _crossing_recovery()
	if 26 in stages:
		await _reactor_recovery()
		await _relay_recovery()
		await _previous_reactor()
	print("Journey cooling (seed %d): %d passed, %d failed" % [seed_value, runs - failures, failures])
	if capture:
		# The audio mixer follows wall time even during fixed-rate captures.
		var drained_at := Time.get_ticks_msec() + 180
		while Time.get_ticks_msec() < drained_at:
			await process_frame
	quit(int(failures > 0))

func _room(stage: int, mode: int, previous := false):
	var game = ROOM.instantiate()
	game.set_script(Cooling)
	game.get_node("Machinery").set_script(CoolingArt)
	game.stage = stage
	game.signal_seed = seed_value
	game.previous_journey = previous
	root.add_child(game)
	game.mode = mode
	game.last_mode = mode
	game.audio.set_muted(true)
	remainder = [Vector2.ZERO, Vector2.ZERO]
	captured = false
	return game

func _play(stage: int, mode: int) -> void:
	var game = _room(stage, mode)
	var initial: Dictionary = game.read_state()
	var seen: Array[String] = []
	var cursor := 0
	var jobs := [{}, {}]
	var relay_captures := []
	for frame in 2700:
		await physics_frame
		await process_frame
		cursor = _events(game, seen, cursor)
		if game.cleared:
			break
		if trace and frame % 90 == 0:
			print(stage, " ", MODES[mode], " ", frame, " ", game.flags, " ", game.read_state().players)
		for i in 2:
			if game.is_auto(i):
				continue
			var action: Dictionary
			if mode == 0:
				action = _intent(game, i, jobs)
			else:
				action = game._guide(i, {})
			_apply_keys(i, action)
		Input.flush_buffered_events()
		if capture and mode == 3 and game.phase == "relay" and game.relay_pass == 2:
			var state := "cross" if game.steam.is_empty() else "fire" if game.steam[0].left <= 0.0 else "warning"
			if state not in relay_captures:
				relay_captures.append(state)
				await RenderingServer.frame_post_draw
				var relay_path := OS.get_environment("TEMP").path_join("rabidora-journey-cooling-26-relay-%s.png" % state)
				print("Capture ", relay_path, " result=", root.get_texture().get_image().save_png(relay_path))
		if capture and not captured and mode == 3 and _mechanism_visible(game):
			await RenderingServer.frame_post_draw
			var path := OS.get_environment("TEMP").path_join("rabidora-journey-cooling-%02d.png" % stage)
			print("Capture ", path, " result=", root.get_texture().get_image().save_png(path))
			captured = true
	_release_keys()
	var valid: bool = game.cleared and _ordered(seen, MILESTONES[stage])
	match stage:
		25:
			valid = valid and _ordered(seen, ["tile_anchor", "island_feed", "finish_anchor", "coolant"])
			valid = valid and "echo_bell" in game.flags and game.attempts==0 and not game.signal_found
		26:
			valid = valid and game.steam.is_empty() and game.core_pulses == 3
			valid = valid and game.decks[game.STEADY_LIFT].y == game.exit.y
			valid = valid and seen.count("relay_checkpoint") == 4 and game.attempts == 0
	var label := "%d / %s / %.2fs / %d falls" % [stage, MODES[mode], game.play_time, game.attempts]
	game.reset_level(false)
	var reset: Dictionary = game.read_state()
	valid = valid and reset.flags.is_empty() and reset.door == 0 and reset.platforms == initial.platforms
	valid = valid and reset.machinery == initial.machinery and not reset.cleared and not game.signal_found
	_report(valid, label, seen)
	game.queue_free()
	await process_frame

func _intent(game, i: int, jobs: Array) -> Dictionary:
	var job: Dictionary = jobs[i]
	if not job.is_empty():
		var action: Dictionary = Tasks.step(game, i, job)
		if not action.has("error") and not action.get("finished", false):
			return action
		jobs[i] = {}
	for option in Tasks.options(game, i):
		if option.target == "memory_roof":
			continue
		if Tasks.accepts(game, i, option.target):
			jobs[i] = {"target":option.target}
			return Tasks.step(game, i, jobs[i])
	return Cooling.Walk.STILL

func _return_recovery() -> void:
	var game = _room(24, 2)
	var missed := false
	var seen: Array[String] = []
	var cursor := 0
	for frame in 2700:
		await physics_frame
		await process_frame
		cursor = _events(game, seen, cursor)
		if game.cleared:
			break
		var action: Dictionary = game._guide(1, {})
		if "press_lock" in game.flags and "press_docked" not in game.flags:
			var athena = game.players[1]
			# Walk off the upper landing and miss the return lift.
			if not missed:
				action = Cooling.Walk._go(athena, 1540.0)
				missed = athena.grounded and athena.position.y > game.RETURN_TOP + 92.0
		_apply_keys(1, action)
		Input.flush_buffered_events()
	_release_keys()
	var valid: bool = missed and game.cleared and game.return_y == game.RETURN_BOTTOM
	valid = valid and _ordered(seen, ["press_lock", "return_power", "return_aboard", "press_docked", "clear"])
	_report(valid, "24 / return lift comes down for missed boarding", seen)
	game.queue_free()
	await process_frame

func _crossing_recovery() -> void:
	var game = _room(25, 3)
	var valid := Tasks.options(game, 0).is_empty()
	valid = valid and not game.decks.slag_1.enabled and not game.decks.far_perch.enabled
	# Reaching the coolant before the reciprocal repair cannot finish the room.
	game.players[0].spawn(Vector2(game.devices.coolant.x, 647.0))
	for tick in 12:
		await physics_frame
	game._use(0)
	valid = valid and not ("coolant" in game.flags)
	for frame in 540:
		await physics_frame
		await process_frame
		if "tile_anchor" in game.flags:
			break
	valid = valid and "tile_anchor" in game.flags and game.decks.slag_1.enabled
	valid = valid and not game.decks.slag_2.enabled and not game.decks.far_perch.enabled
	for failure in 2:
		game.players[0].position.y = 1010.0
		for tick in 42:
			await physics_frame
		valid = valid and game.players[0].position.x < 625.0 and "tile_anchor" in game.flags
	for frame in 540:
		await physics_frame
		await process_frame
		if "island_feed" in game.flags:
			break
	valid = valid and "safety_west" in game.flags and "island_feed" in game.flags
	valid = valid and game.decks.rescue_left.enabled and game.checkpoints[0].x > 625.0
	game.players[0].position.y = 1010.0
	for tick in 42:
		await physics_frame
	valid = valid and game.players[0].position.x > 625.0 and game.decks.far_perch.enabled
	var seen: Array[String] = []
	var cursor := _events(game, seen, 0)
	valid = valid and _ordered(seen, ["tile_anchor", "fall", "respawn", "safety_west", "island_feed", "fall", "respawn"])
	_report(valid, "25 / blocked shortcut, west rescue floor and island checkpoint", seen)

	game.mode = 1
	for frame in 540:
		await physics_frame
		await process_frame
		cursor = _events(game, seen, cursor)
		if "finish_anchor" in game.flags:
			break
	valid = "finish_anchor" in game.flags and not game.devices.safety_east.enabled
	game.players[0].position.y = 1010.0
	for frame in 42:
		await physics_frame
	valid = valid and game.checkpoints[0].x == 750.0 and game.devices.safety_east.enabled
	var choices := Tasks.options(game, 0)
	valid = valid and not choices.is_empty() and choices[0].target == "safety_east"
	var crossed_on_safety := false
	var dropped := false
	var resumed := false
	for frame in 1400:
		await physics_frame
		await process_frame
		cursor = _events(game, seen, cursor)
		if game.cleared:
			break
		if "coolant" in game.flags:
			if not dropped and "echo_middle" in game.flags:
				dropped = true
				game.players[0].position.y = 1010.0
			if dropped and game.aboard(0,game.TILES[1]) and game.players[0].respawn<=0:
				resumed = game.checkpoints[0].y == game.Echo.HEIGHTS[1]-3 and "echo_bell" in game.flags
			_apply_keys(0,game._guide(0,{}))
			Input.flush_buffered_events()
			continue
		if game.decks.rescue_right.enabled and game.checkpoints[0].x >= 1138.0: crossed_on_safety = true
		var target := 813.0 if not game.decks.rescue_right.enabled else 1530.0
		var action := Cooling.Walk._go(game.players[0], target)
		var device := "coolant" if game.decks.rescue_right.enabled else "safety_east"
		action.use = not game.devices[device].on and game.near_device(0, device)
		_apply_keys(0, action)
		Input.flush_buffered_events()
	_release_keys()
	valid = valid and game.cleared and crossed_on_safety and resumed
	valid = valid and _ordered(seen, ["finish_anchor", "fall", "respawn", "safety_east", "coolant", "echo_middle", "fall", "respawn", "echo_west", "clear"])
	_report(valid, "25 / east rescue, rebuild the crossing and recover on the second stair", seen)
	game.queue_free()
	await process_frame

func _reactor_recovery() -> void:
	var game = _room(26, 2)
	var forced := false
	var first_jet := -1.0
	var leaving := false
	var left_lift := false
	var lift_lowered := false
	var lift_before := 0.0
	var seen: Array[String] = []
	var cursor := 0
	for frame in 2700:
		await physics_frame
		await process_frame
		cursor = _events(game, seen, cursor)
		if game.cleared:
			break
		if first_jet < 0.0 and not game.steam.is_empty():
			first_jet = game.steam[0].x
		if not forced and "vent_west" in game.flags:
			for hazard in game.steam:
				if hazard.side == 1 and hazard.left <= 0.0:
					game.players[1].spawn(Vector2(hazard.x, 678.0))
					forced = true
					break
		var action: Dictionary = game._guide(1, {}) if forced else Cooling.Walk.STILL
		if not leaving and game.phase == "lifting" and game.decks[game.STEADY_LIFT].y < 585.0:
			leaving = true
			lift_before = game.decks[game.STEADY_LIFT].y
		if leaving and not left_lift:
			action = Cooling.Walk._go(game.players[1], 1060.0)
			left_lift = game.players[1].position.x > 1028.0
		if left_lift and game.decks[game.STEADY_LIFT].y > lift_before + 30.0:
			lift_lowered = true
		_apply_keys(1, action)
		Input.flush_buffered_events()
	_release_keys()
	var valid: bool = first_jet == game.jet_x(0, posmod(game.signal_seed, 2))
	valid = valid and forced and left_lift and lift_lowered and game.cleared
	valid = valid and game.attempts == 1 and "vent_west" in game.flags and seen.count("core_ride") == 1
	valid = valid and _ordered(seen, ["vent_west", "steam_hit", "respawn", "vent_east", "core_docked", "clear"])
	_report(valid, "26 / steam hit preserves vent and lift returns for partner", seen)
	game.queue_free()
	await process_frame

func _relay_recovery() -> void:
	var game = _room(26, 1)
	var valid := not Tasks.accepts(game, 0, "relay_cross")
	for frame in 1200:
		await physics_frame
		await process_frame
		if game.phase == "relay" and game.relay_pass == 1:
			break
		_apply_keys(0, game._guide(0, {}))
		Input.flush_buffered_events()
	_release_keys()
	valid = valid and game.phase == "relay" and game.relay_pass == 1
	valid = valid and Tasks.accepts(game, 0, "relay_cross") and Tasks.accepts(game, 1, "relay_hold")
	valid = valid and not Tasks.accepts(game, 1, "relay_cross") and not Tasks.accepts(game, 0, "relay_hold")
	if not valid:
		_report(false, "26 / steam relay requires both assigned roles", [])
		game.queue_free()
		await process_frame
		return
	# Leave the pad. The blocked lane keeps venting until the holder returns.
	game.mode = 0
	game.players[1].spawn(Vector2(1550, 678))
	var x: float = game.steam[0].x
	var checkpoint: Vector2 = game.checkpoints[0]
	for frame in 240:
		await physics_frame
	valid = valid and not game.devices.relay_athena_pad.on and not game.steam.is_empty()
	for hit in 2:
		game.players[0].spawn(Vector2(x, 678))
		for frame in 40:
			await physics_frame
		valid = valid and absf(game.players[0].position.x - checkpoint.x) < 1.0 and game.relay_pass == 1
	valid = valid and game.relay_hits == [2, 0] and "vent_west" in game.flags and "vent_east" in game.flags
	# Waiting past the jet while it opens does not count as crossing the lane.
	game.players[0].spawn(Vector2(753, 678))
	for frame in 12:
		await physics_frame
	game.players[1].spawn(Vector2(game.devices.relay_athena_pad.x, 678))
	for frame in 310:
		await physics_frame
	valid = valid and game.steam.is_empty() and game.relay_open_left == game.RELAY_CROSS_TIME
	valid = valid and not game.relay_ready and game.relay_pass == 1 and game.link_age < 0.0
	for frame in 1400:
		await physics_frame
		await process_frame
		if game.cleared:
			break
		for i in 2:
			_apply_keys(i, game._guide(i, {}))
		Input.flush_buffered_events()
	_release_keys()
	var seen: Array[String] = []
	_events(game, seen, 0)
	valid = valid and game.cleared and game.attempts == 2
	valid = valid and _ordered(seen, ["relay_checkpoint", "steam_hit", "respawn", "steam_hit", "relay_assist",
		"respawn", "relay_open", "relay_checkpoint", "relay_handoff", "relay_complete", "clear"])
	_report(valid, "26 / pad required, two hits preserve mid-lane checkpoint, sustained assist still requires crossing", seen)
	game.queue_free()
	await process_frame

func _previous_reactor() -> void:
	var game = _room(26, 3, true)
	var seen: Array[String] = []
	var cursor := 0
	for frame in 1600:
		await physics_frame
		cursor = _events(game, seen, cursor)
		if game.cleared:
			break
	var valid: bool = game.cleared and not game.devices.has("relay_athena_pad") and "core_relay" not in seen
	valid = valid and _ordered(seen, ["purge_warning", "pandora_link", "core_motif", "core_ride", "core_docked", "clear"])
	_report(valid, "26 / prior journey replay keeps original cooling route", seen)
	game.queue_free()
	await process_frame

func _events(game, seen: Array[String], cursor: int) -> int:
	for item in game.event_log:
		if item.seq > cursor:
			seen.append(item.event)
			cursor = item.seq
	return cursor

func _ordered(seen: Array[String], wanted: Array) -> bool:
	var progress := 0
	for event in seen:
		if progress < wanted.size() and event == wanted[progress]:
			progress += 1
	return progress == wanted.size()

func _report(valid: bool, label: String, detail: Array) -> void:
	runs += 1
	failures += int(not valid)
	print("PASS" if valid else "FAIL", " ", label, " ", detail)

func _release_keys() -> void:
	for code in pressed_keys.keys():
		_set_key(code, false)
	Input.flush_buffered_events()

func _mechanism_visible(game) -> bool:
	match game.stage:
		23: return game.cylinder_x > 770.0
		24: return "return_aboard" in game.flags and game.return_y > 505.0
		25: return "island_feed" in game.flags and game.players[1].form
		26: return game.phase == "lifting" and game.core_pulses >= 2
	return false
