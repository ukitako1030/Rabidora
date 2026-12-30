extends "res://tests/campaign_inputs.gd"
## Real controls -> section autosave -> replay menu -> new campaign instance -> Continue.
const Campaign := preload("res://scenes/campaign.tscn")
const Route := preload("res://scripts/journey/route.gd")
const Tape := preload("res://scripts/replay/tape.gd")
var folder := OS.get_temp_dir().path_join("rabidora-journey-"+Crypto.new().generate_random_bytes(12).hex_encode())
var app
var checks := 0

func _check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		push_error(detail)
		failures += 1

func _open() -> void:
	app = Campaign.instantiate()
	app.save_file = folder.path_join("progress.cfg")
	app.library.directory = folder
	root.add_child(app)
	app._load_progress()
	app.verifying = false
	app.freeze_after_clear = true
	app.muted = true
	app.speech = false
	app.narration.blocked = true

func _run() -> void:
	if not "--verify" in OS.get_cmdline_user_args() or DirAccess.make_dir_recursive_absolute(folder)!=OK:
		quit(2)
		return
	var seed := ConfigFile.new()
	seed.set_value("story","checkpoint",9)
	seed.set_value("story","best",{"8":14.5})
	seed.save(folder.path_join("progress.cfg"))
	_open()
	for level in range(1,18):
		var total := 0.0
		for n in Route.ROOMS[level]:
			if level==13: app.command("j13")
			else: app.command("resume_extra" if level>12 else "resume_journey")
			_check(app.selected==n and app.page=="modes","Resume section %d"%n)
			app.command("play0")
			_check((app.puzzle!=null)==(n in [3,7,19,23]),"Intermission before %d"%level)
			if app.puzzle:
				_check(app.puzzle_pending>0 and app.course.size()==(1 if n==3 else 2),"Saved set before %d"%level)
				for index in app.course.size():
					_check(app.course_index==index,"Puzzle cursor")
					for slot in 2:
						app.puzzle.select(slot,app.puzzle.solution)
						app.puzzle.confirm(slot)
					app._puzzle_command("confirm")
			if app.page=="story": app.command("begin")
			if app.room==null or app.room.stage!=n:
				_check(false,"Failed to start %d"%n)
				break
			axis_error = [Vector2.ZERO,Vector2.ZERO]
			for frame in (8400 if n>=Route.NEW_WINGS else MAX_FRAMES):
				await physics_frame
				await process_frame
				if app.completed: break
				var state: Dictionary = app.room.read_state()
				for i in 2:
					_apply_keys(i,app.room._guide(i,state))
				Input.flush_buffered_events()
			_release_keys()
			_check(app.completed and app.room.cleared and app.room.attempts==0,"Play %d: %s"%[n,app.room.objective()])
			if not app.completed: break
			total += app.room.play_time
			var last: bool = n==Route.ROOMS[level].back()
			var saved_id: String = app.library.saved_id
			var positions := [app.room.players[0].position,app.room.players[1].position]
			_check(not saved_id.is_empty() and app.saved,"Record %d"%n)
			_check(app.journey.completed.has(str(level))==last and is_equal_approx(app.success_time,total),"Section total %d"%n)
			var saved := FileAccess.get_file_as_bytes(app.save_file)
			app.command("records")
			var row: int = app.library.rows.find_custom(func(r): return r.id==saved_id)
			_check(row>=0 and app.library.rows[row].get("journey",false),"Story replay list %d"%n)
			if row<0: break
			app.command("view_%d"%row)
			_check(app.library.playing and app.room.stage==n and app.journey.active,"Load %d"%n)
			app.library.faster()
			for frame in (8400 if n>=Route.NEW_WINGS else MAX_FRAMES):
				await process_frame
				if app.library.ended: break
			_check(app.library.ended and app.library.matches and not app.library.failed,"Replay outcome %d"%n)
			for i in 2:
				var drift: float = positions[i].distance_to(app.room.players[i].position)
				if drift>0: print("Room ",n," actor ",i," replay drift ",drift," px")
				_check(drift<0.1,"Replay positions %d"%n)
			_check(saved==FileAccess.get_file_as_bytes(app.save_file),"Replay preserves save %d"%n)
			app.show_page("title")
			app.queue_free()
			await process_frame
			_open()
			_check(app.checkpoint==9 and app.best=={"8":14.5},"Practice save %d"%n)
			_check(app.journey.completed.has(str(level))==last,"Saved clear %d"%n)
			if last:
				_check(is_equal_approx(app.journey.best.get(str(level),0.0),total),"Saved timer %d"%n)
			print("Section ",n," saved and replayed, cumulative ",snappedf(total,0.01))
			runs += 1
	_check(app.journey.completed.size()==17 and app.journey.checkpoint==1 and app.journey.extra_checkpoint==12,"Both endings")
	_check(Tape.list_saved(folder).size()==15,"Shared recent replay limit")
	for row in Tape.list_saved(folder): Tape.delete_saved(row.id,folder)
	DirAccess.remove_absolute(app.save_file)
	DirAccess.remove_absolute(folder)
	print("Journey campaign: %d sections, %d checks, %d failed"%[runs,checks,failures])
	app.verifying = true
	app.close_game(int(failures>0))
