extends SceneTree
# Reproducible native Godot spectator playthrough for recordings.
const Scene := preload("res://scenes/campaign.tscn")

func _initialize() -> void:
	call_deferred("run")

func wait_frames(n: int) -> void:
	for tick in n:
		await process_frame

func run() -> void:
	if "--verify" not in OS.get_cmdline_user_args():
		quit(1)
		return
	var app = Scene.instantiate()
	root.add_child(app)
	await wait_frames(90)
	app.command("select")
	await wait_frames(64)
	app.command("s1")
	app.menu.focus_key = "play3"
	await wait_frames(54)
	app.mode = 3
	app.show_page("story")
	await wait_frames(108)
	app.show_keys = false
	app.launch(1)
	var last := 0
	var count := 0
	while app.page=="game" and count<5200:
		await process_frame
		count+=1
		if app.current_stage!=last:
			last = app.current_stage
			print("Stage ",last," at ", snappedf((316+count)/30.0,0.01))
	var ok: bool = app.page=="end" and last==11
	print("Recording complete ",ok)
	await wait_frames(148)
	app.close_game(int(not ok))
