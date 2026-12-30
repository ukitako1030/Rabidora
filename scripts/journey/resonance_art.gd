extends "res://scripts/chamber_art.gd"

const SKIES := preload("res://art/relay_skies.png")
const ATLAS_LENS := preload("res://art/atlas_eye.png")
const ACCENT := [Color("92e9ff"), Color("75f6c9"), Color("ffd77d"), Color("ff9dbb")]
const SKY_FILTER := [Color("c9e1ff"), Color("c5d6cd"), Color("bdafd8"), Color("d4a4b9")]
const STEEL := Color("5c7485")
const COPPER := Color("b78b64")
const CREAM := Color("fff3d0")
const LABELS := {
	"east_feed":"予備電源", "reverse_feed":"上へ送電", "aim_mirror":"中継鏡",
	"beam_feed":"鏡へ送電", "winch":"引き上げ機", "west_pad":"西の隔壁",
	"east_pad":"東の隔壁", "drain_seal":"西の留め具", "return_seal":"東の留め具",
	"drain_pump":"排水ポンプ", "vent_air":"点検筒の通気口", "roof_winch":"点検リフト",
	"raise_athena":"調律皿", "return_weight":"上の調律器", "tune_receiver":"受信台の共鳴",
	"shade_low":"地上の照準", "shade_top":"屋根の照準", "tilt_mirror":"反射鏡",
	"floor_reflect":"反射板", "east_receiver":"ATLASの受信機"
}

func _backdrop() -> void:
	var index: int = game.stage - 32
	var size := SKIES.get_size() / 2.0
	var uv := Rect2(Vector2(index % 2, floori(index / 2.0)) * size, size).grow(-2)
	draw_texture_rect_region(SKIES, Rect2(0, 0, 1672, 940), uv, SKY_FILTER[index])
	draw_rect(Rect2(0, 0, 1672, 940), Color("020a1d43"))
	for m in motes:
		var p := Vector2(fposmod(m.x + t * m.z * 46, 1672.0), 940.0 - fposmod(m.y + sin(m.x + t) * 9 + t * m.z * 16, 940.0))
		var col: Color = ACCENT[index]
		draw_rect(Rect2(p.round(), Vector2(2.0 + m.z * 5.0, 2.0)), Color(col, 0.16 + 0.16 * sin(t * 2.0 + m.x)))
	match game.stage:
		32: _pier_backdrop()
		33: _underroof_backdrop()
		34: _weight_backdrop()
		35: _lens_backdrop()
	for id in game.motion:
		_railing(id, ACCENT[index])

func _pier_backdrop() -> void:
	for x in [313, 916, 1520]:
		_mast(Vector2(x, 390), Vector2(x, 866), Color("7aa8bd"), false)
	var origin := Vector2(1137, 870)
	var turns := PackedVector2Array([Vector2(283, 729), Vector2(283, 827), Vector2(1137, 827), origin, Vector2(1180, 871), Vector2(1180, 715)])
	_trace(turns, Color("ffb565"), "east_feed" in game.flags)
	var chain := PackedVector2Array([Vector2(1080, 713), Vector2(1064, 607), Vector2(930, 501), Vector2(930, 393)])
	_trace(chain, Color("99eaff"), "beam_feed" in game.flags)
	_dish(Vector2(922, 243), -0.47 if "aim_mirror" not in game.flags else 0.35, "aim_mirror" in game.flags)
	_dish(Vector2(247, 261), -0.52, "reverse_feed" in game.flags)
	if "beam_feed" in game.flags:
		var beam := PackedVector2Array([Vector2(922, 244), Vector2(1423, 302), Vector2(1520, 334)])
		draw_polyline(beam, Color("94f5ff46"), 12, true)
		draw_polyline(beam, Color("d2fcffaa"), 2, true)

func _underroof_backdrop() -> void:
	for id in ["west_pipe", "east_pipe"]:
		var d: Dictionary = game.decks[id]
		for i in range(22, int(d.w), 83):
			_mast(Vector2(d.x + i, d.y), Vector2(d.x + i, 920), Color("718a7b"), false)
	for id in game.shutters:
		var gate: Dictionary = game.decks[id]
		var pad: Dictionary = game.devices[game.shutters[id].pad]
		var x: float = gate.x + gate.w * 0.5
		var y: float = gate.y + (0.0 if gate.enabled else -24.0)
		_trace(PackedVector2Array([Vector2(pad.x, pad.y), Vector2(pad.x, y - 26), Vector2(x, y - 26), Vector2(x, y)]),
			Color("8affdc"), not gate.enabled)
		for side in [-1.0, 1.0]:
			draw_line(Vector2(x + side * 18, y - 8), Vector2(x + side * 18, 726), Color("142b33"), 9)
			draw_line(Vector2(x + side * 18, y - 8), Vector2(x + side * 18, 726), Color("8c9c88"), 2)
	_varnish_fan(Vector2(437, 402), 61.0, "vent_air" in game.flags)
	for j in 6:
		var start := Vector2(1120 + 80 * j, 792 + 32 * sin(j * 2.0))
		var end := start + Vector2(81, 0)
		draw_line(start, end, Color("74d7c233"), 3, true)
		if "drain_pump" not in game.flags:
			draw_line(start.lerp(end, fposmod(t * 0.65 + j * 0.17, 1.0)), end, Color("98eedd66"), 2, true)

func _weight_backdrop() -> void:
	var left: Dictionary = game.decks.west_pan
	var right: Dictionary = game.decks.east_pan
	_balance_link(left, right, 458.0, 808.0, Color("ffc46d"), Color("a2fbf3"), "pan_landing" in game.flags)
	_varnish_fan(Vector2(931, 276), 79.0, "raise_athena" in game.flags)
	_varnish_fan(Vector2(940, 575), 95.0, "return_weight" in game.flags)
	if not game.previous_journey and "raise_athena" in game.flags and "bridge_landing" not in game.flags:
		var control := Vector2(game.devices.raise_athena.x, game.decks.mid_floor.y - 11)
		var pan: Dictionary = game.decks.tuning_pan
		var holding: bool = game.brace_ready("tuning_pan")
		_trace(PackedVector2Array([control, control + Vector2(0, 51),
			Vector2(pan.x + pan.w * 0.5, control.y + 51), Vector2(pan.x + pan.w * 0.5, pan.y)]), GOLD, holding)
	for n in 4:
		var center := Vector2(1474, 464)
		var color := Color(ACCENT[2], 0.28 if "tune_receiver" in game.flags else 0.11)
		draw_arc(center, 29.0 + n * 24.0 + sin(t * 1.8) * 5.0, -PI / 2.0, PI / 2.0, 34, color, 2.5, true)
		draw_arc(center, 29.0 + n * 24.0 + sin(t * 1.8) * 5.0, PI / 2.0, PI * 1.5, 34, color, 2.5, true)

func _lens_backdrop() -> void:
	var eye := Vector2(979, 177)
	var active: bool = game.scan_active(0) or game.scan_active(1)
	for n in 3:
		var r := 86.0 + n * 19.0
		draw_arc(eye, r, 0.35, TAU - 0.35, 70, Color("dd9cb280") if active else Color("82e7ec70"), 3, true)
	draw_texture_rect(ATLAS_LENS, Rect2(eye - Vector2(99, 99), Vector2(198, 198)), false,
		Color("ffd3db") if active else Color("aff1f4"))
	_glow(eye, Vector2(274, 224), Color("fc557c") if active else Color("75eeff"), 0.27)
	for i in 2:
		var y := 708.0 if i == 0 else 463.0
		var cover := [542.0, 772.0] if i == 0 else [581.0, 883.0]
		for x in cover:
			var roof_y := 294.0 if i == 1 and x > 800 else y - 86.0
			_mast(Vector2(x - 43, roof_y), Vector2(x - 43, y + 66), Color("738d98"), true)
			_mast(Vector2(x + 43, roof_y), Vector2(x + 43, y + 66), Color("738d98"), true)
			_part("step", Rect2(x - 52, roof_y - 22, 104, 25), Color("cbbab3"))
			draw_line(Vector2(x - 41, roof_y - 7), Vector2(x + 41, roof_y - 7), Color("98edeb"), 3, true)
		if not game.scan_active(i):
			continue
		var phase: float = game.scan_phase(i)
		if phase > 3.52:
			continue
		var x: float = game.scan_x(i)
		var opacity := 0.14 if phase >= 0.90 else lerpf(0.05, 0.11, sin(phase * 16.0) * 0.5 + 0.5)
		var lens := eye + Vector2(5, 55)
		var cone := PackedVector2Array([lens - Vector2(8, 0), lens + Vector2(8, 0), Vector2(x + 29, y + 4), Vector2(x - 29, y + 4)])
		draw_colored_polygon(cone, Color(1.0, 0.21, 0.43, opacity))
		draw_line(lens, Vector2(x, y + 4), Color("fb527c9e"), 3 if phase > 0.9 else 1, true)
		draw_arc(Vector2(x, y - 9), 24, 0.0, TAU, 32, Color("ff7795"), 2.5, true)
		_glow(Vector2(x, y), Vector2(90, 45), Color("ff2459"), 0.38)
	if "focus_ready" in game.flags:
		_trace(PackedVector2Array([eye + Vector2(112, 13), Vector2(1292, 247), Vector2(1610, 251)]), Color("9afffa"), true)
	if not game.previous_journey and "shade_low" in game.flags and "shade_top" not in game.flags:
		var control := Vector2(game.devices.shade_low.x, game.devices.shade_low.y)
		_trace(PackedVector2Array([control, control + Vector2(0, 34), Vector2(1058, control.y + 34),
			Vector2(1058, 631)]), AQUA, game.ground_cover_held())
	if "observatory_pair" in game.flags and "heard_atlas" not in game.flags:
		_reply_wave(eye)
	var collector := Vector2(286, 682)
	var received: bool = "reroute_light" in game.flags
	var pointed: bool = "tilt_mirror" in game.flags
	_trace(PackedVector2Array([collector, Vector2(286, 767), Vector2(1101, 767), Vector2(1113, 646)]), Color("9aeaff"), received)
	_dish(collector, -0.19, pointed)
	if pointed and not received:
		draw_line(eye + Vector2(-69, 30), collector, Color("a0e8ff42"), 8, true)
		_glow(collector, Vector2(156, 97), Color("9aeaff"), 0.37)

func _reply_wave(eye: Vector2) -> void:
	var catching: bool = "reply_luna" not in game.flags
	var from := eye + Vector2(110, -11) if catching else Vector2(game.devices.reply_luna.x, 231)
	var d: Dictionary = game.devices.reply_luna if catching else game.devices.reply_athena
	var to := Vector2(d.x, d.y - 25)
	var col := GOLD if catching else AQUA
	var phase: float = game.reply_phase()
	draw_line(from, to, Color(col, 0.31), 2, true)
	if phase < game.REPLY_OPEN:
		var signal_pos := from.lerp(to, phase / game.REPLY_OPEN)
		draw_line(from, signal_pos, Color(col, 0.75), 3, true)
		draw_circle(signal_pos, 6.0, CREAM, true, -1.0, true)
		_glow(signal_pos, Vector2(58, 45), col, 0.5)
	elif game.reply_open():
		var radius := 15.0 + 24.0 * fposmod(phase * 1.45, 1.0)
		draw_arc(to, radius, 0, TAU, 40, Color(col, 0.45), 2.5, true)

func _railing(id: String, live_color: Color) -> void:
	var ride: Dictionary = game.motion[id]
	var deck: Dictionary = game.decks[id]
	if not deck.enabled:
		return
	var live: bool = ride.phase in ["transit", "arrival", "parked"]
	var mid := Vector2(deck.w * 0.5, 0)
	if is_equal_approx(ride.from.y, ride.to.y):
		var headroom := 191.0 if id == "scope_ferry" else 107.0
		var rail_start: Vector2 = ride.from + mid - Vector2(28, headroom)
		var rail_end: Vector2 = ride.to + mid + Vector2(28, -headroom)
		var start := Vector2(minf(rail_start.x,rail_end.x)-46,rail_start.y)
		var end := Vector2(maxf(rail_start.x,rail_end.x)+46,rail_start.y)
		var segments := maxi(1,ceili(start.distance_to(end)/186))
		var length := start.distance_to(end)/segments
		for j in segments:
			var origin := start+Vector2(j*length,0)
			draw_texture_rect_region(SHEET,Rect2(origin-Vector2(0,11),Vector2(length+1,22)),LINK_STEEL)
			draw_rect(Rect2(origin-Vector2(0,11),Vector2(length,2)),LINK_EDGE)
			draw_rect(Rect2(origin-Vector2(0,4),Vector2(length,8)),INK_DARK)
			draw_rect(Rect2(origin+Vector2(6,-2),Vector2(length-12,3)),live_color if live else STEEL)
			_rivet(origin)
		for hook in [start,end]:
			_piping(hook.x,-8,hook.y+8,25)
			_bolt(hook,16.0,LINK_RIM)
		var p := Vector2(deck.x + deck.w * 0.5, deck.y - headroom)
		for direction in [-1, 1]:
			var cable := Vector2(deck.x + deck.w * 0.5 + direction * deck.w * 0.39, deck.y + 14)
			draw_line(p + Vector2(direction * 12, 5), cable, INK_DARK, 6, true)
			draw_line(p + Vector2(direction * 12, 5), cable, STEEL, 2, true)
		_part("step",Rect2(p-Vector2(39,14),Vector2(78,29)))
		_bolt(p, 15.0, live_color if live else COPPER)
	else:
		for edge in [17.0, float(deck.w) - 17.0]:
			var origin: Vector2 = ride.from + Vector2(edge, 58)
			var fin: Vector2 = ride.to + Vector2(edge, -39)
			_mast(fin, origin, live_color, live)
			_bolt(fin,11,LINK_RIM)
			_bolt(origin,11,LINK_RIM)
			_bolt(Vector2(deck.x + edge, deck.y + 18), 12.0, live_color if live else COPPER)

func _mast(a: Vector2, b: Vector2, col: Color, live: bool) -> void:
	draw_line(a, b, Color("07121d"), 13, true)
	draw_line(a, b, Color("344957"), 8, true)
	draw_line(a + Vector2(-2, 0), b + Vector2(-2, 0), col, 2, true)
	var span := a.distance_to(b)
	for n in range(13, int(span), 28):
		var p := a.lerp(b, n / span)
		draw_line(p + Vector2(-6, 0), p + Vector2(6, 0), INK_DARK, 4, true)
		if live:
			draw_rect(Rect2(p - Vector2(3, 1), Vector2(6, 2)), Color(col, 0.73))

func _trace(points: PackedVector2Array, col: Color, live: bool) -> void:
	draw_polyline(points, INK_DARK, 9, true)
	draw_polyline(points, COPPER if not live else Color(col, 0.65), 3, true)
	if not live:
		return
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var length := a.distance_to(b)
		for k in range(0, int(length), 39):
			var p := a.lerp(b, fposmod(k + t * 110.0, length) / length)
			draw_circle(p, 2.5, col)

func _bolt(p: Vector2, radius: float, col: Color) -> void:
	draw_circle(p, radius, INK_DARK)
	draw_arc(p, radius - 3.0, 0.0, TAU, 30, COPPER, 2.5, true)
	draw_circle(p, radius * 0.43, col)
	draw_circle(p - Vector2(1, 1), radius * 0.19, CREAM)

func _dish(p: Vector2, angle: float, live: bool) -> void:
	_mast(p + Vector2(0, 13), p + Vector2(0, 159), COPPER, live)
	draw_set_transform(p, angle)
	draw_arc(Vector2(0, -25), 68, 0.41, 2.73, 42, INK_DARK, 15, true)
	draw_arc(Vector2(0, -25), 68, 0.41, 2.73, 42, COPPER, 9, true)
	draw_arc(Vector2(0, -25), 63, 0.41, 2.73, 42, CREAM, 2.5, true)
	draw_line(Vector2(0, 33), Vector2(0, -13), STEEL, 6, true)
	_bolt(Vector2(0, -13), 11, AQUA if live else COPPER)
	draw_set_transform(Vector2.ZERO)
	_glow(p, Vector2(124, 90), AQUA, 0.28 if live else 0.08)

func _varnish_fan(p: Vector2, radius: float, powered: bool) -> void:
	var lamp := AQUA if powered else STEEL
	var size := Vector2.ONE*radius*2.36
	draw_texture_rect(ATLAS_LENS,Rect2(p-size/2,size),false,Color("9caeb6"))
	draw_circle(p,radius*0.55,INK_DARK)
	draw_arc(p,radius*0.51,0,TAU,44,Color("81503b"),3)
	for n in 8:
		var angle := n*TAU/8+t*(2.2 if powered else 0.24)
		draw_set_transform(p,angle,Vector2.ONE*(radius/95))
		draw_texture_rect_region(SHEET,Rect2(8,-9,37,18),LINK_STEEL,Color("90a3b5"))
		draw_rect(Rect2(17,-8,24,2),LINK_RIM)
		draw_rect(Rect2(34,-4,8,3),lamp)
	draw_set_transform(Vector2.ZERO)
	_bolt(p,radius*0.2,lamp)
	_glow(p,Vector2.ONE*radius,lamp,0.2 if powered else 0.06)

func _terminal(d: Dictionary) -> void:
	if d.id in ["reply_luna", "reply_athena"]:
		_reply_terminal(d)
		return
	# The two jobs share one housing on each lane. Hand off the display
	# when its second function becomes available.
	if game.stage==35:
		for pair in [["shade_low","east_receiver"],["shade_top","floor_reflect"]]:
			if d.id not in pair: continue
			var next: Dictionary = game.devices[pair[1]]
			if d.id!=pair[int(next.enabled or next.on)]: return
	if not d.get("enabled", true) and not d.on:
		if d.kind != "pad":
			var size := Vector2(54,34) if d.kind=="mini" else Vector2(90,53)
			var origin := Vector2(d.x-size.x/2,d.y-size.y+1)
			_part("hack" if d.kind=="hack" else "power",Rect2(origin,size),Color("53556a"))
			_part("step",Rect2(d.x-size.x/2,d.y-12,size.x,15),Color("9daaba"))
		else:
			_part("pad",Rect2(d.x-68,d.y-24,136,29),Color("555e71"))
		return
	super._terminal(d)
	if not game.previous_journey:
		if d.id == "raise_athena" and "bridge_landing" not in game.flags:
			var holding: bool = d.on and game.brace_ready("tuning_pan")
			_brace_plate(Vector2(d.x, d.y), GOLD, holding)
			if d.on and not holding and game.motion.tuning_pan.phase == "transit":
				_caption("支えを待つ", Vector2(d.x, d.y - 91), GOLD, 18)
		if d.id == "shade_low" and d.on and "shade_top" not in game.flags:
			_brace_plate(Vector2(d.x, d.y), AQUA, game.ground_cover_held())
	if d.id not in LABELS or d.on:
		return
	var color := Color("ffdb79") if d.who == 0 else Color("9dfbea")
	var y: float = d.y - (43.0 if d.kind in ["pad", "mini"] else 90.0)
	_caption(LABELS[d.id], Vector2(d.x, y), color, 17 if d.kind == "mini" else 19)

func _reply_terminal(d: Dictionary) -> void:
	var open: bool = d.enabled and game.reply_open()
	var col := GOLD if d.who == 0 else AQUA
	var lamp := col if open or d.on else STEEL
	var p := Vector2(d.x, d.y - 25)
	_part("hack" if d.who == 1 else "power", Rect2(p + Vector2(-25, -18), Vector2(50, 45)))
	_bolt(p, 14, lamp)
	for side in [-1.0, 1.0]:
		var offset := 15.0 if open else 8.0
		var center := p + Vector2(side * offset, 0)
		draw_line(center + Vector2(side * 6, -8), center, lamp, 3, true)
		draw_line(center, center + Vector2(side * 6, 8), lamp, 3, true)
	if open:
		_glow(p, Vector2(85, 70), col, 0.5)
	if d.enabled:
		var text := ("ひらいた・操作" if open else "光を待つ")
		_caption(text, p + Vector2(-31, -64), col, 19)

func _caption(label: String, p: Vector2, color: Color, size: int) -> void:
	var font: Font = game.hud.jp
	var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var panel := Rect2(p.x - w * 0.5 - 9, p.y - 15, w + 18, 27)
	draw_rect(panel, Color("071524e9"))
	draw_rect(Rect2(panel.position, Vector2(3, panel.size.y)), color)
	draw_string(font, p + Vector2(-w * 0.5, 5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

func _walkable(d: Dictionary) -> void:
	super._walkable(d)
	if not d.enabled:
		return
	if d.id in game.motion:
		var ride: Dictionary = game.motion[d.id]
		var col: Color = ACCENT[game.stage - 32] if ride.phase != "dock" or ride.needs in game.flags else STEEL
		for n in range(9, int(d.w - 8), 19):
			draw_rect(Rect2(d.x + n, d.y + 4, 10, 2), col)
		for x in [d.x + 16, d.x + d.w - 16]:
			_bolt(Vector2(x, d.y + 24), 7, col)
	if game.stage == 34 and not game.previous_journey:
		if d.id == "west_pan" and "pan_landing" not in game.flags:
			var p := Vector2(d.x + d.w * 0.5, d.y)
			var holding: bool = game.brace_ready("east_pan")
			_brace_plate(p, AQUA, holding)
			if not holding and game.motion.east_pan.phase == "transit":
				_caption("支えを待つ", p - Vector2(0, 68), AQUA, 18)
	if game.stage == 33 and d.style == "pipe":
		draw_rect(Rect2(d.x, d.y + d.h - 11, d.w, 6), Color("76a69c"))
		for x in range(int(d.x + 24), int(d.x + d.w - 11), 54):
			draw_line(Vector2(x, d.y + 39), Vector2(x, d.y + d.h - 14), Color("283b44"), 5)
			draw_rect(Rect2(x + 8, d.y + 53, 17, 3), Color("80e9c5"))

func _brace_plate(p: Vector2, col: Color, holding: bool) -> void:
	var lamp := col if holding else Color(col, 0.49)
	draw_rect(Rect2(p + Vector2(-41, -4), Vector2(82, 7)), INK_DARK)
	draw_rect(Rect2(p + Vector2(-37, -3), Vector2(74, 3)), lamp)
	for side in [-1.0, 1.0]:
		var end := p + Vector2(side * 38, -3)
		draw_line(end, end + Vector2(0, -7), lamp, 2, true)
	if holding:
		_glow(p, Vector2(120, 37), col, 0.52)
