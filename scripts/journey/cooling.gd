extends "res://scripts/foundry/foundry.gd"

const Walk := preload("res://scripts/extra/extra_guide.gd")
const Echo := preload("res://scripts/journey/echo_stairs.gd")
var classic_tape := false
const RETURN_TOP := 398.0
const RETURN_BOTTOM := 681.0
const CORE_LIFT_TOP := 434.0
const CORE_LIFT_BOTTOM := 681.0
const RELEASE_TIME := 1.42
const HEARTBEAT := [0.0, 0.28, 0.76]
const CYLINDER_START := 497.0
const CYLINDER_DOCK := 1150.0
const STEADY_LIFT := "core_lift"
const RELAY_PADS := ["relay_luna_pad", "relay_athena_pad"]
const RELAY_JETS := [451.0, 625.0]
const RELAY_SAFE := [538.0, 729.0]
const RELAY_HOLD_WIDTH := 36.0
const RELAY_CROSS_TIME := 2.45
const TASK_LABELS := {
	"belt_power": "搬送ベルトを右向きにする",
	"belt_relay": "ベルトの上の中継器へ跳んで送電する",
	"belt_lock": "届いたシリンダーを対岸で固定する",
	"intake": "月で点検口に入り、シリンダーを膨らませる",
	"press_lock": "ピストンに乗り、上の水色の制御盤を固定する",
	"return_power": "月で低い管を抜け、元の姿で戻り台に送電する",
	"return_lift": "右の戻り台に乗り、ルナのところまで降りる",
	"tile_anchor": "上の停留台に飛び、中央の一枚を補強する",
	"island_feed": "ひび床から中央島へ跳び、アテナの着陸台に送電する",
	"finish_anchor": "ルナが起こした着陸台に飛び、奥の床を固定する",
	"memory_roof": "停留台の上のかけらを拾い、停留台へ戻る",
	"safety_west": "補助床を出し、中央島まで歩いて渡れるようにする",
	"safety_east": "補助床を出し、右岸まで歩いて渡れるようにする",
	"coolant": "奥の床を渡り、右岸の冷却装置に送電する",
	"echo_bell": "上の着陸台に戻って足音を受信する",
	"echo_east": "右岸から浮いた一段目に跳ぶ",
	"echo_middle": "次に浮いた真ん中の段に跳ぶ",
	"echo_west": "左の最後の段に着地して帰り道を開く",
	"vent_west": "蒸気を避け、左の排気口を開く",
	"vent_east": "蒸気を避け、右の排気口を開く",
	"solar": "金色の同期装置に送電し、炉心の台で待つ",
	"lunar": "水色の同期装置を操作し、炉心の台で待つ",
	"core_board": "炉心の台に戻り、二人で乗る",
	"exit": "光のところで相棒と合流する",
}

var cylinder_x := CYLINDER_START
var return_y := RETURN_TOP
var return_recovering := false
var core_pulses := 0
var board_time := 0.0
var section_falls := [0, 0]
var relay_pass := 0
var relay_ready := false
var relay_open_left := 0.0
var relay_hits := [0, 0]

func _build_bodies() -> void:
	match stage:
		INTAKE:
			super._build_bodies()
			_floor("relay_tray", 678, 860, 600, "step")
			_device("belt_relay", "power", 773, 600, 0)
			devices.belt_relay.enabled = false
			devices.belt_lock.enabled = false
			signal_point = Vector2(932, 521)
		PRESS:
			super._build_bodies()
			_floor("return_duct", 955, 1142, 556, "pipe", 81.0)
			_floor("return_lift", 1378, 1510, RETURN_TOP, "lift")
			_enable("return_lift", false)
			_device("return_power", "power", 1235, 682, 0)
			devices.return_power.enabled = false
		INSULATION:
			_build_crossing()
		CORE:
			super._build_bodies()
			_floor(STEADY_LIFT, 663, 1009, CORE_LIFT_BOTTOM, "lift", 35.0)
			devices.solar.y = CORE_LIFT_BOTTOM
			devices.lunar.y = CORE_LIFT_BOTTOM
			exit = Vector2(836, CORE_LIFT_TOP)
			devices.exit.x = exit.x
			devices.exit.y = exit.y
			signal_point = Vector2(836, 545)
			if _has_core_relay():
				_device(RELAY_PADS[0], "pad", 782.0, CORE_LIFT_BOTTOM, 0)
				_device(RELAY_PADS[1], "pad", 1452.0, 682.0, 1)
				for pad in RELAY_PADS:
					devices[pad].enabled = false

func _build_crossing() -> void:
	starts = [Vector2(127, 647), Vector2(232, 647)]
	exit = Vector2(1530, 650)
	_floor("west_dock", -16, 407, 650)
	_floor("catch_deck", 355, 503, 710, "step")
	_floor(TILES[0], 407, 625, 650, "crumble", 37.0)
	_floor(TILES[1], 690, 849, 650, "crumble", 37.0)
	_floor(TILES[2], 916, 1063, 650, "crumble", 37.0)
	_floor("east_dock", 1138, 1690, 650)
	_floor("relay_perch", 593, 793, 420, "step")
	_floor("far_perch", 956, 1160, 403, "step")
	_floor("heat_screen", 853, 884, 97, "wall", 449.0)
	_floor("rescue_left", 385, 704, 650, "safety")
	_floor("rescue_right", 836, 1157, 650, "safety")
	for id in [TILES[1], TILES[2], "far_perch", "rescue_left", "rescue_right"]:
		_enable(id, false)
	_device("tile_anchor", "hack", 700, 420, 1)
	_device("island_feed", "power", 763, 650, 0)
	_device("finish_anchor", "hack", 1061, 403, 1)
	_device("coolant", "power", 1372, 650, 0)
	_device("safety_west", "power", 353, 650, 0)
	_device("safety_east", "power", 813, 650, 0)
	for id in ["island_feed", "finish_anchor", "coolant", "safety_west", "safety_east"]:
		devices[id].enabled = false
	_device("exit", "goal", exit.x, exit.y)
	signal_point = Vector2(711, 261)
	if not classic_tape: Echo.build(self)

func reset_level(with_sound := true) -> void:
	cylinder_x = CYLINDER_START
	return_y = RETURN_TOP
	return_recovering = false
	core_pulses = 0
	board_time = 0.0
	section_falls = [0, 0]
	relay_pass = 0
	relay_ready = false
	relay_open_left = 0.0
	relay_hits = [0, 0]
	super.reset_level(with_sound)
	if stage == INSULATION:
		for id in [TILES[1], TILES[2]]:
			tiles[id].phase = "awaiting"
	if stage == CORE:
		_music(CORE)

func _opening_line() -> void:
	var lines := {INTAKE:"ATLASから返事が来たよ。炉に空気を送ってほしいって。",
		PRESS:"さっきのシリンダーだ。中に空気が入れば……。",
		INSULATION:"足もと、気をつけて。上から一枚なら支えられそう。",
		CORE:"聞こえる？　蒸気の向こうに、もう一つ音がする。"}
	_say(1,lines[stage],3.2)

func _use(i: int) -> void:
	if cooldown[i] > 0.0 or "unlock" in flags:
		return
	for panel in devices.values():
		var id: String = panel.id
		if id in flags or not near_device(i, id) or id not in TASK_LABELS:
			continue
		if id in VENTS or id in STATIONS:
			super._use(i)
			if id in VENTS and id in flags:
				checkpoints[i] = Vector2(350 if i == 0 else 1322, 679)
			return
		var actor = players[i]
		if actor.form != (id == "intake"):
			hud.notify("月で点検口に入ろう" if id == "intake" else "着地して元の姿で操作")
			return
		cooldown[i] = 0.28
		actor.facing = 1 if actor.position.x < panel.x else -1
		actor.velocity.x = 0.0
		var line := ""
		match id:
			"belt_power":
				devices.belt_relay.enabled = true
				line = "右向きになった。これでシリンダーを運べる！"
			"belt_relay":
				line = "道がつながった！　アテナ、受け取って。"
			"belt_lock":
				line = "シリンダーを固定したよ。次は空気を入れよう！"
			"intake":
				line = "膨らんだよ。ピストンが動くはず！"
			"press_lock":
				devices.return_power.enabled = true
				line = "上は固定できた。ルナ、下の管の向こうに戻り台の電源があるよ。"
			"return_power":
				_enable("return_lift", true)
				line = "戻り台をつないだよ。アテナ、迎えに行くね！"
			"tile_anchor":
				_stabilize(TILES[1])
				devices.island_feed.enabled = true
				line = "中央の一枚を固定したよ。そこなら止まっても大丈夫。"
			"island_feed":
				_enable("heat_screen", false)
				_enable("far_perch", true)
				devices.finish_anchor.enabled = true
				line = "今度は私の番。奥の着陸台に電気を送ったよ！"
			"finish_anchor":
				_stabilize(TILES[2])
				devices.coolant.enabled = true
				line = "奥の足場も安定した。ルナ、右岸まで来られるよ！"
			"safety_west":
				_enable("rescue_left", true)
				_enable(TILES[0], false)
				tiles[TILES[0]] = {"phase":"covered", "left":0.0}
				line = "中央島まで補助床を出したよ。"
			"safety_east":
				_enable("rescue_right", true)
				line = "右岸まで補助床を出したよ。"
			"coolant":
				if not classic_tape:
					Echo.start(self)
					line = "床が浮いた！　左へ跳んでみるね。"
				else:
					line = "冷却水が流れた！　炉心まで届けよう。"
			"echo_bell":
				line = "受信できたよ！　踏むたびに次の床が上がるよ。"
		_mark(id, i, line, "switch" if id == "intake" else panel.kind)
		if id=="belt_lock" or (id=="coolant" and classic_tape):
			_unlock()
		return
	hud.notify(journey_hint())

func _stabilize(id: String) -> void:
	tiles[id] = {"phase":"reinforced", "left":0.0}
	_enable(id, true)

func _machine_step(dt: float) -> void:
	super._machine_step(dt)
	match stage:
		INTAKE:
			if "belt_power" in flags and "belt_lock" not in flags:
				cylinder_x = move_toward(cylinder_x, CYLINDER_DOCK if "belt_relay" in flags else 861.0, maxf(0.0, belt_speed) * dt)
				if cylinder_x >= CYLINDER_DOCK and not devices.belt_lock.enabled:
					devices.belt_lock.enabled = true
					_event("cylinder_arrived")
					audio.cue("lift")
		PRESS:
			_step_return(dt)

func _step_return(dt: float) -> void:
	if "return_power" not in flags or "press_docked" in flags:
		return
	var athena = players[1]
	var aboard_now := aboard(1, "return_lift")
	if aboard_now and not ("return_aboard" in flags):
		_mark("return_aboard", 1, "乗ったよ。そっちへ戻るね。", "lift")
	if aboard_now:
		return_recovering = false
	elif athena.position.y > return_y + 92.0:
		return_recovering = true
	var toward := RETURN_BOTTOM if aboard_now or return_recovering else RETURN_TOP
	return_y = move_toward(return_y, toward, 168.0 * dt)
	_move("return_lift", 1378.0, return_y)
	if aboard_now and return_y == RETURN_BOTTOM:
		_mark("press_docked", 1, "着いた！　二人で冷却路へ。", "switch")
		_unlock()

func _step_insulation(dt: float) -> void:
	if "coolant" in flags and not classic_tape:
		Echo.step(self,dt)
		return
	super._step_insulation(dt)
	if aboard(0, TILES[1]) and checkpoints[0].x < 690.0:
		checkpoints[0] = Vector2(750, 647)
	if aboard(1, "relay_perch") and checkpoints[1].x < 593.0:
		checkpoints[1] = Vector2(700, 417)
	if aboard(1, "far_perch") and checkpoints[1].x < 956.0:
		checkpoints[1] = Vector2(1061, 400)
	devices.safety_west.enabled = not unassisted_watch() and section_falls[0] >= 2 and "tile_anchor" in flags
	devices.safety_east.enabled = not unassisted_watch() and section_falls[1] >= 2 and "finish_anchor" in flags

func _checkpoint_far(west: float, height: float) -> void:
	if stage != INSULATION or "finish_anchor" in flags:
		super._checkpoint_far(west, height)

func _step_core(dt: float) -> void:
	if phase == "relay":
		_step_core_relay(dt)
		return
	if phase == "purge" and _has_core_relay() \
			and steam.all(func(jet): return jet.left - dt <= -STEAM_FIRE):
		steam.clear()
		phase = "relay"
		_event("core_relay")
		_begin_relay_pass()
		_say(1, "右の踏み板は任せて。蒸気が引いたら、ルナは中央へ！", 3.0)
		return
	if link_age < 0.0:
		super._step_core(dt)
		return
	link_age += dt
	var paired := aboard(0, STEADY_LIFT) and aboard(1, STEADY_LIFT)
	if "unlock" in flags:
		_core_lift_step(dt, paired)
		return
	if phase == "cooling" and link_age >= RELEASE_TIME:
		phase = "boarding"
		var remembered := signal_found
		if host != null and host.has_method("memory_found"):
			remembered = remembered or host.memory_found(CORE)
		var line := "聞こえる？　初めて二人で配信した日の起動音だよ。" if remembered else "聞こえる？　炉心が私たちに応えてる。"
		_mark("core_motif", 1, line, "signal")
		_music(1, true)
	if phase not in ["boarding", "lifting"]:
		return
	while core_pulses < HEARTBEAT.size() and link_age >= RELEASE_TIME + HEARTBEAT[core_pulses]:
		core_pulses += 1
		_event("core_beat")
	if paired:
		board_time = minf(0.30, board_time + dt)
		if phase != "lifting" and board_time >= 0.30:
			phase = "lifting"
			_mark("core_ride", 1, "一緒に帰ろう。", "lift")
	else:
		board_time = 0.0
	if phase == "lifting":
		_core_lift_step(dt, paired)
		if paired and decks[STEADY_LIFT].y <= CORE_LIFT_TOP:
			_event("core_docked")
			_unlock()

func _has_core_relay() -> bool:
	return not classic_tape and not previous_journey

func relay_runner() -> int:
	return relay_pass >> 1

func relay_x(west_x: float) -> float:
	return west_x if relay_runner() == 0 else 1672.0 - west_x

func _relay_pad() -> Dictionary:
	return devices[RELAY_PADS[1 - relay_runner()]]

func _begin_relay_pass() -> void:
	relay_ready = false
	relay_open_left = 0.0
	_relay_pad().enabled = true
	_warn_relay_jet()

func _warn_relay_jet() -> void:
	steam.append({"side":relay_runner(), "x":relay_x(RELAY_JETS[relay_pass % 2]), "left":STEAM_WARN})
	_event("steam_warning")
	audio.cue("warning")

func _step_core_relay(dt: float) -> void:
	var runner := relay_runner()
	var holder := 1 - runner
	var pad := _relay_pad()
	var held := near_device(holder, pad.id) and absf(players[holder].position.x - pad.x) <= RELAY_HOLD_WIDTH
	if held != pad.on:
		pad.on = held
		if held:
			audio.cue("switch")
			_event("relay_hold", holder)
	var mark: float = RELAY_SAFE[relay_pass % 2]
	var actor = players[runner]
	if actor.respawn <= 0.0:
		# Both lanes use distance from their own wall so their directions mirror.
		var x := relay_x(actor.position.x)
		var jet_x_west: float = RELAY_JETS[relay_pass % 2]
		if actor.grounded and x < jet_x_west - STEAM_HALF:
			relay_ready = true
		elif not steam.is_empty() and x >= jet_x_west - STEAM_HALF:
			relay_ready = false
		if relay_ready and steam.is_empty() and actor.grounded and x >= mark:
			_relay_arrival(runner, mark)
			return
	if steam.is_empty():
		if unassisted_watch() or not (held and relay_hits[runner] >= 2):
			relay_open_left -= dt
			if relay_open_left <= 0.0:
				_warn_relay_jet()
		return
	var jet: Dictionary = steam[0]
	if jet.left > 0.0:
		jet.left = maxf(0.0, jet.left - dt)
		if jet.left == 0.0:
			_event("steam_fire")
			audio.cue("ray")
	elif held:
		jet.left -= dt
		if jet.left <= -STEAM_FIRE:
			steam.clear()
			relay_open_left = RELAY_CROSS_TIME
			_event("relay_open", runner)
			audio.cue("switch")

func _relay_arrival(runner: int, mark: float) -> void:
	checkpoints[runner] = Vector2(relay_x(mark), 678.0)
	_event("relay_checkpoint", runner)
	if relay_pass % 2 == 1:
		var pad := _relay_pad()
		pad.enabled = false
		pad.on = false
	relay_pass += 1
	if relay_pass == 4:
		phase = "sync"
		for station in STATIONS:
			devices[station].enabled = true
		_event("relay_complete")
		_say(1, "両方渡れたね。中央の二つの装置で同期しよう。", 2.6)
		return
	if relay_pass == 2:
		_event("relay_handoff")
		_say(0, "今度は私が踏み板を押さえるね。アテナ、こっちへ！", 3.0)
	else:
		audio.cue("signal")
	_begin_relay_pass()

func _steam_hit(id: int) -> void:
	super._steam_hit(id)
	if phase != "relay" or id != relay_runner():
		return
	relay_hits[id] += 1
	if not unassisted_watch() and relay_hits[id] == 2:
		_event("relay_assist", id)
		hud.notify("踏み板に乗っている間、蒸気が止まり続けます")

func _core_lift_step(dt: float, paired: bool) -> void:
	var y := CORE_LIFT_TOP if paired else CORE_LIFT_BOTTOM
	_vertical(STEADY_LIFT, y, 105.0, dt)
	for station in STATIONS:
		devices[station].y = decks[STEADY_LIFT].y

func _music(track: int, restart := false) -> void:
	if host != null and "music" in host:
		host.music.music(track, restart)
	else:
		audio.music(track, restart)

func _advance_player(i: int, action: Dictionary, dt: float) -> void:
	var actor = players[i]
	var was_falling: bool = actor.respawn > 0.0
	super._advance_player(i, action, dt)
	if stage == INSULATION and "coolant" not in flags and i == 0 and not was_falling and actor.respawn > 0.0:
		var part := int(checkpoints[0].x > 625)
		section_falls[part] += 1
		if section_falls[part] == 2 and ("finish_anchor" if part == 1 else "tile_anchor") in flags:
			hud.notify("手前の黄色い端末で補助床を出せるよ")
	if stage == PRESS and i == 0 and "press_lock" in flags and actor.form \
			and actor.grounded and actor.position.x > 1040 and actor.position.x < 1142 \
			and actor.position.y > 665.0:
		flags["service_entered"] = true

func near_device(i: int, id: String) -> bool:
	if not super.near_device(i, id):
		return false
	if id == "return_power":
		return "service_entered" in flags
	if id == "safety_east":
		return absf(players[i].position.x - devices[id].x) <= 24.0
	return true

func objective() -> String:
	if phase=="echo": return Echo.hint(self)
	if "unlock" in flags:
		return "二人で光のところへ"
	match stage:
		INTAKE: return "シリンダーを対岸へ運ぼう"
		PRESS: return "空気を送り、ピストンを動かそう" if "press_lock" not in flags else "戻り台で合流しよう"
		INSULATION: return "崩落床を越え、冷却水を送ろう"
		CORE:
			if phase == "work": return "蒸気を避けて左右の排気口へ"
			if phase == "purge": return "縞の外で最後の蒸気をやり過ごそう"
			if phase == "relay":
				var jobs := "アテナが踏み板、ルナが左から中央へ" if relay_runner() == 0 else "ルナが踏み板、アテナが右から中央へ"
				return "%s　%d/2" % [jobs, relay_pass % 2 + 1]
			if phase == "sync": return "二人の力を炉心へ届けよう"
			if phase == "cooling": return "炉心を冷却中"
			return "炉心の台に二人で乗ろう"
	return ""

func journey_hint() -> String:
	if phase=="echo": return Echo.hint(self)
	if "unlock" in flags:
		return objective()
	match stage:
		INTAKE:
			if "belt_power" not in flags: return TASK_LABELS.belt_power
			if "belt_relay" not in flags: return TASK_LABELS.belt_relay
			if not devices.belt_lock.enabled: return "シリンダーが対岸へ搬送中"
			return TASK_LABELS.belt_lock
		PRESS:
			if "intake" not in flags: return TASK_LABELS.intake
			if "press_lock" not in flags: return TASK_LABELS.press_lock
			if "return_power" not in flags: return TASK_LABELS.return_power
			if "return_aboard" in flags and aboard(1, "return_lift"): return "戻り台に乗ったまま下の通路へ"
			return TASK_LABELS.return_lift
		INSULATION:
			if "tile_anchor" not in flags: return TASK_LABELS.tile_anchor
			if devices.safety_west.enabled and "safety_west" not in flags and "island_feed" not in flags:
				return TASK_LABELS.safety_west
			if "island_feed" not in flags: return TASK_LABELS.island_feed
			if "finish_anchor" not in flags: return TASK_LABELS.finish_anchor
			if devices.safety_east.enabled and "safety_east" not in flags and checkpoints[0].x < 1138.0:
				return TASK_LABELS.safety_east
			return TASK_LABELS.coolant
		CORE:
			if phase == "work": return "縞の外で蒸気を待ち、ルナは左へ、アテナは右へ"
			if phase == "relay":
				if not relay_ready: return "金の矢印で待とう。相棒が踏み板を押さえ、蒸気が消えたら中央へ。"
				return "片方は踏み板に乗り続け、もう片方は蒸気が消えたら光る足場へ。"
			if phase == "sync": return "中央で自分の色の装置を起動し、その場で待つ"
	return objective()

func journey_options(i: int) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	if cleared or players[i].respawn > 0.0:
		return options
	if "unlock" in flags:
		if not at_exit(players[i]):
			_offer(options, "exit")
		return options
	if phase=="echo":
		if i==1: _offer_device(options,i,"echo_bell")
		elif "echo_east" not in flags: _offer(options,"echo_east")
		elif "echo_bell" in flags:
			_offer(options,"echo_west" if "echo_middle" in flags else "echo_middle")
		return options
	match stage:
		INTAKE:
			for id in ["belt_power", "belt_relay", "belt_lock"]:
				_offer_device(options, i, id)
		PRESS:
			_offer_device(options, i, "intake" if i == 0 else "press_lock")
			if i == 0:
				_offer_device(options, i, "return_power")
			elif "return_power" in flags and not aboard(i, "return_lift"):
				_offer(options, "return_lift")
		INSULATION:
			for id in ["safety_west", "safety_east", "tile_anchor", "island_feed", "finish_anchor", "coolant"]:
				_offer_device(options, i, id)
			if i == 1 and not signal_found and "tile_anchor" in flags and checkpoints[1].x < 800:
				_offer(options, "memory_roof")
		CORE:
			if phase == "work":
				_offer_device(options, i, VENTS[i])
			elif phase == "relay":
				if i == relay_runner():
					options.append({"target":"relay_cross", "label":"蒸気が止まったら光る足場へ渡る"})
				else:
					options.append({"target":"relay_hold", "label":"踏み板に乗り、相棒が中央に着くまで支える"})
			elif phase == "sync":
				_offer(options, STATIONS[i])
			elif phase in ["boarding", "lifting"] and not aboard(i, STEADY_LIFT):
				_offer(options, "core_board")
	return options

func _offer(options: Array[Dictionary], id: String) -> void:
	options.append({"target":id, "label":TASK_LABELS[id]})

func _offer_device(options: Array[Dictionary], i: int, id: String) -> void:
	var d: Dictionary = devices[id]
	if not d.on and d.who == i and d.get("enabled", true):
		if id == "press_lock" and "intake" not in flags:
			return
		if id == "safety_west" and "island_feed" in flags:
			return
		if id == "safety_east" and checkpoints[i].x >= 1138.0:
			return
		_offer(options, id)

func journey_step(i: int, job: Dictionary) -> Dictionary:
	var target: String = job.target
	if target in Echo.STEPS:
		if target in flags: return {"finished":true}
		return Echo.climb(self)
	match target:
		"relay_cross", "relay_hold":
			if phase != "relay" or (i == relay_runner()) != (target == "relay_cross"):
				return {"finished":true}
		"exit":
			if at_exit(players[i]): return {"finished":true}
		"return_lift":
			if "press_docked" in flags: return {"finished":true}
		"core_board":
			if aboard(i, STEADY_LIFT) or "unlock" in flags: return {"finished":true}
		"solar", "lunar":
			if link_age >= 0.0: return {"finished":true}
		"memory_roof":
			if signal_found and aboard(i, "relay_perch") and not players[i].form: return {"finished":true}
		_:
			if target in flags: return {"finished":true}
			if not devices.has(target) or not devices[target].get("enabled", true):
				return {"error":"target_unavailable"}
	return drive_target(i, target)

func _guide(i: int, _snapshot: Dictionary) -> Dictionary:
	if elapsed < 0.68 + i * 0.13 or players[i].respawn > 0.0:
		return Walk.STILL
	if "unlock" in flags:
		return drive_target(i, "exit")
	var choices := journey_options(i)
	for option in choices:
		if option.target != "memory_roof":
			return drive_target(i, option.target)
	if stage == INTAKE and i == 1 and "belt_power" in flags:
		return Walk._go(players[i], 1075.0)
	if stage == PRESS and i == 0 and "intake" in flags and "press_lock" not in flags:
		return Guide._service(self, players[i])
	return Walk.STILL

func drive_target(i: int, target: String) -> Dictionary:
	var actor = players[i]
	if actor.respawn > 0.0:
		return Walk.STILL
	var x: float = actor.position.x
	var y: float = actor.position.y
	if "coolant" in flags and not classic_tape:
		if i==0: return Echo.climb(self)
		if target=="echo_bell": return _fly_to(i,"relay_perch",devices.echo_bell.x,true)
		if target=="exit": return _fly_to(i,"west_dock",exit.x+34)
	if target == "exit":
		if stage == CORE:
			var spot := exit.x + (-45.0 if i == 0 else 45.0)
			return Walk._go(actor, spot)
		return Guide.drive(self, i, target)
	match target:
		"relay_hold":
			return Walk._go(actor, _relay_pad().x)
		"relay_cross":
			var row := relay_pass % 2
			var crossing := relay_ready and steam.is_empty()
			var goal: float = RELAY_SAFE[row] + 8.0 if crossing else RELAY_JETS[row] - STEAM_HALF - 17.0
			return Walk._go(actor, relay_x(goal))
		"belt_relay":
			if y <= 604 and x > 677:
				return Walk._go(actor, 773.0, false, true)
			return Walk._go(actor, 773.0, x > 584 and x < 728)
		"belt_lock":
			return Walk._go(actor, devices.belt_lock.x, false, true)
		"return_power":
			if "service_entered" not in flags and x > 1148:
				return Walk._go(actor, 1068.0, false, false, not actor.form)
			return Walk._go(actor, devices.return_power.x, false, not actor.form, \
				(not actor.form and x < 1150 and x > 835) or (actor.form and x > 1170))
		"return_lift":
			return Walk.STILL if aboard(i, "return_lift") else Walk._go(actor, 1447.0)
		"tile_anchor":
			return _fly_to(i, "relay_perch", devices.tile_anchor.x, true)
		"finish_anchor":
			return _fly_to(i, "far_perch", devices.finish_anchor.x, true)
		"memory_roof":
			if signal_found:
				return _fly_to(i, "relay_perch", 700.0)
			return Walk._go(actor, signal_point.x, false, false, not actor.form, -1.0)
		"island_feed", "coolant":
			return _cross(i, target)
		"safety_west":
			return Walk._go(actor, devices.safety_west.x, y > 658 and x < 495, true)
		"safety_east":
			return Walk._go(actor, devices.safety_east.x, false, true)
		"core_board":
			return Walk._go(actor, devices[STATIONS[i]].x)
	return Guide.drive(self, i, target)

func _fly_to(i: int, deck: String, target: float, use := false) -> Dictionary:
	var actor = players[i]
	if aboard(i, deck):
		ai_memory[i].erase("flight_deck")
		return Walk._go(actor, target, false, use and not actor.form, actor.form)
	var height: float = decks[deck].y
	if actor.form:
		if actor.position.y < height - 28.0:
			ai_memory[i].flight_deck = deck
		var landing: bool = ai_memory[i].get("flight_deck", "") == deck and absf(actor.position.x - target) < 34.0
		var desired := height + 8.0 if landing else height - 42.0
		return Walk._go(actor, target, false, false, false, clampf((desired - actor.position.y) / 14.0, -1.0, 1.0))
	if actor.position.y < height - 4:
		return Walk._go(actor, target)
	ai_memory[i].erase("flight_deck")
	var launch: bool = deck != "relay_perch" or actor.position.x > 341.0 or actor.position.y > 657.0
	return Walk._go(actor, target if launch else 371.0, false, false, launch, -1.0)

func _cross(i: int, target: String) -> Dictionary:
	var actor = players[i]
	var x: float = actor.position.x
	var y: float = actor.position.y
	if y > 661.0 and x < 508.0:
		return Walk._go(actor, 379.0, true)
	if target == "island_feed" or x < decks[TILES[1]].x:
		var jump: bool = x > 577 and x < 630 and not decks.rescue_left.enabled
		if x < 407 and not decks[TILES[0]].enabled and not decks.rescue_left.enabled:
			return Walk._go(actor, 373.0)
		return Walk._go(actor, devices.island_feed.x, jump, target == "island_feed")
	var jump := (x > 811 and x < 853) or (x > 1017 and x < 1068)
	return Walk._go(actor, devices.coolant.x, jump and not decks.rescue_right.enabled, true)

func read_state() -> Dictionary:
	var state := super.read_state()
	state.machinery.cylinder_x = cylinder_x if stage == INTAKE else -1.0
	state.machinery.return_y = return_y if stage == PRESS else -1.0
	state.machinery.section_falls = section_falls.duplicate()
	state.machinery.core_pulses = core_pulses
	if phase == "relay":
		state.machinery.relay = {"pass":relay_pass + 1, "runner":relay_runner(),
			"holder_ready":_relay_pad().on, "pad_x":_relay_pad().x, "destination_x":relay_x(RELAY_SAFE[relay_pass % 2]),
			"safe_time_left":maxf(0, relay_open_left) if steam.is_empty() else 0.0,
			"assisted":relay_hits[relay_runner()] >= 2}
	return state
