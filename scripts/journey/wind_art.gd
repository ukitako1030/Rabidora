extends "res://scripts/chamber_art.gd"

const COPPER := Color("c78253")
const LIT_COPPER := Color("ffce87")
const GLASS_WIND := Color("132839")
const OFF_WIND := Color("526579")
const LUNA_WIND := Color("ffdb7d")
const ATHENA_WIND := Color("bff7fa")
const WARNING := Color("ff9d70")
const LABELS := {
	"valve":"月の弁", "release":"荷止め", "weight":"吸気口",
	"trim_low":"下の羽根", "trim_high":"上の羽根", "relay_power":"中段の送電",
	"route_near":"手前の台", "route_far":"奥の台 ◆",
	"recommend_near":"手前を提案", "recommend_far":"奥を提案",
	"clamp_near":"風路を固定", "clamp_far":"風路を固定", "brake":"ブレーキ"
}

func _draw() -> void:
	if not is_instance_valid(game) or game.players.size() < 2:
		return
	_backdrop()
	draw_rect(Rect2(0, 0, 1672, 940), Color("07172960"))
	if game.stage == 5:
		_intake_layout()
	else:
		_tower_layout()
	for d in game.decks.values():
		if d.id not in ["blade_low", "blade_high", "crate", "duct"] and d.enabled:
			_walkable(d)
	for d in game.devices.values():
		if d.enabled:
			_wind_terminal(d)
	if game.stage == 5:
		_duct()
	_crate()
	if game.stage == 6:
		_boarding()
	_foreground()

func _intake_layout() -> void:
	var ready: bool = "valve" in game.flags
	var powered: bool = "weight" in game.flags
	var freed: bool = "release" in game.flags
	_track(PackedVector2Array([Vector2(522, 650), Vector2(691, 650), Vector2(691, 769),
		Vector2(1243, 769), Vector2(1243, 729)]), ready, LUNA_WIND)
	_track(PackedVector2Array([Vector2(510, 516), Vector2(667, 516), Vector2(667, 583),
		Vector2(832, 583)]), freed, ATHENA_WIND)
	_track(PackedVector2Array([Vector2(1243, 769), Vector2(1398, 769), Vector2(1398, 658),
		Vector2(1528, 658)]), powered, ATHENA_WIND)
	_duct_trim(Vector2(1242, 421), 261.0, powered)
	_fixed_fan(Vector2(1242, 457), 70.0, powered)
	if powered:
		_air(Vector2(1229, 655), Vector2(1426, 324), ATHENA_WIND, 10)
		_lamp(Vector2(1260, 670), true)

func _tower_layout() -> void:
	_duct_trim(Vector2(644, 219), 589.0, true)
	_fixed_fan(Vector2(644, 463), 99.0, true)
	_air(Vector2(547, 715), Vector2(692, 171), ATHENA_WIND, 14)
	_track(PackedVector2Array([Vector2(448, 481), Vector2(544, 481), Vector2(544, 568)]),
		"trim_low" in game.flags, ATHENA_WIND)
	_track(PackedVector2Array([Vector2(829, 346), Vector2(922, 346), Vector2(922, 429)]),
		"trim_high" in game.flags, ATHENA_WIND)
	var supplied: bool = "relay_power" in game.flags
	_track(PackedVector2Array([Vector2(1124, 350), Vector2(1124, 382), Vector2(984, 382),
		Vector2(984, 286), Vector2(915, 286), Vector2(915, 234), Vector2(1000, 234)]),
		supplied, LUNA_WIND)
	if supplied:
		_route_preview("near", PackedVector2Array([Vector2(888, 302), Vector2(944, 184), Vector2(1047, 214)]))
		_route_preview("far", PackedVector2Array([Vector2(903, 312), Vector2(999, 212), Vector2(1110, 239),
			Vector2(1198, 168), Vector2(1305, 185)]))
	for id in ["blade_low", "blade_high"]:
		_blade(game.decks[id], 1.0 if id == "blade_low" else -1.0)
	var locked: bool = "intake_fixed" in game.flags
	var crate: Dictionary = game.decks.crate
	var lift: Dictionary = game.decks.carriage
	var bottom_left := Vector2(crate.x + crate.w * 0.5, crate.y)
	var bottom_right := Vector2(lift.x + lift.w * 0.50, lift.y + 16)
	_chains(bottom_left, bottom_right, locked)
	if locked:
		_lamp(Vector2(1200, 677), true)
	for i in 2:
		var rx: float = lift.x + 9 + (lift.w - 18.0) * i
		draw_line(Vector2(rx, 284), Vector2(rx, 743), INK_DARK, 20)
		draw_line(Vector2(rx, 284), Vector2(rx, 743), COPPER, 10)
		draw_line(Vector2(rx - 2.0, 284), Vector2(rx - 2.0, 743), Color("ffdea789"), 2)
		for j in 8:
			draw_rect(Rect2(rx - 10.0, 294 + j * 60.0, 20, 5), INK_DARK)
	var mounts := [Vector2(323, 624), Vector2(737, 482), Vector2(1153, 343), Vector2(894, 329)]
	for pos in mounts:
		var checkpoint := false
		for p in game.checkpoints:
			checkpoint = checkpoint or (absf(p.y - pos.y) < 11.0 and absf(p.x - pos.x) < 95.0)
		_lamp(pos - Vector2(0, 25), checkpoint)

func _track(path: PackedVector2Array, on: bool, tint: Color) -> void:
	draw_polyline(path, INK_DARK, 16, true)
	draw_polyline(path, COPPER.darkened(0.41), 9, true)
	draw_polyline(path, COPPER.lightened(0.16), 2, true)
	for k in path.size() - 1:
		var a: Vector2 = path[k]
		var b: Vector2 = path[k + 1]
		if on:
			draw_line(a, b, Color(tint, 0.68), 3, true)
			for u in range(0, maxi(1, floori(a.distance_to(b) / 45))):
				var p := a.lerp(b, fposmod((float(u) * 45.0 + t * 91.0) / maxf(1.0, a.distance_to(b)), 1.0))
				draw_circle(p, 4.0, Color("fff4cd"), true, -1.0, true)

func _route_preview(choice: String, path: PackedVector2Array) -> void:
	var active: bool = game.route == choice
	if not active and not game.route.is_empty():
		return
	var suggested: bool = game.route_request == choice
	var color := ATHENA_WIND if choice == "near" else LIT_COPPER
	var tint := Color(color, 0.78 if active else (0.67 if suggested else 0.38))
	for k in path.size() - 1:
		draw_dashed_line(path[k], path[k + 1], tint, 2.5, 11, true, true)
		if k == path.size() - 2:
			_chevron(path[k + 1] - Vector2(16, 11), tint)
	if choice == "far" and game.route.is_empty():
		_badge(path[-1] - Vector2(0, 25), tint, 10)

func _air(from: Vector2, to: Vector2, tint: Color, density: int) -> void:
	for i in density:
		var u := fposmod(t * 0.48 + float(i) / density, 1.0)
		var point := from.lerp(to, u) + Vector2(sin(u * PI * 2 + i) * 30, 0)
		var direction := from.direction_to(to) * (10.0 + 23.0 * sin(PI * u))
		draw_line(point, point + direction, Color(tint, sin(u * PI) * (0.28 if i % 2 == 0 else 0.56)), 2, true)

func _fixed_fan(center: Vector2, radius: float, powered: bool) -> void:
	_glow(center, Vector2.ONE * (radius * 3.72), ATHENA_WIND if powered else LIT_COPPER, 0.24)
	draw_circle(center, radius + 18, INK_DARK, true, -1, true)
	draw_circle(center, radius + 9, COPPER, false, 4, true)
	draw_circle(center, radius + 3, Color("3b4f61"), false, 3, true)
	draw_circle(center, radius - 1, Color("0d2233"), true, -1, true)
	for i in 6:
		draw_set_transform(center, (t * 1.38 if powered else 0.17) + TAU * float(i) / 6.0)
		var fin := PackedVector2Array([Vector2(-7, 7), Vector2(10, -radius * 0.90),
			Vector2(29, -radius * 0.77), Vector2(19, -radius * 0.43), Vector2(8, 10)])
		draw_colored_polygon(fin, Color("467284") if powered else Color("344759"))
		draw_polyline(fin, Color("bdd1d4"), 1.5, true)
	draw_set_transform(Vector2.ZERO)
	draw_circle(center, 17.0, COPPER, true, -1, true)
	draw_circle(center, 10.0, INK_DARK, true, -1, true)
	draw_circle(center, 5.0, ATHENA_WIND if powered else OFF_WIND, true, -1, true)

func _blade(d: Dictionary, direction: float) -> void:
	var center := Vector2(d.x + d.w / 2.0, d.y + 9.0)
	var tint := ATHENA_WIND if d.enabled else WARNING
	_glow(center, Vector2(d.w * 1.5, 88), tint, 0.22)
	draw_set_transform(center, 0.0 if d.enabled else direction * (t * 2.5 + 0.7))
	_part("step", Rect2(-d.w / 2.0, -13, d.w, 36), Color("bccede"))
	if d.enabled:
		draw_line(Vector2(-d.w / 2.0, -9), Vector2(d.w / 2.0, -9), ATHENA_WIND, 3, true)
		_chevron(Vector2(-41, 1), LIT_COPPER)
		_chevron(Vector2(41, 1), LIT_COPPER)
	draw_set_transform(Vector2.ZERO)
	if not d.enabled:
		draw_arc(center, d.w * 0.51, 3.65, 5.77, 26, Color(WARNING, 0.64), 2.0, true)
		draw_arc(center, d.w * 0.51, 0.51, 2.64, 26, Color(WARNING, 0.64), 2.0, true)
	draw_circle(center, 17.0, INK_DARK, true, -1, true)
	draw_circle(center, 12.0, COPPER, true, -1, true)
	draw_circle(center, 5.0, tint, true, -1, true)

func _duct_trim(point: Vector2, length: float, on: bool) -> void:
	for off in [-37.0, 37.0]:
		var start := point + Vector2(off, -30)
		draw_line(start, start + Vector2(0, length), INK_DARK, 53)
		draw_line(start, start + Vector2(0, length), COPPER.darkened(0.44), 37)
		draw_line(start, start + Vector2(0, length), COPPER, 3)
		if on:
			draw_dashed_line(start, start + Vector2(0, length), Color(ATHENA_WIND, 0.71), 3, 21, true)

func _duct() -> void:
	var d: Dictionary = game.decks.duct
	_walkable(d)
	var pos := Vector2(d.x + 18, d.y + 40)
	draw_rect(Rect2(pos, Vector2(d.w - 36, 52)), INK_DARK)
	draw_rect(Rect2(pos + Vector2(4, 4), Vector2(d.w - 44, 44)), Color("264c59"))
	draw_line(pos + Vector2(12, 9), pos + Vector2(d.w - 48, 9), Color("79abb0"), 2)
	for i in 4:
		var p := pos + Vector2(31 + i * 64, 27)
		draw_circle(p, 13, GLASS_WIND, true, -1, true)
		draw_arc(p, 15, 0, TAU, 24, COPPER, 1.6, true)
		var lit: bool = "valve" in game.flags
		draw_circle(p, 6, LUNA_WIND if lit else OFF_WIND, true, -1, true)
		if lit:
			_glow(p, Vector2(65, 50), LUNA_WIND, 0.18 + 0.11 * sin(t * 4.6 - i))
	draw_line(Vector2(d.x, d.y + d.h), Vector2(d.x + d.w, d.y + d.h), LUNA_WIND, 4)

func _crate() -> void:
	var crate: Dictionary = game.decks.crate
	_walkable(crate)
	var crest := Vector2(crate.x + crate.w * 0.5, crate.y + 18)
	_badge(crest, LIT_COPPER, 11.5)
	if game.stage == 5 and "valve" in game.flags and "release" in game.flags and "weight" not in game.flags:
		var mid := Vector2(crate.x - 19, crate.y + 46)
		for i in 2:
			_chevron(mid - Vector2(18 + 19 * i, 0), Color(LIT_COPPER, 0.70 + 0.26 * sin(t * 5 - i)))
		if crate.x < game.WELL - 0.1:
			_panel(crest - Vector2(0, 54), "二人で右へ押す", LIT_COPPER, 142)
		_panel(Vector2(1241, 726), "吸気口", LIT_COPPER, 72)

func _wind_terminal(d: Dictionary) -> void:
	if d.id == "weight":
		_terminal(d)
		_badge(Vector2(d.x, d.y - 13), LIT_COPPER, 9.5)
		return
	if d.id == "exit":
		_terminal(d)
		return
	var pos := Vector2(d.x, d.y)
	var tint := LUNA_WIND if d.who == 0 else ATHENA_WIND
	var caption: String = LABELS[d.id]
	if d.id.begins_with("route_") or d.id.begins_with("recommend_"):
		var choice: String = d.id.get_slice("_", 1)
		var suggested: bool = game.route_request == choice
		var branch := ATHENA_WIND if choice == "near" else LIT_COPPER
		_part("power", Rect2(pos.x - 20, pos.y - 39, 40, 42), Color("9eb9c1"))
		draw_circle(pos - Vector2(0, 23), 5, branch if suggested else Color(branch, 0.62), true, -1, true)
		_panel(pos - Vector2(0, 57), caption, branch, 92.0)
		if suggested:
			draw_line(pos - Vector2(37, 43), pos + Vector2(37, -43), branch, 3, true)
		return
	if d.kind == "mini":
		_part("power", Rect2(pos.x - 26, pos.y - 31, 52, 31), Color("9eb9c1"))
		draw_circle(pos - Vector2(0, 15), 5, tint if d.on else OFF_WIND, true, -1, true)
		return
	_terminal(d)
	if not d.on or d.id == "brake":
		_panel(pos - Vector2(0, 102), caption, tint, 114.0)

func _panel(at: Vector2, caption: String, tint: Color, width: float) -> void:
	draw_rect(Rect2(at - Vector2(width * 0.5, 12), Vector2(width, 26)), Color("091829e8"))
	draw_rect(Rect2(at - Vector2(width * 0.5, 12), Vector2(width, 26)), Color(tint, 0.49), false, 1.5)
	var font: Font = game.hud.jp
	if font:
		draw_string(font, at + Vector2(-width * 0.5, 7), caption, HORIZONTAL_ALIGNMENT_CENTER, width, 16, tint)

func _boarding() -> void:
	var lift: Dictionary = game.decks.carriage
	if game.carriage == "summit":
		return
	var loaded: bool = "intake_fixed" in game.flags
	if loaded and game.carriage != "rising":
		var approach: Dictionary = game.decks.lift_approach
		var dock: Dictionary = game.decks.dock
		for deck in [approach, dock]:
			var lip := Vector2(deck.x + deck.w - 22.0, deck.y - 13.0)
			_chevron(lip, ATHENA_WIND)
			_chevron(lip - Vector2(14, 0), Color(ATHENA_WIND, 0.56))
		_panel(Vector2(dock.x + 80.0, dock.y + 28.0), "乗り場", ATHENA_WIND, 86)
	for i in 2:
		var p := Vector2(1368 + i * 68.0, lift.y + 21.0)
		_lamp(p, game._rider(i) and loaded, LUNA_WIND if i == 0 else ATHENA_WIND)

func _chains(left: Vector2, right: Vector2, taut: bool) -> void:
	var cable := PackedVector2Array([left, Vector2(left.x, 156), Vector2(right.x, 156), right])
	if not taut:
		cable.insert(1, left.lerp(Vector2(left.x, 156), 0.32) + Vector2(-17, 0))
	draw_polyline(cable, INK_DARK, 12, true)
	draw_polyline(cable, COPPER if taut else Color("685f72"), 6, true)
	for i in cable.size() - 1:
		draw_dashed_line(cable[i], cable[i + 1], LIT_COPPER if taut else OFF_WIND, 2, 8, true)
	for c in [Vector2(left.x, 156), Vector2(right.x, 156)]:
		draw_circle(c, 25, INK_DARK, true, -1, true)
		draw_circle(c, 19, COPPER, false, 4, true)
		_badge(c, LIT_COPPER, 9)

func _badge(p: Vector2, tint: Color, size: float) -> void:
	draw_polyline(PackedVector2Array([p - Vector2(size, 0), p - Vector2(0, size),
		p + Vector2(size, 0), p + Vector2(0, size), p - Vector2(size, 0)]), tint, 2.5, true)
	draw_line(p - Vector2(5, 0), p + Vector2(5, 0), tint, 2.5, true)

func _chevron(p: Vector2, tint: Color) -> void:
	draw_polyline(PackedVector2Array([p + Vector2(-5, -8), p + Vector2(3, 0), p + Vector2(-5, 8)]), tint, 3, true)

func _lamp(p: Vector2, active: bool, tint := ATHENA_WIND) -> void:
	draw_circle(p, 8.5, INK_DARK, true, -1, true)
	draw_arc(p, 7.0, 0.0, TAU, 20, COPPER, 1.8, true)
	draw_circle(p, 4.6, tint if active else OFF_WIND, true, -1, true)
	if active:
		_glow(p, Vector2(49, 41), tint, 0.44)

func _foreground() -> void:
	if not game.signal_found and (game.stage == 5 or game.devices.clamp_far.enabled):
		var p: Vector2 = game.signal_point + Vector2(0, sin(t * 2.9) * 5)
		_glow(p, Vector2(106, 92), ATHENA_WIND, 0.56)
		_badge(p, ATHENA_WIND, 17)
		_badge(p, LIT_COPPER, 8)
	for a in game.players:
		if a.grounded:
			draw_rect(Rect2(a.position.x - 20, a.position.y - 2, 40, 4), Color(0, 0.02, 0.07, 0.47))
	for p in particles:
		var remain: float = p.life / p.duration
		var width := maxf(1, roundf(p.size * remain))
		draw_rect(Rect2(p.pos, Vector2(width, width * 1.4)), Color(p.color, remain))
