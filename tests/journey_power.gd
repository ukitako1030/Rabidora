extends "res://tests/campaign_inputs.gd"
## Bring both players to the preceding safe landing. From there use only
## recorded gameplay inputs and the real campaign's partner command route.
const Campaign := preload("res://scenes/campaign.tscn")
const Pairs := preload("res://scripts/journey/power_pairs.gd")
const STILL := preload("res://scripts/partner_plan.gd").STILL
var app
var capture := false
var shots := {}

func check(ok: bool,label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func photo(label: String) -> void:
	if not capture or shots.has(label): return
	shots[label] = true
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	check(img.save_png("res://build/qa-v18/"+label+".png")==OK,label)

func _run() -> void:
	if not "--verify" in OS.get_cmdline_user_args():
		quit(2)
		return
	capture = "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless"
	if capture: DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/qa-v18"))
	app = Campaign.instantiate()
	root.add_child(app)
	app.muted = true
	app.speech = false
	app.freeze_after_clear = true
	for mode in [1,2]:
		await _readout(mode)
	for id in [31,38]:
		for mode in ([0,1,3] if capture else [0,1,2,3]):
			await _puzzle(id,mode,false)
			if mode!=3 and not capture: await _puzzle(id,mode,true)
		await _legacy(id)
	print("Campaign puzzle failures: ",failures)
	app.close_game(int(failures>0))

func _readout(mode: int) -> void:
	app.journey.select(7)
	app.mode = mode
	app.launch(20)
	var g = app.room
	var actor := mode-1
	var asked := false
	axis_error = [Vector2.ZERO,Vector2.ZERO]
	for frame in 2100:
		await physics_frame
		await process_frame
		if g.cleared: break
		if not asked and g.phase=="memory" and g.memory_actor()==actor and g.memory_age>1.4:
			_release_keys()
			var expected: String = g.journey_readout("記録を読んで")
			_set_key(KEY_T,true)
			Input.flush_buffered_events()
			await process_frame
			_set_key(KEY_T,false)
			Input.flush_buffered_events()
			check(app.chat.visible and "記録を読んで" in app.quick_lines,"memory chat is reachable")
			if not app.chat.visible: break
			app._chat_action("phrase_%d"%app.quick_lines.find("記録を読んで"))
			await photo("chat20")
			app._chat_action("chat_send")
			await physics_frame
			check(not app.chat.visible and app.dialogue.back().text==expected and
				g.memory_actor()==actor,"partner explains but leaves the decision to the player")
			await photo("readout20-%d"%actor)
			asked = true
		_apply_keys(actor,g._guide(actor,{}))
		Input.flush_buffered_events()
	_release_keys()
	check(asked and g.cleared and g.mistakes==0,"readout and clear as player %d"%actor)

func _launch(id: int,mode: int,old: bool):
	app.journey.select(app.Route.level_of(id))
	app.mode = mode
	app.launch(id)
	var g = app.room
	g.before_puzzles = old
	g.stretch = g.course.size()-2
	var d: Dictionary = g.here()
	for key in d.switches: g.devices[key].on=true
	if d.kind=="pursuit":
		d.rider=true
		g._enable(d.order[2],true)
		g.rest=[4,4]
	for i in 2: g.players[i].spawn(Vector2(d.x+g.LENGTH+96+110*i,676))
	g._camera_step(1.0)
	g.message_left = 0
	axis_error = [Vector2.ZERO,Vector2.ZERO]
	for f in 26:
		await physics_frame
		await process_frame
	return g

func _legacy(id: int) -> void:
	var g = await _launch(id,0,true)
	check(g.stretch==g.course.size()-1 and not g.power_gate,"No lock on old replays")

func _choose(g, pair: Vector2i) -> void:
	var before: int = g.power_gate.attempts
	for f in 75:
		await physics_frame
		await process_frame
		if not g.power_gate or g.power_gate.finish>0: break
		for i in 2:
			if not g.is_auto(i):
				var action: Dictionary = g.power_gate.task(i,pair[i])
				_apply_keys(i,STILL if action.has("finished") else action)
		Input.flush_buffered_events()
		if g.power_gate.attempts>before: break
	_release_keys()

func _puzzle(id: int,mode: int,upper: bool) -> void:
	var g = await _launch(id,mode,false)
	var gate = g.power_gate
	if gate==null:
		check(false,"missing puzzle")
		return
	var b: Dictionary = gate.board
	var state: Dictionary = app.snapshot().crossing.power
	check(not state.has("solutions") and state.target==b.target,"Question is public without solution")
	var answer := Vector2i(-1,-1)
	for pair in Pairs.solutions(state):
		if (state.volts[0][pair.x]>state.volts[1][pair.y])==upper: answer=pair
	check(answer.x>=0,"route exists")
	if mode==0:
		await photo("power%d"%id)
		var wrong := Vector2i.ZERO
		if b.limit:
			for x in b.volts[0].size():
				for y in b.volts[1].size():
					if b.volts[0][x]+b.volts[1][y]==b.target and b.heat[0][x]+b.heat[1][y]>b.limit:
						wrong=Vector2i(x,y)
		var job := {"target":"power_%d"%wrong.x}
		g.journey_step(0,job)
		await _choose(g,wrong)
		check(g.journey_step(0,job).get("error")=="power_rejected","failed task cannot repeat stale choice")
		check(gate.error and gate.finish==0 and g.attempts==0 and gate.attempts==1,"retry in place")
		if b.limit: check("熱" in gate.feedback,"overload feedback")
		await photo("retry%d"%id)
		for f in 20: await physics_frame
		await _choose(g,answer)
	elif mode in [1,2]:
		for f in 90: await physics_frame
		check(not gate.locked[0] and not gate.locked[1] and gate.finish==0,"AI awaits human")
		var partner := 2-mode
		app._open_chat()
		check("上の道で計算して" in app.quick_lines and "下の道で計算して" in app.quick_lines,"chat routes")
		await photo("chat%d"%id)
		app._chat_action("phrase_1" if upper else "phrase_0")
		app._chat_action("chat_send")
		for f in 63: await physics_frame
		check(gate.locked[partner],"AI picks one bank")
		app._send_words(partner,"上の道で計算して" if upper else "下の道で計算して")
		for f in 62: await physics_frame
		check(gate.locked[partner] and gate.selected[partner]==answer[partner],"revise AI route")
		await photo("help%d"%id)
		await _choose(g,answer)
	else:
		for f in 74: await physics_frame
		await photo("cast%d"%id)
	for f in 200:
		await physics_frame
		if gate.finish>0: await photo("solved%d"%id)
		if not g.power_gate: break
	var route := "high" if upper or mode==3 else "low"
	check(not g.power_gate and g.here().get("route","")==route,"route %s %d %d"%[route,id,mode])
	for f in 1000:
		await physics_frame
		await process_frame
		if g.cleared: break
		if f==214: await photo("bridge%d"%id)
		for i in 2:
			if not g.is_auto(i): _apply_keys(i,g._guide(i,{}))
		Input.flush_buffered_events()
	_release_keys()
	check(g.cleared and g.attempts==0,"cross %d mode %d %s"%[id,mode,route])
	print(id," mode=",mode," ",route," clear=",g.cleared," falls=",g.attempts)
