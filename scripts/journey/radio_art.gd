extends "res://scripts/relay/relay_art.gd"

const Rules := preload("res://scripts/basic_rules.gd")
const BRASS := Color("d6a16d")
const SIGNAL_DARK := Color("2b5266")

func _backdrop() -> void:
	super._backdrop()
	match game.stage:
		17:
			_bridge_piers()
		18:
			_runway_wiring()
		19:
			_roof_wiring()
		20:
			_half_bridge_wiring()
		21:
			_frequency_routes()
		22:
			if game.sentinel.part >= 2 and game.phase != "exit":
				_refuges()

func _bridge_piers() -> void:
	for i in 3:
		var x := 1125.0 + 107.0 * i
		var active: bool = i < game.confirmed
		var y := 674.0 if active else 751.0
		_part("power", Rect2(x - 37, y - 24, 74, 47), BRASS if active else Muted)
		_cable(Vector2(x, y + 19), Vector2(x, 955), Sea, active)
		draw_rect(Rect2(x - 19, y - 5, 38, 4), Sea if active else SIGNAL_DARK)

func _runway_wiring() -> void:
	var origin := Vector2(480, 430)
	for j in game.RUNWAY.size():
		var d: Dictionary = game.decks[game.RUNWAY[j]]
		var end := Vector2(d.x + d.w * 0.5, d.y)
		var elbow := Vector2(end.x, origin.y + 23)
		_cable(origin, elbow, BRASS, d.enabled)
		_cable(elbow, end, BRASS, d.enabled)
		if not d.enabled:
			draw_dashed_line(Vector2(d.x, d.y + 3), Vector2(d.x + d.w, d.y + 3),
				Color(Chalk, 0.52), 3, 9)
		origin = end + Vector2(0, 23)
	var dock := Vector2(1173, 696)
	_cable(origin, dock, Sea, game.flags.has("lift_released"))
	if not game.previous_journey and game.phase in ["runway", "exit"]:
		for j in game.RUNWAY_SWITCHES.size():
			var sw: Dictionary = game.devices[game.RUNWAY_SWITCHES[j]]
			var deck: Dictionary = game.decks[game.RUNWAY[j]]
			var ground := Vector2(sw.x, sw.y - 12)
			var air := Vector2(deck.x + deck.w * 0.5, deck.y + 28)
			var live: bool = sw.on or j == game.runway_index and game.runway_powered()
			_cable(ground, ground.lerp(air, 0.28), Sea, live)
			_cable(ground.lerp(air, 0.28), air, Sea, live)

func _roof_wiring() -> void:
	var deck: Dictionary = game.decks.coupler
	for j in 4:
		var p := Vector2(deck.x + 19 + j * 31, deck.y + deck.h - 17)
		var color := Sea if j < game.confirmed else SIGNAL_DARK
		var lamp := Rect2(p - Vector2(11, 6), Vector2(22, 12))
		draw_rect(lamp, Ink)
		draw_rect(lamp.grow(-3), color)
	var mast: Dictionary = game.devices.mast
	var start := Vector2(mast.x, 674)
	_cable(start, Vector2(mast.x, 371), BRASS, mast.on)
	if mast.on:
		_glow(Vector2(mast.x, 379), Vector2(190, 160), Sea, 0.24)

func _half_bridge_wiring() -> void:
	var on: bool = game.decks.east_half.enabled
	_cable(Vector2(927, 660), Vector2(847, 698), Rose, on)
	_cable(Vector2(847, 698), Vector2(748, 661), Sea, game.phase in ["crossing", "exit"])
	if _memory_visible():
		for i in 2:
			var p := Vector2(165 if i == 0 else 1112, 656)
			var port := Vector2(435 if i == 0 else 1237, 335)
			var elbow := Vector2(p.x, 431)
			var lit: bool = game.memory_actor() == i or game.memory_answers.size() > 1 - i
			var tint := GOLD if i == 0 else Rose
			_cable(port, elbow, tint, lit)
			_cable(elbow, p, tint, lit)
	if game.phase in ["meet", "crossing", "exit"]:
		var p := Vector2(881, 665)
		var live: bool = game.devices.landing_mark.on
		_glow(p, Vector2(248, 139), Sea if live else Rose, 0.48 if live else 0.25)
		if live:
			for x in [803.0, 873.0]:
				var marker := Vector2(x, 648.0 + sin(t * 3.2) * 3.0)
				draw_circle(marker, 8.0, Ink)
				draw_arc(marker, 7, 0, TAU, 24, GOLD if x < 836.0 else Rose, 3, true)

func _frequency_routes() -> void:
	if game.phase not in ["sync", "exit"]:
		return
	var a := Vector2(695, 641)
	var b := Vector2(698, 401)
	_cable(a, Vector2(1002, 655), GOLD, true)
	_cable(b, Vector2(1163, 401), Rose, true)
	_cable(Vector2(1163, 401), Vector2(1428, 289), Rose, true)

func _refuges() -> void:
	var active: bool = game.sentinel.attack == "pulse"
	for id in game.sentinel.SAFE_DECKS:
		var d: Dictionary = game.decks[id]
		var p := Vector2(d.x + d.w * 0.5, d.y + 49)
		if active:
			_glow(p, Vector2(d.w + 90, 140), Sea, 0.44)
			_tag(Vector2(p.x, d.y - 25), "退避台", Sea, 99)
		for j in [-1, 0, 1]:
			var x := p + Vector2(j * 21, 0)
			draw_polyline(PackedVector2Array([x+Vector2(-7, 4), x+Vector2(0, -4), x+Vector2(7, 4)]),
				Color(Sea, 1.0 if active else 0.59), 3, true)

func _walkable(d: Dictionary) -> void:
	if d.id == "east_half":
		var d_live := d.duplicate()
		d_live.x += d.w * (1.0 - game.half_extension)
		d_live.w *= game.half_extension
		super._walkable(d_live)
		return
	super._walkable(d)
	if not d.enabled:
		return
	if d.id in game.RUNWAY:
		var index: int = game.RUNWAY.find(d.id)
		var p := Vector2(d.x + d.w * 0.5, d.y + 16)
		var color := Sea if game.runway_index > index else Chalk if game.runway_index == index else BRASS
		_case(Rect2(p - Vector2(39, 12), Vector2(78, 24)), color)
		for j in game.RUNWAY.size():
			var light := p + Vector2((j - 1) * 19, 0)
			draw_rect(Rect2(light - Vector2(6, 3), Vector2(12, 6)), color if j <= index else SIGNAL_DARK)
		if game.phase == "runway" and index == game.runway_index:
			_glow(p, Vector2(d.w + 56, 112), Sea, 0.35)
			if game.previous_journey:
				_tag(p - Vector2(0, 49), "次の着陸台", Chalk, 119)
			else:
				_tag(p - Vector2(0, 127), "着陸台 %d" % (index + 1), Chalk, 119)
				draw_rect(Rect2(p.x - 36, p.y + 13, 72 * game.runway_alignment, 4), Sea)

func _terminal(d: Dictionary) -> void:
	if d.id.begins_with("memory_"):
		if _memory_visible():
			_memory_plate(d)
		return
	if _memory_visible() and (d.id == "reader" or d.id in GLOW):
		return
	if d.id in game.RUNWAY_SWITCHES:
		_runway_switch(d)
		return
	if d.id in game.RETURN_TARGETS:
		_return_terminal(d)
		return
	if game.stage == 20 and game.cycle == 2 and d.id in GLOW:
		_shape_plate(d)
		return
	super._terminal(d)
	if d.id == "reader":
		var code: Array = game.onscreen_signal()
		if not code.is_empty():
			_reader_display(d, code)

func _runway_switch(d: Dictionary) -> void:
	if game.phase not in ["runway", "exit"]:
		return
	var p := Vector2(d.x, d.y)
	var index: int = game.RUNWAY_SWITCHES.find(d.id)
	var active: bool = index == game.runway_index
	var powered: bool = d.on or active and game.runway_powered()
	var color := Sea if powered else GOLD if active else Muted
	_part("pad", Rect2(p.x - 43, p.y - 13, 86, 16), color)
	draw_rect(Rect2(p.x - 27, p.y - 7, 54, 3), color)
	if active:
		_glow(p, Vector2(143, 65), color, 0.42 if powered else 0.19)
		_tag(p - Vector2(0, 111), "管制板 %d" % (index + 1), color, 119)

func _return_terminal(d: Dictionary) -> void:
	var p := Vector2(d.x, d.y)
	var tint := Sea if d.on else GOLD if d.who == 0 else Rose
	_part(d.kind, Rect2(p.x - 56, p.y - 79, 112, 80), Color.WHITE if d.enabled else Color("69798a"))
	if not d.enabled:
		return
	_glow(p - Vector2(0, 38), Vector2(180, 110), tint, 0.46 if d.on else 0.27)
	if d.on:
		draw_rect(Rect2(p.x - 44, p.y - 8, 88, 5), tint)
	else:
		var label: String = {"mast":"送電", "roof_catch":"受信器", "landing_mark":"着地点"}[d.id]
		_tag(p - Vector2(0, 102), label, tint, 112)
		if game.near_device(d.who, d.id):
			_operate_hint(d, p - Vector2(0, 102), "操作")

func _shape_plate(d: Dictionary) -> void:
	var p := Vector2(d.x, d.y)
	var near: bool = game.near_device(0, d.id)
	var color: Color = GLOW[d.id]
	var rejected: bool = game.bad_key == d.id and game.feedback_time > 0
	if rejected:
		color = Alert
	var enabled: bool = d.get("enabled", true)
	var live: bool = enabled or d.on
	_part("pad", Rect2(p.x - 65, p.y - 16, 130, 19), color if live else Muted)
	draw_rect(Rect2(p.x - 47, p.y - 10, 94, 3), color)
	var face := p - Vector2(0, 105)
	if live:
		draw_dashed_line(face + Vector2(0, 28), p - Vector2(0, 15), Color(color, 0.48), 2, 6)
		_case(Rect2(face - Vector2(32, 28), Vector2(64, 56)), color, Ink)
		_symbol(d.id, face, 16, color)
		_glow(p, Vector2(155, 60), color, 0.32 if near else 0.12)
	if near and enabled and game.phase == "input":
		_operate_hint(d, face, "受信")

func _reader_display(d: Dictionary, code: Array) -> void:
	var width := 27.0 + code.size() * 30.0
	var p := Vector2(d.x, d.y - (191 if d.kind == "mini" else 207))
	_case(Rect2(p - Vector2(width / 2.0, 20), Vector2(width, 40)), BRASS)
	for j in code.size():
		var id: String = code[j]
		_symbol(id, p + Vector2((j - (code.size() - 1) * 0.5) * 30, 0), 8, GLOW[id])

func _packet_symbol(j: int) -> String:
	if game.unassisted_watch(): return super._packet_symbol(j)
	if j < game.presses.size(): return game.presses[j]
	return game.received[j] if j < game.received.size() else ""

func _packet() -> void:
	if _memory_visible():
		_memory_record()
		return
	if game.phase not in ["scan", "input"]:
		return
	var count: int = game.packet.size()
	var half := 115.0 + count * 30
	var at := Vector2(836, 77)
	_case(Rect2(at - Vector2(half, 46), Vector2(half * 2, 92)), Color("6a8999"), Color("061522ed"))
	var left := at + Vector2(51 - half, 0)
	_label("送信", left - Vector2(0, 15), 16, Muted)
	_label("ルナ" if game.reader == 0 else "アテナ", left + Vector2(0, 12), 20, GOLD if game.reader == 0 else Rose)
	var right := at + Vector2(half - 51, 0)
	_label("受信", right - Vector2(0, 15), 16, Muted)
	_label("アテナ" if game.reader == 0 else "ルナ", right + Vector2(0, 12), 20, Rose if game.reader == 0 else GOLD)
	for j in count:
		var p := at + Vector2((j - (count - 1) * 0.5) * 60, -2)
		var accepted: bool = j < game.presses.size()
		var border := Sea if accepted else Chalk if game.phase == "input" and j == game.presses.size() else SIGNAL_DARK
		if j == 0 and game.bad_key != "" and game.feedback_time > 0:
			border = Alert
		_case(Rect2(p - Vector2(25, 27), Vector2(50, 54)), border, Color("102b37"))
		var id := _packet_symbol(j)
		if not id.is_empty():
			_symbol(id, p, 12, GLOW[id])
		else:
			draw_circle(p, 3.0, Muted)
		draw_rect(Rect2(p.x - 19, p.y + 32, 38, 4), Sea if accepted else SIGNAL_DARK)

func _memory_visible() -> bool:
	return game.phase == "memory" or (game.stage == 20 and game.phase == "meet" and
		game.memory_answers.size() == 2 and game.memory_age < 1.7)

func _memory_plate(d: Dictionary) -> void:
	var base := Vector2(d.x, d.y)
	var shape: String = d.id.trim_prefix(game.MEMORY_BANKS[d.who])
	var rejected: bool = game.bad_key == d.id and game.feedback_time > 0
	var near: bool = game.near_device(d.who, d.id)
	var color: Color = Alert if rejected else Sea if d.on else GLOW[shape] if d.enabled else Muted
	var face := base - Vector2(0, 103)
	_part("pad", Rect2(base - Vector2(37, 16), Vector2(74, 20)), color)
	draw_line(base - Vector2(0, 13), face + Vector2(0, 29), Color(color, 0.7), 3.0, true)
	if d.enabled or d.on:
		_glow(face, Vector2(107, 92), color, 0.42 if near else 0.21)
	_case(Rect2(face - Vector2(31, 29), Vector2(62, 58)), color, Color("101f31"))
	_symbol(shape, face - Vector2(0, 2), 15.0, color)
	if d.on:
		draw_rect(Rect2(face.x - 18, face.y + 18, 36, 3), Sea)
	if near and d.enabled:
		_operate_hint(d, face, "照合")

func _memory_record() -> void:
	var active: int = game.memory_actor()
	var rejected: bool = game.bad_key != "" and game.feedback_time > 0
	var color := GOLD if active == 0 else Rose if active == 1 else Sea
	var box := Rect2(435, 124, 802, 261)
	_case(box.grow(5), Color("25394d"), Color("111722"))
	_case(box, color, Color("0a1c29"))
	for x in [451.0, 1221.0]:
		for y in [140.0, 369.0]:
			draw_circle(Vector2(x, y), 3.0, Color(color, 0.75))
	_label("通信記録", Vector2(836, 154), 29)
	var question: String = Rules.MEMORY_QUESTIONS[active] if active >= 0 else "照合完了　合流地点に送電できます"
	if active >= 0 and rejected and not game.unassisted_watch():
		question = "もう一度、4つ前を数えよう" if active == 1 else "もう一度、印の右隣を1として数えよう"
	_label(question, Vector2(836, 200), 32, Color("ff9dae") if rejected else Chalk)
	_memory_role(Vector2(1143, 156), "アテナ", active == 1, active < 1, Rose)
	_memory_role(Vector2(529, 156), "ルナ", active == 0, active < 0, GOLD)
	var count: int = game.input_history.size()
	var step := 87.0
	var start := 836.0 - (count - 1) * step * 0.5
	_label("第1回", Vector2(start + step, 244), 17, Muted)
	_label("第2回", Vector2(start + step * 4, 244), 17, Muted)
	draw_line(Vector2(836, 242), Vector2(836, 318), Color("557080"), 2.0)
	for j in count:
		var p := Vector2(start + j * step, 287)
		var symbol: String = game.input_history[j]
		var marked_first: bool = active < 1 and j == count - 1 - game.MEMORY_FIRST_BACK
		var marked_last: bool = active < 0 and j == count - 1 - game.memory_back()
		var border := Rose if marked_first else GOLD if marked_last else SIGNAL_DARK
		_case(Rect2(p - Vector2(34, 29), Vector2(68, 58)), border,
			Color("303246") if marked_first or marked_last else Color("132c39"))
		_symbol(symbol, p, 16, GLOW[symbol])
		if marked_first or marked_last:
			draw_colored_polygon(PackedVector2Array([p + Vector2(-7, 38), p + Vector2(7, 38), p + Vector2(0, 31)]), border)
	_label("古い", Vector2(start - 92, 287), 18, Muted)
	_label("最新＝0", Vector2(start + (count - 1) * step + 103, 287), 19, Chalk)
	var help := "0を起点に、左へ1マスずつ数える" if active == 1 else "丸なら2マス　　三角なら3マス　　四角なら4マス"
	if active < 0:
		help = "アテナは右の半橋へ"
	if game.unassisted_watch() and active != 0:
		help = "照合完了" if active < 0 else "アテナの入力を待っています"
	_label(help, Vector2(836, 355), 21, color)

func _memory_role(p: Vector2, title: String, active: bool, accepted: bool, tint: Color) -> void:
	var shade := tint if active or accepted else Muted
	_case(Rect2(p - Vector2(62, 17), Vector2(124, 34)), shade, Color("142837"))
	draw_circle(p - Vector2(44, 0), 4.0, shade, accepted or active)
	_label(title + (" 済" if accepted else ""), p + Vector2(7, 0), 18, shade)

func _danger() -> void:
	var s = game.sentinel
	if s.attack == "laser":
		super._danger()
		return
	var active: bool = s.countdown <= 0
	var urgency := clampf(1.0 - s.countdown / s.warning_duration(), 0.0, 1.0)
	var color := Chalk if active else Alert
	draw_rect(Rect2(0, 661, 1672, 39), Color(Alert, 0.74 if active else 0.12 + 0.2 * urgency))
	for x in range(10, 1670, 49):
		draw_polyline(PackedVector2Array([Vector2(x - 10, 691), Vector2(x, 675), Vector2(x + 10, 691)]),
			color, 4, true)
	draw_line(Vector2(0, 660), Vector2(1672 * urgency, 660), color, 5)

func _eye() -> void:
	super._eye()
	var center: Vector2 = game.BEACON + Vector2(0, 7 * sin(t * 1.6))
	if game.link_age < 0.62:
		var attack: String = game.sentinel.attack
		if attack != "":
			var warning: float = game.sentinel.warning_duration()
			var remaining: float = game.sentinel.countdown
			var fill := clampf(1.0 - remaining / warning, 0.0, 1.0)
			draw_arc(center, 108, -PI * 0.5, TAU * fill - PI * 0.5, 64, Color("ffdfb3"), 5, true)
			if remaining < 0.26 and remaining > 0:
				_glow(center, Vector2(235, 98), Chalk, 0.28 + 0.43 * fill)
				draw_line(center - Vector2(54, 0), center + Vector2(54, 0), Chalk, 5, true)
		return
	var time: float = game.elapsed - game.response_origin
	var blink := 1.0 - sin(PI * time / 0.44) if game.response_origin >= 0 and time < 0.44 else 1.0
	var mean_x: float = (game.players[0].position.x + game.players[1].position.x) * 0.5
	var pupil := center + Vector2(clampf((mean_x - center.x) * 0.14, -31, 31), 3)
	draw_circle(center, 88, Ink)
	_glow(center, Vector2(206, 170), Sea, 0.42)
	var eye_line := PackedVector2Array()
	for j in 33:
		var u := j / 32.0 * TAU
		eye_line.append(center + Vector2(cos(u) * 60, sin(u) * maxf(1.0, 26.0 * blink)))
	draw_polyline(eye_line, Chalk, 4, true)
	if blink > 0.13:
		draw_circle(pupil, 18 * blink, Sea)
		draw_circle(pupil + Vector2(4, -4) * blink, 5 * blink, Chalk)
