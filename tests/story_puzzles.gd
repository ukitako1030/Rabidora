extends "res://tests/flow.gd"

const Course := preload("res://scripts/puzzles/course.gd")
const FakeCloud := preload("res://tests/puzzle_ai.gd").FakeCloud
const BOTH := [true,true]
const LOCAL := [false,false]

func _check_draws() -> void:
	var openings := [{},{},{}]
	for draw in range(1,257):
		var human := []
		var hybrid := []
		var duet := []
		for id in [27,29,18,22]:
			var h := Course.story(id,0,BOTH,draw)
			var a := Course.story(id,1,[false,true],draw)
			var d := Course.story(id,3,BOTH,draw)
			check(h==Course.story(id,1,[true,false],draw) and h==Course.story(id,2,LOCAL,draw),"only partner slot counts")
			check(a==Course.story(id,2,[true,false],draw),"both hybrid orientations")
			check(h.size()==(1 if id==27 else 2) and d.size()==h.size(),"short set length")
			check(a.size()=={27:1,29:3,18:4,22:4}[id],"hybrid set length")
			check(Course.saved(id,h)==h and Course.saved(id,a)==a,"save accepts shuffled orders")
			human.append_array(h)
			hybrid.append_array(a)
			duet.append_array(d)
		check(human[0] in Course.OPENERS,"simple first observation")
		check(human.all(func(k): return k=="emergency" or k in Course.VISUAL),"no AI-only tasks")
		check(duet.filter(func(k): return k in Course.VISUAL).size()==2,"five reading, two visual")
		for deck in [human,hybrid,duet]:
			for kind in deck:
				check(deck.count(kind)==1 and Course.TITLES.has(kind),"unique and playable")
		for i in 3: openings[i][[human,hybrid,duet][i][0]] = true
	check(openings[0].size()==3 and openings[1].size()==4 and openings[2].size()==12,"varied openings")
	check(Course.story(27,3,LOCAL,13)==["emergency"] and Course.story(29,3,[false,true],13).is_empty(),"guide compatibility")
	check(Course.saved(27,["face","dots"]).is_empty() and Course.saved(29,["unknown"]).is_empty(),"invalid save")
	var safe := Course.for_humans(["language","face","circuit","emergency"],1,3)
	check(safe[0]=="language" and safe[1]=="face" and safe[2] in Course.VISUAL and safe[2]!="face" and safe[3]=="emergency","switch to human midway")

func _clear_first(player_mode: int) -> void:
	app.mode = player_mode
	app.journey.select(1)
	app.launch(27)
	app.room.cleared = true
	app.complete()

func run() -> void:
	if "--verify" not in OS.get_cmdline_user_args():
		quit(2)
		return
	_check_draws()
	captures = "--capture" in OS.get_cmdline_user_args()
	var dir := OS.get_temp_dir().path_join("rabidora-draw-%d"%Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(dir)
	app = Campaign.instantiate()
	app.link._cloud.free()
	app.link._cloud = FakeCloud.new()
	app.save_file = dir.path_join("progress.cfg")
	root.add_child(app)
	app.library.enabled = false
	app.music.set_muted(true)
	app.verifying = false
	if captures:
		app.command("journey_map")
		await frames(24)
		await shot("Draw-01-map")
	_clear_first(0)
	await frames(35)
	await shot("Draw-01-clear")
	check(app.puzzle_pending>0 and app.journey.checkpoint==3 and app.puzzle_follows(),"saved between 01 and 02")
	if captures: await tap(KEY_ENTER)
	else: app._step_next()
	if not app.puzzle:
		push_error("No puzzle after 01")
		app.close_game(1)
		return
	var draw: int = app.story_draw
	var task: Dictionary = app.puzzle.task.duplicate(true)
	check(app.puzzle.mode=="pair" and app.course.size()==1 and app.puzzle_panel._skip.visible,"one skippable question")
	await frames(10)
	await shot("Draw-01-pair")
	await tap(KEY_ESCAPE)
	app.story_draw = 0
	app.pending_course = []
	app.puzzle_pending = 0
	app._load_progress()
	check(app.story_draw==draw and app.pending_course==Course.story(27,0,LOCAL,draw),"recover deal from disk")
	app.command("start")
	await frames(8)
	await shot("Draw-01-resume")
	app.command("play0")
	check(app.puzzle.task==task,"resume same layout")
	for i in app.puzzle.solution:
		await tap(KEY_D)
		await tap(KEY_RIGHT)
	await tap(KEY_E)
	await tap(KEY_ENTER)
	check(app.puzzle.phase=="won","pair agreement")
	await shot("Draw-01-won")
	await tap(KEY_ENTER)
	check(not app.puzzle and app.room.stage==3 and app.journey.level==2 and not app.puzzle_pending,"next is 02")
	_clear_first(1)
	app._step_next()
	if captures: await click(1120,42)
	else: app._puzzle_command("skip")
	check(not app.puzzle and app.room.stage==3 and not app.puzzle_pending,"skip into 02")
	_clear_first(3)
	app._step_next()
	check(app.course==["emergency"] and app.puzzle.mode=="watch","local guide after 01")
	app._finish_puzzle()
	check(app.room.stage==3 and not app.puzzle_pending,"spectator leaves save alone")
	app.verifying = true
	var profile := {"provider":"openrouter","key":"fixture","autonomous":true}
	check(app.link.apply_settings([profile,profile],false,47643,true).is_empty(),"direct models")
	_clear_first(3)
	app._step_next()
	var watch: int = app.watch_draw
	check(app.course==Course.story(27,3,BOTH,watch) and app.puzzle.consult,"duet draw")
	app._finish_puzzle()
	if captures:
		# Exercise a real rendered observation with two simulated external players.
		for candidate in range(1,257):
			if Course.story(29,3,BOTH,candidate)[0]=="cube":
				app.watch_draw = candidate
				break
		app.journey.select(3)
		app.launch(29)
		app.room.cleared = true
		app.complete()
		app._step_next()
		var cloud: FakeCloud = app.link._cloud
		for frame in 120:
			if cloud.responses.size()==2: break
			await process_frame
		check(app.course[0]=="cube" and app.puzzle.frames.size()==3,"duet receives three cube views")
		check(cloud.responses.size()==2 and cloud.responses.values().all(func(c): return c.visual_puzzle),"visual requests for both AIs")
		await shot("Draw-03-duet")
		app._finish_puzzle(false,true)
	app.mode = 1
	app.journey.select(3)
	app.launch(29)
	app.room.cleared = true
	app.complete()
	app._step_next()
	check(app.course==Course.story(29,1,BOTH,app.story_draw) and app.course.size()==3,"hybrid after 03")
	app._finish_puzzle(true)
	app.command("start")
	app.command("play0")
	check(app.course.all(func(k): return k in Course.VISUAL or k=="emergency"),"human resume filters text tasks")
	DirAccess.remove_absolute(app.save_file)
	DirAccess.remove_absolute(dir)
	print("Story puzzle draws: 256 seeds, all modes, save/resume, transitions. Errors: ",errors)
	app.close_game(int(errors>0))
