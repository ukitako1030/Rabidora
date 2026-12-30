extends "res://scripts/chamber.gd"

const Walk := preload("res://scripts/partner_plan.gd")
const GROUND := 690.0
const DOCK := 710.0
const SUMMIT := 300.0
const WELL := 1196.0
const APPROACH := 534.0
const ROUTE_DECKS := ["entry", "footstep", "blade_low", "landing", "blade_high", "relay_walk"]
const ORDERS := {
	"valve":"月で点検口の弁を開く",
	"release":"低い段から配管の上へ跳び、箱の荷止めを外す",
	"push":"相棒と箱を右の吸気口に押し込む",
	"trim_low":"フクロウで一段目の制御台に着地し、下の羽根を水平に固定する",
	"trim_high":"二段目の制御台へ飛び、上の羽根を水平に固定する",
	"relay_power":"二枚の羽根を跳び渡って中段へ送電する",
	"recommend_near":"近い止まり木を提案する。短い飛行で吸気口を固定できる",
	"recommend_far":"奥の止まり木を提案する。中継台を挟むと記憶のかけらに届く",
	"route_near":"近い止まり木へ送電する。短い飛行で合流できる",
	"route_far":"奥の止まり木へ送電する。着地が一回増え、記憶のかけらに届く",
	"clamp_near":"近い止まり木に着地し、吸気口を固定する",
	"clamp_far":"中継台へ一度着地し、奥のかけらを回収して吸気口を固定する",
	"brake":"下のリフトに乗り、ブレーキへ送電する",
	"board":"リフトに乗り、相棒と箱の重りで塔頂へ向かう",
	"exit":"出口で相棒と合流する"
}

var checkpoints: Array[Vector2] = []
var route := ""
var route_request := ""
var carriage := "docked"
var board_wait := 0.0
var separation := 0.0

func _build_bodies() -> void:
	if stage == 5:
		starts = [Vector2(119, GROUND - 4), Vector2(203, GROUND - 4)]
		_floor("lower", -12, 1192, GROUND)
		_floor("far_bank", 1289, 1684, GROUND)
		_floor("well", 1192, 1289, 754, "step")
		_floor("step", 183, 339, 611, "step")
		_floor("duct", 354, 651, 532, "pipe", 120)
		_floor("crate", 791, 881, 600, "box", 90)
		_device("valve", "mini", 523, GROUND, 0)
		_device("release", "hack", 507, 532, 1)
		_device("weight", "pad", 1241, 754)
		exit = Vector2(1526, GROUND)
		signal_point = Vector2(630, 414)
	else:
		starts = [Vector2(128, 696), Vector2(212, 696)]
		_floor("entry", -12, 425, 700)
		_floor("footstep", 249, 413, 621, "step")
		_floor("blade_low", 466, 622, 550, "step", 18)
		_floor("landing", 674, 804, 480, "step")
		_floor("blade_high", 849, 994, 409, "step", 18)
		_floor("relay_walk", 1046, 1217, 341, "step")
		_floor("perch_low", 388, 513, 462, "step")
		_floor("perch_high", 752, 912, 327, "step")
		_floor("near_perch", 957, 1144, 214, "step")
		_floor("far_stop", 964, 1105, 234, "step")
		_floor("far_perch", 1220, 1364, 185, "step")
		_floor("lift_approach", 1178, 1300, APPROACH, "step")
		_floor("dock", 1155, 1344, DOCK)
		_floor("carriage", 1329, 1482, DOCK, "lift")
		_floor("summit", 1474, 1684, SUMMIT, "step")
		_floor("crate", 1029, 1119, 568, "box", 90)
		for key in ["blade_low", "blade_high", "near_perch", "far_stop", "far_perch", "lift_approach"]:
			_enable(key, false)
		_device("trim_low", "hack", 448, 462, 1)
		_device("trim_high", "hack", 829, 327, 1)
		_device("relay_power", "power", 1124, 341, 0)
		_device("route_near", "power", 1084, 341, 0)
		_device("route_far", "power", 1180, 341, 0)
		_device("recommend_near", "lever", 780, 327, 1)
		_device("recommend_far", "lever", 882, 327, 1)
		_device("clamp_near", "hack", 1052, 214, 1)
		_device("clamp_far", "hack", 1301, 185, 1)
		_device("brake", "power", 1368, DOCK, 0)
		exit = Vector2(1572, SUMMIT)
		signal_point = Vector2(1315, 143)
	_device("exit", "goal", exit.x, exit.y)
	for d in devices.values():
		d.enabled = false
	_update_devices()

func reset_level(with_sound := true) -> void:
	route = ""
	route_request = ""
	carriage = "docked"
	board_wait = 0.0
	separation = 0.0
	super.reset_level(with_sound)
	checkpoints.assign(starts)
	_update_devices()

func _opening_line() -> void:
	_say(0, "月なら下を通れそう。上の札に、箱と同じ印があるね。" if stage == 5 else "あの箱、鎖につながってる。風が通れば塔を登れそう。", 3.6)

func _update_devices() -> void:
	devices.exit.enabled = true
	if stage == 5:
		devices.valve.enabled = true
		devices.release.enabled = true
		devices.weight.enabled = true
		return
	devices.trim_low.enabled = true
	devices.trim_high.enabled = "trim_low" in flags
	devices.relay_power.enabled = "trim_high" in flags and not "relay_power" in flags
	for choice in ["near", "far"]:
		devices["route_" + choice].enabled = "relay_power" in flags and route.is_empty()
		devices["recommend_" + choice].enabled = "relay_power" in flags and route.is_empty()
	devices.clamp_near.enabled = route == "near"
	devices.clamp_far.enabled = route == "far" and "far_landing" in flags
	devices.brake.enabled = "intake_fixed" in flags

func can_change(i: int) -> bool:
	return i == (0 if stage == 5 else 1)

func near_device(i: int, id: String) -> bool:
	var d: Dictionary = devices[id]
	var a = players[i]
	return d.enabled and a.grounded and a.respawn <= 0 and absf(a.position.y - d.y) < 12 and absf(a.position.x - d.x) < 42

func _use(i: int) -> void:
	if cooldown[i] > 0.0:
		return
	var a = players[i]
	var closest := ""
	var distance := INF
	for d in devices.values():
		var dx := absf(a.position.x - d.x)
		if d.who == i and near_device(i, d.id) and dx < distance:
			closest = d.id
			distance = dx
	if closest.is_empty():
		hud.notify(journey_hint())
		return
	if closest == "valve" and not a.form:
		hud.notify("月の姿で配管を通ろう")
		return
	if closest != "valve" and a.form:
		hud.notify("着地して元の姿で操作しよう")
		return
	if closest == "brake" and (not _rider(i) or carriage != "docked"):
		return
	if closest.begins_with("recommend_"):
		var requested := closest.trim_prefix("recommend_")
		if route_request != requested:
			_recommend(requested)
		return
	if closest in flags:
		return
	cooldown[i] = 0.27
	a.facing = 1 if a.position.x < devices[closest].x else -1
	a.velocity.x = 0
	match closest:
		"valve":
			_mark(closest, i, "配管がつながったよ。箱の印、こっちにもある！", "switch")
		"release":
			_mark(closest, i, "荷止めを外したよ。下で一緒に押そう！", "hack")
		"trim_low":
			_mark(closest, i, "下の羽根を水平にしたよ。足場にして！", "hack")
			_enable("blade_low", true)
		"trim_high":
			_mark(closest, i, "二枚目も止めたよ。中段へ電気を届けられる？", "hack")
			_enable("blade_high", true)
		"relay_power":
			_mark(closest, i, "上の止まり木まで電気が届いたよ。どっちにする？", "power")
		"route_near", "route_far":
			route = closest.trim_prefix("route_")
			_enable("near_perch" if route == "near" else "far_stop", true)
			_mark(closest, i, "手前の止まり木を出したよ！" if route == "near" else "中継台を出したよ。着いたら奥の台が開くよ！", "power")
		"clamp_near", "clamp_far":
			flags.intake_fixed = true
			_enable("lift_approach", true)
			_mark(closest, i, "風路を固定したよ。二人とも、下の乗り場へ！", "hack")
		"brake":
			_mark(closest, i, "ブレーキに電気を入れたよ。二人で乗れば上がる！", "power")
	_update_devices()

func _recommend(requested: String) -> void:
	route_request = requested
	for choice in ["near", "far"]:
		devices["recommend_" + choice].on = choice == requested
	_mark("recommend_" + requested, 1, "手前の台から固定できそう。" if requested == "near" else "奥の台から、かけらまで届きそう。", "signal")

func _machine_step(dt: float) -> void:
	if stage == 5:
		_step_intake(dt)
	else:
		_step_tower(dt)
	if "unlock" in flags:
		door = move_toward(door, 1.0, dt * 2.25)

func _step_intake(dt: float) -> void:
	if "weight" in flags:
		return
	var crate: Dictionary = decks.crate
	if crate.x >= WELL - 0.1:
		_vertical("crate", 664.0, 168.0, dt)
		if crate.y >= 663.9:
			_mark("weight", 0, "箱がはまった！　この風、塔まで届いてる。", "lift")
			_unlock()
		return
	if not ("valve" in flags and "release" in flags):
		return
	for i in 2:
		var a = players[i]
		var gap: float = crate.x - a.position.x
		push[i] = not a.form and a.grounded and absf(a.position.y - GROUND) < 4.0 and gap >= 0.0 and gap < 68.0 and last_inputs[i].axis > 0.1
	if push[0] and push[1]:
		_move("crate", minf(WELL, crate.x + 142.0 * dt), crate.y)
		if crate.x >= WELL - 0.1:
			push = [false, false]

func _rider(i: int) -> bool:
	var a = players[i]
	var d: Dictionary = decks.carriage
	return aboard(i, "carriage") and a.position.x > d.x + 11.0 and a.position.x < d.x + d.w - 10.0

func _step_tower(dt: float) -> void:
	if route == "far" and "far_landing" not in flags and aboard(1, "far_stop"):
		_enable("far_perch", true)
		_mark("far_landing", 1, "ここで一息。奥の止まり木が開いた！", "switch")
		_update_devices()
	match carriage:
		"docked":
			board_wait = board_wait + dt if "brake" in flags and _rider(0) and _rider(1) else 0.0
			if board_wait > 0.40:
				carriage = "rising"
				separation = 0.0
				_mark("ascend", 0, "鎖が張った。あの箱が私たちを持ち上げてる！", "lift")
		"rising":
			var d: Dictionary = decks.carriage
			var safe := true
			for a in players:
				if a.respawn > 0.0 or a.position.x < d.x - 7.0 or a.position.x > d.x + d.w + 7.0 or a.position.y > d.y + 20.0:
					safe = false
			separation = 0.0 if safe else separation + dt
			if separation > 0.18:
				carriage = "returning"
				board_wait = 0.0
				_event("lift_return")
				_say(1, "入口まで台を戻すよ。風とブレーキはそのまま。")
			else:
				_vertical("carriage", SUMMIT, 139.0, dt)
				if d.y <= SUMMIT + 0.1:
					carriage = "summit"
					for i in 2:
						checkpoints[i] = Vector2(1505 + i * 36, SUMMIT - 4.0)
					_unlock()
		"returning":
			_vertical("carriage", DOCK, 181.0, dt)
			if decks.carriage.y >= DOCK - 0.1:
				carriage = "docked"
	devices.brake.y = decks.carriage.y
	var travel := clampf((DOCK - decks.carriage.y) / (DOCK - SUMMIT), 0.0, 1.0)
	_vertical("crate", lerpf(568, 808, travel), 180.0, dt)

func _advance_player(id: int, action: Dictionary, dt: float) -> void:
	var a = players[id]
	if a.respawn > 0.0:
		a.respawn -= dt
		if a.respawn <= 0.0:
			a.spawn(checkpoints[id])
			art.burst(checkpoints[id], Color("8afcfe"), 16)
			_event("respawn", id)
		return
	super._advance_player(id, action, dt)
	_save_checkpoint(id)
	if a.position.y > (SUMMIT + 250.0 if carriage == "summit" else 858.0):
		attempts += 1
		audio.cue("fall")
		_event("fall", id)
		a.respawn = 0.36
		a.visible = false
		a.grounded = false
		ai_memory[id].clear()
		_say(1 - id, "大丈夫、足場で待ってる。", 1.4)

func _save_checkpoint(i: int) -> void:
	var a = players[i]
	if not a.grounded:
		return
	if stage == 5:
		if "weight" in flags and a.position.x > 1295.0:
			checkpoints[i] = Vector2(1349 + 70 * i, GROUND - 4.0)
		elif "valve" in flags and "release" in flags and a.position.x > 681.0 and checkpoints[i].x < 1000.0:
			checkpoints[i] = Vector2(1094.0 + 37.0 * i, GROUND - 4.0) if "weight" in flags else Vector2(700.0 + 33.0 * i, GROUND - 4.0)
		return
	if carriage == "summit":
		return
	if "intake_fixed" in flags:
		if aboard(i, "dock") or (carriage == "docked" and _rider(i)):
			checkpoints[i] = Vector2(1240 + i * 62, DOCK - 4.0)
			return
		if is_equal_approx(checkpoints[i].y, DOCK - 4.0):
			return
		if aboard(i, "lift_approach"):
			checkpoints[i] = Vector2(1218 + i * 43, APPROACH - 4.0)
			return
	var safe_decks := ROUTE_DECKS if i == 0 else ["perch_low", "perch_high", "near_perch", "far_stop", "far_perch"]
	for key in safe_decks:
		if aboard(i, key) and decks[key].y < checkpoints[i].y + 4.0:
			var d: Dictionary = decks[key]
			checkpoints[i] = Vector2(d.x + d.w * 0.5, d.y - 4.0)
			break

func check_signal() -> void:
	if stage == 5 or devices.clamp_far.enabled:
		super.check_signal()

func objective() -> String:
	if stage == 5:
		return "風の通った出口で合流しよう" if "weight" in flags else "二人で吸気口を開こう"
	if "unlock" in flags:
		return "塔頂で二人そろって先へ"
	if "intake_fixed" in flags:
		return "二人でリフトに乗って塔頂へ"
	if not route.is_empty():
		return "選んだ足場から吸気口を固定しよう"
	if "relay_power" in flags:
		if _mcp_route():
			if route_request.is_empty(): return "アテナが手前か奥の止まり木を提案しよう"
			return "アテナの提案は%sの台。ルナが止まり木を選ぼう" % ("奥" if route_request == "far" else "手前")
		return "止まり木を選ぼう"
	return "送風塔に風を通そう"

func _mcp_route() -> bool:
	return mode == Mode.WATCH and host != null and host.link.mcp_quiz_pair() and not unassisted_watch()

func journey_hint() -> String:
	if stage == 5:
		if "valve" not in flags or "release" not in flags:
			return "配管の下に月の弁、上に荷止めがあるよ。"
		return "箱と右の吸気口は同じ印。二人で左から押してみよう。" if "weight" not in flags else "吸気口に落ちた箱は踏み台になるよ。"
	if "trim_high" not in flags:
		return "アテナが下の制御台に着地して、下の羽根を止めよう。" if "trim_low" not in flags else "アテナは上の制御台へ。ルナは止まった下の羽根を渡れるよ。"
	if "relay_power" not in flags:
		return "羽根を跳び渡って、ルナが中段の回路へ送電しよう。"
	if route.is_empty():
		if _mcp_route(): return objective()
		if is_auto(0) and not is_auto(1):
			return "上の左右の端末で提案しよう。T でルナに手前か奥を頼んでもいいよ。"
		return "手前の台はすぐ着ける。奥の台ならもう一度着地して、かけらにも届くよ。"
	if "intake_fixed" not in flags:
		return "アテナが止まり木の端末を固定すると、箱を重りにできるよ。"
	if carriage == "returning":
		return "台が乗り場に戻るよ。風とブレーキは復旧済み。"
	return "右下の乗り場へ降りよう。ルナが台に乗ってブレーキへ送電。" if "unlock" not in flags else "塔頂の右で合流しよう。"

func journey_options(i: int) -> Array[Dictionary]:
	var choices: Array[Dictionary] = []
	if cleared or players[i].respawn > 0.0:
		return choices
	for target in _targets(i):
		var label: String = ORDERS[target]
		if not route_request.is_empty() and target == "route_" + route_request:
			label = "アテナの提案：" + label
		choices.append({"target":target, "label":label})
	return choices

func _targets(i: int) -> Array[String]:
	if "unlock" in flags:
		if at_exit(players[i]):
			return []
		return ["exit"]
	if stage == 5:
		var target := "valve" if i == 0 else "release"
		if target not in flags:
			return [target]
		if "valve" in flags and "release" in flags:
			return ["push"]
		return []
	if i == 0:
		if "trim_high" in flags and "relay_power" not in flags:
			return ["relay_power"]
		if "relay_power" in flags and route.is_empty():
			if mode == Mode.WATCH and route_request.is_empty():
				return []
			return ["route_near", "route_far"]
		if "intake_fixed" in flags and "brake" not in flags:
			return ["brake"]
	else:
		if "trim_low" not in flags:
			return ["trim_low"]
		if "trim_high" not in flags:
			return ["trim_high"]
		if "relay_power" in flags and route.is_empty() and route_request.is_empty():
			return ["recommend_near", "recommend_far"]
		if not route.is_empty() and "intake_fixed" not in flags:
			return ["clamp_" + route]
	if "intake_fixed" in flags and not _rider(i):
		return ["board"]
	return []

func _guide(i: int, _snapshot: Dictionary) -> Dictionary:
	if players[i].respawn > 0.0 or elapsed < 0.50:
		return Walk.STILL
	var choices := _targets(i)
	if not choices.is_empty():
		var target: String = choices[0]
		if target == "route_near":
			if route_request.is_empty():
				return Walk.STILL
			if route_request == "far":
				target = "route_far"
		var step := journey_step(i, {"target":target})
		if not step.has("finished") and not step.has("error"):
			return step
	if stage == 5 and i == 0 and "valve" in flags and "release" not in flags:
		return Walk._go(players[i], 724, false, false, players[i].form and players[i].position.x > 685)
	if stage == 5 and i == 1 and "release" in flags and "valve" not in flags:
		return Walk._go(players[i], 731)
	if stage == 6 and i == 0 and "trim_low" in flags and "trim_high" not in flags:
		return _climb_luna(i, false)
	return Walk.STILL

func journey_local_order(i: int, query: String) -> String:
	if host == null or stage != 6 or not ("relay_power" in flags and route.is_empty()):
		return ""
	if "手前" not in query and "近い" not in query and "奥" not in query:
		return ""
	var choice := "far" if "奥" in query else "near"
	var target := ("route_" if i == 0 else "recommend_") + choice
	if target not in _targets(i):
		return ""
	var accepted: Dictionary = host.pilot.accept(self, i, {"cmd":"task","target":target})
	return ("奥の止まり木にするね。" if choice == "far" else "手前の止まり木にするね。") if accepted.ok else "止まり木を切り替えられないみたい。"

func journey_step(i: int, job: Dictionary) -> Dictionary:
	var key: String = job.target
	var a = players[i]
	if key in flags or (key == "push" and "weight" in flags) or (key == "exit" and at_exit(a)) or (key == "board" and (carriage == "summit" or _rider(i))):
		return {"finished":true}
	if key.begins_with("recommend_") and not route.is_empty():
		return {"finished":true}
	if key.begins_with("route_") and not route.is_empty():
		return {"error":"target_unavailable"}
	if key not in _targets(i):
		return {"error":"target_unavailable"}
	match key:
		"valve":
			return Walk._go(a, 523, false, a.form, not a.form and a.position.x > 121.0)
		"release":
			return _release(a)
		"push":
			if a.form:
				return Walk._go(a, 725, false, false, a.position.x > 685.0)
			if a.position.x >= decks.crate.x - 12.0:
				ai_memory[i].back_to_box = true
			if ai_memory[i].get("back_to_box", false):
				var return_x: float = decks.crate.x - 55.0
				if not a.grounded or a.position.x > return_x + 7.0:
					return Walk._go(a, return_x, a.position.x > decks.crate.x + decks.crate.w + 16.0
						and a.position.x < decks.crate.x + decks.crate.w + 70.0)
				ai_memory[i].erase("back_to_box")
			return Walk._go(a, decks.crate.x + 25.0)
		"trim_low", "trim_high", "recommend_near", "recommend_far", "clamp_near", "clamp_far":
			if key == "clamp_far" and "far_landing" not in flags:
				return _fly_to(a, Vector2(1030, 234))
			return _fly_to(a, Vector2(devices[key].x, devices[key].y), true)
		"relay_power":
			return _climb_luna(i, true)
		"route_near", "route_far":
			if not aboard(i, "relay_walk"):
				return _climb_luna(i, true)
			return Walk._go(a, devices[key].x, false, true)
		"brake", "board":
			if carriage != "docked":
				return Walk.STILL if _rider(i) else Walk._go(a, 1264 + i * 34.0)
			return Walk._go(a, (1368.0 if i == 0 else 1436.0), false, key == "brake", a.form)
		"exit":
			if stage == 5:
				var x: float = a.position.x
				return Walk._go(a, exit.x + (-40 if i == 0 else 38), a.position.y >= 662.0 and x > 1094.0 and x < 1290.0, false, a.form and x > 689.0)
			return Walk._go(a, exit.x + (-32 if i == 0 else 34), false, false, a.form)
	return Walk.STILL

func _release(a) -> Dictionary:
	if not a.grounded:
		return Walk._go(a, ai_memory[1].get("release_hop", a.position.x))
	if aboard(1, "duct"):
		return Walk._go(a, 507, false, true)
	if aboard(1, "step"):
		if a.position.x < 280.0:
			return Walk._go(a, 300.0)
		ai_memory[1].release_hop = 507.0
		return Walk._go(a, 507.0, true)
	ai_memory[1].release_hop = 271.0
	return Walk._go(a, 271.0, a.position.x > 147.0 and a.position.x < 324.0)

func _fly_to(a, target: Vector2, use := false) -> Dictionary:
	var p: Vector2 = a.position
	if a.grounded and absf(p.y - target.y) < 4.0 and absf(p.x - target.x) < 43.0:
		return Walk._go(a, target.x, false, use and not a.form, a.form)
	var vertical := -1.0 if p.y > target.y - 19.0 else 0.0
	if absf(p.x - target.x) < 13.0 and (p.y < target.y - 13.0 or (p.y < target.y + 4.0 and a.velocity.y > 0.0)):
		vertical = 0.87
	return Walk._go(a, target.x, false, false, not a.form, vertical)

func _climb_luna(i: int, onward: bool) -> Dictionary:
	var a = players[i]
	if not a.grounded:
		return Walk._go(a, ai_memory[i].get("hop", a.position.x))
	for n in range(ROUTE_DECKS.size() - 1, -1, -1):
		var key: String = ROUTE_DECKS[n]
		if not aboard(i, key):
			continue
		if n == ROUTE_DECKS.size() - 1:
			return Walk._go(a, 1124, false, onward)
		var here: Dictionary = decks[key]
		var next: Dictionary = decks[ROUTE_DECKS[n+1]]
		if not next.enabled:
			return Walk._go(a, here.x + here.w / 2.0)
		var launch: float = 222.0 if n == 0 else here.x + here.w - 43.0
		if a.position.x < launch:
			return Walk._go(a, launch + 12.0)
		var dest: float = next.x + next.w * 0.46
		ai_memory[i].hop = dest
		return Walk._go(a, dest, true)
	if aboard(i, "perch_low") or aboard(i, "perch_high"):
		var perch: Dictionary = decks.perch_low if aboard(i, "perch_low") else decks.perch_high
		ai_memory[i].hop = perch.x + perch.w + 87.0
		return Walk._go(a, ai_memory[i].hop)
	return Walk._go(a, 304.0)

func read_state() -> Dictionary:
	var state := super.read_state()
	state.wind = {"part":1 if stage == 5 else 2, "route":route, "proposed":route_request,
		"carriage":carriage, "checkpoints":[{"x":checkpoints[0].x,"y":checkpoints[0].y},
			{"x":checkpoints[1].x,"y":checkpoints[1].y}]}
	return state
