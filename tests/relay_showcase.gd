extends SceneTree
## Capture from the actual campaign with simulated inputs, without touching a save.
const Scene := preload("res://scenes/campaign.tscn")
var app
var captures := {}
var stills := false
var errors := 0
var frames := 0

func _initialize() -> void:
	run.call_deferred()

func shot(tag: String) -> void:
	if captures.has(tag):
		return
	captures[tag] = true
	print("Frame ",frames,"  ",tag,"   ",snappedf(app.room.elapsed,0.01) if app.room else 0)
	if stills:
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png("res://build/Relay-"+tag+".png") != OK:
			errors += 1

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--verify" not in args or DisplayServer.get_name()=="headless":
		quit(2)
		return
	stills = "--capture" in args
	app = Scene.instantiate()
	root.add_child(app)
	app.freeze_after_clear = true
	app.show_keys = "--hints" in args
	app.close_up = false
	var stages := [17,18,19,20,21,22]
	if "--short" in args:
		stages = [17,19,21,22]
	if "--boss" in args:
		stages = [22]
	for n in stages:
		app.mode = 3
		app.launch(n)
		var g = app.room
		print("Launch ",n," frame ",frames)
		var hold := 0
		for tick in 1150:
			await process_frame
			frames += 1
			if g.cleared:
				hold+=1
				if hold == (9 if stills else 18):
					await shot(str(n)+"-clear")
				if hold > (12 if stills else 61):
					break
				continue
			if g.elapsed > 0.6:
				await shot(str(n)+"-start")
			for actor in g.players:
				if actor.form and actor.form_clock>0.62:
					await shot(str(n)+"-form"+str(actor.who))
			if g.phase=="input" and g.signal_age>0.72:
				await shot(str(n)+"-send"+str(g.cycle))
			if g.phase=="input" and g.presses.size() >= 2:
				await shot(str(n)+"-input")
			if g.phase=="exit" and g.door>=1.0:
				await shot(str(n)+"-restored")
			if n==18 and g.decks.elevator.y < 552:
				await shot("18-lift")
			if n == 22:
				var s = g.sentinel
				if s.attack!="" and s.countdown>0 and s.countdown<0.54:
					await shot("aim-"+str(s.part))
				if s.attack!="" and s.countdown<0:
					await shot("fire-"+str(s.part))
				if s.part==2 and s.shot>=1 and s.attack=="":
					await shot("22-cross")
			if g.link_fill>0.42:
				await shot(str(n)+"-link")
			if g.link_age>0.32:
				await shot(str(n)+"-duo")
			if g.link_age>0.65:
				await shot(str(n)+"-repair")
		if not g.cleared or g.attempts!=0:
			errors += 1
		print("End ",n," frame ",frames," attempts ",g.attempts," clear ",g.cleared)
	print("Relay showcase failures: ", errors)
	app.close_game(int(errors>0))
