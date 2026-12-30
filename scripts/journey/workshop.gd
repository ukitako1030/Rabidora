extends "res://scripts/chamber.gd"

const Jobs := preload("res://scripts/link/tasks.gd")
const Light := preload("res://scripts/journey/light_return.gd")
var classic_tape := false
const SUPPORT := {
	"winch":"上の青い床を踏み、相棒を引き上げる",
	"receive":"上から戻った光を下の受電器で受け取る",
	"beacon":"橋から一段跳んで灯りを固定する",
	"board":"中央の移動床に乗り、相棒と出発する",
	"mast":"上のアンテナから右の中継台へ飛び、受信する",
	"return_pan":"下の昇降床で迎えを待つ",
	"ride":"二人で中央の台に乗り直す"
}

func _build_bodies() -> void:
	super._build_bodies()
	match stage:
		2,10:
			_device("winch","pad",1316 if stage==2 else 1186,340,1)
			if stage == 10:
				devices.lock.x = 1065
			devices.lock.who = 1
		3:
			_device("receive","power",853,695,0)
		4:
			_floor("lantern",1234,1415,460,"step")
			_device("beacon","hack",1325,460,1)
			_enable("lantern",false)
			_enable("step",false)
			_enable("high",false)
			if not classic_tape: Light.build(self)
		7:
			_device("board","pad",1118,556)
		9:
			_floor("transmitter",1284,1495,265,"step")
			_device("mast","hack",1383,265,1)
			_enable("transmitter",false)
		11:
			# The plates themselves become the central elevator.
			exit = Vector2(1553,349)
			devices.exit.y = exit.y
			devices.exit.x = exit.x
			_floor("balcony",1477,1684,349,"step")
	for id in ["winch","receive","beacon","board","mast"]:
		if id in devices: devices[id].enabled = false

func _opening_line() -> void:
	var lines := {1:"あの二つの床、一本の腕でつながってる！",2:"さっきの床が天秤になったんだね。",
		3:"リフトの上にかすかな明かりが見えるよ。",4:"上から返した灯り、ここまで届いてる！",
		7:"この先の台車まで、電線が切れてるね。",9:"天井と足もとから、同じ音がする。",10:"あの天秤だ！　今度は向こうに台車もある。",
		11:"二つの回路がここに集まってる。"}
	_say(0 if stage in [1,4,9] else 1,lines[stage],2.7)

func _unlock() -> void:
	if _returning() and not "unlock" in flags:
		Light.light(self)
		return
	var id: String = {2:"winch",3:"receive",4:"beacon",7:"board",9:"mast",10:"winch",11:"docked"}.get(stage,"")
	if id and not id in flags:
		if id in devices: devices[id].enabled = true
		return
	super._unlock()

func _returning() -> bool:
	return stage==4 and not classic_tape and "beacon" in flags

func _use(i: int) -> void:
	if cooldown[i] > 0: return
	if _returning() and Light.activate(self,i): return
	for id in ["receive","beacon","mast"]:
		if not id in devices or not near_device(i,id) or id in flags: continue
		var d: Dictionary = devices[id]
		if not d.enabled or d.who!=i or players[i].form:
			hud.notify(journey_hint())
			return
		cooldown[i] = 0.28
		_mark(id,i,{"receive":"下まで届いた！　道が光ってるよ。","beacon":"階段が二つ！　私が上を行くよ。","mast":"上もつながった。中枢へ行こう！"}[id],"power" if i==0 else "hack")
		_unlock()
		return
	super._use(i)

func _scales(dt: float) -> void:
	if "lock" in flags and not "winch" in flags:
		if near_device(1,"winch") and absf(players[1].position.x-devices.winch.x)<57:
			_mark("winch",1,"巻き上げるよ、ルナ！","lift")
			_unlock()
		else:
			# A missed jump back onto the scales must never strand the winch operator.
			if players[1].grounded and players[1].position.y>480:
				players[1].spawn(Vector2(1058,335))
				art.burst(Vector2(1058,320),Color("5af5ed"),12)
			return
	super._scales(dt)

func _machine_step(dt: float) -> void:
	super._machine_step(dt)
	match stage:
		1:
			if "pads" in flags:
				_vertical("west",534,119,dt)
				_vertical("east",675,119,dt)
				devices.a.y = decks.west.y
				devices.b.y = decks.east.y
		4:
			if "lock" in flags:
				_enable("step",true)
				_enable("high",true)
			if "cell" in flags: _enable("lantern",true)
			if _returning() and "unlock" not in flags and Light.step(self,dt):
				super._unlock()
		7:
			if "motor" in flags and "board" not in flags:
				if aboard(0,"ferry") and aboard(1,"ferry"):
					charge_time += dt
					if charge_time > 0.28:
						_mark("board",0,"二人そろったよ。出発！","lift")
						_unlock()
				else:
					charge_time = 0
			devices.board.x = decks.ferry.x+94
		9:
			if "cell" in flags: _enable("transmitter",true)
		11:
			if "pads" in flags and "docked" not in flags:
				var together := aboard(0,"deck") and aboard(1,"deck")
				_vertical("deck",349 if together else 618,145,dt)
				devices.a.y = decks.deck.y
				devices.b.y = decks.deck.y
				if decks.deck.y<=349 and together:
					_mark("docked",0,"中枢の灯りが戻ったよ。次は声を届けよう！","link")
					_unlock()
			elif "docked" in flags:
				# Leave the balcony open. Call the lift down for a rider who stepped off.
				if players.any(func(a): return a.position.y>380 and not aboard(a.who,"deck")):
					_vertical("deck",618,188,dt)
				elif aboard(0,"deck") or aboard(1,"deck"):
					_vertical("deck",349,188,dt)

func _special() -> String:
	match stage:
		2,10:
			if "lock" in flags and "winch" not in flags: return "winch"
		3:
			if "lock" in flags and "receive" not in flags: return "receive"
		4:
			if "cell" in flags and "beacon" not in flags: return "beacon"
			if _returning() and "unlock" not in flags: return "light"
		7:
			if "motor" in flags and "board" not in flags: return "board"
		9:
			if "cell" in flags and "mast" not in flags: return "mast"
		11:
			if "pads" in flags and "docked" not in flags: return "ride"
	return ""

func objective() -> String:
	var id := _special()
	if id=="light": return Light.objective(self,false)
	if id: return SUPPORT[id]
	if stage == 11 and "unlock" in flags: return "中枢の上の出口に二人で合流しよう"
	return super.objective()

func journey_hint() -> String:
	match _special():
		"light": return Light.objective(self,true)
		"winch": return "アテナは高台の感圧床へ。ルナは下の大きな昇降床へ"
		"receive": return "ルナはリフトの右下にある黄色い受電器を操作しよう"
		"beacon": return "アテナは橋から青い灯台へジャンプして、上の端末を操作しよう"
		"board": return "二人が同じ移動床に立つと出発するよ。対岸でジャンプ！"
		"mast": return "アテナは右上の足場でフクロウを解除し、端末を操作しよう"
		"ride": return "二つの感圧床がリフトになるよ。台の上で一緒に待とう"
	return objective()

func journey_options(i: int) -> Array:
	var id := _special()
	if id=="light": return Light.options(self,i)
	if id.is_empty(): return Jobs.base_options(self,i)
	if id=="winch" and i==0: return [] if aboard(i,"rescue") else [{"target":"return_pan","label":SUPPORT.return_pan}]
	if id=="board" and aboard(i,"ferry"): return []
	if id=="ride" and aboard(i,"deck"): return []
	if id not in ["board","ride"] and devices[id].who!=i: return []
	return [{"target":id,"label":SUPPORT[id]}]

func _special_move(i: int, id: String) -> Dictionary:
	var a = players[i]
	var p: Vector2 = a.position
	match id:
		"winch": return PartnerPlan._go(a,devices.winch.x)
		"return_pan": return PartnerPlan._go(a,638)
		"receive": return PartnerPlan._go(a,853,false,true)
		"beacon":
			if p.y>657: return PartnerPlan._go(a,791,p.x>584)
			if p.y>573: return PartnerPlan._go(a,1055,p.x>813)
			if extension<0.97: return PartnerPlan.STILL
			return PartnerPlan._go(a,1325,p.y>493 and p.x>1138,true)
		"board":
			if p.x<805: return PartnerPlan._go(a,896,p.y>591 and p.x>662)
			return PartnerPlan._go(a,1077 if i==0 else 1160)
		"mast":
			if p.y>280 or a.form:
				return PartnerPlan._fly(a,Vector2(1383,265))
			return PartnerPlan._go(a,1383,false,true)
		"ride":
			if aboard(i,"deck"): return PartnerPlan.STILL
			return PartnerPlan._go(a,1260 if i==0 else 1402,p.y>660 and p.x>1090 and decks.deck.y>608)
	return PartnerPlan.STILL

func _top(i: int) -> Dictionary:
	var a = players[i]
	if not aboard(i,"balcony") and (a.position.y>370 or decks.deck.y>361):
		return _special_move(i,"ride")
	return PartnerPlan._go(a,exit.x+(-35 if i==0 else 35))

func journey_step(i: int, job: Dictionary) -> Dictionary:
	var id: String = job.target
	if _returning() and (id in Light.TARGETS or id=="exit"):
		if id in flags or at_exit(players[i]): return {"finished":true}
		return Light.move(self,i)
	if id in SUPPORT:
		if id in flags or (id=="ride" and (aboard(i,"deck") or "docked" in flags)) or (id=="return_pan" and (aboard(i,"rescue") or "winch" in flags)) or (id=="board" and aboard(i,"ferry")):
			return {"finished":true}
		return _special_move(i,id)
	if stage==11 and id=="exit" and not at_exit(players[i]): return _top(i)
	return Jobs.base_step(self,i,job)

func _guide(i: int, snapshot: Dictionary) -> Dictionary:
	if players[i].respawn>0: return PartnerPlan.STILL
	if _returning():
		if not "unlock" in flags and Light.TARGETS[i] in flags: return PartnerPlan.STILL
		return Light.move(self,i)
	var id := _special()
	if id:
		if id=="winch" and i==0: return _special_move(i,"return_pan")
		if id in ["board","ride"] or devices[id].who==i: return _special_move(i,id)
		return PartnerPlan.STILL
	if stage==11 and "unlock" in flags: return _top(i)
	return super._guide(i,snapshot)
