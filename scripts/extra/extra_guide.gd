extends RefCounted

const STILL := {"axis": 0.0, "jump": false, "use": false, "form": false, "vertical": 0.0}

# Targets and triggers use the actor's feet and the live collision geometry.
static func _go(a, x: float, jump := false, use := false, change := false, vertical := 0.0) -> Dictionary:
	var dx: float = x - a.position.x
	return {"axis": clampf(dx / 12.0, -1.0, 1.0) if absf(dx) > 4.0 else 0.0,
		"jump": jump and a.grounded, "use": use and a.grounded and absf(dx) < 16.0 and absf(a.velocity.x) < 37.0 and not a.cast,
		"form": change and not a.cast, "vertical": vertical}

static func decide(g, i: int) -> Dictionary:
	var a = g.players[i]
	if a.respawn > 0.0 or g.elapsed < 0.76 + i * 0.15:
		return STILL
	var finish: float = g.exit.x + (-36.0 if i == 0 else 36.0)
	match g.stage:
		12: return _carriage(g, a, i, finish)
		13: return _cargo(g, a, i, finish)
		14: return _clocks(g, a, i, finish)
		15: return _shutters(g, a, i, finish)
		16: return _ascender(g, a, i, finish)
	return STILL

static func _carriage(g, a, i: int, finish: float) -> Dictionary:
	if "docked" in g.flags:
		return _go(a, finish)
	var id := "drive" if i == 0 else "pilot"
	if g.carriage_returning and not g.aboard(i, "carriage"):
		return _go(a, 341.0 - i * 48.0)
	return _go(a, g.devices[id].x, false, id not in g.flags)

static func _cargo(g, a, i: int, finish: float) -> Dictionary:
	var x: float = a.position.x
	var y: float = a.position.y
	if "weight" in g.flags:
		return _go(a, finish, y > 640.0 and x > 984.0 and x < 1059.0)
	if i == 0:
		return _go(a, g.decks.crate.x + 34.0)
	if y > 620.0:
		return _go(a, 350.0, x > 230.0 and x < 430.0)
	if y > 506.0:
		return _go(a, 594.0, x > 355.0 and x < 442.0)
	if "relay" not in g.flags:
		return _go(a, 593.0, false, true)
	return _go(a, 705.0)

static func _clocks(g, a, i: int, finish: float) -> Dictionary:
	var x: float = a.position.x
	var y: float = a.position.y
	if "supply" not in g.flags:
		return _go(a, 210.0 if i == 0 else 365.0, false, i == 0)
	if x > 1228.0:
		return _go(a, finish)
	if x >= 917.0:
		return _go(a, 1290.0, x >= 1085.0 and x < 1145.0 and y > 575.0)
	if x >= 718.0:
		return _cross(g, a, i, "east", 836.0, 1130.0, 868.0)
	if x > 442.0:
		return _go(a, 806.0 + i * 30.0, x >= 613.0 and x < 672.0 and y > 624.0)
	return _cross(g, a, i, "west", 365.0, 650.0, 400.0)

static func _cross(g, a, i: int, side: String, clock: float, target: float, lip: float) -> Dictionary:
	var window: float = g.pulse_left[side]
	# An early pulse is long enough for two jumps, even with a short wait for a friend.
	if window < 1.86 and a.grounded:
		var other = g.players[1 - i]
		var offset := -17.0 if other.position.x > clock else 17.0
		return _go(a, clock + offset, false,
			g.checkpoints[1-i].x > clock + 180.0 or absf(other.position.x - clock) < 146.0 or not g.is_auto(1-i))
	return _go(a, target, a.position.x >= lip)

static func _shutters(g, a, i: int, finish: float) -> Dictionary:
	var x: float = a.position.x
	if "east_lock" in g.flags:
		return _go(a, finish)
	if "west_lock" not in g.flags:
		if i == 0:
			return _go(a, 340.0)
		var can_pass: bool = g.decks.west_shutter.y + g.decks.west_shutter.h < g.SHUTTER_GROUND - 74.0
		var approach := can_pass or x > 604.0
		return _go(a, 727.0 if approach else 478.0, false, approach)
	if i == 1:
		return _go(a, 853.0)
	var can_pass: bool = g.decks.east_shutter.y + g.decks.east_shutter.h < g.SHUTTER_GROUND - 74.0
	var approach := can_pass or x > 1068.0
	return _go(a, 1200.0 if approach else 943.0, false, approach)

static func _ascender(g, a, i: int, finish: float) -> Dictionary:
	var x: float = a.position.x
	var y: float = a.position.y
	if "unlock" in g.flags:
		return _go(a, finish)
	if i == 1:
		if "roof" not in g.flags:
			if a.grounded and y < g.LIFT_UPPER + 7.0 and not a.form:
				return _go(a, 649.0, false, true)
			if x > 536.0 and x < 831.0 and y < g.LIFT_UPPER + 4.0:
				return _go(a, 649.0, false, false, a.form)
			if y < g.LIFT_UPPER - 15.0:
				return _go(a, 649.0)
			var takeoff := 929.0 if x > 863.0 else 413.0
			return _go(a, takeoff, false, false, not a.form and absf(x - takeoff) < 18.0, -1.0)
		if "lift_power" not in g.flags:
			return _go(a, 944.0 if y < 650.0 else 1068.0)
	elif "valve" not in g.flags:
		return _go(a, 682.0, false, "roof" in g.flags and a.form, not a.form and x > 350.0)
	elif a.form:
		return _go(a, 926.0, false, false, x > 898.0)
	elif "lift_power" not in g.flags:
		return _go(a, 1001.0, false, true)
	var stand := 1212.0 if i == 0 else 1313.0
	if g.decks.ascender.y < g.LIFT_LOWER - 4.0 and not g.aboard(i, "ascender"):
		stand = 1129.0
	return _go(a, stand)
