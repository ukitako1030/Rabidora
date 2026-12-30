extends "res://scripts/relay/relay.gd"

const RadioTasks := preload("res://scripts/link/tasks.gd")
const JourneySentinel := preload("res://scripts/journey/radio_sentinel.gd")
const Walk := preload("res://scripts/partner_plan.gd")
const RUNWAY := ["runway_west", "runway_middle", "runway_east"]
const RUNWAY_SWITCHES := ["runway_power_west", "runway_power_middle", "runway_power_east"]
const RUNWAY_DOCK := 1016.0
const RETURN_TARGETS := {"mast":"外の支柱へ送電", "roof_catch":"屋根に着地して受信器を固定",
	"landing_mark":"半橋の先で合流地点を照らす"}
const SHAPE_DESTINATIONS := {"square":"平地の四角床", "triangle":"低い段の三角床", "circle":"高い段の丸床"}
const SHAPE_FLOORS := {"square":"west", "triangle":"shape_triangle", "circle":"shape_circle"}
const MEMORY_BANKS := ["memory_luna_", "memory_athena_"]
const MEMORY_FIRST_BACK := 4
const MEMORY_ADVANCE := {"circle":2, "triangle":3, "square":4}
var confirmed := 0
var runway_index := 0
var runway_alignment := 0.0
var response_origin := -1.0
var half_extension := 0.0
var input_history: Array[String] = []
var memory_answers: Array[String] = []
var memory_age := 0.0
var _memory_spoken := false
var _transmission_lock := false
var _radio_line := RegEx.new()

func _ready() -> void:
	_radio_line.compile("^\\s*(?:丸|三角|四角|まる|さんかく|しかく|マル|サンカク|シカク|[○〇◯●△▲□■]|circle|triangle|square)(?:(?:[\\s、,，・→＞>]+|から)(?:丸|三角|四角|まる|さんかく|しかく|マル|サンカク|シカク|[○〇◯●△▲□■]|circle|triangle|square)){2,3}\\s*(?:の順(?:番)?(?:だよ|です|ね)?|だよ|です|ね)?[、。！!\\s]*$")
	super._ready()

func reset_level(with_sound := true) -> void:
	confirmed = 0
	runway_index = 0
	runway_alignment = 0.0
	response_origin = -1.0
	half_extension = 0.0
	input_history.clear()
	memory_answers.clear()
	memory_age = 0.0
	_memory_spoken = false
	_transmission_lock = false
	super.reset_level(with_sound)
	if stage == BOSS:
		sentinel = JourneySentinel.new()
		sentinel.adopt_initial_circuit()

func _opening_line() -> void:
	if stage==17:
		_say(1,"灯りは戻った。今度はATLASに声を届けよう！",3.0)
	else:
		super._opening_line()

func _build_bodies() -> void:
	super._build_bodies()
	match stage:
		18:
			_floor("runway_west", 557, 737, 327, "step")
			_floor("runway_middle", 802, 996, 288, "step")
			_floor("runway_east", 1060, 1250, 249, "step")
			for id in RUNWAY:
				_enable(id, false)
			if not previous_journey:
				var anchors := [637.0, 831.0, RUNWAY_DOCK]
				for index in RUNWAY_SWITCHES.size():
					_device(RUNWAY_SWITCHES[index], "pad", anchors[index], 696, 0)
					devices[RUNWAY_SWITCHES[index]].enabled = false
		19:
			_floor("coupler", 1054, 1188, 454, "pipe", 246)
			_floor("roof_recovery", 1188, 1406, 350, "step")
			_enable("roof_recovery", false)
			_device("mast", "power", 1284, 700, 0)
			_device("roof_catch", "hack", 1294, 350, 1)
			for id in ["mast", "roof_catch"]:
				devices[id].enabled = false
		20:
			_floor("east_half", 827, 931, 660, "step")
			_floor("shape_triangle", 276, 455, 609, "step")
			_floor("return_step", 453, 540, 609, "step")
			_floor("shape_circle", 538, 714, 560, "step")
			for id in ["east_half", "shape_triangle", "return_step", "shape_circle"]:
				_enable(id, false)
			_device("landing_mark", "hack", 881, 660, 1)
			devices.landing_mark.enabled = false
			if not previous_journey and not before_puzzles:
				for who in 2:
					for column in SYMBOLS.size():
						var key: String = MEMORY_BANKS[who] + SYMBOLS[column]
						_device(key, "lever", (77.0 if who == 0 else 1024.0) + column * 88, 660, who)
						devices[key].enabled = false
		21:
			_resize_antenna()
			_floor("return_rung", 750, 864, 669, "step")
			_floor("lower_socket", 888, 1127, 627, "step")
			_floor("upper_socket", 1321, 1534, 272, "step")
			_sync_units(1002, 627, 1428, 272)
		BOSS:
			_floor("safe_west", 368, 580, 634, "step")
			_floor("safe_east", 1009, 1209, 634, "step")

func _resize_antenna() -> void:
	var deck: Dictionary = decks.antenna
	deck.w = 509.0
	deck.shape.shape.size.x = deck.w
	deck.body.position.x = deck.x + deck.w * 0.5

func _half() -> void:
	if cycle == 1:
		super._half()
		return
	_device("reader", "lever", 1280, 660, 1)
	_device("square", "lever", 163, 660, 0)
	_device("triangle", "lever", 365, 609, 0)
	_device("circle", "lever", 625, 560, 0)

func near_device(i: int, id: String) -> bool:
	if not super.near_device(i, id):
		return false
	if id.begins_with(MEMORY_BANKS[i]):
		return absf(players[i].position.x - devices[id].x) <= 37.0
	return not (stage == 20 and cycle == 2 and id in SHAPE_FLOORS) or aboard(i, SHAPE_FLOORS[id])

func onscreen_signal() -> Array:
	if is_auto(reader) or (host != null and host.broadcast) or not received.is_empty():
		return []
	return private_signal(reader)

func _press(i: int, d: Dictionary) -> void:
	var previous_mistakes := mistakes
	if packet[presses.size()] == d.id:
		var previous := confirmed
		confirmed = maxi(confirmed, presses.size() + 1)
		if confirmed > previous:
			_power_path(i)
	super._press(i, d)
	if mistakes > previous_mistakes and received != packet:
		# Do not keep replaying an incorrect spoken sequence on every retry.
		received.clear()

func _power_path(i: int) -> void:
	if stage == 17:
		art.burst(Vector2(1101 + (confirmed - 1) * 107, 650), Color("60f6df"), 19)
	elif stage == 18:
		var id: String = RUNWAY[confirmed - 1]
		var d: Dictionary = decks[id]
		_enable(id, true)
		art.burst(Vector2(d.x + d.w / 2, d.y - 8), Color("f5ca88"), 19)
	elif stage == 19:
		art.burst(Vector2(1069 + confirmed * 25, decks.coupler.y + 120), Color("69ffe8"), 16)
	if stage in [17, 18, 19]:
		_event("relay_path_"+str(confirmed), i)

func _finish_packet(i: int) -> void:
	if stage == 20 and not previous_journey and not before_puzzles:
		# Only completed rounds enter the record. A rejected input clears the live presses.
		input_history.append_array(presses)
	if stage in [17, 21]:
		super._finish_packet(i)
		return
	if stage == 20 and cycle == 1:
		for id in ["shape_triangle", "return_step", "shape_circle"]:
			_enable(id, true)
		art.burst(Vector2(870, 648), Color("69ffe8"), 24)
		_event("relay_half_live", i)
		super._finish_packet(i)
		confirmed = 0
		return
	flags["signal_"+str(cycle)] = true
	audio.cue("link")
	_event("signal_locked", i)
	for id in SYMBOLS + ["reader"]:
		devices[id].on = true
		devices[id].enabled = false
	match stage:
		18:
			phase = "runway"
			if previous_journey:
				_say(0, "着陸台をつないだよ。アテナ、リフトまでお願い！")
			else:
				devices[RUNWAY_SWITCHES[0]].enabled = true
				_say(0, "地上と空の回路をつないで、リフトを呼ぼう。")
		19:
			phase = "mast"
			devices.mast.enabled = true
			_say(1, "配管が開いた！　ルナ、外の支柱をお願い！")
		20:
			if previous_journey or before_puzzles:
				_begin_meet("左岸の受信完了！　アテナ、真ん中を照らせる？")
			else:
				phase = "memory"
				_enable_memory_bank(1)
				_say(1, "橋にふたりの受信記録が残ってる！", 2.15)
				_event("memory_start")

func memory_actor() -> int:
	return 1 - memory_answers.size()

func memory_back() -> int:
	if memory_answers.is_empty(): return MEMORY_FIRST_BACK
	return MEMORY_FIRST_BACK - MEMORY_ADVANCE[memory_answers[0]]

func journey_readout(query: String) -> String:
	if phase != "memory": return ""
	if "言わない" in query or "教えない" in query or "読まない" in query: return journey_hint()
	if "4つ前" in query or "四つ前" in query or "４つ前" in query or "4個前" in query:
		return "右端が0。4つ前は%sだよ。" % NAMES[input_history[-1 - MEMORY_FIRST_BACK]]
	if not ("記録" in query or "答え" in query or "どの図形" in query or "どの記号" in query):
		return ""
	var name: String = NAMES[input_history[-1 - memory_back()]]
	if memory_actor() == 1: return "右端を0にして、左へ4つ。%sだよ。" % name
	var first := memory_answers[0]
	return "%sの印から右へ%dつ。%sだよ。" % [NAMES[first], MEMORY_ADVANCE[first], name]

func _enable_memory_bank(who: int) -> void:
	for i in 2:
		for symbol in SYMBOLS:
			devices[MEMORY_BANKS[i] + symbol].enabled = i == who

func _begin_meet(line: String) -> void:
	phase = "meet"
	devices.landing_mark.enabled = true
	_say(0, line)

func _memory_use(i: int) -> void:
	if i != memory_actor():
		return
	for symbol in SYMBOLS:
		var key: String = MEMORY_BANKS[i] + symbol
		if not near_device(i, key):
			continue
		var d: Dictionary = devices[key]
		if symbol != input_history[input_history.size() - 1 - memory_back()]:
			mistakes += 1
			bad_key = key
			feedback_time = 2.25
			cooldown[i] = 0.42
			audio.cue("denied")
			_event("memory_wrong", i)
			return
		_accept(d, i, "link")
		d.on = true
		memory_answers.append(symbol)
		bad_key = ""
		feedback_time = 0.0
		memory_age = 0.0
		_memory_spoken = false
		_enable_memory_bank(memory_actor())
		_event("memory_" + ("luna" if i == 0 else "athena"), i)
		if i == 1:
			_say(1, "4つ前は%s。ここに印をつけたよ。" % NAMES[symbol], 2.35)
		else:
			_event("memory_open", i)
			art.burst(Vector2(836, 646), Color("8bffee"), 24)
			_begin_meet("%sで照合完了！　アテナ、橋を照らして。" % NAMES[symbol])
		return

func _memory_tick(dt: float) -> void:
	memory_age += dt
	if _memory_spoken or memory_age < 1.2 or mode == Mode.PAIR:
		return
	_memory_spoken = true
	if memory_actor() == 1:
		if is_auto(0):
			_say(0, "記録の右端が0。そこから左へ4つだね。", 2.45)
	else:
		if is_auto(1) and not is_auto(0):
			_say(1, "印の形で、進む数が変わるみたい。", 2.45)

func _use(i: int) -> void:
	if phase == "memory":
		if cooldown[i] <= 0 and not players[i].form:
			_memory_use(i)
		return
	if cooldown[i] <= 0 and not players[i].form:
		for id in RETURN_TARGETS:
			if not near_device(i, id) or devices[id].on:
				continue
			_mark(id, i, "", "power" if id == "mast" else "hack")
			cooldown[i] = 0.32
			match id:
				"mast":
					_enable("roof_recovery", true)
					devices.roof_catch.enabled = true
					phase = "roof"
					_say(i, "支柱が立ったよ。屋根の受信器まで届くよ！")
				"roof_catch":
					_say(i, "屋根までつながった！　下で合流しよう。")
					_open_exit()
				"landing_mark":
					_say(i, "ここにいるよ！　橋の真ん中で会おう。")
					phase = "crossing"
			return
	super._use(i)

func _machine_step(dt: float) -> void:
	super._machine_step(dt)
	if stage == 17 and phase != "exit" and confirmed > 0:
		_extend_bridge(confirmed / 3.0, dt)
	if stage == 18 and runway_index < RUNWAY.size():
		_runway_step(dt)
	if stage == 19:
		_vertical("coupler", 454.0 - confirmed * 25.0, 135, dt)
	if stage == 20 and cycle == 2 and half_extension < 1.0:
		_extend_east_half(dt)
	if phase == "memory":
		_memory_tick(dt)
	elif phase == "meet" and not memory_answers.is_empty():
		memory_age += dt
	if phase == "crossing":
		_extend_bridge(1.0, dt)
		if extension >= 0.99 and _at_rendezvous(0) and _at_rendezvous(1):
			_mark("relay_met", 0, "届いた！　二人で出口に向かおう。", "link")
			art.burst(Vector2(834, 628), Color("8bffee"), 24)
			_open_exit()
	if stage == BOSS and link_age >= 0:
		_restore_eye(dt)

func runway_powered() -> bool:
	if phase != "runway" or previous_journey or runway_index >= RUNWAY_SWITCHES.size():
		return false
	var sw: Dictionary = devices[RUNWAY_SWITCHES[runway_index]]
	return aboard(0, "quay") and players[0].respawn <= 0 and absf(players[0].position.x - sw.x) <= 39.0

func _runway_step(dt: float) -> void:
	var id: String = RUNWAY[runway_index]
	var landed := aboard(1, id)
	if not previous_journey:
		if phase != "runway":
			return
		var paired: bool = landed and players[1].respawn <= 0 and runway_powered()
		runway_alignment = move_toward(runway_alignment, 1.0 if paired else 0.0, dt * (2.0 if paired else 3.0))
		if runway_alignment < 1.0:
			return
		var sw: Dictionary = devices[RUNWAY_SWITCHES[runway_index]]
		sw.on = true
		art.burst(Vector2(sw.x, sw.y - 9), Color("d5fffa"), 13)
		runway_alignment = 0.0
	elif not landed:
		return
	runway_index += 1
	_event(id, 1)
	audio.cue("signal", 1.0 + runway_index * 0.12)
	var deck: Dictionary = decks[id]
	starts[1] = Vector2(deck.x + deck.w * 0.5, deck.y - 3)
	art.burst(Vector2(deck.x + deck.w * 0.5, deck.y), Color("d5fffa"), 16)
	if runway_index == RUNWAY.size():
		flags.lift_released = true
		_say(1, "リフトを送ったよ。上で待ってる！")
		_open_exit()
	elif not previous_journey:
		devices[RUNWAY_SWITCHES[runway_index]].enabled = true

func _at_rendezvous(i: int) -> bool:
	return aboard(i, "span") and absf(players[i].position.x - 836.0) <= 62.0

func _extend_bridge(target: float, dt: float) -> void:
	extension = move_toward(extension, target, dt * 1.4)
	var d: Dictionary = decks.span
	_enable("span", true)
	d.shape.shape.size.x = maxf(1, d.w * extension)
	d.body.position.x = d.x + d.w * extension * 0.5

func _extend_east_half(dt: float) -> void:
	half_extension = move_toward(half_extension, 1.0, dt * 1.65)
	var d: Dictionary = decks.east_half
	var width := maxf(1.0, d.w * half_extension)
	_enable("east_half", true)
	d.shape.shape.size.x = width
	d.body.position.x = d.x + d.w - width * 0.5

func _open_exit() -> void:
	if stage == BOSS and link_age < 2.35:
		return
	super._open_exit()

func _restore_eye(dt: float) -> void:
	var stage_floor: Dictionary = decks.dais
	if phase != "exit" or aboard(0, "dais") or aboard(1, "dais"):
		_vertical("dais", 513, 91, dt)
		for id in STATIONS:
			devices[id].y = stage_floor.y
	if not flags.has("eye_answer") and link_age >= 1.75:
		flags.eye_answer = true
		response_origin = elapsed
		_event("eye_answer")
		audio.cue("signal", 1.33484)
		art.burst(BEACON, Color("8bffee"), 29)

func _external(i: int) -> bool:
	return (host == null or not host.library.playing) and super._external(i)

func _transmit(i: int) -> void:
	_transmission_lock = true
	super._transmit(i)
	_transmission_lock = false

func _say(id: int, line: String, duration := 2.2, external := false) -> void:
	var saved := received.duplicate()
	super._say(id, line, duration, external)
	if not _transmission_lock and (not external or _radio_line.search(line.strip_edges().to_lower()) == null):
		received.assign(saved)

func _guide(i: int, snapshot: Dictionary) -> Dictionary:
	var a = players[i]
	if a.respawn > 0 or elapsed < 0.72 + i * 0.14:
		return Walk.STILL
	if phase == "exit":
		return _reach_exit(i)
	if stage == BOSS:
		return sentinel.guide(self, i)
	if stage == 21 and phase == "sync":
		return Walk.STILL if link_age >= 0 else _sync_approach(i)
	if phase == "memory":
		if memory_actor() != i or memory_age < 1.2:
			return Walk.STILL
		var symbol := input_history[input_history.size() - 1 - memory_back()]
		# Keep the explanation and the handoff readable before automated input.
		return _memory_approach(i, MEMORY_BANKS[i] + symbol, memory_age >= 2.45)
	var jobs := _return_targets(i)
	if not jobs.is_empty():
		return _return_step(i, jobs[0])
	if phase == "input" and stage == 20 and cycle == 2 and i == 0:
		if received.size() > presses.size() and signal_age >= 1.04:
			return _shape_approach(received[presses.size()])
		return Walk.STILL
	if phase in ["scan", "input"]:
		return super._guide(i, snapshot)
	return Walk.STILL

func _live_input(i: int, snapshot: Dictionary, dt: float) -> Dictionary:
	var action := super._live_input(i, snapshot, dt)
	if stage == BOSS and is_auto(i) and sentinel.attack != "" and players[i].respawn <= 0:
		return sentinel.retreat(self, i)
	return action

func _return_targets(i: int) -> Array[String]:
	match phase:
		"runway":
			if runway_index < RUNWAY.size():
				if i == 1:
					return [RUNWAY[runway_index]]
				if not previous_journey:
					return [RUNWAY_SWITCHES[runway_index]]
			if absf(players[0].position.x - RUNWAY_DOCK) > 17.0 and i == 0:
				return ["lift_dock"]
		"mast":
			if i == 0:
				return ["mast"]
		"roof":
			if i == 1:
				return ["roof_catch"]
		"meet":
			if i == 1:
				return ["landing_mark"]
		"crossing":
			return ["meet_center"]
	return []

func journey_options(i: int) -> Array[Dictionary]:
	var choices: Array[Dictionary] = []
	if cleared or players[i].respawn > 0:
		return choices
	if phase == "memory" and memory_actor() == i:
		for symbol in SYMBOLS:
			choices.append({"target":MEMORY_BANKS[i] + symbol, "label":"照合台で「%s」を答える" % NAMES[symbol]})
		return choices
	for id in _return_targets(i):
		var label: String = RETURN_TARGETS.get(id, "橋の真ん中で相棒と合流")
		if id in RUNWAY:
			label = "点灯した着陸台に降りる %d / %d" % [runway_index + 1, RUNWAY.size()]
		elif id in RUNWAY_SWITCHES:
			label = "地上の管制板 %d に立って相棒の着陸を待つ" % (runway_index + 1)
		elif id == "lift_dock":
			label = "地上のリフト乗り場で待つ"
		choices.append({"target":id, "label":label})
	if phase in ["scan", "input", "exit", "repair", "sync"]:
		choices.assign(RadioTasks.base_options(self, i))
		if stage == 20 and cycle == 2 and phase == "input":
			for option in choices:
				option.label = SHAPE_DESTINATIONS[option.target] + "に着地して合わせる"
	return choices

func journey_step(i: int, job: Dictionary) -> Dictionary:
	var id: String = job.target
	if id.begins_with(MEMORY_BANKS[i]) and devices.has(id):
		if devices[id].on:
			return {"finished":true}
		if phase != "memory" or memory_actor() != i:
			return {"error":"target_unavailable"}
		if mistakes != job.get("memory_mistakes", mistakes):
			return {"error":"memory_rejected"}
		job.memory_mistakes = mistakes
		return _memory_approach(i, id)
	if id == "exit":
		return {"finished":true} if at_exit(players[i]) else _reach_exit(i)
	if id == "meet_center":
		return {"finished":true} if flags.has("relay_met") else _return_step(i, id)
	if id == "lift_dock":
		if phase != "runway" or absf(players[0].position.x - RUNWAY_DOCK) <= 17.0:
			return {"finished":true}
		return _return_step(i, id)
	if id in RUNWAY:
		if RUNWAY.find(id) < runway_index:
			return {"finished":true}
		return _return_step(i, id) if id in _return_targets(i) else {"error":"target_unavailable"}
	if id in RUNWAY_SWITCHES:
		if RUNWAY_SWITCHES.find(id) < runway_index:
			return {"finished":true}
		return _return_step(i, id) if id in _return_targets(i) else {"error":"target_unavailable"}
	if id in RETURN_TARGETS:
		if devices.get(id, {}).get("on", false):
			return {"finished":true}
		return _return_step(i, id) if id in _return_targets(i) else {"error":"target_unavailable"}
	if stage == 21 and id in STATIONS:
		return {"finished":true} if link_age >= 0 else _sync_approach(i)
	if stage == 20 and cycle == 2 and id in SYMBOLS:
		if job.has("before"):
			if uses.get(id, 0) > job.before:
				return {"finished":true}
			if mistakes != job.mistakes:
				return {"error":"signal_rejected"}
		else:
			job.before = int(uses.get(id, 0))
			job.mistakes = mistakes
		return _shape_approach(id) if phase == "input" and i == 0 else {"error":"target_unavailable"}
	return RadioTasks.base_step(self, i, job)

func _memory_approach(i: int, id: String, submit := true) -> Dictionary:
	return Walk._go(players[i], devices[id].x, false, submit and near_device(i, id))

func _return_step(i: int, id: String) -> Dictionary:
	var a = players[i]
	if id == "lift_dock":
		return Walk._go(a, RUNWAY_DOCK)
	if id in RUNWAY_SWITCHES:
		return Walk._go(a, devices[id].x)
	if id in RUNWAY:
		var d: Dictionary = decks[id]
		return _fly_and_land(a, d.x + d.w * 0.5, d.y)
	if id == "meet_center":
		var x := 803.0 if i == 0 else 873.0
		return Walk._go(a, x if extension >= 0.99 or i == 1 else 695.0)
	var dest: Dictionary = devices[id]
	match id:
		"mast":
			if decks.coupler.y + decks.coupler.h >= 656:
				return Walk.STILL
			if a.form:
				return Walk._go(a, dest.x, false, false, a.position.x > 1210)
		"roof_catch":
			if not near_device(i, id) or a.form:
				return _fly_and_land(a, dest.x, dest.y)
		"landing_mark":
			if half_extension < 0.99:
				return Walk._go(a, 960)
	return Walk._go(a, dest.x, false, true)

func _shape_approach(id: String) -> Dictionary:
	var a = players[0]
	var d: Dictionary = devices[id]
	var x: float = a.position.x
	var y: float = a.position.y
	if id == "circle" and y > 570 and not (y < 620 and x > 447):
		return Walk._go(a, 513, y > 619 and absf(x - 513) < 110)
	return Walk._go(a, d.x, y > d.y + 10 and absf(x - d.x) < 120, near_device(0, id))

func _fly_and_land(a, x: float, y: float) -> Dictionary:
	var p: Vector2 = a.position
	if a.grounded and absf(p.y - y) < 7:
		return Walk._go(a, x, false, false, a.form)
	if not a.form and not a.grounded:
		return Walk._go(a, x)
	if absf(p.x - x) < 32 and p.y <= y:
		return Walk._go(a, x, false, false, not a.form, 1)
	if p.y > y - 18:
		return Walk._go(a, p.x if p.y > y + 100 else x, false, false, not a.form, -1)
	return Walk._go(a, x, false, false, not a.form)

func _sync_approach(i: int) -> Dictionary:
	var a = players[i]
	var d: Dictionary = devices[STATIONS[i]]
	if i == 0:
		if decks.duct.y + decks.duct.h > 628:
			return Walk.STILL
		return Walk._go(a, d.x, a.position.y > d.y + 12 and a.position.x > 776,
			not d.on and near_device(i, d.id), a.form)
	if near_device(i, d.id) and not a.form:
		return Walk._go(a, d.x, false, not d.on)
	return _fly_and_land(a, d.x, d.y)

func _reach_exit(i: int) -> Dictionary:
	var a = players[i]
	if stage == 18 and i == 1 and a.position.y < 390 and a.position.x < 1376:
		return _fly_and_land(a, 1408, 400)
	return Guide._home(self, a, i)

func objective() -> String:
	if stage == BOSS:
		if phase == "exit":
			return "ATLASからの応答を受け取り、二人で出口へ"
		if link_age >= 0:
			return "修復した足場に乗って、ATLASの応答を待とう"
		if sentinel.attack == "pulse":
			return "床に電流がくる。近くの退避台へ"
		if sentinel.attack == "laser":
			return "縞の照準から離れて、光が消えるのを待とう"
		return sentinel.hint(self)
	match phase:
		"exit":
			if stage == 18 and players[0].position.y > 415:
				return "アテナが送った右のリフトに乗って、上で合流しよう"
			return "復旧した経路で二人が合流しよう"
		"runway":
			if previous_journey:
				return "アテナは次の着陸台へ　%d / %d　ルナは下のリフト乗り場へ" % [runway_index + 1, RUNWAY.size()]
			return "地上と空の回路を合わせてリフトを動かそう　%d / %d" % [runway_index, RUNWAY.size()]
		"mast":
			return "開いた配管を通って、外の支柱を起こそう"
		"roof":
			return "屋根に届いた電気で、受信器を固定しよう"
		"memory":
			return "アテナは右の照合台で答えよう" if memory_actor() == 1 else "ルナは左の照合台で答えよう"
		"meet":
			return "合流地点を照らして、二つの橋をつなごう"
		"crossing":
			return "つながった橋の真ん中で合流しよう"
		"sync":
			if link_age >= 0:
				return "届いた！　二人の周波数が重なった"
			return "上下の経路を渡り、二つの回路の周波数を合わせよう"
		"input":
			if bad_key != "" and feedback_time > 0:
				return "同じ信号を最初から合わせよう"
			if received.is_empty():
				return ("ルナ" if reader == 0 else "アテナ") + "は読取機で読んだ図形の順番を相棒に伝えよう"
			if stage == 20 and cycle == 2:
				return "聞いた図形の床に降りて受信しよう　%d / %d" % [presses.size(), packet.size()]
			return "聞いた信号を順番に合わせよう　%d / %d" % [presses.size(), packet.size()]
	return super.objective()

func journey_hint() -> String:
	if stage == BOSS:
		return sentinel.hint(self)
	match phase:
		"runway":
			if previous_journey:
				return "アテナは点灯した着陸台を左からたどる。ルナは下のリフト乗り場へ。"
			return "ルナは地上の管制板、アテナは同じ番号の着陸台へ。二人で少し立ち止まり、左から順につなごう。"
		"mast":
			return "ルナは月の姿で配管から出て、元に戻って支柱に送電。"
		"roof":
			return "アテナはフクロウで右の受信器へ。着地して変身を解除しよう。"
		"memory":
			if memory_actor() == 1:
				return "記録の右端が最新で0。左へ4マス進み、その図形を右の照合台で答えよう。"
			return "%sの印から右へ%dマス。右隣を1として数え、その図形を左の照合台で答えよう。" % [
				NAMES[memory_answers[0]], MEMORY_ADVANCE[memory_answers[0]]]
		"meet":
			return "アテナは右の半橋にあるハック端末へ。ルナは左岸で待とう。"
		"crossing":
			return "二人とも中央の橋に乗ろう。"
		"sync":
			return "ルナは低い踏み段から金色の装置へ。アテナは右上の足場で水色の装置へ。"
	return super.objective()

func read_state() -> Dictionary:
	var state := super.read_state()
	state.relay.confirmed = confirmed
	if stage == 18:
		state.relay.runway_landed = runway_index
		if phase == "runway" and not previous_journey:
			state.relay.runway_powered = runway_powered()
			state.relay.runway_alignment = runway_alignment
	if stage == 20:
		if phase == "memory" or memory_answers.size() == 2:
			state.relay.memory = {"history":input_history.duplicate(), "actor":memory_actor(),
				"back":memory_back() if phase == "memory" else -1, "answers":memory_answers.duplicate()}
		for platform in state.platforms:
			if platform.id == "east_half":
				platform.x += platform.w * (1.0 - half_extension)
				platform.w *= half_extension
	if stage == BOSS:
		state.relay.answered = flags.has("eye_answer")
	return state
