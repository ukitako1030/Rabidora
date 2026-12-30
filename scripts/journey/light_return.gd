extends RefCounted
## The beacon lights two paths back over the room. Each switch latches on its own.
const Walk := preload("res://scripts/partner_plan.gd")
const TARGETS := ["light_power","light_lens"]
const LABELS := ["ルナは下の光をたどって左に送電","アテナは上の光をたどってレンズを調整"]
const PATHS := ["amber","reflector","prism","lens"]

static func build(g) -> void:
	g.exit = Vector2(151,308)
	g.devices.exit.x = g.exit.x
	g.devices.exit.y = g.exit.y
	g._floor("doorstep",-10,297,308,"step")
	g._floor("amber",697,905,460,"step")
	g._floor("reflector",420,635,382,"lift")
	g._floor("prism",989,1178,384,"step")
	g._floor("lens",717,929,308,"step")
	g._floor("join_left",295,423,308,"span")
	g._floor("join_right",632,720,308,"span")
	for id in PATHS + ["join_left","join_right"]:
		g._enable(id,false)
	g._device("light_power","power",521,382,0)
	g._device("light_lens","hack",823,308,1)
	for id in TARGETS: g.devices[id].enabled = false
	g.signal_point = Vector2(1514,368)

static func light(g) -> void:
	for id in PATHS: g._enable(id,true)
	for id in TARGETS: g.devices[id].enabled = true

static func activate(g,i: int) -> bool:
	var target: String = TARGETS[i]
	if target in g.flags or not g.near_device(i,target): return false
	g.cooldown[i] = 0.28
	var last: bool = TARGETS[1-i] in g.flags
	var reply := "つながった！　左の矢印まで渡れるよ。" if last else ("下は点いたよ。そっちは？" if i==0 else "上は合わせたよ。下をお願い！")
	g._mark(target,i,reply,"power" if i==0 else "hack")
	return true

static func step(g,dt: float) -> bool:
	if not (TARGETS[0] in g.flags and TARGETS[1] in g.flags): return false
	g._vertical("reflector",308,142,dt)
	g.devices.light_power.y = g.decks.reflector.y
	if g.decks.reflector.y>308: return false
	g._enable("join_left",true)
	g._enable("join_right",true)
	return true

static func objective(g,help: bool) -> String:
	if TARGETS[0] in g.flags and TARGETS[1] in g.flags: return "二つの光が合流するよ。左上の出口へ！"
	if TARGETS[0] in g.flags: return LABELS[1]
	if TARGETS[1] in g.flags: return LABELS[0]
	if help: return "左へ折り返そう。ルナは下の金色の電源、アテナは上の青い端末へ"
	return "上下に分かれて、左の合流地点へ光を返そう"

static func options(g,i: int) -> Array:
	if TARGETS[i] in g.flags: return []
	return [{"target":TARGETS[i],"label":LABELS[i]}]

static func _jump(g,i: int,x: float,ready: bool) -> Dictionary:
	g.ai_memory[i].landing = x
	return Walk._go(g.players[i],x,ready)

static func move(g,i: int) -> Dictionary:
	var a = g.players[i]
	var x: float = a.position.x
	var home: bool = "unlock" in g.flags
	var upper: bool = i==1 or home
	if not a.grounded:
		return Walk._go(a,g.ai_memory[i].get("landing",x))
	if g.aboard(i,"lower"):
		return _jump(g,i,789,absf(x-789)<178)
	if g.aboard(i,"step"):
		return _jump(g,i,1050,x>824)
	if g.aboard(i,"amber"):
		if upper: return _jump(g,i,1065,x>850)
		return _jump(g,i,521,x<747)
	if g.aboard(i,"lantern"):
		if upper: return _jump(g,i,1065,x<1285)
		return _jump(g,i,1027,false)
	if g.aboard(i,"prism"):
		return _jump(g,i,823,x<1043)
	if g.aboard(i,"high") or g.aboard(i,"span") or g.aboard(i,"goal"):
		if upper: return _jump(g,i,1325,absf(x-1325)<165)
		return _jump(g,i,795,x<984)
	if home: return Walk._go(a,g.exit.x+(-34 if i==0 else 34))
	if TARGETS[i] in g.flags: return Walk.STILL
	if i==1 and g.aboard(i,"reflector"): return _jump(g,i,823,x>594)
	if i==0 and g.aboard(i,"lens"): return _jump(g,i,521,false)
	return Walk._go(a,g.devices[TARGETS[i]].x,false,true)
