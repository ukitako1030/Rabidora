extends "res://tests/extra_rooms.gd"

const Foundry := preload("res://scripts/foundry/foundry.gd")
const FoundryArt := preload("res://scripts/foundry/foundry_art.gd")
const Milestones := {
	23:["belt_power", "belt_lock", "unlock", "clear"],
	24:["transform", "intake", "press_raise", "press_raised", "press_lock", "unlock", "clear"],
	25:["transform", "bridge_lock", "coolant", "unlock", "clear"],
	26:["steam_warning", "steam_fire", "purge_warning", "pandora_link", "unlock", "clear"],
}

func _run() -> void:
	var stages := range(23, 27)
	var modes := range(MODES.size())
	var scenario := "--scenario" in OS.get_cmdline_user_args()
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
			if not Milestones.has(stage) or mode < 0:
				push_error("Use stage 23..26 and mode pair, luna, athena or watch.")
				quit(2)
				return
			await _play(stage, mode)
		if scenario:
			await _exercise(stage)
	print("Foundry rooms: %d passed, %d failed" % [runs - failures, failures])
	quit(int(failures > 0))

func _play(stage: int, mode: int) -> void:
	var game = ROOM.instantiate()
	game.set_script(Foundry)
	game.get_node("Machinery").set_script(FoundryArt)
	game.stage = stage
	game.signal_seed = 3571 * (stage + mode)
	root.add_child(game)
	game.mode = mode
	game.last_mode = mode
	game.audio.set_muted(true)
	remainder = [Vector2.ZERO, Vector2.ZERO]
	captured = false
	var captured_cooling := false
	var initial: Dictionary = game.read_state()
	var logs := []
	var event_cursor := 0
	for frame in 1560:
		await physics_frame
		await process_frame
		for item in game.event_log:
			if item.seq > event_cursor:
				logs.append(item.event)
				event_cursor = item.seq
		if game.cleared:
			break
		if trace and frame % 90 == 0:
			print(stage, " frame=", frame, " L=", game.players[0].position.round(), " A=", game.players[1].position.round(),
				" flags=", game.flags, " forms=", game.players.map(func(actor): return actor.form), " machine=", game.read_state().machinery)
		for i in 2:
			if not game.is_auto(i):
				_apply_keys(i, game._guide(i, {}))
		Input.flush_buffered_events()
		if capture and not captured and mode == 3 and _mechanism_visible(game):
			await _screenshot("rabidora-foundry-%02d.png" % stage)
			captured = true
		if capture and stage == 26 and mode == 3 and not captured_cooling and game.link_age > 1.25:
			await _screenshot("rabidora-foundry-cooled.png")
			captured_cooling = true
	for code in pressed_keys.keys():
		_set_key(code, false)
	Input.flush_buffered_events()
	var milestones: Array = Milestones[stage]
	var progress := 0
	for event in logs:
		if progress < milestones.size() and event == milestones[progress]:
			progress += 1
	var valid: bool = game.cleared and game.attempts == 0 and progress == milestones.size()
	var time: float = game.play_time
	if not valid:
		print("State ", game.read_state())
	var label := "動力炉 %02d / %s" % [stage - 22, MODES[mode]]
	game.reset_level(false)
	var reset: Dictionary = game.read_state()
	valid = valid and reset.flags.is_empty() and reset.door == 0 and not reset.cleared and not game.signal_found
	valid = valid and reset.platforms == initial.platforms and reset.machinery == initial.machinery
	runs += 1
	failures += int(not valid)
	print("PASS" if valid else "FAIL", " ", label, " ", "%.2fs" % time, " ", logs)
	game.queue_free()
	await process_frame

func _mechanism_visible(game) -> bool:
	match game.stage:
		23: return game.aboard(1, "belt") and game.players[1].position.x > 710.0
		24: return game.press_motion == "rising" and game.decks.press.y < 495.0
		25: return game.players[1].form and game.players[1].position.x > 734.0
		26: return not game.steam.is_empty() and game.steam[0].left < -0.18
	return false

func _screenshot(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var path := OS.get_environment("TEMP").path_join(filename)
	print("Capture ", path, " result=", root.get_texture().get_image().save_png(path))

func _exercise(stage: int) -> void:
	var game = ROOM.instantiate()
	game.set_script(Foundry)
	game.get_node("Machinery").set_script(FoundryArt)
	game.stage = stage
	game.signal_seed = 405
	root.add_child(game)
	game.audio.set_muted(true)
	remainder = [Vector2.ZERO, Vector2.ZERO]
	var fallen := false
	var recovered := false
	var restored := false
	var logs: Array[String] = []
	var cursor := 0
	for frame in 1800:
		await physics_frame
		await process_frame
		for event in game.event_log:
			if event.seq > cursor:
				logs.append(event.event)
				cursor = event.seq
		if game.cleared:
			break
		var luna = game.players[0]
		var athena = game.players[1]
		var left: Dictionary = game._guide(0, {})
		var right: Dictionary = game._guide(1, {})
		match stage:
			23:
				if "belt_power" in game.flags and not game.signal_found:
					right = Foundry.Guide.Walk._go(athena, 818.0, athena.position.x > 720.0)
			24:
				if "press_raised" in logs and not game.signal_found:
					right = Foundry.Guide.Walk._go(athena, 916.0, athena.position.x > 845.0)
			25:
				fallen = fallen or "fall" in logs
				recovered = recovered or (fallen and "respawn" in logs and luna.position.x < 150.0)
				restored = restored or (fallen and game.tiles.slag_0.phase == "solid")
				if not recovered or not restored:
					left = Foundry.Guide.Walk._go(luna, 542.0) if not fallen else Foundry.Guide.Walk.STILL
					right = Foundry.Guide.Walk.STILL
			26:
				fallen = fallen or "steam_hit" in logs
				recovered = recovered or (fallen and "respawn" in logs and athena.position.x < 980.0)
				if not game.signal_found:
					left = Foundry.Guide.Walk._go(luna, 836.0, luna.position.x > 756.0)
				elif not recovered:
					left = Foundry.Guide.Walk._go(luna, 836.0)
				if not fallen:
					right = Foundry.Guide.Walk._go(athena, game.jet_x(1, 1))
		_apply_keys(0, left)
		_apply_keys(1, right)
		Input.flush_buffered_events()
	for code in pressed_keys.keys():
		_set_key(code, false)
	Input.flush_buffered_events()
	var valid: bool = game.cleared and game.signal_found and "memory" in logs
	if stage in [25, 26]:
		valid = valid and recovered and game.attempts == 1
	if stage == 25:
		valid = valid and "break_slag_0" in logs and restored
	runs += 1
	failures += int(not valid)
	print("PASS" if valid else "FAIL", " ", stage, " memory and recovery scenario ", logs)
	if not valid:
		print(game.read_state())
	game.queue_free()
	await process_frame
