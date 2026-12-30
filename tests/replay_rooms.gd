extends SceneTree

const Tape := preload("res://scripts/replay/tape.gd")
const Chapters := preload("res://scripts/chapters.gd")
const Scene := preload("res://scenes/power_hall.tscn")
const ChamberArt := preload("res://scripts/chamber_art.gd")
const ExtraArt := preload("res://scripts/extra/extra_art.gd")
const FoundryArt := preload("res://scripts/foundry/foundry_art.gd")
const RelayArt := preload("res://scripts/relay/relay_art.gd")
const NO_INPUT := preload("res://scripts/partner_input.gd").NOTHING

class RecordedChamber extends "res://scripts/chamber.gd":
	var tape_input: Callable

	func _player_input(player: int, snapshot: Dictionary, dt: float) -> Dictionary:
		return tape_input.call(self, player, snapshot, dt)

class RecordedHall extends "res://scripts/power_hall.gd":
	var tape_input: Callable

	func _player_input(player: int, snapshot: Dictionary, dt: float) -> Dictionary:
		return tape_input.call(self, player, snapshot, dt)

class RecordedExtra extends "res://scripts/extra/extra.gd":
	var tape_input: Callable

	func _player_input(player: int, snapshot: Dictionary, dt: float) -> Dictionary:
		return tape_input.call(self, player, snapshot, dt)

class RecordedFoundry extends "res://scripts/foundry/foundry.gd":
	var tape_input: Callable

	func _player_input(player: int, snapshot: Dictionary, dt: float) -> Dictionary:
		return tape_input.call(self, player, snapshot, dt)

class RecordedRelay extends "res://scripts/relay/relay.gd":
	var tape_input: Callable

	func _player_input(player: int, snapshot: Dictionary, dt: float) -> Dictionary:
		return tape_input.call(self, player, snapshot, dt)

var failures := 0
var directory := OS.get_temp_dir().path_join("labydra-replay-rooms-" + Crypto.new().generate_random_bytes(8).hex_encode())
var tape := Tape.new(directory)
var input_error := OK
var relay_seed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stages := range(1, Chapters.ROOMS.size())
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage="):
			var stage := arg.trim_prefix("--stage=").to_int()
			if stage not in stages:
				push_error("Unknown stage %s" % stage)
				quit(2)
				return
			stages = [stage]
	if "--relay-permutations" in OS.get_cmdline_user_args():
		var seeds := _relay_seeds()
		if seeds.size() != 36:
			push_error("Expected 36 pairs of LINK 04 codes, found %d" % seeds.size())
			quit(1)
			return
		stages.clear()
		for seed_value in seeds:
			relay_seed = seed_value
			stages.append(20)
			await _verify_room(20)
	else:
		for stage: int in stages:
			await _verify_room(stage)
	DirAccess.remove_absolute(directory)
	print("Replay rooms: %d/%d passed" % [stages.size() - failures, stages.size()])
	quit(int(failures > 0))


# Drive the production packet generator without stepping the scene or sharing a
# random stream with the physics run. LINK 04 has six orders per reader.
func _relay_seeds() -> Array[int]:
	var probe := RecordedRelay.new()
	probe.stage = 20
	var seen := {}
	var seeds: Array[int] = []
	for seed_value in range(1,1001):
		probe.radio.seed = seed_value
		var pair := []
		for cycle in [1,2]:
			probe.cycle = cycle
			probe._new_packet()
			pair.append(probe.packet.duplicate())
		var key := JSON.stringify(pair)
		if seen.has(key):
			continue
		seen[key] = true
		seeds.append(seed_value)
		if seeds.size()==36:
			break
	probe.free()
	return seeds


func _room(stage: int, source: Callable) -> Node2D:
	var room := Scene.instantiate()
	if stage == 8:
		room.set_script(RecordedHall)
	elif stage >= Chapters.FIRST_RELAY:
		room.set_script(RecordedFoundry if stage >= Chapters.FIRST_FOUNDRY else RecordedRelay)
		room.get_node("Machinery").set_script(FoundryArt if stage >= Chapters.FIRST_FOUNDRY else RelayArt)
		if source == _playback:
			room.signal_seed = tape.signal_seed
		elif stage==20 and relay_seed>0:
			room.signal_seed = relay_seed
	elif stage >= Chapters.FIRST_EX:
		room.set_script(RecordedExtra)
		room.get_node("Machinery").set_script(ExtraArt)
	else:
		room.set_script(RecordedChamber)
		room.get_node("Machinery").set_script(ChamberArt)
	room.stage = stage
	room.tape_input = source
	root.add_child(room)
	room.mode = 3
	room.audio.set_muted(true)
	return room


func _record(room: Node2D, player: int, snapshot: Dictionary, _dt: float) -> Dictionary:
	var input: Dictionary
	if room.stage == 8 and tape.frame_count < 320:
		# Cut the power while Athena crosses, then finish with the guide after respawn.
		input = NO_INPUT.duplicate()
		if player == 0:
			input.use = tape.frame_count in [12, 178]
		elif tape.frame_count >= 66 and tape.frame_count < 178:
			input.axis = 1.0
	else:
		input = room._guide(player, snapshot)
	var error := tape.record_input(player, input)
	if error != OK:
		input_error = error
	return input


func _playback(_room: Node2D, player: int, _snapshot: Dictionary, _dt: float) -> Dictionary:
	var input := tape.next_input(player)
	if input.is_empty():
		input_error = ERR_FILE_CORRUPT
		return NO_INPUT
	return input


func _verify_room(stage: int) -> void:
	await process_frame
	input_error = OK
	var original = _room(stage, _record)
	tape.begin(stage, "watch", original.signal_seed if stage >= Chapters.FIRST_RELAY else 0)
	var positions: Array[Vector4] = []
	for index in range(3600):
		await physics_frame
		await process_frame
		positions.append(_positions(original))
		if original.cleared or input_error != OK:
			break
	var expected := _result(original)
	var expected_events: Array = original.event_log.duplicate(true)
	original.free()
	if input_error != OK or not expected.cleared or (stage == 8 and expected.falls != 1):
		_fail(stage, "live validation did not reach the expected result %s (%s)" % [expected, input_error])
		return
	var id := tape.save(expected)
	if id.is_empty() or tape.load_saved(id) != OK or tape.frame_count != positions.size():
		_fail(stage, "could not load the stage's recorded frames")
		Tape.delete_saved(id, directory)
		return
	await process_frame
	var replay = _room(stage, _playback)
	replay.mode = 0
	var divergence := -1
	for index in range(tape.frame_count):
		await physics_frame
		await process_frame
		if divergence == -1 and _positions(replay) != positions[index]:
			divergence = index + 1
		if input_error != OK or replay.cleared:
			break
	if divergence != -1 or input_error != OK or not tape.matches_result(_result(replay)) or replay.event_log != expected_events:
		_fail(stage, "playback differs at frame %s, expected %s, got %s (%s)" %
			[divergence, expected, _result(replay), input_error])
	else:
		print("Stage %02d replay: %d frames, %.3fs, %d falls, shard=%s" %
			[stage, tape.frame_count, expected.seconds, expected.falls, expected.shard])
	replay.free()
	Tape.delete_saved(id, directory)


func _positions(room: Node2D) -> Vector4:
	var luna: Vector2 = room.players[0].position
	var athena: Vector2 = room.players[1].position
	return Vector4(luna.x, luna.y, athena.x, athena.y)


func _result(room: Node2D) -> Dictionary:
	return {"cleared": room.cleared, "seconds": room.play_time, "falls": room.attempts, "shard": room.signal_found}


func _fail(stage: int, reason: String) -> void:
	failures += 1
	push_error("Stage %s: %s" % [stage, reason])
