extends "res://scripts/chamber.gd"

const ExtraGuide := preload("res://scripts/extra/extra_guide.gd")
const RAIL_WEST := 382.0
const RAIL_EAST := 1266.0
const PULSE_DURATION := 2.9
const SHUTTER_GROUND := 650.0
const SHUTTER_CLOSED := 348.0
const SHUTTER_CLEAR := 222.0
const LIFT_UPPER := 345.0
const LIFT_LOWER := 690.0

var checkpoints: Array[Vector2] = []
var pulse_left := {"west": 0.0, "east": 0.0}
var carriage_running := false
var carriage_returning := false

func _build_bodies() -> void:
	starts = [Vector2(134, 647), Vector2(230, 647)]
	exit = Vector2(1540, 650)
	match stage:
		12:
			_floor("west", -12, 424, 650)
			_floor("carriage", RAIL_WEST, RAIL_WEST + 184, 650, "car", 30)
			_floor("east", 1290, 1684, 650)
			_device("drive", "power", RAIL_WEST + 55, 650, 0)
			_device("pilot", "hack", RAIL_WEST + 137, 650, 1)
			signal_point = Vector2(1006, 536)
		13:
			_floor("lower", -12, 1684, 650)
			_floor("stair", 280, 410, 570, "step")
			_floor("relay_deck", 449, 770, 490, "step")
			_floor("crate", 644, 738, 564, "box", 86)
			_device("relay", "hack", 593, 490, 1)
			_device("hold", "pad", 705, 490, 1)
			_device("weight", "pad", 1114, 650)
			signal_point = Vector2(751, 377)
		14:
			_floor("start", -12, 433, 653)
			_floor("pulse_west", 499, 675, 633, "step")
			_enable("pulse_west", false)
			_floor("island", 747, 900, 613)
			_floor("pulse_east", 973, 1149, 587, "step")
			_enable("pulse_east", false)
			_floor("goal", 1223, 1684, 560)
			_device("supply", "power", 210, 653, 0)
			_device("clock_west", "lever", 365, 653)
			_device("clock_east", "lever", 836, 613)
			signal_point = Vector2(1058, 467)
			exit.y = 560
		15:
			_floor("hall", -12, 1684, SHUTTER_GROUND)
			_floor("west_shutter", 535, 594, SHUTTER_CLOSED, "wall", 302)
			_floor("east_shutter", 999, 1058, SHUTTER_CLOSED, "wall", 302)
			_device("west_hold", "pad", 340, SHUTTER_GROUND, 0)
			_device("west_lock", "hack", 727, SHUTTER_GROUND, 1)
			_device("east_hold", "pad", 853, SHUTTER_GROUND, 1)
			_device("east_lock", "power", 1200, SHUTTER_GROUND, 0)
			_floor("archive", 1280, 1408, 550, "step")
			signal_point = Vector2(1348, 500)
		16:
			starts = [Vector2(155, 687), Vector2(245, 687)]
			_floor("ground", -12, 1365, LIFT_LOWER)
			_floor("vent", 486, 863, LIFT_UPPER, "pipe", 301)
			_floor("vent_lock", 760, 798, 646, "wall", 44)
			_floor("ascender", 1164, 1362, LIFT_UPPER, "lift", 27)
			_floor("goal", 1350, 1684, LIFT_UPPER)
			_device("roof", "hack", 649, LIFT_UPPER, 1)
			_device("valve", "mini", 683, LIFT_LOWER, 0)
			_device("lift_power", "power", 1020, LIFT_LOWER, 0)
			signal_point = Vector2(792, 227)
			exit.y = LIFT_UPPER
	_device("exit", "goal", exit.x, exit.y)
	checkpoints.assign(starts)

func reset_level(with_sound := true) -> void:
	pulse_left = {"west": 0.0, "east": 0.0}
	carriage_running = false
	carriage_returning = false
	super.reset_level(with_sound)

func can_change(_i: int) -> bool:
	return stage == 16

func _use(i: int) -> void:
	if cooldown[i] > 0.0:
		return
	for d in devices.values():
		if d.kind in ["goal", "pad"] or d.who not in [-1, i] or not near_device(i, d.id):
			continue
		if d.id.begins_with("clock_"):
			_start_clock(d.id.trim_prefix("clock_"), i)
			return
		if d.on:
			continue
		var a = players[i]
		if a.form != (d.kind == "mini"):
			audio.cue("denied")
			_say(i, "月に変身して通気口へ！" if d.kind == "mini" else "元の姿で操作しよう。")
			return
		match d.id:
			"drive", "pilot":
				if not aboard(i, "carriage"):
					continue
				_operate(d, i, "送電したよ。二人そろったら出発！" if i == 0 else "操縦盤を起動。二人で乗っていこう！")
			"relay":
				_operate(d, i, "水色の床で待ってるね。貨物を押して！")
			"supply":
				_operate(d, i, "充電できたよ。時計を動かそう！")
			"west_lock":
				_operate(d, i, "一枚目を固定したよ。次は私が水色の床に乗るね！")
			"east_lock":
				if "west_lock" not in flags:
					audio.cue("denied")
					_say(i, "先にアテナが一枚目を固定して！")
					return
				_operate(d, i, "二枚目も固定！　アテナ、合流しよう。")
				_unlock()
			"roof":
				_operate(d, i, "天窓から通気口のロックを解除したよ！")
			"valve":
				if "roof" not in flags:
					_say(i, "上のロックが残ってるよ。アテナ、お願い！")
					return
				_operate(d, i, "通れた！　向こうで電源を入れるね。")
				_enable("vent_lock", false)
			"lift_power":
				if "valve" not in flags:
					continue
				_operate(d, i, "リフトを呼んだよ。二人で乗ろう！")
		return
	if "unlock" not in flags:
		hud.notify(objective())

func _operate(d: Dictionary, i: int, line: String) -> void:
	cooldown[i] = 0.28
	var a = players[i]
	a.facing = 1 if a.position.x < d.x else -1
	a.velocity.x = 0
	var cue := "power" if d.kind == "power" else ("hack" if d.kind == "hack" else "switch")
	_mark(d.id, i, line, cue)

func _start_clock(side: String, i: int) -> void:
	if "supply" not in flags:
		_say(i, "ルナ、黄色い電源をお願い！")
		return
	if pulse_left[side] > PULSE_DURATION - 0.4:
		return
	pulse_left[side] = PULSE_DURATION
	cooldown[i] = 0.12
	var id := "clock_" + side
	_mark(id, i, "", "switch")

func _pad(id: String, live: bool) -> bool:
	var d: Dictionary = devices[id]
	var a = players[d.who]
	var pressed: bool = live and near_device(d.who, id) and absf(a.position.x - d.x) < 56.0
	if pressed != d.on:
		d.on = pressed
		if pressed:
			audio.cue("switch")
			_event(id + "_down", d.who)
	return pressed

func _machine_step(dt: float) -> void:
	match stage:
		12: _roll_carriage(dt)
		13: _sort_cargo(dt)
		14: _tick_clocks(dt)
		15: _shutters(dt)
		16: _raise_ascender(dt)
	if "unlock" in flags:
		door = move_toward(door, 1.0, dt * 2.25)

func _roll_carriage(dt: float) -> void:
	if "docked" in flags:
		return
	var x: float = decks.carriage.x
	if carriage_running:
		for a in players:
			if a.position.y > 806.0 or (x > 566.0 and a.grounded and a.position.x < 424.0):
				carriage_running = false
				carriage_returning = true
				_event("carriage_return")
				break
	if carriage_returning:
		x = move_toward(x, RAIL_WEST, 252.0 * dt)
		carriage_returning = x > RAIL_WEST
	elif carriage_running:
		x = move_toward(x, RAIL_EAST, 238.0 * dt)
	elif "drive" in flags and "pilot" in flags and aboard(0, "carriage") and aboard(1, "carriage"):
		carriage_running = true
		_mark("depart", 1, "出発！　光るレールを進むよ。", "lift")
	_move("carriage", x, 650)
	devices.drive.x = x + 55.0
	devices.pilot.x = x + 137.0
	if x >= RAIL_EAST:
		carriage_running = false
		for i in 2:
			checkpoints[i] = Vector2(1340 + i * 68, 647)
		_mark("docked", 0, "着いた！　出口はすぐそこだよ。", "plate")
		_unlock()

func _sort_cargo(dt: float) -> void:
	var live := _pad("hold", "relay" in flags)
	if "weight" in flags:
		return
	var cargo: Dictionary = decks.crate
	var luna = players[0]
	push[0] = live and luna.grounded and absf(luna.position.y - 650.0) < 4.0 and cargo.x - luna.position.x < 27.0 and luna.position.x < cargo.x and last_inputs[0].axis > 0.1
	push[1] = live
	if push[0]:
		_move("crate", move_toward(cargo.x, 1067.0, 159.0 * dt), cargo.y)
	if cargo.x >= 1067.0:
		_mark("weight", 0, "荷物が届いた！　箱を飛び越えよう。")
		_unlock()

func _tick_clocks(dt: float) -> void:
	for side in pulse_left:
		var before: float = pulse_left[side]
		if before <= 0.0:
			continue
		pulse_left[side] = maxf(before - dt, 0.0)
		var active: bool = pulse_left[side] > 0.0
		_enable("pulse_" + side, active)
		devices["clock_" + side].on = active
		if not active:
			_event("clock_" + side + "_expired")
	for i in 2:
		if aboard(i, "island"):
			checkpoints[i] = Vector2(782 + i * 58, 610)
		elif aboard(i, "goal"):
			checkpoints[i] = Vector2(1280 + i * 70, 557)
	if aboard(0, "goal") and aboard(1, "goal"):
		_unlock()

func _shutters(dt: float) -> void:
	for side in ["west", "east"]:
		var id: String = side + "_shutter"
		var d: Dictionary = decks[id]
		var locked_open: bool = side + "_lock" in flags
		var held := _pad(side + "_hold", side == "west" or "west_lock" in flags)
		var target := SHUTTER_CLEAR if locked_open or held else SHUTTER_CLOSED
		# Do not close on a player whose route intersects the gate.
		if target == SHUTTER_CLOSED:
			for a in players:
				if a.respawn <= 0.0 and a.position.x > d.x - 26.0 and a.position.x < d.x + d.w + 26.0 and a.position.y > d.y + d.h:
					target = d.y
					break
		_vertical(id, target, 324.0, dt)

func _raise_ascender(dt: float) -> void:
	if "lift_power" not in flags:
		return
	if "launch" not in flags and decks.ascender.y >= LIFT_LOWER and aboard(0, "ascender") and aboard(1, "ascender"):
		charge_time += dt
		if charge_time > 0.32:
			_mark("launch", 1, "二人そろった！　天窓に向かうよ。", "lift")
	elif "launch" not in flags:
		charge_time = 0.0
	if "launch" in flags and "unlock" not in flags:
		for a in players:
			if a.position.y > decks.ascender.y + 38.0:
				flags.erase("launch")
				charge_time = 0.0
				_event("ascender_return")
				break
	_vertical("ascender", LIFT_UPPER if "launch" in flags else LIFT_LOWER, 194.0, dt)
	if "launch" in flags and decks.ascender.y <= LIFT_UPPER:
		for i in 2:
			checkpoints[i] = Vector2(1414 + i * 56, 342)
		_unlock()

func _advance_player(id: int, action: Dictionary, dt: float) -> void:
	var spawning: bool = players[id].respawn > 0.0
	# Chamber uses starts for respawns. Keep the original points available for reset.
	var original: Vector2 = starts[id]
	if spawning:
		starts[id] = checkpoints[id]
	super._advance_player(id, action, dt)
	starts[id] = original

func _guide(i: int, _snapshot: Dictionary) -> Dictionary:
	return ExtraGuide.decide(self, i)

func objective() -> String:
	if "unlock" in flags:
		return "二人で光る出口に入ろう"
	match stage:
		12:
			if carriage_running: return "二人で搬送台車に乗って対岸へ"
			if carriage_returning: return "台車が戻ったら二人で乗り直そう"
			return "台車に乗り、ルナが送電。アテナが操縦盤を起動"
		13:
			if "relay" in flags: return "アテナは水色の床を保持。ルナは貨物を左から押そう"
			return "アテナは段差を登って上の中継端末をハッキング"
		14:
			if "supply" not in flags: return "ルナが黄色い電源に送電して時計を起動"
			if checks_at_island(): return "島の時計を操作。光る足場を経由して対岸へ"
			return "手前の時計を操作。光る足場を経由して島へ"
		15:
			if "west_lock" in flags: return "アテナは水色の床を保持。ルナは奥の黄色い端末へ"
			return "ルナは黄色い床を保持。アテナは一枚目の先の端末へ"
		16:
			if "lift_power" in flags: return "二人で右の昇降床に乗り天窓へ"
			if "valve" in flags: return "ルナは通気口を出て変身を解除し、黄色い電源へ"
			if "roof" in flags: return "ルナは月に変身し、通気口のスイッチを操作"
			return "アテナはフクロウで屋根に上がり、端末をハッキング"
	return ""

func checks_at_island() -> bool:
	return checkpoints[0].x > 747.0 or checkpoints[1].x > 747.0

func read_state() -> Dictionary:
	var state := super.read_state()
	state["chapter"] = "EX"
	state["room"] = stage
	state["machinery"] = {
		"pulse_left": pulse_left.duplicate() if stage == 14 else {},
		"carriage_running": carriage_running,
		"carriage_returning": carriage_returning,
		"lift_running": "launch" in flags and "unlock" not in flags,
	}
	return state
