extends "res://tests/extra_rooms.gd"

const Radio := preload("res://scripts/journey/radio.gd")
const RadioArt := preload("res://scripts/journey/radio_art.gd")
const MEMORY_CAPTURES := "res://build/qa-echo18"
const EVENTS := {
	17: ["relay_path_1", "relay_path_2", "relay_path_3", "signal_locked", "clear"],
	18: ["relay_path_3", "runway_west", "runway_middle", "runway_east", "clear"],
	19: ["relay_path_4", "mast", "roof_catch", "clear"],
	20: ["relay_half_live", "scan", "signal_locked", "memory_start", "memory_athena", "memory_luna", "memory_open", "landing_mark", "relay_met", "clear"],
	21: ["signal_locked", "pandora_link", "clear"],
	22: ["fire_laser", "fire_pulse", "repaired", "pandora_link", "eye_answer", "clear"],
}

func _run() -> void:
	var stages := range(17, 23)
	var modes := [1, 2, 3]
	var seeds := [0, 127, 913]
	var explicit_mode := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage="):
			stages = [arg.trim_prefix("--stage=").to_int()]
		elif arg.begins_with("--mode="):
			modes = [MODES.find(arg.trim_prefix("--mode="))]
			explicit_mode = true
		elif arg.begins_with("--seed-offset="):
			seeds = [arg.trim_prefix("--seed-offset=").to_int()]
		elif arg == "--trace":
			trace = true
		elif arg == "--capture":
			capture = DisplayServer.get_name() != "headless"
	if capture:
		_check(DirAccess.make_dir_recursive_absolute(MEMORY_CAPTURES) == OK, "create capture directory")
		root.focus_exited.connect(_release_radio_keys)
	await _message_scope()
	if 20 in stages:
		await _memory_scope()
		if not explicit_mode:
			await _play_radio(20, 0, seeds[0])
	if 18 in stages:
		await _runway_pairing()
		await _previous_runway()
	for stage in stages:
		for mode in modes:
			if stage not in EVENTS or mode < 0:
				quit(2)
				return
			for offset in seeds:
				await _play_radio(stage, mode, offset)
	if 18 in stages and 2 in modes:
		await _play_radio(18, 2, 0, "runway_fall")
	if 22 in stages:
		if 1 in modes:
			await _play_radio(22, 1, 0, "laser_hit")
		if 2 in modes:
			await _play_radio(22, 2, 0, "pulse_hit")
	print("Story relay checks: %d rooms, %d failures" % [runs, failures])
	quit(int(failures > 0))

func _spawn_radio(stage: int, mode: int, seed_offset := 0, previous_journey := false, before_puzzles := false):
	var g = ROOM.instantiate()
	g.set_script(Radio)
	g.get_node("Machinery").set_script(RadioArt)
	g.stage = stage
	g.previous_journey = previous_journey
	g.before_puzzles = before_puzzles
	g.signal_seed = 7187 * (mode + 1) + stage + seed_offset
	root.add_child(g)
	g.mode = mode
	g.last_mode = mode
	g.audio.set_muted(true)
	return g

func _message_scope() -> void:
	var g = _spawn_radio(20, 0)
	g.set_physics_process(false)
	_check(g.private_signal(0).is_empty(), "scan has no private code")
	g._finish_packet(1)
	g._machine_step(0.65)
	_check(g.cycle == 2 and g.reader == 1 and g.decks.east_half.enabled, "first round activates the east bridge")
	g.phase = "input"
	g.packet.assign(["square", "triangle", "circle"])
	var shared: Dictionary = g.read_state().relay
	var choices: Array = g.journey_options(0)
	_check(not shared.has("code") and not shared.has("heard"), "public state has no unread code")
	_check(g.private_signal(0).is_empty() and g.private_signal(1) == g.packet, "private code follows the new reader")
	_check(g.onscreen_signal() == g.packet, "a local reader can see the unsent code")
	g.mode = g.Mode.AS_LUNA
	_check(g.onscreen_signal().is_empty(), "the local receiver cannot see the unsent code")
	g.mode = g.Mode.WATCH
	_check(g.onscreen_signal().is_empty(), "the public watch view cannot see the unsent code")
	g.mode = g.Mode.PAIR
	_check(choices.size() == 3, "all plates remain available")
	_check(g.devices.square.y > g.devices.triangle.y and g.devices.triangle.y > g.devices.circle.y,
		"the opposite bank has three playable heights")
	g._say(0, "丸、三角、四角 の順だよ！", 1.0, true)
	g._say(1, "丸と三角と四角の形がとてもきれいだね", 1.0, true)
	_check(g.received.is_empty(), "old reader and casual shape names do not set the message")
	g._transmit(1)
	_check(g.received == g.packet, "the transmission control sends every symbol in order")
	_check(g.onscreen_signal().is_empty() and g.read_state().relay.heard == g.packet,
		"the public transcript appears after transmission")
	g._press(0, g.devices.circle)
	_check(g.presses.is_empty() and g.mistakes == 1 and g.decks.east_half.enabled and g.received == g.packet,
		"a wrong sequence leaves the first round and received message intact")
	g._say(1, "丸から三角、四角の順だよ！", 1.0, true)
	_check(g.received == ["circle", "triangle", "square"], "a deliberate spoken sequence may contain a mistake")
	g._press(0, g.devices.circle)
	_check(g.received.is_empty() and g.private_signal(1) == g.packet and g.flags.has("signal_1"),
		"a mistaken transmission calls for a resend without resetting either role or the first round")
	g._say(1, "■ → △ → ○", 1.0, true)
	_check(g.received == g.packet, "the new reader can send corrected symbols")
	g.queue_free()
	await process_frame

func _memory_scope() -> void:
	var g = _spawn_radio(20, 0)
	g.set_physics_process(false)
	g.phase = "input"
	g.packet.assign(["square", "circle", "triangle"])
	g._press(1, g.devices.square)
	g._press(1, g.devices.triangle)
	_check(g.input_history.is_empty() and g.presses.is_empty(), "failed first attempt never enters the record")
	for id in g.packet.duplicate():
		g._press(1, g.devices[id])
	_check(g.input_history == ["square", "circle", "triangle"] and g.presses.is_empty(),
		"the first round survives the radio roles switching")
	g.phase = "input"
	g.packet.assign(["circle", "square", "triangle"])
	g._say(1, "三角、四角、丸 の順だよ！", 1.0, true)
	g._press(0, g.devices.triangle)
	_check(g.input_history.size() == 3 and g.received.is_empty(), "mistaken dialogue and rejected inputs keep the first round intact")
	g._say(1, "丸、四角、三角 の順だよ！", 1.0, true)
	for id in g.packet.duplicate():
		g._press(0, g.devices[id])
	var view: Dictionary = g.read_state().relay.memory
	_check(view.history == ["square", "circle", "triangle", "circle", "square", "triangle"] and view.actor == 1 and view.back == 4,
		"the chronology contains exactly the two successful rounds and requests Athena's answer first")
	_check(not g.devices.landing_mark.enabled and g.journey_options(0).is_empty() and g.journey_options(1).size() == 3,
		"all three answers are offered only to the current role, with the bridge locked")
	g._machine_step(60.0)
	_check(g.memory_actor() == 1 and g.journey_hint().contains("左へ4マス"), "the first prompt has no time limit")
	var pilot = preload("res://scripts/pilot.gd").new()
	_check(pilot.local_chat(g, 0, "4つ前の入力って何？").contains("丸") and
		pilot.local_chat(g, 0, "記録のヒント").contains("左へ4マス"), "explicit readout and gentle hint are distinct")
	_memory_press(g, 0, "square")
	_check(g.memory_answers.is_empty(), "the downstream role cannot answer early")
	var attempt := {"target":"memory_athena_triangle"}
	g.journey_step(1, attempt)
	_memory_press(g, 1, "triangle")
	_check(g.memory_answers.is_empty() and g.journey_step(1, attempt).get("error") == "memory_rejected",
		"a wrong choice from the latest record position is rejected and the task reports it")
	_memory_press(g, 1, "circle")
	view = g.read_state().relay.memory
	_check(view.actor == 0 and view.back == 2 and view.answers == ["circle"] and g.journey_hint().contains("右へ2マス"),
		"Athena pins her reference and the other role sees a different question")
	_check(pilot.local_chat(g, 1, "記録を読んで").contains("右へ2つ。丸") and g.memory_answers.size()==1,
		"the partner counts from the mark and leaves the player's controls untouched")
	_check(g.journey_step(1, {"target":"memory_athena_circle"}).get("finished"), "an accepted choice completes the task")
	_memory_press(g, 0, "triangle")
	_check(g.memory_answers == ["circle"] and not g.devices.landing_mark.enabled,
		"a wrong second answer leaves the first confirmed and the bridge locked")
	_memory_press(g, 0, "circle")
	_check(g.phase == "meet" and g.devices.landing_mark.enabled and g.memory_answers == ["circle", "circle"],
		"the two answers unlock the meeting point")
	for symbol in ["triangle","square"]:
		g.memory_answers.assign([symbol])
		_check(g.memory_back() == (1 if symbol=="triangle" else 0), "shape-dependent second offset: "+symbol)
	g.reset_level(false)
	_check(g.input_history.is_empty() and g.memory_answers.is_empty() and g.phase == "scan", "retry clears both rounds and the lock")
	g.queue_free()
	await process_frame
	for legacy in [true, false]:
		g = _spawn_radio(20, 0, 0, legacy, not legacy)
		g.set_physics_process(false)
		g._finish_packet(1)
		g._finish_packet(0)
		_check(g.phase == "meet" and not g.devices.has("memory_luna_circle"), "older tape layouts retain their direct meeting step")
		g.queue_free()
		await process_frame

func _memory_press(g, i: int, symbol: String) -> void:
	var d: Dictionary = g.devices[g.MEMORY_BANKS[i] + symbol]
	g.players[i].grounded = true
	g.players[i].position = Vector2(d.x, d.y)
	g.cooldown[i] = 0.0
	g._use(i)

func _runway_pairing() -> void:
	var g = _spawn_radio(18, 0)
	g.set_physics_process(false)
	for id in g.RUNWAY:
		g._enable(id, true)
	g._finish_packet(0)
	var deck: Dictionary = g.decks.runway_west
	var wrong: Dictionary = g.devices.runway_power_middle
	var right: Dictionary = g.devices.runway_power_west
	g.players[0].grounded = true
	g.players[1].grounded = true
	g.players[1].position = Vector2(deck.x + deck.w * 0.5, deck.y)
	g.players[0].position = Vector2(wrong.x, wrong.y)
	g._machine_step(0.65)
	_check(g.runway_index == 0, "landing alone and standing on the wrong plate do not link the runway")
	_check(g.journey_options(0)[0].target == right.id and g.journey_options(1)[0].target == deck.id,
		"each role receives its corresponding runway task")
	_check(g.journey_step(0, {"target":wrong.id}).get("error") == "target_unavailable",
		"an external task cannot skip a runway pair")
	g.players[0].position = Vector2(right.x, right.y)
	g._machine_step(0.15)
	_check(g.runway_index == 0 and g.runway_alignment > 0.0, "pairing needs a brief overlap")
	g.players[0].position = Vector2(wrong.x, wrong.y)
	g._machine_step(0.35)
	_check(is_zero_approx(g.runway_alignment), "partial overlap can be retried without consuming a landing")
	g.players[0].position = Vector2(right.x, right.y)
	g._machine_step(0.55)
	_check(g.runway_index == 1 and g.devices[right.id].on and not g.flags.has("lift_released"),
		"the first pair latches and advances to the next runway without calling the lift")
	_check(g.journey_step(0, {"target":right.id}).get("finished") and g.journey_options(0)[0].target == wrong.id,
		"the paired plate task completes and the next one becomes available")
	g.queue_free()
	await process_frame

func _previous_runway() -> void:
	var g = _spawn_radio(18, 0, 0, true)
	g.set_physics_process(false)
	g._enable("runway_west", true)
	g._finish_packet(0)
	var deck: Dictionary = g.decks.runway_west
	g.players[1].grounded = true
	g.players[1].position = Vector2(deck.x + deck.w * 0.5, deck.y)
	g._machine_step(0.02)
	_check(g.runway_index == 1 and not g.devices.has("runway_power_west"),
		"a previous replay still advances from Athena's landing alone")
	g.queue_free()
	await process_frame

func _play_radio(stage: int, mode: int, seed_offset: int, incident := "") -> void:
	var g = _spawn_radio(stage, mode, seed_offset)
	remainder = [Vector2.ZERO, Vector2.ZERO]
	var log: Array[String] = []
	var last_serial := 0
	var incident_started := false
	var connected_before_hit := false
	var restored := false
	var memory_images := []
	var memory_started := -1.0
	var memory_duration := 0.0
	for frame in 3600:
		await physics_frame
		await process_frame
		for item in g.event_log:
			if item.seq > last_serial:
				log.append(item.event)
				last_serial = item.seq
				if item.event == "memory_start":
					memory_started = item.time
				elif item.event == "memory_open":
					memory_duration = item.time - memory_started
		if g.cleared:
			break
		if capture and g.phase == "memory" and g.memory_actor() not in memory_images and g.memory_age > 1.3:
			await RenderingServer.frame_post_draw
			var path := MEMORY_CAPTURES.path_join("memory-%s-%s.png" % [MODES[mode], g.memory_actor()])
			_check(root.get_texture().get_image().save_png(path) == OK, "native memory screenshot")
			memory_images.append(g.memory_actor())
		if trace and frame % 120 == 0:
			print(stage, " ", MODES[mode], " ", frame, " ", g.phase, " ", g.players[0].position.round(),
				" ", g.players[1].position.round(), " ", g.flags)
		for i in 2:
			if g.is_auto(i):
				continue
			if incident == "runway_fall" and i == 1:
				if not incident_started and g.runway_index == 1:
					incident_started = true
					g.players[i].position.y = 1004.0
				if "respawn" in log and not restored:
					restored = g.players[i].position.distance_to(g.starts[i]) < 25.0
			elif incident in ["laser_hit", "pulse_hit"]:
				var expected_attack := incident.trim_suffix("_hit")
				if g.sentinel.attack == expected_attack and "beam_hit" not in log:
					incident_started = true
					connected_before_hit = connected_before_hit or g.devices[g.STATIONS[i]].on
					_apply_keys(i, g.Walk.STILL)
					continue
				if "beam_hit" in log and not restored:
					restored = g.devices[g.STATIONS[i]].on
			_apply_keys(i, g._guide(i, {}))
		Input.flush_buffered_events()
	_release_radio_keys()
	var expected: Array = EVENTS[stage]
	var index := 0
	for event in log:
		if index < expected.size() and expected[index] == event:
			index += 1
	runs += 1
	var expected_falls := 0 if incident.is_empty() else 1
	var valid: bool = g.cleared and index == expected.size() and g.mistakes == 0 and g.attempts == expected_falls
	var label := "%s / %s / seed %s" % [stage, MODES[mode], g.signal_seed]
	_check(valid, "%s %s stopped at %s (%.2fs): %s" % [label, incident, g.phase, g.elapsed, str(log)])
	if incident == "runway_fall":
		_check(incident_started and "fall" in log and restored and g.attempts == 1, "runway fall returns to the last landing")
	elif incident != "":
		_check(incident_started and "respawn" in log and connected_before_hit and restored,
			"%s at an active station preserves the completed connection: %s" % [incident, str(log)])
	if valid:
		print(label, " ", incident, " clear (", snappedf(g.elapsed, 0.01), "s, ", g.attempts, " falls)")
		if stage == 20:
			print("  Memory lock: ", snappedf(memory_duration, 0.01), "s")
	g.queue_free()
	await process_frame

func _release_radio_keys() -> void:
	for key in pressed_keys.keys():
		_set_key(key, false)
	Input.flush_buffered_events()

func _check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		push_error(label)
