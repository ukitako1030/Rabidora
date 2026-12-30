extends SceneTree

var app
var captures := false
var errors := 0
var stage_ids := {}
const Campaign := preload("res://scenes/campaign.tscn")

func _initialize() -> void:
	call_deferred("run")

func check(ok:bool, why:String) -> void:
	if not ok:
		push_error("FAIL " + why)
		errors += 1

func frames(n:int) -> void:
	for i in n:
		await physics_frame

func tap(key:Key) -> void:
	for down in [true,false]:
		var e := InputEventKey.new()
		e.keycode = key
		e.physical_keycode = key
		e.pressed = down
		Input.parse_input_event(e)
		await process_frame
	await frames(3)

func click(x:float,y:float) -> void:
	for down in [true,false]:
		var e := InputEventMouseButton.new()
		e.position = root.get_final_transform() * Vector2(x,y)
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		Input.parse_input_event(e)
		await process_frame
	await frames(3)

func shot(label: String) -> void:
	if captures:
		var folder := "res://build/"
		if "--journey-views" in OS.get_cmdline_user_args():
			folder += "qa-v151/"
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(folder+label+".png")==OK,label)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--verify" not in args:
		quit(2)
		return
	captures = "--capture" in args
	app = Campaign.instantiate()
	root.add_child(app)
	await frames(25)
	check(app.page=="title","title")
	await shot("Title")
	await tap(KEY_ENTER)
	check(app.page=="modes","open modes")
	await frames(20)
	await shot("Modes")
	await tap(KEY_ENTER)
	check(app.page=="story","story")
	await frames(20)
	await shot("Prologue")
	await tap(KEY_ENTER)
	await frames(30)
	check(app.room!=null and app.mode==1,"begin with Luna")
	if not app.room:
		quit(1)
		return
	await shot("Stage01")
	await tap(KEY_ESCAPE)
	check(app.room.ui_paused,"pause")
	await shot("Pause")
	await tap(KEY_ENTER)
	check(not app.room.ui_paused,"continue")
	await tap(KEY_T)
	check(app.chat.visible,"chat")
	await shot("Chat")
	app.chat.text = "待って"
	await tap(KEY_ENTER)
	check(not app.chat.visible and app.pilot.held[1],"local wait")
	await tap(KEY_T)
	app.chat.text = "進んで"
	await tap(KEY_ENTER)
	check(not app.chat.visible and not app.pilot.held[1],"local guide")
	await tap(KEY_R)
	await tap(KEY_F3)
	await frames(3)
	await shot("Diagnostics")
	await tap(KEY_F3)
	await tap(KEY_ESCAPE)
	await click(611,773)
	check(app.page=="select" and app.journey.active and app.menu.regions.has("j12"),"story map with mouse")
	await frames(20)
	await shot("Select")
	await tap(KEY_ESCAPE)
	await frames(20)
	await click(352,739)
	check(app.page=="settings","settings with mouse")
	await frames(20)
	await shot("Options")
	await click(1402,858)
	check(app.link.is_open(),"link")
	await frames(15)
	await shot("Link")
	app.link.close_settings()
	await tap(KEY_ESCAPE)
	if captures:
		for stage in [2,3,4,5,6,7,8,9,10,11]:
			app.mode=0
			app.launch(stage)
			await frames(26)
			await shot("Stage%02d"%stage)
			if stage in [5,6,9,11]:
				app.room.command("watch")
				await frames(145)
				await shot("Action%02d"%stage)
		app.show_page("end")
		await frames(25)
		await shot("Ending")
	if "--full" in args:
		app.show_page("title")
		await frames(5)
		await tap(KEY_F2)
		var n := 0
		for tick in 105000:
			await physics_frame
			if app.page=="end": break
			if app.room==null: continue
			var step: int = app.room.stage
			if not step in stage_ids:
				stage_ids[step]=true
				print("entered ",step)
			if app.room.cleared and n!=step:
				n=step
				check(app.room.attempts==0,"falls %s"%step)
		check(app.page=="end" and stage_ids.size()==app.Route.LAST_ROOM-5 and not stage_ids.has(12),"story reaches the ending without optional EX")
		check(app.finished.is_empty() and app.journey.completed.is_empty(),"watch must not modify completed list")
		await tap(KEY_ENTER)
		check(app.page=="title","title after ending")
	print("UI flow failures: ",errors)
	app.close_game(int(errors>0))
