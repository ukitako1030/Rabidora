extends SceneTree

const Campaign := preload("res://scenes/campaign.tscn")

func _initialize() -> void:
	run.call_deferred()

func hold(count: int) -> void:
	for frame in count:
		await process_frame

func run() -> void:
	if not "--verify" in OS.get_cmdline_user_args():
		quit(2)
		return
	var app=Campaign.instantiate()
	root.add_child(app)
	app.menu.focus_key="ex_map"
	await hold(52)
	app.command("ex_map")
	await hold(64)
	app.mode=3
	app.show_keys=false
	app.freeze_after_clear=true
	app.launch(12)
	for stage in range(12,17):
		print("EX start ", stage, " / ", Engine.get_process_frames())
		for frame in 950:
			await process_frame
			if app.completed: break
		if not app.completed or app.room.attempts>0:
			push_error("EX failed")
			app.close_game(1)
			return
		await hold(42)
		app._step_next()
		await hold(2)
	await hold(104)
	print("EX spectator capture, ending = ",app.page)
	app.close_game(0 if app.page=="end" else 1)
