extends RefCounted
const Walk := preload("res://scripts/partner_plan.gd")

static func step(g,i: int,state: Dictionary) -> Dictionary:
	var a = g.players[i]
	var gem: Vector2 = g.signal_point
	if g.signal_found:
		if state.has("fly_back") and a.position.x>state.fly_back+28:
			return Walk._go(a,state.fly_back,false,false,not a.form,-1.0)
		# Let the jump finish on the same ledge before releasing the guide.
		if state.get("jumping",false) and not a.grounded: return Walk._go(a,gem.x)
		return {}
	var target := int(gem.x/g.LENGTH)
	if g.stretch<target:
		state.help = "この先の%d番目にあるよ。二人で踊り場まで行こう。"%(target+1)
		return {}
	if g.stretch>target:
		return {"error":"前の踊り場には戻れないよ。区間をやり直すと取れるよ。"}
	var d: Dictionary = g.here()
	var perch := 2 if d.kind=="duct" else 1
	var slot: int = g._slot(i,d)
	if slot>perch or a.position.x>gem.x+151:
		return {"error":"もう通り過ぎたよ。手前の足場にいたら、真上に跳んでみて。"}
	if d.kind=="soar" and i==1:
		# Pass below the nest, then climb up its left side to the terminal.
		if g.devices[d.switches[0]].on:
			return {"error":"上の端末からは戻れないよ。ルナが左の足場で跳んでみて。"}
		if a.position.x<d.x+220 and not a.form: return Walk._go(a,gem.x)
		if a.position.y<376 and a.position.x>d.x+406:
			return {"error":"もう上の端末に着いたよ。ルナが下の足場で跳んでみて。"}
		state.fly_back=d.x+304
		var height := gem.y+22
		var approach: float = d.x+304 if a.position.y<395 or a.position.y>570 else gem.x
		return Walk._go(a,approach,false,false,not a.form,clampf((height-a.position.y)/18.0,-1.0,1.0))
	if slot<perch:
		state.help = g.journey_hint()
		return Walk._go(a,gem.x) if state.get("jumping",false) else {}
	if a.form: return Walk._go(a,gem.x,false,false,true)
	if a.cast: return Walk.STILL
	var jump := absf(a.position.x-gem.x)<18
	if jump: state.jumping=true
	return Walk._go(a,gem.x,jump)
