extends RefCounted

const Walk := preload("res://scripts/extra/extra_guide.gd")

static func decide(g, i: int) -> Dictionary:
	if g.elapsed < 0.68 + i * 0.13 or g.players[i].respawn > 0.0:
		return Walk.STILL
	if "unlock" in g.flags:
		return drive(g, i, "exit")
	match g.stage:
		g.INTAKE:
			if i == 0 and "belt_power" in g.flags:
				return Walk.STILL
			return drive(g, i, "belt_power" if i == 0 else "belt_lock")
		g.PRESS:
			if i == 0 and "intake" in g.flags:
				return _service(g, g.players[i])
			return drive(g, i, "intake" if i == 0 else "press_lock")
		g.INSULATION:
			if i == 1 and "bridge_lock" in g.flags:
				return Walk._go(g.players[i], 1323.0)
			return drive(g, i, "coolant" if i == 0 else "bridge_lock")
		g.CORE:
			if g.phase == "work":
				return drive(g, i, g.VENTS[i]) if not g.devices[g.VENTS[i]].on else Walk.STILL
			if g.phase == "sync":
				return drive(g, i, g.STATIONS[i])
	return Walk.STILL

static func drive(g, i: int, target: String) -> Dictionary:
	var actor = g.players[i]
	if actor.respawn > 0.0:
		return Walk.STILL
	if target == "exit":
		if "unlock" not in g.flags:
			return Walk.STILL
		if g.stage == g.PRESS and actor.form:
			return _service(g, actor)
		return Walk._go(actor, g.exit.x + (-36.0 if i == 0 else 36.0), false, false, actor.form)
	if not g.devices.has(target) or g.devices[target].who not in [-1, i]:
		return Walk.STILL
	var panel: Dictionary = g.devices[target]
	match target:
		"belt_lock":
			if "belt_power" not in g.flags:
				return Walk._go(actor, 414.0)
		"intake":
			return Walk._go(actor, panel.x, false, not panel.on and actor.form,
				not actor.form and actor.position.x > 270.0)
		"press_lock":
			return _press(g, actor, panel)
		"bridge_lock":
			return _fly_bridge(g, actor, panel)
		"coolant":
			if g.extension < 1.0:
				return Walk._go(actor, 378.0)
		"vent_west", "vent_east":
			return _vent(g, actor, panel)
		"solar", "lunar":
			if not panel.enabled:
				return Walk.STILL
	return Walk._go(actor, panel.x, false, not panel.on)

static func _service(g, actor) -> Dictionary:
	var in_tunnel: bool = actor.position.x < 668.0 and g.decks.intake.y + g.decks.intake.h > 610.0
	return Walk._go(actor, 710.0, false, false, actor.form and not in_tunnel)

static func _press(g, actor, panel: Dictionary) -> Dictionary:
	var x: float = actor.position.x
	var y: float = actor.position.y
	if "intake" not in g.flags or g.decks.intake.y + g.decks.intake.h > 611.0:
		return Walk._go(actor, 272.0)
	if y <= g.PRESS_HIGH + 7.0:
		return Walk._go(actor, panel.x, false, not panel.on)
	if x > 748.0 and x < 1028.0 and y < g.PRESS_LOW + 10.0:
		return Walk._go(actor, 870.0)
	if g.decks.press.y < g.PRESS_LOW - 8.0:
		return Walk._go(actor, 702.0)
	var takeoff: bool = x > 673.0 and x < 758.0 and y > g.PRESS_LOW + 10.0
	return Walk._go(actor, 870.0, takeoff)

static func _fly_bridge(g, actor, panel: Dictionary) -> Dictionary:
	var x: float = actor.position.x
	var y: float = actor.position.y
	if x > 1149.0 and actor.grounded:
		return Walk._go(actor, panel.x, false, not panel.on and not actor.form, actor.form)
	if actor.form:
		var altitude: float = 558.0 if x < 1094.0 else panel.y + 5.0
		return Walk._go(actor, panel.x, false, false, false, clampf((altitude - y) / 13.0, -1.0, 1.0))
	if x > 1142.0:
		return Walk._go(actor, panel.x)
	return Walk._go(actor, 452.0, false, false, x > 421.0 and y < 700.0, -1.0)

static func _vent(g, actor, panel: Dictionary) -> Dictionary:
	var x: float = actor.position.x
	for jet in g.steam:
		var edge: float = g.STEAM_HALF + 31.0
		if absf(x - jet.x) < edge or (x - jet.x) * (panel.x - jet.x) < 0.0:
			var side := signf(x - jet.x)
			if absf(x - jet.x) < 9.0:
				side = signf(panel.x - jet.x)
			return Walk._go(actor, jet.x + edge * side)
	return Walk._go(actor, panel.x, false, not panel.on)
