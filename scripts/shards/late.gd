extends RefCounted

const Walk := preload("res://scripts/partner_plan.gd")

static func step(g, i: int, state: Dictionary) -> Dictionary:
	var a = g.players[i]
	if a.respawn > 0.0:
		return {}
	state.erase("help")
	if g.signal_found:
		return _return_from_detour(g, i, state)
	match g.stage:
		17, 20:
			if g.phase != "exit" or g.extension < 0.99:
				state.help = "先に信号をそろえて橋をつなごう。"
				return {}
			return _jump_to_shard(g, i)
		18:
			var runway: bool = g.decks.has("runway_middle")
			if i != 1:
				return _ask_athena("着陸台の上")
			if (runway and g.runway_index < 2) or (not runway and g.phase != "exit"):
				state.help = "読取機の図形を順番どおりに合わせて。"
				return {}
			if runway:
				state.return_deck = "runway_middle" if g.phase != "exit" else "runway_east"
				return _fly_to_shard(g, i, 321.0, 778.0)
			state.flying = true
			return _fly_to_shard(g, i, 333.0, 792.0)
		19:
			if i != 1:
				return _ask_athena("屋根の高さ")
			if g.phase != "exit":
				state.help = "配管の読取機から信号を送って。支柱が開いたら送電もお願い。"
				return {}
			var roof := "roof_recovery" if g.decks.has("roof_recovery") else "duct"
			var deck: Dictionary = g.decks[roof]
			state.flying = true
			return _fly_to_shard(g, i, 339.0, 1208.0, deck)
		21:
			if i != 1:
				return _ask_athena("配管の上")
			if g.link_age < 0.0:
				state.help = "ルナ側の装置を操作して、同期が終わるまでそこで待って。"
				return {}
			if a.position.y > 360.0 and a.position.x > 695.0:
				state.flying = true
				return _fly_to_shard(g, i, 305.0, 850.0)
			state.flying = true
			return _fly_to_shard(g, i, 265.0, 548.0, g.decks.duct)
		22:
			if g.link_age < 0.0 or (g.phase != "exit" and g.sentinel.attack != ""):
				state.help = "装置を操作して、先に二人の回路を同期しよう。"
				return {}
			return _jump_to_shard(g, i, "dais")
		23:
			if "belt_power" not in g.flags:
				state.help = "ルナ側の電源でベルトを右向きにしよう。"
				return {}
			if g.decks.has("relay_tray") and "belt_relay" not in g.flags:
				state.help = "ベルトの上の中継器にも送電しよう。"
				return {}
			return _jump_to_shard(g, i)
		24:
			if i != 1:
				return _ask_athena("ピストンの上")
			if "press_lock" in g.flags and a.position.y > g.PRESS_HIGH + 30.0:
				return {"error":"今はピストンが上で固定されていて戻れないよ。取りに行くなら、上の制御盤を操作する前に声をかけて。"}
			if a.position.y > g.PRESS_HIGH + 7.0:
				if "intake" not in g.flags:
					state.help = "ルナは月になって下の点検口を操作して。ピストンが動いたら取りに行くよ。"
				return {}
			return _jump_to_shard(g, i)
		25:
			if g.decks.has("relay_perch"):
				if i != 1:
					return _ask_athena("高い停留台の上")
				if "tile_anchor" not in g.flags:
					return {}
				state.return_deck = "relay_perch"
				if g.aboard(i, "relay_perch") or a.form and a.position.x < 825:
					return g.drive_target(i, "memory_roof")
				return _fly_to_shard(g, i, 283.0, 711.0, g.decks.heat_screen)
			if g.extension < 0.99:
				state.help = "先にアテナが補助橋をつなごう。"
				return {}
			return _jump_to_shard(g, i)
		26:
			if g.link_age < 0.0:
				state.help = "蒸気を止めて、中央の装置を二人で同期しよう。"
				return {}
			if g.decks.has("core_lift"):
				if g.decks.core_lift.y < 544.0:
					return {"error":"今は炉心の台が上まで来ているよ。取りに行くなら、上がり始める前に声をかけて。"}
				return Walk._go(a, g.signal_point.x)
			return _jump_to_shard(g, i)
		32:
			if i != 1:
				if "reunited" not in g.flags:
					state.help = "アテナに引き上げ機を動かしてもらおう。桟橋に着いたら取りに行くよ。"
					return {}
				state.luna_perch = true
				var takeoff: bool = g.aboard(i, "summit") and a.position.x < 1450.0
				return Walk._go(a, 1265.0 if takeoff or not a.grounded or g.aboard(i, "memory_perch") else 1436.0, takeoff)
			if "crossed_mirror" not in g.flags:
				state.help = "下の柱から順番に送電して。二台目のゴンドラで渡ったら取りに行くよ。"
				return {}
			state.return_deck = "summit"
			return _fly_to_shard(g, i, 277.0, 1265.0)
		33:
			if i == 0:
				if "roof_landing" not in g.flags:
					state.help = "アテナに踏み板と点検リフトをお願い。屋根に上がったら取りに行くよ。"
					return {}
				if not g.aboard(i, "roof") and not g.aboard(i, "memory_rail") and not state.get("jumping", false):
					return {}
				state.jumping = true
				return _jump_to_shard(g, i)
			if a.position.x < 1400 and "roof_winch" not in g.flags:
				state.help = "下の隔壁と排水ポンプをお願い。次に東の屋根へ戻ったら取りに行くよ。"
				return {}
			state.return_deck = "roof"
			return _fly_to_shard(g, i, 377.0, 1488.0)
		34:
			if i != 1:
				if "choir_landing" not in g.flags:
					state.help = "下の受信機まで進んで、二人で最後の台に乗ろう。上に着いたら取りに行くよ。"
					return {}
				state.luna_balcony = true
				return Walk._go(a, 1169.0)
			if "return_weight" not in g.flags:
				state.help = "中央の整備床から調律皿を起動して。"
				return {}
			if not state.has("return_deck"):
				state.return_deck = "choir" if "choir_landing" in g.flags else "high_spur"
			return _fly_to_shard(g, i, 217.0, 1169.0)
		35:
			if i == 0:
				if "heard_atlas" in g.flags and not state.get("jumping", false):
					return {"error":"今は観測台まで渡ったところだよ。瞳の上のかけらはフクロウで飛べるアテナにお願い。"}
				if "focus_ready" not in g.flags:
					state.help = "上の端末を操作して桟橋に上がろう。"
					return {}
				if not g.aboard(i, "eyebrow") and not g.aboard(i, "memory_eye") and not state.get("jumping", false):
					return {}
				state.jumping = true
				return _jump_to_shard(g, i)
			if "heard_atlas" in g.flags and "heard_landing" not in g.flags:
				state.help = "今は返事のゴンドラに乗ろう。向こうに着いたら取りに戻るね。"
				return {}
			if a.position.x < 1110 and "east_receiver" not in g.flags:
				return {}
			if not state.has("return_deck"):
				state.return_deck = "hearing" if "heard_landing" in g.flags else ("observatory" if "focus_ready" in g.flags else "east_crow")
			return _fly_to_shard(g, i, 178.0, 1375.0, g.decks.exit_screen)
	return {}

static func _ask_athena(place: String) -> Dictionary:
	return {"error":"かけらは%sにあるよ。ここはフクロウで飛べるアテナに任せて。" % place}

static func _jump_to_shard(g, i: int, floor_id := "") -> Dictionary:
	var a = g.players[i]
	var x: float = g.signal_point.x
	if a.grounded and not floor_id.is_empty() and not g.aboard(i, floor_id):
		var deck: Dictionary = g.decks[floor_id]
		var edge := clampf(a.position.x, deck.x, deck.x + deck.w)
		return Walk._go(a, x, absf(a.position.x - edge) < 62.0)
	var dx: float = absf(a.position.x - x)
	var y: float = a.position.y - g.signal_point.y
	return Walk._go(a, x, dx < 82.0 and y > 68.0, false, a.form)

static func _fly_to_shard(g, i: int, height: float, x: float, barrier := {}) -> Dictionary:
	var a = g.players[i]
	var desired := height
	var target := x
	if not barrier.is_empty() and barrier.enabled and a.position.y > barrier.y - 15.0:
		var left: float = barrier.x
		var right: float = left + barrier.w
		if a.position.y >= barrier.y and a.position.x > left - 25.0 and a.position.x < right + 25.0:
			target = right + 37.0 if a.position.x >= left + barrier.w / 2.0 else left - 37.0
			desired = a.position.y
		elif (a.position.x < left and x > left - 20.0) or (a.position.x > right and x < right + 20.0):
			target = a.position.x
			desired = minf(height, barrier.y - 27.0)
	var vertical := clampf((desired - a.position.y) / 10.0, -1.0, 1.0)
	return Walk._go(a, target, false, false, not a.form, vertical)

static func _return_from_detour(g, i: int, state: Dictionary) -> Dictionary:
	var a = g.players[i]
	if state.get("luna_balcony", false):
		if g.aboard(i, "twin_car") or g.aboard(i, "choir"):
			state.erase("luna_balcony")
			return {}
		var takeoff: bool = g.aboard(i, "memory_balcony") and a.position.x < 1150.0
		if g.aboard(i, "memory_balcony"):
			return Walk._go(a, 1054.0, takeoff)
		return Walk._go(a, 1102.0)
	if state.get("luna_perch", false):
		if g.aboard(i, "summit"):
			return {}
		if g.aboard(i, "memory_perch") or state.get("leaving_perch", false):
			var takeoff: bool = g.aboard(i, "memory_perch") and a.position.x > 1296.0
			state.leaving_perch = state.get("leaving_perch", false) or takeoff
			return Walk._go(a, 1472.0, takeoff)
		return Walk._go(a, 1270.0)
	if g.stage == 35 and i == 0 and state.get("jumping", false):
		if g.aboard(i, "observatory"):
			state.erase("jumping")
			return {}
		return Walk._go(a, 1600.0, a.position.x > 1408.0)
	if state.has("return_deck"):
		var id: String = state.return_deck
		if id == "hearing" and not state.get("refueled", false):
			if not g.aboard(i, "memory_eye"):
				return _land(g, i, "memory_eye")
			state.refueled = true
		if g.aboard(i, id) and not a.form:
			state.erase("return_deck")
			return {}
		return _land(g, i, id)
	if state.get("flying", false) and a.form:
		return Walk._go(a, a.position.x, false, false, true)
	return {}

static func _land(g, i: int, id: String) -> Dictionary:
	var a = g.players[i]
	var d: Dictionary = g.decks[id]
	# Use the uncovered part of the platform, beside the two ledges above it.
	var x: float = 1296.0 if g.stage == 35 and id == "east_crow" else d.x + d.w * 0.5
	if g.aboard(i, id):
		return Walk._go(a, x, false, false, a.form)
	var y: float = d.y
	var same_column: bool = absf(a.position.x - x) < minf(30.0, d.w * 0.3)
	var target_y: float = y + 4.0 if same_column and a.position.y <= y else y - 28.0
	return _fly_to_shard(g, i, target_y, x)
