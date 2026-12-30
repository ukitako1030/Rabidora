extends "res://tests/flow.gd"

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--verify" not in args:
		quit(2)
		return
	captures = "--capture" in args
	app = Campaign.instantiate()
	root.add_child(app)
	app.music.set_muted(true)
	await frames(15)
	for kind in ["face","dots"]:
		app.command("journey_map")
		await frames(15)
		await shot("StoryMap11")
		await click(866,860)
		await frames(5)
		await click(1168,404 if kind=="face" else 748)
		check(app.puzzle_entry=="quiz" and app.quiz_topic==kind,"practice from map")
		app.command("play0")
		await frames(12)
		var board = app.puzzle
		if not board or board.kind!=kind:
			push_error("Missing board "+kind)
			quit(1)
			return
		if kind=="dots": await tap(KEY_SPACE)
		await shot("Story-"+kind)
		check(not board.observation().has("solution") and board.view().solution==-1,"sealed")
		await tap(KEY_D)
		await tap(KEY_E)
		await tap(KEY_ENTER)
		check(not board.locked.has(true) and board.phase=="play","disagreement")
		for i in 2:
			board.select(i, (board.solution+1)%4)
			board.confirm(i)
		check(board.phase=="wrong","incorrect pair")
		await tap(KEY_ENTER)
		for i in board.solution:
			await tap(KEY_D)
			await tap(KEY_DOWN)
		await tap(KEY_E)
		await tap(KEY_ENTER)
		check(board.phase=="won","correct pair")
		await tap(KEY_ENTER)
		check(not app.puzzle and app.page=="puzzles","back to puzzle list")
		app.command("title")
	var dir := OS.get_temp_dir().path_join("rabidora-visual-%d"%Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(dir)
	app.save_file = dir.path_join("progress.cfg")
	app.library.enabled = false
	app.verifying = false
	for level in [6,9]:
		app.mode = 1
		app.journey.select(level)
		app.launch(18 if level==6 else 22)
		app.room.cleared = true
		app.complete()
		app._step_next()
		if app.course[0]=="emergency": app._puzzle_command("skip")
		var index: int = app.course_index
		var order: Array = app.course.duplicate()
		var task: Dictionary = app.puzzle.task.duplicate(true)
		var seed_id: int = app.puzzle_pending
		await tap(KEY_ESCAPE)
		app.puzzle_pending = 0
		app._load_progress()
		app.command("start")
		app.command("play1")
		check(app.course==order and app.course_index==index,"resume shuffled order and position")
		check(seed_id>0 and app.puzzle_pending==seed_id and app.puzzle.task==task,"resume saved observation")
		app.puzzle.select(0,task.solution)
		await tap(KEY_ENTER)
		await tap(KEY_ENTER)
		if index+1<order.size():
			check(app.course_index==1 and app.pending_index==1,"saved next question")
			app._puzzle_command("adventure")
		check(not app.puzzle and app.journey.level==level+1 and not app.puzzle_pending,"next chapter")
		app.command("title")
	app.verifying = true
	DirAccess.remove_absolute(app.save_file)
	DirAccess.remove_absolute(dir)
	if "--local-model" in args:
		var profile := {"provider":"ollama","model":"qwen3.5:4b","autonomous":true,"budget":8}
		check(app.link.apply_settings([profile,profile],false,47643,true).is_empty(),"local settings")
		for kind in ["face","dots"]:
			app.command(kind)
			app.command("play3")
			var board = app.puzzle
			var start := Time.get_ticks_msec()
			while board.phase=="play" and board.errors==["",""] and Time.get_ticks_msec()-start<90000:
				await create_timer(0.08).timeout
			print(kind," frames=",board.frames.size()," answers=",board.picks," solution=",board.solution," errors=",board.errors)
			check(board.ready==[true,true] and board.phase!="play","local watch "+kind)
			await shot("Duet-"+kind)
			app._finish_puzzle(true)
		app.command("face")
		app.command("play2")
		var hybrid = app.puzzle
		await frames(20)
		check(hybrid.frames.is_empty() and not app.link._puzzle_requested.has(true),"no image before request")
		await tap(KEY_T)
		var until := Time.get_ticks_msec()+60000
		while not hybrid.ready[0] and not hybrid.errors[0] and Time.get_ticks_msec()<until:
			await create_timer(0.1).timeout
		check(hybrid.ready[0] and hybrid.view().picks[0]==-1,"sealed partner answer")
		await tap(KEY_T)
		check(hybrid.view().picks[0]>=0,"revealed on second request")
		app._finish_puzzle(true)
	print("Visual campaign failures: ",errors)
	app.close_game(int(errors>0))
