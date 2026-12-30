extends RefCounted
## No access to the source packet. The receiver only follows a spoken message.
const Walk := preload("res://scripts/extra/extra_guide.gd")
const IDLE := Walk.STILL

static func _approach(g, a, d: Dictionary, press: bool) -> Dictionary:
	var x: float = a.position.x
	var y: float = a.position.y
	if a.who == 0 and d.kind == "mini":
		return Walk._go(a,d.x,false,press and a.form,not a.form and x>275)
	if a.who == 1 and d.y < 420 and y > d.y+8:
		if a.grounded and not a.form and x < 284:
			return Walk._go(a,308)
		var aim: float = d.x
		if g.stage in [19,21]:
			var edge: float = g.decks.duct.x
			if x < edge and y > g.decks.duct.y-16:
				aim = edge-72
			elif x > edge+g.decks.duct.w and y > g.decks.duct.y-16:
				aim = edge+g.decks.duct.w+60
		return Walk._go(a,aim,false,false,not a.form,-1)
	if a.form:
		if a.who == 1 and (absf(x-d.x) > 34 or y > d.y+8):
			return Walk._go(a,d.x,false,false,false,-1.0 if y>d.y-15 else 0.0)
		return Walk._go(a,d.x,false,false,true)
	return Walk._go(a,d.x,false,press)

static func _home(g,a,i: int) -> Dictionary:
	var finish: float = g.exit.x + (36 if i == 1 else -36)
	if g.stage == 18 and a.position.y > 414:
		if g.decks.elevator.y < 690 and not g.aboard(i,"elevator"):
			return Walk._go(a,959)
		return Walk._go(a,1176 + i*43)
	if g.stage == 18 and a.position.x < 550 and i==1:
		return Walk._go(a,1112,false,false,not a.form,-1 if a.position.y>363 else 0)
	if g.stage == 18 and i==1 and a.form and a.position.x < 1390:
		return Walk._go(a,1392,false,false,false,-1 if a.position.y>350 else 0)
	if g.decks.has("span") and g.extension < 0.98:
		return IDLE
	if a.form and i==0 and g.decks.has("duct") and g.decks.duct.y+g.decks.duct.h>628:
		return IDLE
	return Walk._go(a,finish,false,false,a.form)

static func decide(g,i: int) -> Dictionary:
	var a = g.players[i]
	if a.respawn>0 or g.elapsed < 0.72+i*0.14:
		return IDLE
	if g.phase == "exit":
		return _home(g,a,i)
	if g.stage == 22:
		return g.sentinel.guide(g,i)
	if g.phase == "sync":
		if i==0 and g.decks.duct.y+g.decks.duct.h>628:
			return IDLE
		var station: Dictionary = g.devices[g.STATIONS[i]]
		return _approach(g,a,station,not station.on)
	if i==g.reader:
		if g.phase=="scan":
			return _approach(g,a,g.devices.reader,true)
		if g.received.is_empty() and g.signal_age > 0.62:
			return _approach(g,a,g.devices.reader,true)
		return IDLE
	if g.received.is_empty() or g.signal_age < 1.04:
		var wait_point: Dictionary = g.devices.triangle
		return _approach(g,a,wait_point,false)
	var key: String = g.received[g.presses.size()]
	return _approach(g,a,g.devices[key],true)
