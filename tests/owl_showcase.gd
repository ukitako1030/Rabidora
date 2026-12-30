extends SceneTree
## Native, save-free visual check. --capture writes stills, --write-movie records at 30 fps.
const Scene := preload("res://scenes/campaign.tscn")
const Actor := preload("res://scripts/partner.gd")
var app
var stills := false
var errors := 0
var frames := 0

func _initialize() -> void:
	run.call_deferred()

func wait_frames(n: int) -> void:
	for tick in n:
		await process_frame
		frames += 1

func check(ok: bool, description: String) -> void:
	if not ok:
		errors += 1
		push_error("FAIL "+description)

func shot(label: String) -> void:
	print("Frame ",frames," ",label)
	if stills:
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png("res://build/Owl"+label+".png")==OK,label)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--verify" not in args or DisplayServer.get_name()=="headless":
		quit(2)
		return
	stills = "--capture" in args
	app = Scene.instantiate()
	root.add_child(app)
	app.freeze_after_clear = true
	app.show_keys = false
	app.close_up = true
	if stills:
		app.command("select")
		await wait_frames(14)
		await shot("Select")
		app.shards = {"6": true, "9": true, "16": true}
		await wait_frames(2)
		await shot("Shards")
		app.command("ex_map")
		await wait_frames(14)
		await shot("Extra")
		app.shards.clear()
		app.command("back")
	app.command("settings")
	app.command("sound")
	app.command("listen_6")
	await wait_frames(26)
	await shot("Cover")
	await wait_frames(4 if stills else 49)
	if stills:
		app.command("effects")
		app.command("listen_7")
		await wait_frames(6)
		await shot("Wings")
		await wait_frames(12)
		await shot("WingsOpen")
	app.command("back")
	for n in ([6,9,16] if stills else [6,9]):
		app.mode = 3
		app.launch(n)
		var owl = app.room.players[1]
		var captured := {}
		var reverted := false
		var until := 5.45 if n==6 else 6.68
		for tick in 360:
			if app.room.elapsed >= until:
				break
			await wait_frames(1)
			if not owl.form:
				if not captured.is_empty():
					reverted = true
				continue
			check(owl.sprite.texture==Actor.OWL, "owl texture on stage %d"%n)
			if owl.grounded or owl.form_clock < 0.54:
				continue
			var frame := Actor.OWL_CELLS.find(owl.sprite.region_rect)
			if not captured.has(frame):
				captured[frame] = true
				await shot("%02d_%d"%[n,frame])
		check(captured.has(1) and captured.has(2) and captured.has(3),"three wing poses in %d"%n)
		check(reverted and app.room.attempts==0,"return to normal in %d"%n)
		print("End stage ",n," frame ",frames)
	print("Owl showcase failures: ",errors)
	app.close_game(int(errors>0))
