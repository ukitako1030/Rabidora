extends "res://tests/flow.gd"

var isolated := OS.get_temp_dir().path_join("pandora-ui-"+Crypto.new().generate_random_bytes(8).hex_encode())

func run() -> void:
	if not "--verify" in OS.get_cmdline_user_args():
		quit(2)
		return
	captures = "--capture" in OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(isolated)
	app = Campaign.instantiate()
	app.save_file = isolated.path_join("progress.cfg")
	app.library.directory = isolated.path_join("replays")
	root.add_child(app)
	await frames(25)
	await shot("Home")
	await click(212,835)
	await click(411,839)
	await frames(21)
	check(app.page=="select" and app.journey.active and app.selected==12,"EX from title")
	await tap(KEY_TAB)
	check(app.menu.regions.has("j12") and app.journey.level==1,"story map from EX")
	await click(561,854)
	check(not app.journey.active,"open original practice map")
	await tap(KEY_TAB)
	check(app.selected==12,"practice EX")
	await shot("EX-Menu")
	await tap(KEY_TAB)
	check(app.page=="select" and app.selected==17,"relay from EX")
	await tap(KEY_TAB)
	check(app.selected==23,"foundry from relay")
	await tap(KEY_TAB)
	check(app.selected==1,"story from foundry")
	await tap(KEY_TAB)
	await tap(KEY_RIGHT)
	await tap(KEY_ENTER)
	check(app.page=="modes" and app.selected==13,"EX02 mode selection")
	await tap(KEY_ENTER)
	await frames(46)
	check(app.page=="game" and app.room.stage==13 and app.mode==1,"EX02 human")
	await shot("EX-Pair")
	await tap(KEY_ESCAPE)
	await shot("EX-Pause")
	await click(611,773)
	check(app.page=="select" and app.selected==13,"return to EX map")
	await tap(KEY_ESCAPE)
	await click(212,835)
	await click(610,839)
	await frames(21)
	check(app.page=="archive","title to archive")
	await shot("VaultEmpty")
	await click(414,665)
	check(app.memory_slot==15,"EX04 hint selected")
	app.shards["15"] = true
	await shot("Vault")
	await tap(KEY_ESCAPE)
	await click(212,835)
	await click(351,735)
	await frames(21)
	check(app.page=="records" and app.library.rows.size()==0,"empty library")
	await shot("EmptyLibrary")
	await tap(KEY_ESCAPE)
	if errors>0:
		quit(1)
		return
	# Feed the two local navigators through the same capture path as a two-person game.
	app.mode = 3
	app.freeze_after_clear = true
	for n in range(12,17):
		app.launch(n)
		app.library.start(n,0,false)
		app.watched = false
		for i in 1800:
			await physics_frame
			if i==[214,291,137,233,98][n-12]:
				await shot("Ex%02d"%(n-11))
			if app.completed: break
		check(app.completed and app.room.attempts==0,"EX clear %d"%n)
		if not app.completed:
			quit(1)
			return
		app.library.finish(app.room)
		check(not app.library.saved_id.is_empty(),"captured %d"%n)
	app._step_next()
	await frames(26)
	check(app.page=="end","EX ending")
	await shot("EX-Ending")
	await tap(KEY_ENTER)
	await click(212,835)
	await click(351,735)
	await frames(20)
	check(app.library.rows.size()==5,"replay list")
	await shot("Library")
	await click(614,263)
	await frames(80)
	check(app.library.playing,"mouse play")
	await shot("Playback")
	await tap(KEY_SPACE)
	await tap(KEY_X)
	check(app.room.ui_paused and app.library.speed==1,"pause and speed")
	await tap(KEY_SPACE)
	for i in 1800:
		await physics_frame
		if app.library.ended: break
	check(app.library.ended and app.library.matches,"replay result")
	await shot("PlaybackEnd")
	await tap(KEY_ENTER)
	await click(1472,267)
	check(app.page=="erase","delete dialog")
	await shot("Delete")
	await tap(KEY_ESCAPE)
	check(app.page=="records" and app.library.rows.size()==5,"cancel")
	for row in app.library.rows:
		app.library.Tape.delete_saved(row.id,app.library.directory)
	DirAccess.remove_absolute(app.library.directory)
	app.verifying = false
	app.mode = 1
	app.checkpoint = 7
	app.launch(14)
	app.room.signal_found = true
	app.room.play_time = 12.25
	app.room.cleared = true
	app.complete()
	var saved = Campaign.instantiate()
	saved.save_file = app.save_file
	saved._load_progress()
	check(saved.checkpoint==7 and saved.continue_at()==15 and saved.finished.has("14") and saved.shards.has("14") and saved.count_entries(saved.finished)==0,"separate EX progress")
	root.add_child(saved)
	saved.music.shutdown()
	saved.queue_free()
	app.verifying = true
	DirAccess.remove_absolute(isolated.path_join("progress.cfg"))
	DirAccess.remove_absolute(isolated)
	print("Expansion UI failures: ",errors)
	app.close_game(int(errors>0))
