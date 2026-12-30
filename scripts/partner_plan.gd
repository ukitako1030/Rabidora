extends RefCounted

# Every decision reduces to a single frame of the same physical controls as a pad.
# Targets are feet coordinates. Jump triggers are evaluated against live geometry.
const STILL := {"axis":0.0, "jump":false, "use":false, "form":false, "vertical":0.0}

static func _go(a, x: float, jump := false, use := false, change := false, vertical := 0.0) -> Dictionary:
	var diff: float = x - a.position.x
	return {"axis":clampf(diff/16.0,-1,1) if absf(diff)>3 else 0.0, "jump":jump and a.grounded,
		"use":use and a.grounded and absf(diff)<13 and absf(a.velocity.x)<24 and not a.cast,
		"form":change and not a.cast, "vertical":vertical}

static func _fly(a, dest: Vector2) -> Dictionary:
	var p: Vector2 = a.position
	if (p.y < dest.y + 6.0 and p.x > dest.x-96) or (p.y < dest.y+5 and a.grounded):
		return _go(a,dest.x, false, false, a.form)
	if not a.form and p.x < 376:
		return _go(a, 395)
	if p.x < 420 and p.y > 630 and dest.y > 325:
		return _go(a, 650, false, false, not a.form, -1)
	# Clear the top edge of the duct before flying horizontally.
	var target := 365.0 if dest.y > 325 and p.y > dest.y - 12 and p.x < 440 else dest.x
	return _go(a,target,false,false,not a.form,-1 if p.y>dest.y-18 else 0)

static func _ferry(g, a, i: int, finish: float) -> Dictionary:
	var d: Dictionary = g.decks.ferry
	var end: float = g.decks.goal.x
	var p: Vector2 = a.position
	var dock := 1024.0 if g.stage == 7 else 1215.0
	var mem: Dictionary = g.ai_memory[i]
	if p.x > end + 8 or (mem.get("leap",false) and not a.grounded):
		return _go(a,finish)
	if g.aboard(i, "ferry") or (p.x > dock + 12 and p.x < end):
		if d.x + d.w > end - 46 and p.x > end - 146:
			mem.leap = true
			return _go(a,finish,true)
		return _go(a, d.x + d.w * (0.43 if i == 0 else 0.75))
	if d.x < dock + 15:
		return _go(a, d.x + d.w * 0.5)
	return _go(a, dock - 32 - i*48)

static func decide(g, i: int) -> Dictionary:
	var a = g.players[i]
	if a.respawn > 0 or g.elapsed < 0.89 + i * 0.16:
		return STILL
	var p: Vector2 = a.position
	var x := p.x
	var y := p.y
	var f: Dictionary = g.flags
	var finish: float = g.exit.x + (-36 if i == 0 else 36)
	var ready: bool = g.phase_time > 0.45
	match g.stage:
		1:
			# A partner may choose either pad, even when joining mid-level.
			var target := 416.0 if i == 0 else 818.0
			if "pads" in f:
				if g.extension < 0.98:
					return STILL
				return _go(a,finish,y > 646 and x > 757)
			var other = g.players[1-i]
			if not g.is_auto(1-i) and other.grounded and absf(other.position.x-target)<68 and other.position.y < 621:
				target = 1234.0 - target
			return _go(a, target, y > 648 and absf(x-target) < 178 and x < target+145)
		2, 10:
			if not "lock" in f:
				if i == 0:
					return _go(a,405.0,y > 700 and g.balance < 0.1)
				if x > 988 and y < 379:
					return _go(a,1114.0,false,ready)
				if g.balance < 0.96 or y > 430:
					return _go(a,784.0,y > 675)
				return _go(a,1114.0,x > 848)
			if y > 361:
				return _go(a,655)
			if g.stage == 10:
				return _ferry(g,a,i,finish)
			return _go(a,finish)
		3:
			if "lock" in f:
				if g.extension < 0.98:
					return STILL
				return _go(a,finish)
			if i == 0:
				return _go(a,290,false,not "cell" in f)
			if y < 355 and g.decks.elevator.y < 345:
				return _go(a,1072,false,true)
			return _go(a,648,y > 683 and x > 403 and g.decks.elevator.y > 652)
		4:
			if not "lock" in f:
				return _go(a,335 if i == 0 else 438,false,i == 1 and ready)
			if y > 657:
				return _go(a,791,x > 584)
			if y > 573:
				return _go(a,1055,x > 813)
			if not "cell" in f:
				return _go(a,1019 if i == 0 else 1124,false,i==0)
			return _go(a,finish) if g.extension > 0.95 else STILL
		5:
			if not "valve" in f:
				if i == 1:
					return _go(a,338)
				return _go(a,705,false,a.form,not a.form and x>260)
			if a.form:
				return _go(a,946,false,false,x > 905)
			if not "weight" in f:
				return _go(a,g.decks.crate.x + 55)
			return _go(a,finish,y>660 and x>1162 and x<1384)
		6:
			if i == 1:
				if y > 330 or a.form:
					return _fly(a,Vector2(991,321))
				if not "lock" in f:
					return _go(a,1006,false,true)
				return _go(a,finish)
			if y <= 334:
				return _go(a,finish)
			# Wait beside the shaft until the platform has come to rest.
			return _go(a,633 if g.decks.elevator.y > 695 or g.rise else 447)
		7:
			if not "lock" in f:
				return _go(a,164 if i else 361, false, i==1)
			if not "cell" in f:
				return _go(a,368 if i==0 else 247,false,i==0 and ready)
			if g.extension < 0.97:
				return STILL
			if x < 805:
				return _go(a,896,y > 591 and x > 662)
			if not "motor" in f:
				return _go(a,838 if i==0 else 933,false,i==1)
			return _ferry(g,a,i,finish)
		9, 11:
			if i == 0:
				if not "valve" in f:
					return _go(a,649,false,a.form,not a.form and x>260)
				if not "lock" in f:
					return _go(a,738)
				if a.form:
					return _go(a,1009,false,false,x>919)
				if not "cell" in f:
					return _go(a,1041,false,true)
			else:
				if not "lock" in f:
					if y > 346 or a.form:
						return _fly(a, Vector2(1012,333))
					return _go(a,1046,false,"valve" in f and ready)
				if not "cell" in f:
					return _go(a,1138)
			var dest := finish
			if g.stage == 11 and not "pads" in f:
				dest = 1260.0 if i==0 else 1433.0
				var partner = g.players[1-i]
				if not g.is_auto(1-i) and partner.grounded and absf(partner.position.x-dest)<61 and partner.position.y<630:
					dest = 2693.0 - dest
			return _go(a,dest,y > 670 and (x > 1090 if g.stage == 11 else x > 1197))
	return STILL
