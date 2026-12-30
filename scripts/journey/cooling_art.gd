extends "res://scripts/foundry/foundry_art.gd"

const STEEL_BLUE := Color("324554")
const SAFE_LIGHT := Color("d9fff0")

func _backdrop() -> void:
	super._backdrop()
	match game.stage:
		game.INTAKE:
			_conduit(PackedVector2Array([Vector2(773, 600), Vector2(773, 705), Vector2(950, 705),
				Vector2(989, 666), Vector2(1150, 666)]), "belt_relay" in game.flags, COOL)
			if game.devices.belt_relay.enabled and not game.devices.belt_relay.on:
				_chevron(Vector2(641, 654), Vector2(1, -1).normalized(), GOLD)
		game.PRESS:
			_conduit(PackedVector2Array([Vector2(1235, 683), Vector2(1235, 749), Vector2(1444, 749),
				Vector2(1444, 685)]), "return_power" in game.flags, GOLD)
			_guide_rail(1389, game.RETURN_TOP, game.RETURN_BOTTOM, 112)
			if game.decks.return_lift.enabled and not ("press_docked" in game.flags):
				_chevron(Vector2(1445, game.return_y - 24), Vector2.DOWN, COOL)
		game.INSULATION:
			if _echoing(): _echo_wires()
			else: _crossing_wires()
		game.CORE:
			_guide_rail(677, game.CORE_LIFT_TOP, game.CORE_LIFT_BOTTOM, 318)
			for side in 2:
				_steam_marks(side)
			if game.phase == "relay":
				_relay_circuit()
			if game.core_pulses > 0:
				_core_echo()

func _draw() -> void:
	super._draw()
	if not is_instance_valid(game) or game.players.size() < 2:
		return
	match game.stage:
		game.INTAKE:
			_cylinder(Vector2(game.cylinder_x, 645), false, "belt_lock" in game.flags)
		game.PRESS:
			_cylinder(Vector2(887, game.decks.press.y + 48), "intake" in game.flags, "press_lock" in game.flags)
		game.CORE:
			if game.phase == "relay":
				_relay_landing()

func _relay_circuit() -> void:
	var pad: Dictionary = game.devices[game.RELAY_PADS[1 - game.relay_runner()]]
	var jet_x: float = game.relay_x(game.RELAY_JETS[game.relay_pass % 2])
	var accent := GOLD if pad.who == 0 else COOL
	var direction := signf(jet_x - pad.x)
	var path := PackedVector2Array([Vector2(pad.x, 681), Vector2(pad.x, 603),
		Vector2(pad.x + direction * 19, 584), Vector2(jet_x - direction * 19, 584),
		Vector2(jet_x, 603), Vector2(jet_x, 681)])
	draw_polyline(path, FOUNDRY_INK, 14.0, true)
	draw_polyline(path, COPPER.darkened(0.3), 9.0, true)
	draw_polyline(path, accent if pad.on else RAIL.darkened(0.32), 3.0, true)
	if pad.on:
		for j in 5:
			var progress := fposmod(t * 1.12 + j / 5.0, 1.0)
			draw_circle(path[2].lerp(path[3], progress), 4.0, SAFE_LIGHT, true, -1.0, true)

func _relay_landing() -> void:
	var row: int = game.relay_pass % 2
	var clear_way: bool = game.steam.is_empty()
	var color := SAFE_LIGHT if clear_way else RAIL.lightened(0.32)
	var x: float = game.relay_x(game.RELAY_SAFE[row])
	_machine_panel(Rect2(x - 28, 678, 56, 26), color)
	if clear_way:
		_glow(Vector2(x, 677), Vector2(120, 87), SAFE_LIGHT, 0.34)
		var direction := Vector2.RIGHT if game.relay_runner() == 0 else Vector2.LEFT
		_chevron(Vector2(game.relay_x(game.RELAY_JETS[row]), 632), direction, SAFE_LIGHT)
	_chevron(Vector2(x, 646 + 4.0 * sin(t * 5.0)), Vector2.DOWN, color)
	var safe_x: float = game.relay_x(game.RELAY_JETS[row] - game.STEAM_HALF - 17.0)
	if not game.relay_ready:
		_chevron(Vector2(safe_x, 646 + 4.0 * sin(t * 5.0)), Vector2.DOWN, GOLD)
	if clear_way and game.relay_hits[game.relay_runner()] < 2:
		var fill: float = clampf(game.relay_open_left / game.RELAY_CROSS_TIME, 0.0, 1.0)
		draw_rect(Rect2(x - 33, 606, 66, 8), FOUNDRY_INK)
		draw_rect(Rect2(x - 30, 608, 60 * fill, 4), SAFE_LIGHT)

func _cylinder(pos: Vector2, charged: bool, seated: bool) -> void:
	var radius := 23.0 if charged else 15.0
	var color := COOL if seated else (GOLD if charged else HOT)
	var left := pos - Vector2(32, 0)
	var right := pos + Vector2(32, 0)
	draw_line(left, right, FOUNDRY_INK, radius * 2.0 + 10.0, true)
	draw_circle(left, radius + 5.0, FOUNDRY_INK, true, -1.0, true)
	draw_circle(right, radius + 5.0, FOUNDRY_INK, true, -1.0, true)
	draw_rect(Rect2(left - Vector2(0, radius), Vector2(64, radius * 2.0)), STEEL_BLUE)
	draw_circle(left, radius, COPPER, true, -1.0, true)
	draw_circle(right, radius, COPPER, true, -1.0, true)
	draw_circle(right, radius * 0.67, STEEL, true, -1.0, true)
	draw_line(pos - Vector2(20, radius - 6.0), pos + Vector2(22, 6.0 - radius), color, 3.0)
	draw_circle(right, 6.0, color, true, -1.0, true)
	_glow(pos, Vector2(133, 90), color, 0.22 if not seated else 0.38)

func _echoing() -> bool:
	return "coolant" in game.flags and not game.classic_tape

func _echo_wires() -> void:
	var sensor: Dictionary = game.decks.relay_perch
	var live: bool = "echo_bell" in game.flags
	_conduit(PackedVector2Array([Vector2(656,sensor.y+22),Vector2(656,374),Vector2(766,374),
		Vector2(766,game.decks.slag_1.y)]),live,COOL)
	for j in 3:
		var d: Dictionary = game.decks[game.TILES[j]]
		var p := Vector2(d.x+d.w/2,d.y)
		var done: bool = game.Echo.STEPS[j] in game.flags
		var color := GOLD if not done else COOL
		var tip := Vector2(d.x+d.w+44,d.y+24)
		if not d.enabled:
			var y: float = game.Echo.HEIGHTS[j]
			draw_dashed_line(Vector2(d.x,y),Vector2(d.x+d.w,y),Color(COOL,0.55),3,12)
			continue
		_guide_rail(p.x-25,d.y,730,50)
		if not done:
			_chevron(tip+Vector2(4*sin(t*5),0),Vector2(-1,-1).normalized(),GOLD)
		else:
			var wave := fposmod(t*0.8+0.27*j,1.0)
			draw_arc(p,24+wave*56,PI,TAU,32,Color(color,(1-wave)*0.75),3,true)
	if not live: _chevron(Vector2(656,sensor.y-109+4*sin(t*5)),Vector2.DOWN,COOL)

func _crossing_wires() -> void:
	_conduit(PackedVector2Array([Vector2(700, 420), Vector2(700, 519), Vector2(735, 554), Vector2(735, 650)]),
		"tile_anchor" in game.flags, COOL)
	_conduit(PackedVector2Array([Vector2(762, 650), Vector2(762, 685), Vector2(885, 685), Vector2(928, 642),
		Vector2(928, 476), Vector2(1001, 403)]), "island_feed" in game.flags, GOLD)
	_conduit(PackedVector2Array([Vector2(1061, 403), Vector2(1061, 540), Vector2(993, 608), Vector2(993, 651)]),
		"finish_anchor" in game.flags, COOL)
	var launch := Vector2(351, 631)
	draw_polyline(PackedVector2Array([launch + Vector2(-16, 3), launch + Vector2(2, -13),
		launch + Vector2(17, 3)]), COOL, 4.0, true)
	_glow(launch, Vector2(105, 47), COOL, 0.26)

func _guide_rail(x: float, top: float, bottom: float, width: float) -> void:
	for edge in [x, x + width]:
		draw_line(Vector2(edge, top), Vector2(edge, bottom + 24), FOUNDRY_INK, 19.0)
		draw_line(Vector2(edge, top), Vector2(edge, bottom + 24), RAIL, 7.0)
		for y in range(roundi(top), roundi(bottom), 38):
			draw_line(Vector2(edge - 7, y), Vector2(edge + 7, y), COPPER, 4.0)

func _steam_marks(side: int) -> void:
	var vent: Dictionary = game.devices[game.VENTS[side]]
	for jet in game.steam:
		if jet.side != side or jet.left <= 0.0:
			continue
		var left := Vector2(jet.x - game.STEAM_HALF - 20.0, 666)
		var right := Vector2(jet.x + game.STEAM_HALF + 20.0, 666)
		_chevron(left, Vector2.LEFT, SAFE_LIGHT)
		_chevron(right, Vector2.RIGHT, SAFE_LIGHT)
	if not vent.on:
		return
	var direction := 1.0 if side == 0 else -1.0
	var elbow := Vector2(vent.x, 470)
	var target := Vector2(836 - direction * 296, 470)
	for j in 3:
		var step := fposmod(t * 0.66 + j / 3.0, 1.0)
		var p: Vector2 = Vector2(vent.x, 654).lerp(elbow, step * 2.0) if step < 0.5 else elbow.lerp(target, step * 2.0 - 1.0)
		draw_circle(p, 5.0, SAFE_LIGHT, true, -1.0, true)

func _chevron(tip: Vector2, direction: Vector2, color: Color) -> void:
	var back := tip - direction * 12.0
	var cross := direction.orthogonal() * 9.0
	var shape := PackedVector2Array([back + cross, tip, back - cross])
	draw_polyline(shape, FOUNDRY_INK, 8.0, true)
	draw_polyline(shape, color, 4.0, true)

func _core_echo() -> void:
	var age: float = game.link_age - game.RELEASE_TIME
	var origin := Vector2(836, 318)
	for pulse in game.core_pulses:
		var u := clampf((age - game.HEARTBEAT[pulse]) / 1.6, 0.0, 1.0)
		if u < 1.0:
			draw_arc(origin, 75 + u * 205, 0.0, TAU, 72, Color(COOL, (1.0 - u) * 0.7), 3.0, true)
	var lift: Dictionary = game.decks[game.STEADY_LIFT]
	_glow(Vector2(836, lift.y + 18), Vector2(364, 112), COOL, 0.38)

func _furnace() -> void:
	super._furnace()
	if core_sprite != null:
		var lift_y: float = game.decks[game.STEADY_LIFT].y
		core_sprite.position.y -= (game.CORE_LIFT_BOTTOM - lift_y) * 0.60
		core_sprite.modulate.a = lerpf(1.0, 0.24, game.door)

func _walkable(d: Dictionary) -> void:
	if d.id == "heat_screen":
		if d.enabled:
			var area := Rect2(d.x, d.y, d.w, d.h)
			draw_rect(area, FOUNDRY_INK)
			draw_rect(area.grow(-4), STEEL_BLUE)
			for y in range(int(d.y) + 15, int(d.y + d.h) - 7, 25):
				draw_line(Vector2(d.x + 5, y + 9), Vector2(d.x + d.w - 6, y), HOT, 5.0)
		else:
			draw_line(Vector2(d.x, d.y), Vector2(d.x, d.y + d.h), Color(COOL, 0.35), 3.0)
		return
	if d.style == "safety":
		if d.enabled:
			_machine_panel(Rect2(d.x, d.y + 9, d.w, 20), SAFE_LIGHT)
		return
	if d.style == "crumble" and game.tiles.has(d.id):
		match game.tiles[d.id].phase:
			"awaiting":
				_outline(d)
				return
			"reinforced":
				_machine_panel(Rect2(d.x, d.y, d.w, d.h), COOL)
				if _echoing():
					var index: int = game.TILES.find(d.id)
					for j in 3-index:
						draw_circle(Vector2(d.x+d.w/2+(j-1+index*0.5)*16,d.y+13),5,
							SAFE_LIGHT if game.Echo.STEPS[index] in game.flags else GOLD)
				_glow(Vector2(d.x + d.w * 0.5, d.y + 8), Vector2(d.w + 25, 67), COOL, 0.38)
				return
	if d.id in ["far_perch", "return_lift"] and not d.enabled:
		_outline(d)
		return
	if d.id == game.STEADY_LIFT:
		_machine_panel(Rect2(d.x, d.y, d.w, d.h), COOL if game.link_age >= 0.0 else COPPER)
		for i in 2:
			var station: Dictionary = game.devices[game.STATIONS[i]]
			var color := GOLD if i == 0 else COOL
			draw_rect(Rect2(station.x - 35, d.y + 11, 70, 9), FOUNDRY_INK)
			if game.aboard(i, game.STEADY_LIFT):
				draw_rect(Rect2(station.x - 30, d.y + 13, 60, 5), color)
		return
	super._walkable(d)

func _outline(d: Dictionary) -> void:
	draw_rect(Rect2(d.x, d.y, d.w, d.h), Color(FOUNDRY_INK, 0.58))
	draw_dashed_line(Vector2(d.x, d.y), Vector2(d.x + d.w, d.y), Color(COOL, 0.55), 3.0, 12.0)

func _terminal(d: Dictionary) -> void:
	if game.stage == game.CORE:
		if d.id in game.RELAY_PADS:
			if d.enabled:
				_relay_plate(d)
			return
		if game.phase == "relay" and d.id in game.STATIONS:
			return
	if d.id=="echo_bell" and not d.enabled: return
	if game.stage==game.INSULATION and _echoing() and not d.get("enabled",true): return
	if d.id.begins_with("safety_") and not d.enabled:
		return
	if game.stage == game.CORE and d.kind == "goal" and not d.on:
		var y: float = d.y
		draw_line(Vector2(d.x - 69, y), Vector2(d.x + 69, y), Color(COOL, 0.48), 4.0)
		return
	super._terminal(d)

func _relay_plate(pad: Dictionary) -> void:
	var accent := GOLD if pad.who == 0 else COOL
	var pos := Vector2(pad.x, pad.y)
	var depth: float = 7.0 if pad.on else 14.0
	_machine_panel(Rect2(pos - Vector2(41, depth), Vector2(82, 27)), accent)
	if pad.on:
		_glow(pos, Vector2(123, 68), accent, 0.30)
	else:
		_chevron(pos - Vector2(0, 94 + 5.0 * sin(t * 5.0)), Vector2.DOWN, accent)
