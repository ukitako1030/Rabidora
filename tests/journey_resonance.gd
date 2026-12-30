extends SceneTree

const Packed := preload("res://scenes/power_hall.tscn")
const Visual := preload("res://scripts/journey/resonance_art.gd")

class Harness extends "res://scripts/journey/resonance.gd":
	var scripted := [false, false]
	var manual := [{}, {}]
	var target_time := [0.0, 0.0]
	var targets := ["", ""]
	var longest := 0.0

	func _player_input(i: int, snapshot: Dictionary, dt: float) -> Dictionary:
		if not scripted[i]:
			return super._player_input(i, snapshot, dt)
		if not manual[i].is_empty():
			return manual[i]
		if targets[i].is_empty():
			var choices := journey_options(i)
			if choices.is_empty():
				return _guide(i, snapshot)
			targets[i] = choices[0].target
			target_time[i] = 0.0
		var move := journey_step(i, {"target":targets[i]})
		if move.has("finished") or move.has("error"):
			longest = maxf(longest, target_time[i])
			targets[i] = ""
			return Controls.NOTHING
		target_time[i] += dt
		return move

var room
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func load_room(id: int, mode: int, scripted: Array, previous_journey := false) -> void:
	if is_instance_valid(room):
		room.audio.shutdown()
		room.queue_free()
		await process_frame
	room = Packed.instantiate()
	room.set_script(Harness)
	room.get_node("Machinery").set_script(Visual)
	room.stage = id
	room.mode = mode
	room.scripted = scripted
	room.previous_journey = previous_journey
	root.add_child(room)
	room.audio.set_muted(true)
	await physics_frame

func until(test: Callable, frames: int) -> bool:
	for index in frames:
		if test.call():
			return true
		await physics_frame
	return test.call()

func check(test: bool, label: String) -> void:
	if test:
		print("ok ", label)
	else:
		failures += 1
		push_error(label + " | " + JSON.stringify(room.read_state()))

func capture(selected: Array) -> void:
	var moments := {32:[198, 685, 1510], 33:[265, 650, 1300], 34:[247, 1020, 1450], 35:[165, 690, 1050]}
	var folder := OS.get_environment("RESONANCE_CAPTURE_DIR")
	if folder.is_empty():
		folder = "res://build/qa-v16/resonance"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	for id in selected:
		await load_room(id, 3, [false, false])
		root.move_to_center()
		for frame in moments[id]:
			await until(func(): return room.elapsed >= frame / 60.0 or room.cleared, 4200)
			await RenderingServer.frame_post_draw
			var picture := root.get_texture().get_image()
			check(picture.save_png(folder.path_join("room-%d-%04d.png" % [id, frame])) == OK, "capture %d/%d" % [id, frame])
		if id == 35:
			check(await until(func(): return "observatory_pair" in room.flags, 1200), "both arrive at the observatory")
			room.mode = room.Mode.AS_LUNA
			check(await until(func(): return "reply_luna" not in room.flags and room.reply_open(), 240), "reply opens on the observatory")
			await RenderingServer.frame_post_draw
			var picture := root.get_texture().get_image()
			check(picture.save_png(folder.path_join("room-35-reply.png")) == OK, "capture the open receiver")

func recovery() -> void:
	await load_room(32, 3, [false, false])
	check(await until(func(): return room.motion.cradle.phase == "transit", 1300), "first gondola departs with its rider")
	room.scripted[0] = true
	room.manual[0] = room.Controls.NOTHING
	var other: Vector2 = room.players[0].position
	var checkpoint: Vector2 = room.checkpoints[1]
	room.players[1].position.y = 900.0
	check(await until(func(): return room.players[1].respawn > 0.0, 4), "missing the gondola triggers individual recovery")
	check(await until(func(): return room.players[1].respawn <= 0.0, 35), "Athena returns to the checkpoint")
	check(room.players[1].position.distance_to(checkpoint) < 8.0, "Athena returns to her own last stable landing")
	check(room.players[0].position.distance_to(other) < 6.0 and room.players[0].visible, "Luna keeps her position and progress")
	room.scripted[0] = false
	check(await until(func(): return room.cleared, 3400), "the gondola returns to pick up Athena and both can clear")

func manual_handoff() -> void:
	await load_room(35, 2, [false, false])
	for n in 65:
		await physics_frame
	check("shade_low" not in room.flags and room.players[0].position.x < 165.0, "Luna waits for the human player at the scanner")
	Input.action_press("ath_r")
	var approached := await until(func(): return room.players[1].position.x > 1390.0, 60)
	Input.action_release("ath_r")
	check(approached, "native Athena movement reaches the scanner terminal")
	Input.action_press("ath_use")
	await physics_frame
	await physics_frame
	Input.action_release("ath_use")
	check(await until(func(): return room.ground_cover_held() and room.players[0].position.x > 285.0, 100), "cover lets the local partner advance")
	Input.action_press("ath_l")
	var left_cover := await until(func(): return room.scan_active(0), 60)
	Input.action_release("ath_l")
	check(left_cover and room.scan_phase() < 0.90, "stepping away reactivates the scanner with a warning")
	for n in 73:
		await physics_frame
	check("shade_top" not in room.flags and room.attempts == 0, "the partner waits safely when cover is lost")
	Input.action_press("ath_r")
	var restored_cover := await until(func(): return room.players[1].position.x > 1390.0, 60)
	Input.action_release("ath_r")
	check(restored_cover, "the human player can restore cover without resetting")
	check(await until(func(): return "shade_top" in room.flags, 350), "native interaction hands the ground route to the local partner")
	check("tilt_mirror" not in room.flags, "the local partner leaves the next upper route to the human player")

func manual_balance() -> void:
	await load_room(34, 2, [false, false])
	Input.action_press("ath_r")
	var boarded := await until(func(): return room.players[1].position.x > 379.0, 120)
	Input.action_release("ath_r")
	check(boarded, "Athena can reach the counterweight using keyboard movement")
	check(await until(func(): return room.motion.east_pan.t > 0.20, 180), "the pans move together when both players are aboard")
	Input.action_press("ath_l")
	var stepped_off := await until(func(): return room.players[1].position.x < 317.0, 60)
	Input.action_release("ath_l")
	check(stepped_off, "Athena can step away from the counterweight")
	var position: float = room.motion.east_pan.t
	for n in 40:
		await physics_frame
	check(is_equal_approx(position, room.motion.east_pan.t) and is_equal_approx(position, room.motion.west_pan.t),
		"both pans hold their position when the player leaves the counterweight")
	Input.action_press("ath_r")
	var reboarded := await until(func(): return room.players[1].position.x > 374.0, 65)
	Input.action_release("ath_r")
	check(reboarded and await until(func(): return "pan_landing" in room.flags, 300), "returning to the counterweight resumes the ride")
	room.mode = room.Mode.WATCH
	check(await until(func(): return room.motion.tuning_pan.t > 0.20, 600), "Luna takes over the support at the tuning pan")
	room.mode = room.Mode.AS_LUNA
	Input.action_press("lun_l")
	var left_tuning_plate := await until(func(): return room.players[0].position.x < 857.0, 65)
	Input.action_release("lun_l")
	check(left_tuning_plate, "Luna can step off the tuning plate")
	position = room.motion.tuning_pan.t
	for n in 40:
		await physics_frame
	check(is_equal_approx(position, room.motion.tuning_pan.t), "the tuning pan pauses without Luna's support")
	Input.action_press("lun_r")
	var returned_to_plate := await until(func(): return room.players[0].position.x > 890.0, 65)
	Input.action_release("lun_r")
	check(returned_to_plate, "Luna can return to the tuning plate")
	check(await until(func(): return "bridge_landing" in room.flags, 600), "Luna takes over and sends Athena to the upper bridge")
	check(room.attempts == 0, "pausing and resuming costs no falls")

func manual_reply() -> void:
	await load_room(35, 3, [false, false])
	check(await until(func(): return "observatory_pair" in room.flags, 2400), "both players reach the observatory")
	room.mode = room.Mode.AS_LUNA
	check(room.near_device(0, "reply_luna"), "Luna reaches her receiver")
	Input.action_press("lun_use")
	await physics_frame
	await physics_frame
	Input.action_release("lun_use")
	check("reply_luna" not in room.flags and "heard_atlas" not in room.flags, "an early press leaves the reply available")
	check(await until(func(): return room.reply_open(), 240), "the incoming light opens the first receiver")
	Input.action_press("lun_use")
	await physics_frame
	await physics_frame
	Input.action_release("lun_use")
	check("reply_luna" in room.flags and "heard_atlas" not in room.flags, "the human player catches the light and hands it on")
	check(await until(func(): return "reply_athena" in room.flags, 240), "the partner returns the light through the other receiver")
	room.mode = room.Mode.WATCH
	check(await until(func(): return room.cleared, 600), "both take the reply gondola after their exchange")

func previous_replay(id: int) -> void:
	await load_room(id, 3, [false, false], true)
	check(await until(func(): return room.cleared, 2800), "%d previous physics finish without the new interactions" % id)
	if id == 35:
		check(not room.devices.has("reply_luna") and "observatory_pair" not in room.flags, "previous recordings keep their original observatory")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--verify" not in args:
		quit(2)
		return
	var selected: Array = range(32, 36)
	var modes: Array = [3, 0, 1, 2]
	for arg in args:
		if arg.begins_with("--room="):
			selected = [int(arg.trim_prefix("--room="))]
	if "--debug" in args:
		modes = [3]
	if "--capture" in args:
		if DisplayServer.get_name() == "headless":
			quit(2)
			return
		await capture(selected)
	else:
		for id in selected:
			for mode in modes:
				await load_room(id, mode, [[true, true], [true, false], [false, true], [false, false]][mode])
				check(await until(func(): return room.cleared, 4200), "%d mode %d completes via live controls" % [id, mode])
				check(room.attempts == 0 and room.longest <= 10.0, "%d mode %d clears without falls or long orders" % [id, mode])
				check(not room.signal_found, "%d mode %d keeps the memory shard optional" % [id, mode])
				print("stage=%d mode=%d time=%.2f falls=%d longest_task=%.2f" % [id, mode, room.play_time, room.attempts, room.longest])
		if modes.size() == 4:
			if selected.size() == 4:
				await recovery()
			if 34 in selected:
				await manual_balance()
				await previous_replay(34)
			if 35 in selected:
				await manual_handoff()
				await manual_reply()
				await previous_replay(35)
	if is_instance_valid(room):
		room.audio.shutdown()
		room.queue_free()
		await process_frame
	print("Resonance verification failures: ", failures)
	quit(int(failures > 0))
