extends SceneTree
## Uses the real campaign, input plans, audio mixer and HUD. No save or microphone.
## Use --fixed-fps 30 --write-movie <file.avi> or --audio-driver Dummy for stills.
const Scene := preload("res://scenes/campaign.tscn")
var app
var stills := false
var seen := {}
var frame := 0
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, why: String) -> void:
	if not ok:
		push_error("FAIL "+why)
		errors += 1

func shot(label: String) -> void:
	if seen.has(label):
		return
	seen[label] = true
	print("Frame %d  %s" % [frame,label])
	if stills:
		await RenderingServer.frame_post_draw
		var texture := root.get_texture().get_image()
		check(texture.save_png("res://build/Fx"+label+".png")==OK, label)

func wait_frames(n: int) -> void:
	for i in n:
		await process_frame
		frame += 1

func run() -> void:
	if "--verify" not in OS.get_cmdline_user_args() or DisplayServer.get_name()=="headless":
		quit(2)
		return
	stills = "--capture" in OS.get_cmdline_user_args()
	app = Scene.instantiate()
	root.add_child(app)
	app.show_keys = false
	app.freeze_after_clear = true
	app.close_up = true
	await wait_frames(18 if stills else 104)
	if stills:
		app.command("settings")
		await wait_frames(21)
		await shot("Options")
		app.command("back")
		app.command("select")
		await wait_frames(18)
		await shot("Select")
	for n in ([4,5,8,12,9,3,6] if stills else [4,5,8,9,12]):
		print("Starting stage ",n," frame ",frame)
		app.mode = 3
		app.launch(n)
		var g = app.room
		var end_time: float = {4:12.5,5:5.2,8:9.8,12:12.8,9:7.95,3:4.3,6:6.2}[n]
		for tick in 600:
			await wait_frames(1)
			for p in g.effects.pulses:
				if p.age >= 0.145 and p.age < 0.24:
					await shot("%02d_%s_start"%[n,p.device.id])
				if p.age > 0.51 and p.age < 0.68:
					await shot("%02d_%s"%[n,p.device.id])
				if p.hold and p.age > 1.42:
					await shot("%02d_live"%n)
					check(g.audio._hum.playing,"current loop")
			var actor = g.players[0]
			if actor.form and actor.form_clock > 0.4:
				await shot("%02d_moon"%n)
			if actor.form and actor.form_clock > 1.20:
				await shot("%02d_duct"%n)
			if g.players[1].form and g.players[1].form_clock > 0.65:
				await shot("%02d_owl"%n)
			if g.cleared:
				await wait_frames(6 if stills else 58)
				break
			if g.elapsed > end_time:
				break
		check(g.attempts==0, "fall in stage %s"%n)
		check(app.music._decks[app.music._front].playing,"music on stage %s"%n)
		print("Finished ",n," at frame ",frame," play time ",g.elapsed)
	for tag in ["04_lock","04_cell","05_duct","08_live","08_terminal","12_drive","12_pilot"]:
		check(seen.has(tag),tag)
	print("Capture failures: ",errors)
	app.close_game(int(errors>0))
