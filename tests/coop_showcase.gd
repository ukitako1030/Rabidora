extends "res://tests/campaign_inputs.gd"
## Record the approach, puzzle and playable exit in an isolated campaign.
## Run with --fixed-fps 60 --write-movie ... --script tests/coop_showcase.gd
## -- --verify --story=5 (also 7, 12 or 12 --duo for the spectator take).
const Campaign := preload("res://scenes/campaign.tscn")
const Pairs := preload("res://scripts/journey/power_pairs.gd")
const STILL := preload("res://scripts/partner_plan.gd").STILL
var app
var tick := 0
var trace := 0

func mark(line: String) -> void:
	print("%05d  %6.2fs  %s" % [tick, tick / 60.0, line])

func advance() -> void:
	await physics_frame
	await process_frame
	tick += 1
	for e in app.room.event_log:
		if e.seq > trace:
			trace = e.seq
			mark(e.event)

func hold(count: int) -> void:
	_release_keys()
	for n in count: await advance()

func ask(phrase: String) -> void:
	_release_keys()
	_set_key(KEY_T,true)
	Input.flush_buffered_events()
	await advance()
	_set_key(KEY_T,false)
	Input.flush_buffered_events()
	mark("open chat")
	var index: int = app.quick_lines.find(phrase)
	if not app.chat.visible or index<0:
		push_error("Prompt not found: "+phrase)
		app.close_game(1)
		return
	await hold(47)
	app._chat_action("phrase_%d"%index)
	mark("select "+phrase)
	await hold(101)
	app._chat_action("chat_send")
	mark("send "+app.dialogue.back().text)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var stage := 0
	for arg in args:
		if arg.begins_with("--story="): stage=int(arg.trim_prefix("--story="))
	if "--verify" not in args or stage not in [5,7,12]:
		quit(2)
		return
	app = Campaign.instantiate()
	root.add_child(app)
	app.freeze_after_clear = true
	app.muted = false
	app.speech = false
	app.show_keys = false
	app.close_up = false
	app.sfx_level = 68
	app.bgm_level = 70
	var watch := "--duo" in args
	app.journey.select(stage)
	app.mode = 3 if watch else 0 if stage==12 else 1
	app.launch({5:31,7:20,12:38}[stage])
	var g = app.room
	if stage==7:
		g.signal_seed = 7207
		g.radio.seed = g.signal_seed
		g._new_packet()
		mark("first code "+str(g.packet))
	else:
		# The shot begins one full traversal before the puzzle, on the safe dock.
		g.signal_seed = 509 if stage==5 else 1208
		g.stretch = g.course.size()-2
		for i in 2: g.players[i].spawn(Vector2(g.here().x+110+80*i,676))
		g._light_controls()
		g._camera_step(1.0)
		g.message_left = 0
	var consulted := false
	var solved := false
	for frame in 3000:
		await advance()
		if g.cleared: break
		if stage==7:
			if g.phase=="memory" and g.memory_actor()==0 and not consulted:
				mark("history "+str(g.input_history))
				await hold(119)
				await ask("記録を読んで")
				await hold(124)
				consulted = true
		elif g.power_gate and not solved:
			_release_keys()
			mark("power board "+str(g.power_gate.board))
			if not watch: await power(g,stage==5)
			solved = true
			continue
		for i in 2:
			if not g.is_auto(i): _apply_keys(i,g._guide(i,{}))
		Input.flush_buffered_events()
	_release_keys()
	await hold(80)
	var ok: bool = g.cleared and not g.attempts and (consulted if stage==7 else solved)
	mark("end %s falls=%d" % [ok,g.attempts])
	app.close_game(int(not ok))

func power(g, solo: bool) -> void:
	var b: Dictionary = g.power_gate.board
	var right := Vector2i(-1,-1)
	for pair in Pairs.solutions(b):
		if (b.volts[0][pair.x]<b.volts[1][pair.y])==solo: right=pair
	mark("solution "+str(right))
	await hold(156)
	if solo:
		await ask("下の道で計算して")
		await hold(151)
	else:
		for x in b.volts[0].size():
			for y in b.volts[1].size():
				if b.volts[0][x]+b.volts[1][y]==b.target and b.heat[0][x]+b.heat[1][y]>b.limit:
					mark("warm pair "+str(Vector2i(x,y)))
					await select_pair(g,Vector2i(x,y))
					await hold(172)
	await select_pair(g,right)
	await hold(24)

func select_pair(g, pair: Vector2i) -> void:
	for i in 2:
		if g.is_auto(i): continue
		var delta: int = pair[i]-g.power_gate.selected[i]
		for n in absi(delta):
			_apply_keys(i,{"axis":signi(delta),"jump":false,"use":false})
			Input.flush_buffered_events()
			await advance()
			await hold(11)
		await hold(9)
		_apply_keys(i,{"axis":0.0,"jump":false,"use":true})
		Input.flush_buffered_events()
		await advance()
		await hold(11)
