extends "res://scripts/power_hall.gd"

const PartnerPlan := preload("res://scripts/partner_plan.gd")
var decks := {}
var devices := {}
var flags := {}
var starts := []
var exit := Vector2(1518, 600)
var cooldown := [0.0, 0.0]
var balance := 0.0
var car_time := 0.0
var rise := false
var charge_time := 0.0
var push := [false, false]
var ai_memory := [{}, {}]

func start_point(id: int) -> Vector2:
	return starts[id]

# All walkable/deforming geometry carries the same ID in the renderer, the
# physics scene and the machine-readable snapshot. Positions are in world px.
func _floor(id: String, left: float, right: float, y: float, style := "base", height := 26.0) -> void:
	var body := _deck(id, right - left, height)
	var shape: CollisionShape2D = body.get_child(0)
	if style in ["wall", "pipe", "box"]:
		shape.one_way_collision = false
	body.position = Vector2((left + right) / 2, y)
	decks[id] = {"id":id, "x":left, "y":y, "w":right-left, "h":height,
		"style":style, "enabled":true, "body":body, "shape":shape}

func _device(id: String, kind: String, x: float, y: float, who := -1) -> void:
	devices[id] = {"id":id, "kind":kind, "x":x, "y":y, "who":who, "on":false}

func _bridge_slot(left: float, right: float, y: float) -> void:
	_floor("span", left, right, y, "span")
	_enable("span", false)

func _gate(x: float, y: float, height: float) -> void:
	_floor("gate", x - 28, x + 28, y - height, "wall", height)

func _build_bodies() -> void:
	starts = [Vector2(118, 670), Vector2(215, 670)]
	match stage:
		1:
			_floor("start", -12, 1040, 678)
			_floor("west", 300, 533, 605, "step")
			_floor("east", 701, 935, 605, "step")
			_device("a", "pad", 416, 605)
			_device("b", "pad", 818, 605)
			_bridge_slot(925, 1330, 605)
			_floor("goal", 1327, 1684, 605)
			exit.y = 605
			signal_point = Vector2(620, 490)
		2, 10:
			starts = [Vector2(141, 551), Vector2(764, 551)]
			_floor("landing", -10, 269, 558)
			_floor("west", 267, 555, 558, "pan")
			_floor("east", 631, 919, 558, "pan")
			_floor("rescue", -10, 1004, 730, "lift")
			_floor("upper", 995, 1684 if stage == 2 else 1220, 340)
			_device("lock", "lever" if stage == 2 else "hack", 1105, 340, 1 if stage == 10 else -1)
			if stage == 10:
				_floor("ferry", 1215, 1375, 340, "car")
				_floor("goal", 1470, 1684, 340)
			exit = Vector2(1561, 340)
			signal_point = Vector2(951, 258)
		3:
			_floor("lower", -10, 967, 695)
			_floor("elevator", 516, 765, 668, "lift")
			_floor("upper", 788, 1243, 340, "step")
			_floor("goal", 1312, 1684, 695)
			_bridge_slot(951, 1330, 695)
			_device("cell", "power", 319, 695, 0)
			_device("lock", "lever", 1068, 340)
			exit.y = 695
			signal_point = Vector2(1175, 237)
		4:
			_floor("lower", -10, 1194, 695)
			_floor("step", 668, 915, 615, "step")
			_floor("high", 919, 1195, 536, "step")
			_gate(579, 695, 301)
			_device("lock", "hack", 404, 695, 1)
			_device("cell", "power", 1052, 536, 0)
			_bridge_slot(1180, 1420, 536)
			_floor("goal", 1407, 1682, 536)
			exit.y = 536
			signal_point = Vector2(842, 483)
		5:
			_floor("lower", -10, 1684, 682)
			_floor("duct", 402, 874, 412, "pipe", 222)
			_device("valve", "mini", 695, 682, 0)
			_floor("crate", 1051, 1141, 598, "box", 84)
			_device("weight", "pad", 1332, 682)
			exit.y = 682
			signal_point = Vector2(922, 539)
		6:
			_floor("lower", -10, 1685, 707)
			_floor("elevator", 509, 758, 321, "lift")
			_floor("upper", 795, 1685, 321, "step")
			_device("lock", "hack", 1001, 321, 1)
			exit.y = 321
			signal_point = Vector2(494, 228)
		7:
			_floor("start", -10, 493, 624)
			_bridge_slot(480, 788, 624)
			_floor("dock", 779, 1028, 556)
			_floor("ferry", 1024, 1212, 556, "car")
			_floor("goal", 1404, 1684, 485)
			_device("lock", "hack", 192, 624, 1)
			_device("cell", "power", 401, 624, 0)
			_device("motor", "hack", 895, 556, 1)
			exit.y = 485
			starts = [Vector2(287, 621), Vector2(104, 621)]
			signal_point = Vector2(1264, 392)
		9, 11:
			var final := stage == 11
			_floor("lower", -10, 1684, 700)
			_floor("duct", 418, 886, 333, "pipe", 319)
			_floor("antenna", 873, 1173, 333, "step")
			_device("valve", "mini", 648, 700, 0)
			_device("lock", "hack", 1013, 333, 1)
			_device("cell", "power", 1064, 700, 0)
			_gate(829, 700, 54)
			if final:
				_floor("deck", 1194, 1684, 618, "step")
				_device("a", "pad", 1260, 618)
				_device("b", "pad", 1433, 618)
				exit = Vector2(1582, 618)
			else:
				_floor("deck", 1306, 1684, 619, "step")
				exit.y = 619
			signal_point = Vector2(717, 196)
	_device("exit", "goal", exit.x, exit.y)

func _enable(id: String, active: bool) -> void:
	var d: Dictionary = decks[id]
	d.enabled = active
	d.shape.disabled = not active

func aboard(id: int, what: String) -> bool:
	var a = players[id]
	var d: Dictionary = decks[what]
	return a.grounded and d.enabled and absf(a.position.y - d.y) < 4.5 and a.position.x > d.x - 12 and a.position.x < d.x + d.w + 12

func _move(what: String, x: float, y: float, carry := true) -> void:
	var d: Dictionary = decks[what]
	var delta := Vector2(x - d.x, y - d.y)
	if delta.is_zero_approx():
		return
	if carry:
		for i in 2:
			if aboard(i, what):
				players[i].position += delta
	d.x = x
	d.y = y
	d.body.position = Vector2(x + d.w * 0.5, y)

func _vertical(id: String, target: float, speed: float, dt: float) -> void:
	_move(id, decks[id].x, move_toward(decks[id].y, target, speed * dt))

func reset_level(with_sound := true) -> void:
	_new_run()
	if with_sound:
		audio.cue("restart")
	event_log.clear()
	flags.clear()
	cooldown = [0.0, 0.0]
	push = [false, false]
	ai_memory = [{}, {}]
	charge_time = 0.0
	balance = 0
	car_time = 0
	rise = false
	elapsed = 0
	play_time = 0
	started = false
	attempts = 0
	phase_time = 0
	door = 0
	extension = 0
	feed = Feed.OFF
	cleared = false
	ui_paused = false
	_settle = 0
	hud.clear_focus()
	if run_seq > 1:
		for item in decks.values():
			item.body.free()
		decks.clear()
		devices.clear()
		_build_bodies()
	for i in 2:
		players[i].spawn(starts[i])
	last_inputs = [Controls.NOTHING, Controls.NOTHING]
	_camera_step(1)
	art.reset_fx()
	_opening_line()
	_event("start")

func _opening_line() -> void:
	_say(0 if stage in [5,10] else 1, Chapters.ROOMS[stage].intro, 3.3)

func _mark(id: String, who: int, say: String, sound := "plate") -> void:
	flags[id] = true
	if id in devices:
		devices[id].on = true
		var d: Dictionary = devices[id]
		if d.kind in ["power", "hack"]:
			effects.activate(who, d, stage == 3 and id == "cell")
		art.burst(Vector2(d.x, d.y - 24), Color("ffd248") if who == 0 else Color("53fff6"), 22)
	if stage == 3 and id == "lock":
		effects.finish_power()
		audio.cue("link")
	audio.cue(sound)
	_event(id, who)
	phase_time = 0.0
	if not say.is_empty():
		_say(who, say, 2.45)

func _unlock() -> void:
	if "unlock" in flags:
		return
	_mark("unlock", 1, "", "door")
	devices.exit.on = true
	art.burst(exit - Vector2(0, 56), Color("52faff"), 23)

func near_device(i: int, id: String) -> bool:
	var d: Dictionary = devices[id]
	var a = players[i]
	return a.grounded and a.respawn <= 0 and absf(a.position.x - d.x) <= 88 and absf(a.position.y - d.y) < 13

func passage_direction() -> Vector2:
	if not host or not host.has_method("intermediate") or not host.intermediate() or previous_journey:
		return Vector2.ZERO
	if exit.x < 300: return Vector2.LEFT
	if exit.x < 1300: return Vector2.UP
	return Vector2.RIGHT

func at_exit(a) -> bool:
	if not a.grounded or absf(a.position.y-exit.y)>=10.0: return false
	# Running through the marker to the very edge still counts as meeting up.
	var dx: float = a.position.x-exit.x
	return absf(dx)<79.0 or passage_direction().x*dx>0

func can_change(i: int) -> bool:
	return stage in ([5, 9, 11] if i == 0 else [6, 9, 11])

func _use(i: int) -> void:
	if cooldown[i] > 0:
		return
	var a = players[i]
	for d in devices.values():
		var id: String = d.id
		if d.kind in ["goal", "pad"] or not near_device(i, id):
			continue
		if d.who >= 0 and d.who != i:
			audio.cue("denied")
			_say(i, "ここはアテナに任せよう。" if i == 0 else "ルナ、ここはお願い。")
			return
		if d.on:
			if stage == 3 and id == "cell" and not "lock" in flags:
				flags.erase("cell")
				d.on = false
				a.cast = false
				effects.finish_power()
				audio.cue("switch")
				_event("power_off", i)
				_say(i, "いったん送電を止めるね。")
			return
		if d.kind == "mini" and not a.form:
			_say(i, "月になって入ろう！")
			return
		if id == "lock" and stage in [9,11] and not "valve" in flags:
			audio.cue("denied")
			_say(1, "ルナ、下のスイッチを先に！")
			return
		if id == "cell" and stage in [4,7,9,11] and not "lock" in flags:
			audio.cue("denied")
			_say(0, "先にアテナのハッキングが必要だよ。")
			return
		if id == "cell" and a.form:
			audio.cue("denied")
			_say(0, "元に戻ってから送電しよう！")
			return
		cooldown[i] = 0.28
		a.facing = 1 if a.position.x < d.x else -1
		a.velocity.x = 0
		match id:
			"valve":
				_mark(id, i, "開いた！　アテナ、こっち！" if stage == 5 else "下はつないだよ。上をお願い！")
			"lock":
				var lines := {2:"床を上げるよ。真ん中に乗って！", 3:"下の橋を固定したよ！", 4:"解除したよ。奥の電源をお願い！", 6:"リフトを降ろすよ。乗って！", 7:"回路つないだよ。送電して！", 9:"開いた！　下の電源に行けるよ。", 10:"昇降床と移動床、起動！", 11:"ロック解除。次はルナの番！"}
				_mark(id, i, lines[stage], "hack" if d.kind == "hack" else "switch")
				if decks.has("gate"):
					_enable("gate", false)
				if stage in [2, 3, 6, 10]:
					_unlock()
			"cell":
				var lines := {3:"送電するね。リフトに乗って！", 4:"電源復帰！　橋を渡ろう。", 7:"通った！　向こうにも端末があるよ。", 9:"電源が入ったよ。出口で合流！", 11:"最後に二人でスイッチを踏もう！"}
				_mark(id, i, lines[stage], "power")
				if stage in [4, 9]:
					_unlock()
			"motor":
				_mark(id, i, "動いた！　手前で待って乗ろう。", "hack")
				_unlock()
		return
	if i == 1 and a.form:
		_say(1, "足場に降りてから操作しよう。")
	elif not ("unlock" in flags):
		hud.notify(objective())

func _pads(dt: float) -> void:
	var active := []
	for id in ["a", "b"]:
		var d: Dictionary = devices[id]
		var occupied := false
		for i in 2:
			if near_device(i,id) and absf(players[i].position.x - d.x) < 61.0:
				occupied = true
		if occupied != d.on and not "pads" in flags:
			d.on = occupied
			audio.cue("switch")
			_event(id + ("_down" if occupied else "_up"))
		active.append(occupied)
	if "pads" in flags:
		return
	charge_time = charge_time + dt if active[0] and active[1] else 0.0
	if charge_time > 0.24:
		_mark("pads", 0, "ぴったり！　出口へ行こう！")
		_unlock()

func _scales(dt: float) -> void:
	if "lock" in flags:
		if decks.rescue.y > 342:
			_enable("east", false)
			_enable("west", false)
		var needs_ride := false
		for a in players:
			if a.position.y > decks.rescue.y + 12 and a.position.x < 1000:
				needs_ride = true
		if needs_ride:
			rise = false
		if not rise and (aboard(0, "rescue") or aboard(1, "rescue")) and not needs_ride:
			rise = true
			audio.cue("lift")
		_vertical("rescue", 340 if rise else 730, 193, dt)
		return
	var pressed := aboard(0,"west") or aboard(1,"west")
	balance = move_toward(balance, 1.0 if pressed else 0.0, dt * 0.95)
	_move("west", 267, 558.0 + 161 * balance)
	_move("east", 631, 558.0 - 161 * balance)
	if balance > 0.98 and not "pan" in flags:
		_mark("pan", 0, "今だよ。高台にジャンプ！", "lift")

func _machine_step(dt: float) -> void:
	match stage:
		1:
			_pads(dt)
		2, 10:
			_scales(dt)
		3:
			var powered := "cell" in flags and not "lock" in flags
			if not powered:
				rise = false
			elif aboard(1, "elevator") and not rise:
				rise = true
				audio.cue("lift")
			elif rise and players[1].position.y > decks.elevator.y + 32:
				rise = false
			_vertical("elevator", 340 if rise else 668, 188, dt)
		5:
			if "valve" in flags:
				_vertical("duct", 215, 184, dt)
			var crate: Dictionary = decks.crate
			for i in 2:
				var a = players[i]
				push[i] = a.grounded and absf(a.position.y - 682) < 4 and crate.x - a.position.x < 105 and a.position.x < crate.x and last_inputs[i].axis > 0.1 and not a.form
			if push[0] and push[1] and not "weight" in flags:
				_move("crate", minf(1287, crate.x + 116 * dt), crate.y)
				if crate.x >= 1286:
					_mark("weight", 0, "届いた！　箱を飛び越えよう。")
					_unlock()
		6:
			if "lock" in flags:
				if not rise:
					if decks.elevator.y >= 695 and aboard(0, "elevator"):
						charge_time += dt
						if charge_time > 0.38:
							rise = true
							audio.cue("lift")
					else:
						charge_time = 0
				elif players[0].position.y > decks.elevator.y + 30:
					rise = false
				_vertical("elevator", 321 if rise else 706, 212, dt)
		11:
			if "cell" in flags:
				_pads(dt)
	if decks.has("span"):
		var active := "pads" in flags if stage == 1 else ("lock" in flags if stage == 3 else "cell" in flags)
		if active:
			extension = move_toward(extension, 1.0, 1.75 * dt)
			var d: Dictionary = decks.span
			_enable("span", true)
			d.shape.shape.size.x = maxf(1, d.w * extension)
			d.body.position.x = d.x + d.w * extension / 2
	if decks.has("ferry") and "unlock" in flags:
		car_time += dt
		var cycle := fmod(car_time, 5.4)
		var u := clampf((cycle-1.05)/1.65, 0, 1) if cycle < 2.7 else 1.0-clampf((cycle-3.75)/1.65, 0, 1)
		var origin := 1024.0 if stage == 7 else 1215.0
		var end := 1217.0 if stage == 7 else 1311.0
		_move("ferry", lerpf(origin, end, smoothstep(0,1,u)), 556 if stage == 7 else 340)
	if "unlock" in flags:
		door = move_toward(door, 1.0, dt*2.25)

func _advance_player(id: int, action: Dictionary, dt: float) -> void:
	var a = players[id]
	if a.respawn > 0:
		a.respawn -= dt
		if a.respawn <= 0:
			var point: Vector2 = starts[id]
			if stage in [2,10] and not "lock" in flags and id==1:
				point.y = decks.east.y-3
			if stage == 7 and "motor" in flags:
				point = Vector2(841 + id * 87, 553)
			if stage == 10 and "lock" in flags:
				point = Vector2(1054 + id * 85, 337)
			a.spawn(point)
			art.burst(point, Color("8afcfe"), 16)
			_event("respawn", id)
		return
	a.cast = (stage == 3 and id == 0 and "cell" in flags and not "lock" in flags) or cooldown[id] > 0.06
	if action.get("form",false):
		if can_change(id) and a.toggle_form():
			_event("transform" if a.form else "revert", id)
			audio.cue(("transform" if id == 0 else "owl") if a.form else "revert")
			art.burst(a.position - Vector2(0,30), Color("ffcc4a" if id == 0 else "ffc1e3"), 17)
		elif can_change(id):
			audio.cue("denied")
			hud.notify("広い場所で元に戻ろう" if id == 0 else "着地で飛行時間が回復")
		else:
			hud.notify("このエリアでは変身できません")
	var before: bool = a.form
	a.simulate(action.axis, action.jump, dt, action.get("vertical", 0.0))
	if before and not a.form:
		_event("revert", id)
		audio.cue("revert")
	# Keep both silhouettes readable while they lean into the same crate.
	var behind := -48.0 if stage == 5 and id == 1 and push[0] and push[1] else 0.0
	a.sprite.position.x = move_toward(a.sprite.position.x, behind, dt*420)
	if a.jump_started:
		audio.cue("jump")
		art.dust(a.position)
	elif a.hard_landing:
		audio.cue("land")
		art.dust(a.position)
	# Return a fallen rider to their own pan without releasing the partner's pan.
	var missed_pan := stage in [2,10] and not "lock" in flags and aboard(id,"rescue") and not aboard(id,"west")
	if a.position.y > 995 or missed_pan:
		attempts += 1
		audio.cue("fall")
		_event("fall", id)
		a.respawn = 0.32
		a.visible = false
		a.grounded = false
		ai_memory[id] = {}
		_say(1 - id, "大丈夫、もう一回！", 1.3)

func _physics_process(dt: float) -> void:
	if ui_paused or cleared:
		return
	elapsed += dt
	phase_time += dt
	message_left = maxf(0, message_left - dt)
	for i in 2:
		cooldown[i] = maxf(0, cooldown[i] - dt)
		var input := _player_input(i, {}, dt)
		last_inputs[i] = input
		if input.axis or input.jump or input.use or input.get("form",false):
			started = true
	if started:
		play_time += dt
	for i in 2:
		if last_inputs[i].use and players[i].respawn <= 0:
			_use(i)
	_machine_step(dt)
	for i in 2:
		_advance_player(i, last_inputs[i], dt)
	check_signal()
	if door >= 1 and at_exit(players[0]) and at_exit(players[1]):
		_settle += dt
		if _settle > 0.32:
			cleared = true
			hud.clear_focus()
			_event("clear")
			audio.cue("link" if passage_direction()!=Vector2.ZERO else "clear")
	else:
		_settle = 0
	_camera_step(dt)
	_feedback(dt)

func _guide(i: int, _snapshot: Dictionary) -> Dictionary:
	return PartnerPlan.decide(self, i)

func objective() -> String:
	if "unlock" in flags:
		if stage in [2,10] and decks.rescue.y > 343:
			return "下の昇降床に乗り、高台で合流"
		if stage == 6 and players[0].position.y > 345:
			return "ルナはリフトに乗って上の通路へ"
		if stage in [7,10]:
			return "移動床に乗り、対岸の出口へ"
		return "二人で光る出口に入ろう"
	match stage:
		1: return "別々の台にジャンプして、二つのスイッチを同時に踏もう"
		2, 10: return "左の皿に乗り、右の相棒を持ち上げる" if balance < 0.9 else ("アテナは右上の端末をハッキング" if stage == 10 else "右の皿から高台へジャンプしてスイッチを操作")
		3: return "アテナはリフトで上のスイッチへ" if "cell" in flags else "ルナは黄色い電源で送電。アテナはリフトへ"
		4: return "ルナが段差を登って電源を入れる" if "lock" in flags else "アテナが水色の端末でロックを解除"
		5: return "月を解除し、箱の左から二人で右に押す" if "valve" in flags else "ルナは月に変身し、配管の中でスイッチを操作"
		6: return "アテナはフクロウに変身。上昇して右上の端末へ"
		7:
			if "cell" in flags: return "橋を渡り、アテナが中央の端末で移動床を起動"
			return "ルナが黄色い電源を起動" if "lock" in flags else "アテナが手前の端末で断線を修理"
		9, 11:
			if "cell" in flags: return "右の二つのスイッチを同時に踏もう"
			if "lock" in flags: return "ルナは配管を出て変身を解除し、電源へ"
			if "valve" in flags: return "アテナは飛行で上の端末へ。着地してハッキング"
			return "ルナは月で配管へ、アテナは飛行で上層へ"
	return ""

func read_state() -> Dictionary:
	var actors := []
	var platforms := []
	for i in 2:
		var a: Dictionary = players[i].observe()
		a.merge({"name":"luna" if i == 0 else "athena", "auto":is_auto(i),
			"at_exit":at_exit(players[i]), "can_transform":can_change(i)})
		actors.append(a)
	for d in decks.values():
		platforms.append({"id":d.id, "x":d.x, "y":d.y, "w":d.w * (extension if d.id == "span" else 1.0),
			"h":d.h, "kind":d.style, "enabled":d.enabled})
	return {"stage":Chapters.number(stage), "section":2 if stage == 11 else 1, "elapsed":elapsed,
		"players":actors, "platforms":platforms, "devices":devices.duplicate(true),
		"flags":flags.keys(), "bridge":extension, "door":door, "balance":balance,
		"paused":ui_paused, "events":event_log.duplicate(true), "falls":attempts, "play_time":play_time,
		"cleared":cleared, "goal":"both_at_exit", "objective":objective()}
