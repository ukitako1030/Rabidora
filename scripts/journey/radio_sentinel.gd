extends "res://scripts/relay/sentinel.gd"

const LASER_WARN := 1.65
const PULSE_WARN := 2.15
const SAFE_DECKS := ["safe_west", "dais", "safe_east"]
var safe_targets: Array[float] = [0.0, 0.0]

func adopt_initial_circuit() -> void:
	after = 2.35

func _set_part(g, n: int) -> void:
	super._set_part(g, n)
	after = 4.0 if n == 2 else 3.05

func _warn(g) -> void:
	super._warn(g)
	countdown = warning_duration()
	for i in 2:
		safe_targets[i] = _retreat_point(g, i)

func warning_duration() -> float:
	return PULSE_WARN if attack == "pulse" else LASER_WARN

func _retreat_point(g, i: int) -> float:
	var x: float = g.players[i].position.x
	var best := INF
	var point := x
	if attack == "pulse":
		for id in SAFE_DECKS:
			var deck: Dictionary = g.decks[id]
			var mid := clampf(x, deck.x + 42, deck.x + deck.w - 42)
			if absf(x - mid) < best:
				point = mid
				best = absf(x - mid)
		return point
	for candidate in range(45, 1630, 24):
		if not unsafe(candidate, 43) and absf(x - candidate) < best:
			point = candidate
			best = absf(x - candidate)
	return point

func _hit(g, i: int) -> void:
	var id: String = g.STATIONS[i]
	var connected: bool = g.devices[id].on
	super._hit(g, i)
	g.devices[id].on = connected

func hint(g) -> String:
	if attack == "pulse":
		return "太い床の縞は電流の予告。中央か両脇の水色の退避台へ。"
	if attack == "laser":
		return "縦の縞は射線の予告。縞の外でまばたきが終わるまで待とう。"
	return super.hint(g)

func retreat(g, i: int) -> Dictionary:
	var a = g.players[i]
	var x: float = a.position.x
	if attack == "laser":
		return Walk._go(a, safe_targets[i])
	if a.grounded and a.position.y < 661:
		return Walk.STILL
	var point := safe_targets[i]
	var reachable := absf(x - point) < 119.0
	var last_moment := countdown > 0.0 and countdown < 0.21
	return Walk._go(a, point, reachable or last_moment)

func guide(g, i: int) -> Dictionary:
	if attack != "":
		return retreat(g, i)
	if part != 3:
		var d: Dictionary = g.devices[g.STATIONS[i]]
		var a = g.players[i]
		# A one-way refuge above the station is safe during the pulse. Walk off it
		# before returning to a ground-level terminal under its lip.
		for id in ["safe_west", "safe_east"]:
			if g.aboard(i, id):
				var deck: Dictionary = g.decks[id]
				return Walk._go(a, deck.x - 29 if d.x < deck.x + deck.w * 0.5 else deck.x + deck.w + 29)
		if a.position.y < 690 and absf(a.position.x - d.x) < 56:
			return Walk._go(a, d.x + (-62 if i == 1 else 62))
	return super.guide(g, i)
