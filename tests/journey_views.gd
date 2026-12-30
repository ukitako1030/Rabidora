extends "res://tests/flow.gd"

func snap(name_: String) -> void:
	await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	check(picture.save_png("res://build/qa-v151/"+name_+".png")==OK,name_)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not "--verify" in args or DisplayServer.get_name()=="headless":
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/qa-v151"))
	app = Campaign.instantiate()
	root.add_child(app)
	app.freeze_after_clear = true
	await frames(24)
	if "--menus" in args:
		await snap("title")
		await click(332,585)
		await frames(24)
		check(app.journey.active and app.menu.regions.has("j12"),"journey list")
		await snap("map")
		for level in [1,2,3,5,7,9,11]:
			app.journey.completed[str(level)] = true
			app.journey.best[str(level)] = 83.21
			app.journey.collected[str(app.Route.ROOMS[level][0])] = true
		app.journey.checkpoint = 8
		await frames(6)
		await snap("map-progress")
		app.journey.completed.clear()
		app.journey.collected.clear()
		app.journey.best.clear()
		app.journey.checkpoint = 0
		await tap(KEY_TAB)
		await frames(24)
		await snap("ex")
		await tap(KEY_TAB)
		await tap(KEY_RIGHT)
		await tap(KEY_RIGHT)
		await tap(KEY_ENTER)
		await frames(22)
		check(app.page=="modes" and app.selected==5,"wind selected")
		await snap("modes")
		await tap(KEY_ENTER)
		await frames(22)
		await tap(KEY_F1)
		await snap("hint")
		await tap(KEY_ESCAPE)
		await snap("pause")
	for arg in args:
		if not arg.begins_with("--view="):continue
		var scene := arg.trim_prefix("--view=").split(",")
		var id := int(scene[0])
		app.mode = 3
		app.journey.select(app.Route.level_of(id))
		app.launch(id)
		var last := 0
		for f in scene.slice(1):
			await frames(maxi(1,int(f)-last))
			last = int(f)
			print("Capture ",id,"/",last," ",app.room.objective()," ",app.room.players[0].position," ",app.room.players[1].position)
			await snap("v%d-%d"%[id,last])
	app.close_game(int(errors>0))
