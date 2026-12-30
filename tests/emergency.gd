extends "res://tests/flow.gd"

const Board := preload("res://scripts/puzzles/emergency.gd")

func check_boards() -> void:
	for layout in range(1,501):
		var b := Board.new()
		b.setup(layout,1,[false,true],false)
		var good := 0
		var connected := 0
		var matches := 0
		for c in b.cells:
			good += int(b._valid_meter(c))
			connected += int(c.ok)
			matches += int(c.ok and b._valid_meter(c))
		check(good==3 and connected==3 and matches==1,"unique solution %d"%layout)
		check(b.reserve(1,{"cmd":"reserve","choice":"F"}).ok,"reserve")
		check(not b.reserve(1,{"cmd":"reserve","choice":"B"}).ok,"no second answer")
		check(b.view().picks[1]==-1 and not b.observation().has("solution"),"sealed")
		b.asked = true
		check(b.view().picks[1]==-1 and b.view().can_reveal,"missing hints do not spoil answer")
		b.reveal = true
		check(b.view().picks[1]==5,"second request reveals answer")
	var watch := Board.new()
	watch.setup(7,3,[true,true],false)
	for slot in 2: watch.reserve(slot,{"cmd":"reserve","choice":"B"})
	watch.advance(7.99)
	check(watch.view().picks==[-1,-1],"no premature disclosure")
	watch.advance(0.02)
	check(watch.view().picks==[1,1],"public reveal")
	var raw := Board.new()
	raw.setup(12,3,[false,false],false)
	raw.advance(60.0)
	check(raw.ready==[false,false] and raw.view().picks==[-1,-1],"no unassisted guide")
	var disagreed := Board.new()
	disagreed.setup(13,3,[true,true],false)
	for n in 3:
		for slot in 2:
			var chosen: int = (disagreed.solution+slot+1)%6
			disagreed.reserve(slot,{"cmd":"reserve","choice":Board.IDS[chosen]})
		disagreed.advance(8.0)
		check(disagreed.phase=="wrong" and disagreed.reason.begins_with(Board.IDS[(disagreed.solution+1+n%2)%6]),"alternate choice")
		check(disagreed.advance(4.0)==("stop" if n==2 else "retry"),"retry cap")
		disagreed.retry()

func run() -> void:
	if "--verify" not in OS.get_cmdline_user_args():
		quit(2)
		return
	check_boards()
	captures = "--capture" in OS.get_cmdline_user_args()
	app = Campaign.instantiate()
	root.add_child(app)
	app.muted = true
	app.music.set_muted(true)
	await frames(12)
	await click(342,592)
	await frames(24)
	await shot("Emergency-Map")
	await click(866,860)
	await frames(5)
	await click(444,748)
	check(app.puzzle_entry=="quiz" and app.quiz_topic=="emergency","map practice")
	await tap(KEY_ENTER)
	if not app.puzzle:
		push_error("Missing puzzle")
		quit(1)
		return
	await shot("Emergency-Offline")
	await click(346,307)
	check(app.puzzle_panel._zoom==0,"enlarge diagram")
	var bad: int = (app.puzzle.solution+1)%6
	await click(200+319*(bad%3),352+224*(bad/3))
	await click(1460,847)
	check(app.puzzle.phase=="wrong","mouse wrong")
	await shot("Emergency-Wrong")
	await tap(KEY_ENTER)
	for i in app.puzzle.solution: await tap(KEY_RIGHT)
	await tap(KEY_ENTER)
	check(app.puzzle.phase=="won","keyboard win")
	await shot("Emergency-Won")
	await tap(KEY_ENTER)
	check(app.page=="puzzles" and not app.journey.checkpoint,"practice leaves story unchanged")
	app.command("emergency")
	app.command("play0")
	await tap(KEY_D)
	await tap(KEY_E)
	await tap(KEY_ENTER)
	check(app.puzzle.phase=="play" and not app.puzzle.locked.has(true),"pair disagreement")
	await shot("Emergency-Pair")
	for i in posmod(app.puzzle.solution-1,6): await tap(KEY_D)
	for i in app.puzzle.solution: await tap(KEY_RIGHT)
	await tap(KEY_E)
	await tap(KEY_ENTER)
	check(app.puzzle.phase=="won","both agree")
	await tap(KEY_ESCAPE)
	check(app.page=="puzzles","back to puzzle list")
	app.command("journey_map")
	app.command("emergency")
	app.command("play3")
	await frames(12)
	check(app.puzzle.mode=="watch","watch")
	await shot("Emergency-Watch")
	await frames(880)
	check(not app.puzzle and not app.journey.checkpoint,"local watch auto completion")
	app.command("emergency")
	app.command("play2")
	app.puzzle = Board.new()
	app.puzzle.setup(913,2,[true,false],false)
	var candidates := ""
	for i in 6:
		if app.puzzle._valid_meter(app.puzzle.cells[i]): candidates += Board.IDS[i]
	var choice := Board.IDS[app.puzzle.solution]
	check(app.submit(0,{"cmd":"reserve","choice":choice,"candidates":candidates}).ok,"partner reserve")
	await frames(5)
	await shot("Emergency-Hybrid")
	await tap(KEY_J)
	check(app.puzzle.view().lines==app.puzzle.japanese and app.puzzle.observation().lines!=app.puzzle.japanese,"local translation only")
	await tap(KEY_J)
	await tap(KEY_T)
	check(app.puzzle.view().can_reveal and app.puzzle.view().picks[0]==-1,"candidate hint first")
	await shot("Emergency-Hint")
	await tap(KEY_T)
	check(app.puzzle.view().picks[0]==app.puzzle.solution,"T reveals")
	await tap(KEY_ESCAPE)
	var dir := OS.get_temp_dir().path_join("rabidora-emergency-%d"%Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(dir)
	app.save_file = dir.path_join("progress.cfg")
	app.library.enabled = false
	app.verifying = false
	app.journey.select(3)
	app.launch(29)
	app.room.cleared = true
	app.complete()
	# Simulate a pre-shuffle save, including the exact order that must resume.
	app.pending_course = ["emergency","shadow"]
	app._store()
	app._step_next()
	var old_layout: Array = app.puzzle.cells.duplicate(true)
	check(app.puzzle_pending>0,"intermission saved")
	await tap(KEY_ESCAPE)
	app.puzzle_pending = 0
	app._load_progress()
	app.command("start")
	app.command("play1")
	check(app.puzzle!=null and app.puzzle.cells==old_layout,"resume same puzzle")
	for i in app.puzzle.solution: await tap(KEY_D)
	await tap(KEY_ENTER)
	await tap(KEY_ENTER)
	check(app.course_index==1 and app.puzzle.kind=="shadow","second intermission question")
	app._puzzle_command("adventure")
	check(app.puzzle==null and app.room.stage==7 and app.puzzle_pending==0,"continue into 04")
	app._load_progress()
	check(app.puzzle_pending==0 and app.journey.checkpoint==7,"consumed exactly once")
	app.command("title")
	app.command("resume_journey")
	app.command("play1")
	check(not app.puzzle and app.room.stage==7,"no extra puzzle after restarting")
	app.verifying = true
	DirAccess.remove_absolute(app.save_file)
	DirAccess.remove_absolute(dir)
	print("Emergency checks: 500 boards, pair, solo, watch, hybrid, save/resume, failures: ",errors)
	app.close_game(int(errors>0))
