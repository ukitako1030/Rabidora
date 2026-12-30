extends SceneTree

const Campaign := preload("res://scenes/campaign.tscn")
const Tape := preload("res://scripts/replay/tape.gd")
const STAGE := 2
const KEYS := [
	[KEY_A, KEY_D, KEY_W, KEY_E],
	[KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_ENTER],
]

var app
var directory := OS.get_temp_dir().path_join("labydra-replay-campaign-" + Crypto.new().generate_random_bytes(8).hex_encode())
var held := {}
var axis_residual := [0.0, 0.0]
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if "--verify" not in OS.get_cmdline_user_args():
		push_error("Use --verify to run in isolation")
		quit(2)
		return
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		push_error("Could not create isolated test directory")
		quit(2)
		return
	app = Campaign.instantiate()
	app.save_file = directory.path_join("progress.cfg")
	app.library.directory = directory
	app.muted = true
	var sentinel := FileAccess.open(app.save_file, FileAccess.WRITE)
	sentinel.store_string("[story]\ncheckpoint=9\n")
	sentinel.close()
	root.add_child(app)
	await process_frame
	_check(app.verifying and app.checkpoint == 1, "Verify mode does not load progress")
	app.mode = 0
	app.launch(STAGE)
	_check(app.library.recording, "Manual campaign attempt records in the isolated directory")
	await _clear_with_keys()
	var expected := _result()
	var expected_events: Array = app.room.event_log.duplicate(true)
	var expected_positions := _positions()
	var expected_frame_count := roundi(app.room.elapsed * Tape.TICKS_PER_SECOND)
	_check(app.completed and expected.cleared and expected.falls == 0 and expected.shard,
		"Clear stage %d with both players and collect its shard" % STAGE)
	var expected_id: String = app.library.saved_id
	_check(not expected_id.is_empty(), "Campaign clear automatically writes a replay")
	var expected_progress := _progress_state()
	app.command("records")
	var rows: Array[Dictionary] = app.library.rows
	_check(rows.size() == 1, "Campaign replay list shows the saved run")
	if rows.size() == 1:
		var row := rows[0]
		_check(row.id == expected_id and row.stage == STAGE and row.mode == "pair", "Campaign list metadata")
		_check(row.frame_count == expected_frame_count and row.summary == expected, "Saved frame count and clear result")
		var normal_frames := await _replay(0, expected, expected_events, expected_positions, expected_frame_count)
		var fast_frames := await _replay(1, expected, expected_events, expected_positions, expected_frame_count)
		var slow_frames := await _replay(2, expected, expected_events, expected_positions, expected_frame_count)
		_check(absi(fast_frames * 2 - normal_frames) <= 4, "2x replay finishes in about half as many render frames")
		_check(absi(slow_frames - normal_frames * 2) <= 4, "0.5x replay finishes in about twice as many render frames")
		await _replay_controls()
		_check(_progress_state() == expected_progress, "Replay does not change in-memory campaign progress")
		_check(app.library.rows.size() == 1 and app.library.rows[0].id == expected_id, "Playback never creates a replay")
		app.command("erase_0")
		_check(app.page == "erase", "Open replay deletion confirmation")
		app.command("cancel_erase")
		_check(app.page == "records" and app.library.rows.size() == 1, "Cancel preserves the recording")
		app.command("erase_0")
		app.command("confirm_erase")
		_check(app.page == "records" and app.library.rows.is_empty(), "Confirmed deletion removes the saved run")
	_check(FileAccess.get_file_as_string(app.save_file) == "[story]\ncheckpoint=9\n", "Verify mode preserves progress on disk")
	app.music.shutdown()
	app.queue_free()
	await process_frame
	var dir := DirAccess.open(directory)
	for filename in dir.get_files():
		dir.remove(filename)
	DirAccess.remove_absolute(directory)
	print("Replay campaign: %d/%d passed" % [checks - failures, checks])
	quit(int(failures > 0))


func _clear_with_keys() -> void:
	for frame in range(1800):
		await physics_frame
		await process_frame
		if app.room.cleared:
			break
		for i in 2:
			var action: Dictionary = app.room._guide(i, {})
			# Quantize the guide's analog amount into keyboard presses over time.
			var amount: float = axis_residual[i] + action.axis
			var direction := roundi(amount) if not is_zero_approx(action.axis) else 0
			axis_residual[i] = amount - direction if not is_zero_approx(action.axis) else 0.0
			_key(KEYS[i][0], direction < 0)
			_key(KEYS[i][1], direction > 0)
			_key(KEYS[i][2], action.jump, action.jump)
			_key(KEYS[i][3], action.use, action.use)
		Input.flush_buffered_events()
	for key: Key in held.keys():
		_key(key, false)
	Input.flush_buffered_events()
	await process_frame


func _key(code: Key, pressed: bool, tap := false) -> void:
	if tap and held.has(code):
		_key(code, false)
	if held.has(code) == pressed:
		return
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	if pressed:
		held[code] = true
	else:
		held.erase(code)


func _replay(speed: int, expected: Dictionary, events: Array, positions: Vector4, physics_frames: int) -> int:
	app.command("view_0")
	_check(app.library.playing and app.room != null and app.room.stage == STAGE, "Open replay from campaign list")
	if not app.library.playing:
		return 0
	for index in speed:
		app.library.faster()
	var multiplier: float = app.library.SPEEDS[speed]
	_check(Engine.time_scale == multiplier and Engine.physics_ticks_per_second == roundi(60 * multiplier),
		"Set replay speed %.1fx" % multiplier)
	var render_frames := 0
	while not app.library.ended and render_frames < 2400:
		await process_frame
		render_frames += 1
	_check(app.library.ended and app.library.matches and not app.library.failed, "Finish replay %.1fx" % multiplier)
	_check(app.library.frames == physics_frames and _result() == expected, "Match saved frame count and result at %.1fx" % multiplier)
	_check(app.room.event_log == events and _positions() == positions, "Match event log and final positions at %.1fx" % multiplier)
	_check(Engine.time_scale == 1.0 and Engine.physics_ticks_per_second == 60, "Restore game clocks after replay")
	print("Campaign replay %.1fx: %d physics frames in %d render frames" % [multiplier, app.library.frames, render_frames])
	app.room.command("records")
	await process_frame
	_check(app.page == "records" and not app.library.playing, "Return to replay list")
	return render_frames


func _replay_controls() -> void:
	app.command("view_0")
	if not app.library.playing:
		_check(false, "Open replay to test pause and restart")
		return
	for tick in 12:
		await process_frame
	app.room.command("pause")
	var paused_frames: int = app.library.frames
	for tick in 8:
		await process_frame
	_check(app.room.ui_paused and app.library.frames == paused_frames, "Pause leaves the replay cursor in place")
	app.room.command("pause")
	app.room.command("rate")
	for tick in 8:
		await process_frame
	_check(app.library.frames > paused_frames and Engine.time_scale == 2.0, "Resume and switch speed during playback")
	var old_room_id: int = app.room.get_instance_id()
	app.room.command("restart")
	await process_frame
	_check(app.room.get_instance_id() != old_room_id and app.library.frames < paused_frames,
		"Restart reconstructs the scene and rewinds the replay")
	app.room.command("records")
	await process_frame
	_check(app.page == "records" and not app.library.playing and Engine.time_scale == 1.0
		and Engine.physics_ticks_per_second == 60, "Leaving an unfinished replay restores game clocks")


func _result() -> Dictionary:
	var room: Node = app.room
	return {"cleared": room.cleared, "falls": room.attempts, "seconds": room.play_time, "shard": room.signal_found}


func _positions() -> Vector4:
	var luna: Vector2 = app.room.players[0].position
	var athena: Vector2 = app.room.players[1].position
	return Vector4(luna.x, luna.y, athena.x, athena.y)


func _progress_state() -> Array:
	return [app.finished.duplicate(), app.best.duplicate(), app.shards.duplicate(), app.checkpoint,
		app.ex_checkpoint, app.campaign_falls, app.campaign_time]


func _check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(reason)
