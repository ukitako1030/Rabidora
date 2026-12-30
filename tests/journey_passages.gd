extends "res://tests/campaign_inputs.gd"
## Real keyboard actions, one local partner. Isolate an individual landing
## for retries, then enter the next room through an actual campaign clear.
const Campaign := preload("res://scenes/campaign.tscn")
const Walk := preload("res://scripts/partner_plan.gd")
var app
var capture := false
var shots := {}

func check(value: bool, label: String) -> void:
	if not value:
		failures += 1
		push_error(label)

func shot(label: String) -> void:
	if not capture or shots.has(label): return
	shots[label] = true
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.save_png("res://build/qa-v17/"+label+".png")==OK,label)

func _run() -> void:
	if "--verify" not in OS.get_cmdline_user_args():
		quit(2)
		return
	capture = "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless"
	if capture: DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/qa-v17"))
	app = Campaign.instantiate()
	root.add_child(app)
	app.muted = true
	app.speech = false
	await _handoff(1,Vector2.RIGHT)
	await _handoff(4,Vector2.LEFT)
	await _handoff(34,Vector2.UP)
	for kind in ["relay","switchlift","surge","pursuit"]:
		for i in 2:
			await _cross(kind,i,i==0 and kind!="pursuit")
			if kind!="pursuit" and not capture: await _cross(kind,i,i==1)
	print("Passage failures: ",failures)
	app.close_game(int(failures>0))

func _handoff(id: int, direction: Vector2) -> void:
	app.mode = 1
	app.journey.select(app.Route.level_of(id))
	app.launch(id)
	var g = app.room
	var alone := 0
	var moving := false
	var next: int = app.Route.next_room(id)
	axis_error = [Vector2.ZERO,Vector2.ZERO]
	for f in 4000:
		await physics_frame
		await process_frame
		if app.current_stage==next:
			if not app.busy: break
			moving = true
			check(app.room.elapsed==0,"physics during pan")
			if absf(app.room.camera.offset.length()*app.room.camera.zoom.x-Vector2(836,470).dot(direction.abs()))<45:
				await shot("pan%d"%id)
			continue
		if g.cleared: continue
		var a: Dictionary = g._guide(0,{})
		if id==1 and g.door>=1 and g.players[0].position.x>1345:
			if alone<45:
				a = Walk.STILL
				if g.at_exit(g.players[1]): alone+=1
				if alone==22: await shot("one")
			else: a = Walk._go(g.players[0],1648.0)
		_apply_keys(0,a)
		Input.flush_buffered_events()
	_release_keys()
	check(app.current_stage==next and not app.busy,"advance %d"%id)
	check(id!=1 or alone==45,"one actor cannot advance")
	check(not capture or moving,"visible scroll %d"%id)
	check(app.room.hud.visible and app.room.camera.offset==Vector2.ZERO and app.room.is_physics_processing(),"resume %d"%id)
	print("Handoff ",id," -> ",app.current_stage," pan=",moving)

func _cross(kind: String,i: int,support: bool) -> void:
	var id := 29 if kind=="relay" else 38
	app.mode = i+1
	app.journey.select(app.Route.level_of(id))
	app.launch(id)
	var g = app.room
	var k: int = g.course.find(kind)
	g.stretch = k
	var d: Dictionary = g.here()
	for who in 2: g.players[who].spawn(Vector2(d.x+110+80*who,676))
	g._light_controls()
	g._camera_step(1.0)
	g.message_left = 0
	axis_error = [Vector2.ZERO,Vector2.ZERO]
	if kind!="pursuit":
		app.chat_id = 1-i
		app._quick_choices()
		check("レバーお願い" in app.quick_lines and "先に渡って" in app.quick_lines,"choices")
		app._send_words(1-i,"先に渡って" if support else "レバーお願い")
		check(d.get("requested",-1)==(i if support else 1-i),"accepted role")
	var lift_hold := 0
	var retry: bool = not support and kind!="switchlift"
	for frame in 1450:
		await physics_frame
		await process_frame
		if g.stretch>k: break
		var action: Dictionary = g._guide(i,{})
		if retry and g.attempts==0 and g._slot(i,d)==2:
			action = Walk.STILL
		if support and kind=="switchlift" and g.aboard(1-i,d.order[2]) and lift_hold<60:
			action = Walk.STILL
			lift_hold+=1
			check(not d.rider,"Rider cannot lift themselves")
			if lift_hold==30: await shot("lift")
		if d.remaining>0 and d.remaining<1.12: await shot(kind)
		if d.remaining>0 and d.remaining<d.window-1.1: await shot(kind+"-run")
		_apply_keys(i,action)
		Input.flush_buffered_events()
	_release_keys()
	check(g.stretch>k,"%s stalled at %s"%[kind,g.objective()])
	check(g.attempts==int(retry),"recovery %s %d actual %d"%[kind,i,g.attempts])
	check(kind=="pursuit" or d.holder==(i if support else 1-i),"holder %s %d"%[kind,i])
	check(not support or kind!="switchlift" or lift_hold==60,"hold the lift")
	print(kind," player=",i," holder=",d.holder," falls=",g.attempts," next=",g.stretch>k)
