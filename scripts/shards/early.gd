extends RefCounted

const Walk := preload("res://scripts/partner_plan.gd")

static func step(g, i: int, state: Dictionary) -> Dictionary:
	var a = g.players[i]
	if g.signal_found:
		if state.has("return_x"):
			var x: float = state.return_x
			if not a.grounded or absf(a.position.x - x) > 12.0:
				return Walk._go(a, x, false, false, a.form)
			state.erase("return_x")
		if state.get("under_duct", false) and a.position.y < 684.0:
			return Walk._go(a, 151.0)
		if state.get("cargo_return", false) and a.position.y < 644.0:
			return Walk._go(a, 248.0)
		if g.stage == 5 and not "release" in g.devices:
			return _after_crate(g, a, state)
		return {}
	if a.respawn > 0.0:
		return Walk.STILL
	var p: Vector2 = a.position
	match g.stage:
		1:
			# The floor beneath the shard is within jumping distance even before the plates latch.
			return _under(a, g.signal_point.x)
		2, 10:
			if i == 1 and not "lock" in g.flags:
				if g.balance < 0.90:
					state.help = "左の天秤に乗って。右の皿が上がったら、かけらに跳ぶよ。"
				return {}
			if p.y < 351.0 and p.x >= 972.0:
				return _jump(a, 991.0, 979.0, true, state, 1020.0)
			if "lock" not in g.flags:
				state.help = "右の皿からかけらに届くよ。私は左の皿を下げるから、右から跳んでみて。"
			return {}
		3:
			if p.y < 360.0 and p.x > 789.0:
				return _under(a, g.signal_point.x, state, 1174.0)
			if "lock" in g.flags and p.y > 420.0:
				return {"error":"リフトが降りたから上の通路に届かないよ。上にいる相棒に頼むか、リフトを上げるところからやり直そう。"}
			if i == 0:
				state.help = "かけらは上の通路にあるよ。下の送電は私がするから、アテナはリフトで上がってね。"
			if i == 1 and not "cell" in g.flags:
				state.help = "下の受電器に送電するとリフトで上がれるよ。ルナ、先に送電して。"
			return {}
		4:
			if i == 0 and not "lock" in g.flags:
				state.help = "アテナが手前の端末を操作すると、奥の足場へ行けるよ。"
			if "light_power" in g.devices:
				return _light_room(g, i, state)
			if p.y > 572.0 and p.y <= 619.0 and p.x > 663.0:
				return _jump(a, 786.0, 846.0, false, state, 860.0)
			if p.y <= 621.0 and p.x > 662.0 and p.x < 1204.0:
				return _under(a, g.signal_point.x)
			return {}
		5:
			if "release" in g.devices:
				return _wind_intake(g, i, state)
			if "valve" in g.flags and (p.x > 879.0 or i == 1):
				if a.form:
					return Walk._go(a, 914.0, false, false, p.x > 904.0)
				return _under(a, g.signal_point.x, state, 932.0)
			if i == 1:
				state.help = "配管の下を月で通って弁を開けて。管が上がるとかけらに向かえるよ。"
			return {}
		6:
			if "route_far" in g.devices:
				return _wind_tower(g, i, state)
			if i == 1 and p.y > 250.0 and (p.x > 385.0 or a.form):
				return Walk._go(a, 494.0, false, false, not a.form, -1.0)
			if i == 0 and p.y < 334.0 and p.x >= 493.0:
				return _jump(a, 517.0, 496.0, true, state, 543.0)
			if i == 0 and not "lock" in g.flags:
				state.help = "アテナが塔の上の端末を操作すると、リフトでかけらに届くよ。"
			return {}
		7:
			if g.aboard(i, "ferry") and g.decks.ferry.x > 1087.0:
				return _jump(a, 1176.0, 1274.0, false, state, 1274.0)
			if p.x > g.decks.goal.x and a.grounded:
				return {"error":"かけらは移動床の上だよ。移動床にいる相棒に頼むか、入口からもう一度、移動中に跳んで取ろう。"}
			state.help = ["アテナ、対岸の端末を操作して。移動床に乗れたら跳んで取るよ。", "ルナが送電すると対岸の端末へ行けるよ。二人で移動床に乗って取りに行こう。"][i]
			return {}
		8:
			if g.feed == g.Feed.LIFT:
				if i == 1 and p.x > 971.0 and not g.at_top(a) and not g.lift_up:
					return Walk._go(a, 1088.0, false, true)
				return {"error":"橋の上にかけらがあるよ。アテナが端末を操作して、電力を橋に戻して。"}
			if g.extension > 0.98 and (i == 1 or g.latched):
				if p.x < 381.0 or p.y < 571.0:
					return _under(a, g.signal_point.x, state, 813.0)
			if i == 1 and g.feed == g.Feed.OFF:
				state.help = "橋の上にかけらがあるよ。ルナ、左の電源から送電して。"
			if i == 0 and g.feed == g.Feed.CHANNEL:
				state.help = "送電中は動けないよ。アテナが右の端末で橋を固定したら取りに行ける。"
			return {}
		9, 11:
			if i == 1 and p.y < 346.0 and p.x > 683.0:
				if a.form:
					return Walk._go(a, 780.0, false, false, true)
				return _under(a, g.signal_point.x, state, 730.0)
			if i == 0:
				return {"error":"かけらは配管の屋根にあるよ。フクロウで上がれるアテナに頼んで。"}
			return {}
		12:
			if g.carriage_running and g.aboard(i, "carriage") and g.decks.carriage.x > 823.0:
				return _jump(a, 929.0, 1118.0, false, state)
			if "docked" in g.flags:
				return {"error":"かけらは台車が通ったレールの上だよ。入口から台車に乗って、途中で跳んで取ろう。"}
			state.help = "二人で台車に乗って、黄色と水色の端末を動かしてから取りに行くよ。"
			return {}
		13:
			if i == 0 and p.y > 500.0:
				if p.y > 620.0:
					return Walk._go(a, 371.0, p.x > 235.0 and p.x < 386.0)
				return Walk._go(a, 593.0, p.x > 360.0 and p.x < 437.0)
			if p.y < 504.0 and p.x > 449.0:
				if i == 0 and "weight" not in g.flags:
					state.cargo_return = true
				return _under(a, g.signal_point.x, state, 744.0)
			return {}
		14:
			if p.x > 978.0 and p.x < 1148.0 and p.y < 594.0 and g.pulse_left.east > 0.84:
				return _jump(a, 1050.0, 1239.0, false, state, 1260.0)
			if i == 1 and not "supply" in g.flags:
				state.help = "ルナが最初の受電器に送電すると、時限足場を渡れるよ。かけらは二つ目の足場の上だよ。"
			return {}
		15:
			if "east_lock" in g.flags:
				if p.x > 1350.0 and p.y > 570.0:
					return _jump(a, 1480.0, 1350.0, true, state, 1350.0)
				return _jump(a, 1213.0, 1351.0, false, state, 1351.0)
			return {}
		16:
			if i == 0:
				return {"error":"かけらは屋根の端末の上にあるよ。フクロウになれるアテナに頼んで。"}
			if p.x > 495.0 and p.x < 863.0 and p.y < 352.0:
				if a.form:
					return Walk._go(a, 700.0, false, false, true)
				return _under(a, g.signal_point.x, state, 801.0)
			return {}
	return {}

static func _under(a, x: float, state: Dictionary = {}, landing := -1.0) -> Dictionary:
	return _jump(a, x, x, false, state, landing)

static func _jump(a, approach: float, target: float, left: bool, state: Dictionary, landing := -1.0) -> Dictionary:
	if not a.grounded:
		return Walk._go(a, state.get("in_air", target))
	if a.form or a.cast:
		return Walk._go(a, approach, false, false, a.form)
	var ready: bool = a.position.x <= approach + 4.0 if left else a.position.x >= approach - 4.0
	if approach == target:
		ready = absf(a.position.x - approach) < 7.0
	if ready:
		state.in_air = target
		if landing > 0.0:
			state.return_x = landing
		return Walk._go(a, target, true)
	state.erase("in_air")
	return Walk._go(a, approach)

static func _after_crate(g, a, state: Dictionary) -> Dictionary:
	if not "weight" in g.flags or a.position.x > 1398.0:
		return {}
	if not a.grounded and state.get("vaulting", false):
		return Walk._go(a, 1450.0)
	var takeoff: bool = a.grounded and absf(a.position.x - 1204.0) < 6.0
	state.vaulting = takeoff
	return Walk._go(a, 1450.0 if takeoff else 1204.0, takeoff)

static func _light_room(g, i: int, state: Dictionary) -> Dictionary:
	var a = g.players[i]
	var p: Vector2 = a.position
	if i == 1 and "lock" in g.flags and not "cell" in g.flags:
		state.help = "ルナが奥の受電器に送電したら、灯台の先にあるかけらへ行けるよ。"
	if not "cell" in g.flags or (i == 1 and not "beacon" in g.flags):
		return {}
	if p.x < 967.0 and p.y <= 465.0:
		return Walk._go(a, 1060.0)
	if p.x < 967.0 or p.y > 542.0:
		return {}
	if g.extension < 0.97:
		return Walk.STILL
	if not a.grounded or p.x > 1414.0:
		return _under(a, g.signal_point.x, state, 1517.0)
	if g.aboard(i, "lantern"):
		return _jump(a, 1367.0, 1517.0, false, state, 1517.0)
	return Walk._go(a, 1517.0)

static func _wind_intake(g, i: int, state: Dictionary) -> Dictionary:
	var a = g.players[i]
	var p: Vector2 = a.position
	if p.y < 541.0 and p.x > 350.0:
		if i == 0 and not "valve" in g.flags:
			state.under_duct = true
		return _under(a, g.signal_point.x, state, 617.0)
	if p.x > 651.0:
		if i == 0:
			return Walk._go(a, 151.0, false, false, not a.form)
		if g.decks.crate.x > 809.0:
			return {"error":"箱が配管から離れたので、右から屋根には届かないよ。入口からやり直して、先に左の踏み台から登ろう。"}
		return _intake_box(g, a, state)
	if a.form:
		return Walk._go(a, 151.0, false, false, p.x < 164.0)
	if not a.grounded:
		return Walk._go(a, state.get("climb", 282.0))
	if g.aboard(i, "step"):
		state.climb = 515.0
		return Walk._go(a, 515.0, p.x > 279.0) if p.x > 279.0 else Walk._go(a, 294.0)
	state.climb = 282.0
	return Walk._go(a, 282.0, p.x > 146.0)

static func _intake_box(g, a, state: Dictionary) -> Dictionary:
	var box: Dictionary = g.decks.crate
	if not a.grounded:
		return Walk._go(a, state.get("climb", box.x + 9.0))
	if g.aboard(1, "crate"):
		state.climb = 623.0
		return Walk._go(a, 623.0, true) if a.position.x < box.x + 14.0 else Walk._go(a, box.x + 8.0)
	var left: bool = a.position.x < box.x
	var launch: float = box.x - 63.0 if left else box.x + box.w + 63.0
	state.climb = box.x + 12.0 if left else box.x + box.w - 16.0
	return Walk._go(a, state.climb, true) if absf(a.position.x - launch) < 9.0 else Walk._go(a, launch)

static func _wind_tower(g, i: int, state: Dictionary) -> Dictionary:
	if g.route == "near":
		return {"error":"手前の止まり木を選んだので、奥の足場が出ていないよ。この区間をやり直して奥に送電しよう。"}
	if i == 0 and g.route.is_empty() and "relay_power" in g.flags:
		var a = g.players[i]
		if not g.aboard(i, "relay_walk"):
			return g._climb_luna(i, true)
		return Walk._go(a, g.devices.route_far.x, false, true)
	if i == 0:
		state.help = "かけらは奥の止まり木にあるよ。私は奥へ送電するから、アテナはフクロウで飛んで取ってね。"
	if i == 1 and g.route.is_empty() and "relay_power" in g.flags:
		state.help = "かけらは奥の止まり木にあるよ。ルナが奥に送電したら取りに行ける。"
		return g.journey_step(i, {"target":"recommend_far"}) if g.route_request.is_empty() else {}
	return {}
