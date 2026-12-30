extends "res://tests/flow.gd"

const Data := preload("res://scripts/chapters.gd")
const Tape := preload("res://scripts/replay/tape.gd")
const Controls := preload("res://scripts/partner_input.gd")

var directory := OS.get_temp_dir().path_join("labydra-signal-campaign-"+Crypto.new().generate_random_bytes(8).hex_encode())

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--verify" not in args:
		quit(2)
		return
	captures = "--capture" in args and DisplayServer.get_name() != "headless"
	app = Campaign.instantiate()
	app.save_file = directory.path_join("progress.cfg")
	app.library.directory = directory
	# Leave playback running through the mixer even when the test is silent.
	AudioServer.set_bus_mute(0,true)
	root.add_child(app)
	_seed_storage()
	await frames(22)
	await shot("Signal-Title")
	await _menus()
	if "--menus-only" not in args:
		await _playthrough()
		_progress()
	check(not FileAccess.file_exists(app.save_file),"no progress file written during verification")
	var dir := DirAccess.open(directory)
	if dir != null:
		for filename in dir.get_files():
			dir.remove(filename)
		DirAccess.remove_absolute(directory)
	print("Signal campaign failures: ",errors)
	app.close_game(int(errors>0))

func _seed_storage() -> void:
	var original_seed := -0x2244688ace00bdf
	var tape := Tape.new(directory)
	check(tape.begin(Data.FINAL_RELAY,"pair",original_seed)==OK,"boss supports seeded recordings")
	tape.record_input(0,Controls.NOTHING)
	tape.record_input(1,Controls.NOTHING)
	var id := tape.save({"cleared":false,"seconds":0.0,"falls":0,"shard":false})
	var rows := Tape.list_saved(directory)
	check(rows.size()==1 and rows[0].signal_seed==original_seed,"metadata stores all bits of a signed seed")
	check(tape.load_saved(id)==OK and tape.signal_seed==original_seed,"saved seed is recovered with the input")
	if not id.is_empty():
		Tape.delete_saved(id,directory)

func _menus() -> void:
	await click(212,835)
	await click(351,520)
	await click(882,861)
	check(app.page=="select" and app.selected==17,"通信区域 is accessible from the title")
	await frames(19)
	for stage in range(17,23):
		check(app.menu.regions.has("s%d"%stage),"map offers stage %d"%stage)
	await shot("Signal-Map")
	await tap(KEY_DOWN)
	check(app.menu.focus_key=="s20","map moves between rows")
	await tap(KEY_ENTER)
	check(app.page=="modes" and app.selected==20,"map opens mode selection for the highlighted stage")
	await tap(KEY_ESCAPE)
	await tap(KEY_PAGEUP)
	check(app.selected==12,"EX and 通信区域 link through the selection screens")
	await tap(KEY_PAGEDOWN)
	check(app.selected==17,"EX can return to 通信区域")
	await tap(KEY_ESCAPE)
	await click(212,835)
	await click(610,839)
	await tap(KEY_TAB)
	check(app.page=="archive" and app.memory_slot==17,"archive offers 通信区域 records")
	check(app.menu.regions.has("memory_22"),"archive lists the boss fragment")
	app.shards["17"] = true
	await frames(20)
	await shot("Signal-Archive")
	await tap(KEY_ESCAPE)
	if captures:
		app.current_stage = Data.FINAL_RELAY
		app.mode = 3
		app.show_page("end")
		await frames(20)
		await shot("Signal-Ending")
		app.command("title")

func _playthrough() -> void:
	app.freeze_after_clear = true
	app.command("relay_map")
	app.command("watch")
	check(app.mode==3 and app.room.stage==17,"watch starts from the first selected relay stage")
	var original_seed: int = app.room.signal_seed
	app.intercept("restart")
	check(original_seed != app.room.signal_seed,"reset rerolls the puzzle seed")
	var seeds := {}
	for stage in range(17,23):
		check(app.page=="game" and app.room.stage==stage,"advance to stage %d"%stage)
		check(app.room.elapsed==0.0,"record stage %d from its first physics tick"%stage)
		seeds[stage] = app.room.signal_seed
		app.library.start(stage,0,true,seeds[stage])
		for tick in 3600:
			await physics_frame
			if app.completed:
				break
		check(app.completed and app.room.attempts==0,"watch clears stage %d without falls"%stage)
		if not app.completed:
			return
		app.library.finish(app.room)
		check(not app.library.saved_id.is_empty(),"stage %d created a replay"%stage)
		app._step_next()
		# launch is deferred. Start the recorder before the new room consumes any input.
		await physics_frame
	check(app.page=="end","boss opens the relay ending")
	app.command("records")
	check(app.library.rows.size()==seeds.size(),"all relay stages appear in the replay library")
	for index in app.library.rows.size():
		var row: Dictionary = app.library.rows[index]
		check(row.signal_seed==seeds[row.stage],"stored replay lists the original seed for stage %d"%row.stage)
		await _replay(index,row.stage,seeds[row.stage])
	app.show_page("title")

func _replay(index: int, stage: int, seed_value: int) -> void:
	app.command("view_%d"%index)
	if not app.library.playing:
		check(false,"stage %d replay opens from the library"%stage)
		return
	check(app.room.signal_seed==seed_value,"stage %d seed restored before room initializes"%stage)
	if stage == Data.FIRST_RELAY:
		app.intercept("restart")
		await frames(3)
		check(app.room.signal_seed==seed_value,"replay restart preserves the original seed")
	for tick in 3600:
		await physics_frame
		if app.library.ended:
			break
	if not app.library.matches:
		print("Replay divergence stage=",stage," seed=",seed_value," frames=",app.library.frames,"/",app.library.tape.frame_count," failed=",app.library.failed," expected=",app.library.tape.summary," got=",app.library._summary(app.room)," events=",app.room.event_log)
	check(app.library.ended and app.library.matches,"stage %d replay reproduces the saved clear result"%stage)
	app.show_page("records")

func _progress() -> void:
	app.mode = 1
	app.library.enabled = false
	app.checkpoint = 8
	app.ex_checkpoint = 14
	app.launch(20)
	app.room.signal_found = true
	app.room.cleared = true
	app.room.play_time = 12
	app.complete()
	check(app.checkpoint==8 and app.ex_checkpoint==14 and app.continue_at()==21,"relay progress keeps separate checkpoints")
	check(app.finished.has("20") and app.shards.has("20") and app.best["20"]==12,"relay clear awards a fragment and a best time")
	app.launch(22)
	app.room.cleared = true
	app.complete()
	check(app.continue_at()==17,"boss completion returns continue to the start of 通信区域")
