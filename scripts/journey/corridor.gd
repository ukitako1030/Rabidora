extends "res://scripts/chamber.gd"
## A continuous side-scrolling course. The pawls, switches, landing order and
## respawns are driven by contact with the same decks for all control schemes.
const Walk := preload("res://scripts/partner_plan.gd")
const Pair := preload("res://scripts/journey/crossings.gd")
const Hold := preload("res://scripts/journey/maintain.gd")
const PowerGate := preload("res://scripts/journey/power_gate.gd")
const LENGTH := 1440
const FLOOR_Y := 680
const STOPS := [[394,584],[650,845],[911,1106],[1170,1365]]
const OLD_COURSES := {
	27:["steps","scale","lamps","hoist","scale","car"],
	28:["lamps","wave","steps","car","hoist","lamps","wave"],
	29:["duct","draft","car","soar","wave","duct","draft","soar"],
	30:["car","lamps","hoist","wave","scale","car","hoist","lamps"],
	31:["scale","duct","steps","draft","car","soar","lamps","hoist"],
	36:["steam","car","duct","steam","hoist","wave","draft","car","steam"],
	37:["break","scale","soar","break","duct","wave","break","car","draft"],
	38:["steam","break","draft","duct","car","soar","steam","hoist","break","steam"]
}
const COURSES := {
	27:OLD_COURSES[27], 28:OLD_COURSES[28],
	29:["duct","draft","car","soar","wave","relay","draft","soar"],
	30:["car","lamps","switchlift","wave","scale","relay","hoist","switchlift"],
	31:["scale","relay","steps","draft","car","soar","switchlift","lamps","relay"],
	36:["steam","car","relay","duct","hoist","pursuit","wave","draft","steam","switchlift"],
	37:["break","scale","switchlift","break","duct","wave","surge","car","pursuit","draft"],
	38:["steam","break","pursuit","duct","switchlift","soar","draft","surge","hoist","break","pursuit","surge"]
}
const HEIGHTS := {
	"steps":[610,536,465,407], "lamps":[620,560,486,548],
	"scale":[614,632,482,407], "hoist":[612,546,294,362],
	"car":[614,559], "duct":[680,607,535], "draft":[610,538,298,373],
	"wave":[614,542,616,548], "steam":[616,543,543,466],
	"break":[608,552,491,558], "soar":[609,538,466,392],
	"relay":[601,539,601,522], "switchlift":[609,601,379,322],
	"pursuit":[620,548,486,553], "surge":[605,543,504,435]
}
const NAMES := {
	"steps":"足踏み階段", "lamps":"光の継ぎ目", "scale":"連動天秤", "hoist":"歯車リフト",
	"car":"渡し舟", "duct":"二重配管", "draft":"噴き上げ口", "wave":"波打つ床",
	"steam":"排気弁", "break":"ひび割れ回廊", "soar":"空の留め金",
	"relay":"送電リレー", "switchlift":"往復昇降機", "pursuit":"迫る熱波", "surge":"限界送電"
}
const OPEN := {
	27:"この先も二人の重さで動くみたい。",28:"さっきの光、ずっと先まで続いてる。",29:"風の行き先を追ってみよう！",
	30:"台車ごと向こうの回路まで運ぼう。",31:"覚えてる？　最初に乗った天秤だよ！",
	36:"圧力が戻った！　噴き出す蒸気に気をつけて。",37:"ひびが走ったら、次の足場まで一気にね。",38:"あの鼓動、こんなところまで響いてる。"
}
var signal_seed := 1
var course: Array = []
var stretch := 0
var passages: Array[Dictionary] = []
var rest := [0,0]
var station_time := 0.0
var misses := [0,0]
var power_gate: PowerGate

func _build_bodies() -> void:
	course = OLD_COURSES[stage] if previous_journey else COURSES[stage]
	starts = [Vector2(108,676),Vector2(207,676)]
	passages.clear()
	for k in course.size()+1:
		var x := k*LENGTH
		_floor("dock%d"%k,x-4,x+323,FLOOR_Y)
		if k==course.size(): break
		var kind: String = course[k]
		var data := {"kind":kind,"x":x,"order":["dock%d"%k],"switches":[],"k":k,
			"rider":false,"arrived":false,"cracks":{},"guarded":false,"pressure":0.0,
			"anchored":kind=="scale" and (stage!=27 or k>1)}
		passages.append(data)
		var first := (k+int(stage in [28,31,36]))%2
		var heights: Array = HEIGHTS[kind]
		for j in heights.size():
			var name_ := "pier_%d_%d"%[k,j]
			var span: Array = STOPS[j]
			var style := "step"
			# Stagger run-ups and landing distances without changing the take-off
			# height or moving a support out from under a machine.
			if kind in ["steps","lamps","wave","break","steam","soar"] and j>0:
				var inset: int = [0,16,-19,8][(stage+k+j)%4]
				span = [span[0]+inset,span[1]-inset/2]
			if kind=="duct":
				span = [[317,853],STOPS[2],STOPS[3]][j]
			elif kind=="car" and j==1:
				span = [650,920]
				style = "car"
			elif kind=="hoist" and j==1:
				style = "lift"
			elif kind=="switchlift" and j==1:
				style = "lift"
			elif kind in ["relay","surge","pursuit"] and j in [1,2]:
				span = [span[0]+12,span[1]-12]
			_floor(name_,x+span[0],x+span[1],heights[j],style)
			data.order.append(name_)
			if kind=="break" and j in [0,2]: data.cracks[name_] = 0.0
		data.order.append("dock%d"%(k+1))
		match kind:
			"relay","switchlift","surge","pursuit":
				Pair.build(self,data)
			"steps","lamps","steam","break":
				_switch(data,1 if kind!="break" else 2,first,kind!="lamps")
				if kind in ["steps","lamps"]: _switch(data,3,1-first,kind=="steps")
				for id in data.switches:
					var panel: Dictionary = devices[id]
					if kind!="steam": _enable(data.order[panel.slot+1],false)
			"scale":
				_switch(data,1,first,true)
				_switch(data,2,1-first,true)
				_enable(data.order[3],false)
			"duct":
				_floor("tunnel%d"%k,x+383,x+740,397,"pipe",237)
				_switch(data,1,0,false)
				_switch(data,1,1,false)
				_enable(data.order[2],false)
			"soar":
				_floor("nest%d"%k,x+437,x+644,316,"step")
				_switch(data,1,1,false)
				_switch(data,2,0,false)
				_enable(data.order[3],false)
			"draft","wave":
				_switch(data,2,first,kind=="draft")
				if kind=="wave": _enable(data.order[3],false)
			"car","hoist":
				_switch(data,1,first,false)
				_switch(data,2,1-first,true)
			_:
				assert(false)
		if k==course.size()/2:
			var gem: Dictionary = decks[data.order[2 if kind=="duct" else 1]]
			signal_point = Vector2(gem.x+gem.w*0.5,gem.y-134)
	exit = Vector2(course.size()*LENGTH+196,FLOOR_Y)
	_device("exit","goal",exit.x,exit.y)

func _switch(d: Dictionary,slot: int,who: int,pad: bool) -> void:
	var platform: Dictionary = decks[d.order[slot]]
	var id := "key_%d_%d"%[d.k,who]
	var kind := "pad" if pad else ("power" if who==0 else "hack")
	var x: float = platform.x+platform.w*0.5
	var y: float = platform.y
	if d.kind=="duct":
		x = d.x+565
		if who==0: kind="mini"
		else: y=397
	if d.kind=="soar" and who==1:
		x = d.x+540
		y = 316
	_device(id,kind,x,y,who)
	devices[id].merge({"slot":slot,"enabled":false})
	d.switches.append(id)

func reset_level(with_sound := true) -> void:
	power_gate = null
	stretch = 0
	station_time = 0
	rest = [0,0]
	misses = [0,0]
	super.reset_level(with_sound)
	for a in players: a.right_boundary = course.size()*LENGTH+296.0
	_light_controls()

func _opening_line() -> void:
	_say(1,OPEN[stage],2.6)

func here() -> Dictionary:
	return passages[stretch]

func _light_controls() -> void:
	var d := here()
	for id in d.switches:
		var panel: Dictionary = devices[id]
		panel.enabled = decks[d.order[panel.slot]].enabled
		if d.kind in Pair.BRIDGES and panel.slot==4: panel.enabled = devices[d.switches[0]].on
		if d.kind=="soar" and panel.who==0: panel.enabled = devices[d.switches[0]].on

func _activate(panel: Dictionary) -> void:
	var d := here()
	var line := ""
	match d.kind:
		"scale":
			if panel.slot==1:
				line = "ここを踏んでおくね。右の皿をお願い！" if d.anchored else "もう一方の皿に重さをかけて！"
			else: line = "天秤が止まった。今なら渡れるよ！"
		"duct": line = "こっちは開いたよ！"
		"lamps":
			if panel.slot==1: line = "向こうから灯りを返してくれる？"
			else: line = "点いたよ！　こっちにおいで。"
		"soar": line = "上からロックを外したよ。" if panel.who==1 else "足場を出したよ！"
		"draft": line = "風に乗って大きく跳ぼう！"
		"steam": line = "警告が消えたら、次の台へ！"
		"car","hoist": line = "二人で乗れば動きそう。" if panel.slot==1 else ""
	_mark(panel.id,panel.who,line, "plate" if panel.kind in ["pad","mini"] else panel.kind)
	match d.kind:
		"steps","lamps","wave","break": _enable(d.order[panel.slot+1],true)
		"duct","soar","scale":
			if _wired(d): _enable(d.order[2 if d.kind=="duct" else 3],true)
	_light_controls()

func _wired(d: Dictionary) -> bool:
	if d.get("sustain",false): return d.secured
	for id in d.switches:
		if not devices[id].on: return false
	return true

func hold_use_enabled() -> bool:
	return not power_gate and here().get("press",false) and not here().secured

func _live_input(i: int, snapshot: Dictionary, dt: float) -> Dictionary:
	var action := super._live_input(i,snapshot,dt)
	# Keep the held input in the recorded action stream. Other devices and
	# the voltage selector still receive only the initial button press.
	if not is_auto(i) and not power_gate and here().get("press",false) and not here().secured:
		action.use = Input.is_action_pressed(Controls.ACTIONS[i][3])
	return action

func _use(i: int) -> void:
	if power_gate or cooldown[i]>0: return
	if here().kind in Pair.BRIDGES:
		if Pair.operate(self,here(),i) or here().sustain: return
	for id in here().switches:
		var panel: Dictionary = devices[id]
		if panel.who!=i or panel.kind=="pad" or panel.on or not panel.enabled or not near_device(i,id): continue
		if players[i].form!=(panel.kind=="mini"):
			hud.notify("月に変身してから弁を操作しよう" if i==0 else "着地してフクロウを解除しよう")
			return
		cooldown[i]=0.26
		_activate(panel)
		return
	hud.notify(journey_hint())

func can_change(i: int) -> bool:
	return stretch<course.size() and (course[stretch]=="duct" or (course[stretch]=="soar" and i==1))

func _machine_step(dt: float) -> void:
	var d := here()
	if power_gate:
		if power_gate.tick(self,dt):
			power_gate.energize(self,d)
			power_gate = null
			_light_controls()
		return
	station_time += dt
	for id in d.switches:
		var panel: Dictionary = devices[id]
		if panel.on or not panel.enabled or panel.kind!="pad": continue
		if d.anchored and panel.slot==2 and (not devices[d.switches[0]].on or panel.y>555): continue
		if near_device(panel.who,id) and absf(players[panel.who].position.x-panel.x)<66:
			_activate(panel)
	match d.kind:
		"relay","switchlift","surge","pursuit": Pair.tick(self,d,dt)
		"car","hoist": _shuttle(d,dt)
		"scale":
			var anchor: Dictionary = devices[d.switches[0]]
			if d.anchored and anchor.on and not _wired(d) and not aboard(anchor.who,d.order[1]):
				anchor.on = false
				flags.erase(anchor.id)
			_vertical(d.order[1],635 if anchor.on else 614,110,dt)
			_vertical(d.order[2],554 if anchor.on else 632,132,dt)
			for id in d.switches:
				devices[id].y = decks[d.order[devices[id].slot]].y
		"break": _fracture(d,dt)
		"wave":
			for slot in [1,3]:
				_vertical(d.order[slot],616+sin(station_time*2.7+slot*PI/2)*15.0,50,dt)
		"steam": d.pressure = fmod(station_time,3.2)
	if "unlock" in flags:
		door = move_toward(door,1.0,dt*2.25)
		return
	if not _wired(d) or not aboard(0,d.order.back()) or not aboard(1,d.order.back()): return
	if players[0].form or players[1].form: return
	_event("joined_%d"%stretch)
	if stretch==course.size()-1:
		_unlock()
		return
	for id in d.switches: devices[id].enabled = false
	stretch += 1
	station_time = 0
	rest = [0,0]
	misses = [0,0]
	ai_memory = [{},{}]
	_light_controls()
	if stage in [31,38] and stretch==course.size()-1 and not before_puzzles and not previous_journey:
		power_gate = PowerGate.new(signal_seed,stage==38)
		for id in here().switches: devices[id].enabled = false
		message_left = 0.0
		_event("power_gate")
	audio.cue("link")
	art.burst(Vector2(stretch*LENGTH+145,652),Color("ffdc7a"),19)

func _shuttle(d: Dictionary,dt: float) -> void:
	var vessel: Dictionary = decks[d.order[2]]
	var train: bool = d.kind=="car"
	var start := Vector2(d.x+650,559 if train else 546)
	var end := Vector2(d.x+1084,560) if train else Vector2(d.x+650,364)
	var pair := aboard(0,vessel.id) and aboard(1,vessel.id)
	if _wired(d) and pair and not d.rider:
		d.rider = true
		audio.cue("lift")
	if d.rider and not d.arrived:
		# A short hop is harmless, a missed boarding calls the carriage back.
		for a in players:
			if a.respawn>0 or a.position.x<vessel.x-15 or a.position.x>vessel.x+vessel.w+15 or a.position.y>vessel.y+24:
				d.rider = false
				break
	var target := end if d.rider else start
	var xy := Vector2(vessel.x,vessel.y).move_toward(target,dt*(190 if train else 158))
	_move(vessel.id,xy.x,xy.y)
	if xy==end: d.arrived = true
	var panel: Dictionary = devices[d.switches[1]]
	panel.x = xy.x+vessel.w/2
	panel.y = xy.y

func _fracture(d: Dictionary,dt: float) -> void:
	for id in d.cracks:
		var time: float = d.cracks[id]
		if d.guarded: continue
		if time==0:
			if aboard(0,id) or aboard(1,id): d.cracks[id]=0.01
			continue
		time += dt
		if time>=2.55:
			time = 0
			_enable(id,true)
		elif time>1.40 and decks[id].enabled:
			_enable(id,false)
			art.burst(Vector2(decks[id].x+99,decks[id].y),Color("ff975a"),15)
		d.cracks[id]=time

func _slot(i: int, d: Dictionary) -> int:
	for j in d.order.size():
		if aboard(i,d.order[j]): return j
	return -1

func _advance_player(i: int, action: Dictionary, dt: float) -> void:
	var a = players[i]
	var d := here()
	if power_gate:
		a.velocity.x = 0
		a.buffer = 0
		action = Walk.STILL
	var was_recovering: bool = a.respawn>0
	var pad: Dictionary = decks[d.order[rest[i]]]
	starts[i] = Vector2(pad.x+pad.w*0.5+(i*2-1)*30,pad.y-3)
	var lift_off: bool = d.kind=="draft" and _wired(d) and aboard(i,d.order[2])
	if not was_recovering and d.get("caught",0)&(1<<i):
		d.caught &= ~(1<<i)
		art.burst(a.position,Color("ff8362"),20)
		a.position.y = 1020
	if d.kind=="steam" and not d.guarded and d.pressure>=2.45:
		var vent: Dictionary = decks[d.order[3]]
		if absf(a.position.x-vent.x-vent.w*0.5)<56 and a.position.y>vent.y-76 and a.position.y<=vent.y+12:
			art.burst(a.position,Color("ff8362"),20)
			a.position.y = 1020
	super._advance_player(i,action,dt)
	if was_recovering: return
	if a.respawn>0:
		misses[i] += 1
		if d.kind in Pair.BRIDGES or d.kind=="pursuit": Pair.recover(self,d,i)
		if not unassisted_watch() and misses[i]>=2 and not d.guarded and d.kind in ["steam","break"]:
			d.guarded = true
			for id in d.cracks:
				_enable(id,true)
				d.cracks[id] = 0.0
			_say(1-i,"ここは私が止めておくよ。先に進もう！")
		return
	if lift_off and a.jump_started:
		a.velocity.y = -937
		art.burst(a.position, Color("62fbff"),25)
	# Interlocks prevent bypassing a partner's controls or leaving a rider behind.
	var limit: float = d.x+LENGTH+259
	if (d.kind=="pursuit" and (not d.rider or d.retrying&(1<<i))) or (d.kind in Pair.BRIDGES and d.holder<0):
		limit = d.x+568
	if Hold.active(d) and Hold.keeper(d)==i:
		# The operator can step out of the powered area. Don't let them
		# skip the receiver or run past the handoff on the final landing.
		limit = d.x+(1350 if d.returning else 574)
	elif _must_hold(i,d):
		var anchor: Dictionary = decks[d.order[1]]
		limit = anchor.x+anchor.w-36
	for id in d.switches:
		var panel: Dictionary = devices[id]
		if panel.who==i and not panel.on:
			var stop: Dictionary = decks[d.order[panel.slot]]
			limit = minf(limit,panel.x+83 if panel.kind=="mini" else stop.x+stop.w-17)
	if d.kind in ["car","hoist"] and not d.arrived:
		var car: Dictionary = decks[d.order[2]]
		limit = minf(limit,car.x+car.w-16)
	a.position.x = clampf(a.position.x,d.x+23,limit)
	# Separate the silhouettes on a shared landing. Feet and controls keep
	# their real coordinates, including when the two players swap sides.
	var partner = players[1-i]
	if a.grounded and partner.grounded and absf(a.position.y-partner.position.y)<8:
		var gap: float = a.position.x-partner.position.x
		var side := signf(gap) if absf(gap)>1 else float(2*i-1)
		a.sprite.position.x = roundf(side*maxf(0,52-absf(gap))*0.5)
	var slot := _slot(i,d)
	if slot<=rest[i] or d.order[slot] in d.cracks: return
	if slot in [2,3] and (d.kind=="pursuit" or (d.kind in Pair.BRIDGES and not _wired(d))): return
	if slot==2 and d.kind=="switchlift" and not d.arrived: return
	if slot==2 and d.kind in ["car","hoist"] and not d.arrived: return
	if slot==1 and d.kind=="duct": return
	if slot==3 and d.kind=="steam" and not d.guarded: return
	rest[i] = slot

func _must_hold(i: int,d: Dictionary) -> bool:
	if d.get("sustain",false): return false
	return (d.kind=="lamps" or d.anchored or d.kind in Pair.BRIDGES) and devices[d.switches[0]].who==i and not _wired(d)

func _guide(i: int, _snapshot: Dictionary) -> Dictionary:
	if power_gate: return power_gate.guide(self,i)
	var a = players[i]
	if a.respawn>0: return Walk.STILL
	if "unlock" in flags: return Walk._go(a,exit.x-34+i*68)
	var d := here()
	var x: float = a.position.x-d.x
	var slot := _slot(i,d)
	var key := "key_%d_%d"%[stretch,i]
	if d.kind in Pair.BRIDGES:
		var action := Pair.guide(self,d,i,slot)
		if not action.is_empty(): return action
		key = d.switches[0] if devices[d.switches[0]].who==i else d.switches[1]
	var panel: Dictionary = devices.get(key,{})
	var needs: bool = not panel.is_empty() and not panel.on
	if i==1 and d.kind in ["duct","soar"]:
		if needs:
			if near_device(i,key):
				return Walk._go(a,panel.x,false,not a.form,a.form)
			var up: bool = a.position.y>panel.y-22 and absf(a.position.x-panel.x)>40
			var target: float = d.x+304 if up and x<370 else panel.x
			return Walk._go(a,target,false,false,not a.form,-1.0 if up else (1.0 if absf(a.position.x-panel.x)<38 else 0.0))
		if d.kind=="duct" and x<375 and a.position.y>376:
			return Walk._go(a,d.x+304,false,false,not a.form,-1)
		if x<790 and (a.position.y<525 or a.form):
			ai_memory[i].landing = d.x+802
			return Walk._go(a,d.x+802,false,false,a.form and (x>410 or d.kind=="soar"))
	if i==0 and d.kind=="duct" and x<782:
		return Walk._go(a,panel.x if needs else d.x+806,false,needs and a.form,not a.form)
	if a.form: return Walk._go(a,a.position.x,false,false,true)
	if slot<0:
		return Walk._go(a,ai_memory[i].get("landing",d.x+143+70*i))
	if slot==d.order.size()-1:
		return Walk._go(a,d.x+LENGTH+110+80*i)
	var ground: Dictionary = decks[d.order[slot]]
	var next: Dictionary = decks[d.order[slot+1]]
	var middle: float = ground.x+ground.w*0.5
	if needs and panel.slot==slot:
		return Walk._go(a,panel.x,false,panel.enabled and panel.kind!="pad")
	if slot==1 and _must_hold(i,d): return Walk._go(a,middle)
	if slot==1 and d.kind=="pursuit" and (not d.rider or d.retrying&(1<<i)): return Walk._go(a,middle-27+54*i)
	if not next.enabled or (d.kind=="scale" and slot==1 and next.y>556):
		return Walk._go(a,middle-37+74*i)
	if d.kind in ["car","hoist"] and slot==2 and not d.arrived:
		return Walk._go(a,middle-35+70*i)
	if d.kind=="steam" and slot==2 and not d.guarded and d.pressure>0.88 and d.pressure<2.75:
		return Walk._go(a,middle-32+64*i)
	if d.kind=="draft" and slot==2 and not _wired(d):
		return Walk._go(a,middle-32+64*i)
	var run: float = ground.x+ground.w-(62 if d.kind=="draft" and slot==2 else 31)
	var landing: float = next.x+next.w*0.5-25+50*i
	ai_memory[i].landing = landing
	return Walk._go(a,landing,a.position.x>=run)

func journey_options(i: int) -> Array[Dictionary]:
	if power_gate: return power_gate.options(i)
	var options: Array[Dictionary] = []
	if cleared or players[i].respawn>0: return options
	if "unlock" in flags:
		if not at_exit(players[i]): options.append({"target":"exit","label":"二人で出口へ"})
		return options
	var d := here()
	if aboard(i,d.order.back()) and not players[i].form: return options
	var label: String = NAMES[d.kind]+"を渡って合流"
	if d.kind in Pair.BRIDGES: label = Pair.order_label(self,d,i)
	for id in d.switches:
		var panel: Dictionary = devices[id]
		if panel.who==i and not panel.on and d.kind not in Pair.BRIDGES:
			var verb: String = {"pad":"踏み板を踏む","hack":"端末を解除","power":"送電","mini":"月で弁を開く"}[panel.kind]
			label = NAMES[d.kind]+"で"+verb+" → 合流"
	options.append({"target":"cross_%02d"%stretch,"label":label})
	return options

func journey_step(i: int, job: Dictionary) -> Dictionary:
	if job.target.begins_with("power_"):
		if not power_gate: return {"finished":true}
		if job.get("power_attempt",power_gate.attempts)!=power_gate.attempts:
			return {"error":"power_rejected"}
		job.power_attempt=power_gate.attempts
		return power_gate.task(i,int(job.target.trim_prefix("power_")))
	if job.target=="exit":
		if at_exit(players[i]): return {"finished":true}
	elif job.target!="cross_%02d"%stretch or "unlock" in flags:
		return {"finished":true}
	elif aboard(i,here().order.back()) and not players[i].form and absf(players[i].velocity.x)<5:
		return {"finished":true}
	return _guide(i,{})

func role_choices() -> bool:
	var d := here()
	return not power_gate and d.kind in Pair.BRIDGES and d.holder<0

func support_order(i: int,query: String) -> bool:
	var d := here()
	if power_gate or not d.get("sustain",false) or d.secured: return false
	if Hold.stay_request(query): return true
	return Hold.active(d) and Hold.keeper(d)==i and query in ["待って","レバーお願い","支えて","支えてて","送電して"]

func keeping_post(i: int) -> bool:
	var d := here()
	return Hold.active(d) and Hold.keeper(d)==i and d.feeding

func can_raise(panel: Dictionary) -> bool:
	var d := here()
	if d.kind!="switchlift" or d.rider or not panel.on or panel.id!=d.switches[0]: return false
	return not _wired(d) and aboard(1-d.holder,d.order[2])

func journey_local_order(i: int, query: String) -> String:
	if power_gate and host: return power_gate.order(self,i,query)
	var stay := support_order(i,query)
	if not (role_choices() or stay) or host==null: return ""
	var support := stay or query in ["レバーお願い","レバーをお願い","支えて","支えてて","送電して","私が渡る","私が先に渡るね"]
	if not support and query not in ["先に渡って","先に行って","走って","私が支える","私がレバーやるね"]: return ""
	var d := here()
	if stay and d.holder>=0 and Hold.keeper(d)!=i:
		if d.returning or not d.press:
			host.pilot.accept(self,i,{"cmd":"stop"})
			return "ここで待つね。動くときは「進んで」と言ってね。"
	var task := {"cmd":"task","target":"cross_%02d"%stretch} if host.link.controlled(i) else {"cmd":"guide"}
	if not host.pilot.accept(self,i,task).ok: return ""
	if d.holder<0: d.requested = i if support else 1-i
	if d.get("sustain",false) and support:
		if d.returning: return "こっちで押さえてるよ。渡ってきて！"
		if d.holder==1-i: return "対岸に着いたら、私が押さえるね。"
		if d.kind=="switchlift": return "レバーに残るよ。乗ったら持ち上げるね。"
		return "ここで押し続けるね。対岸で交代しよう！" if d.press else "レバーに残るね。向こうの端末をお願い！"
	return "手前のレバーは任せて。先に渡ってね！" if support else "私が先に渡るよ。レバーをお願い！"

func journey_hint() -> String:
	if power_gate: return power_gate.hint()
	var d := here()
	if "unlock" in flags: return "二人で光る出口へ"
	if d.kind in Pair.BRIDGES or d.kind=="pursuit": return Pair.hint(self,d)
	if d.guarded: return "安全装置が作動中。右の踊り場で合流"
	if d.kind=="duct" and not _wired(d):
		if devices[d.switches[0]].on: return "アテナは屋上で変身を解いて端末を操作"
		if devices[d.switches[1]].on: return "ルナは月に変身して配管の中で弁を操作"
		return "ルナは月で配管の中へ、アテナは屋上の端末へ"
	if not _wired(d) and (d.anchored or d.kind=="lamps") and devices[d.switches[0]].on:
		var partner := "ルナ" if devices[d.switches[1]].who==0 else "アテナ"
		return partner+("が右の皿に乗るまで、相棒は左の皿に残ろう" if d.anchored else "が向こうの端末から灯りを返そう")
	if d.kind=="soar" and not devices[d.switches[0]].on: return "アテナは飛んで高台へ。変身を解いて端末を操作"
	for id in d.switches:
		var panel: Dictionary = devices[id]
		if panel.on: continue
		var who := "ルナ" if panel.who==0 else "アテナ"
		return who+("が印のある踏み板に乗ろう" if panel.kind=="pad" else ("が電源を入れよう" if panel.who==0 else "が端末を解除しよう"))
	if d.kind in ["car","hoist"] and not d.arrived:
		if d.rider: return "台が止まったら、右の足場へジャンプ"
		return "二人で矢印の台に乗ろう"
	if d.kind=="steam": return "赤い警告が消えたら噴出口を越えよう"
	if d.kind=="break": return "ひびのある足場は止まらずにジャンプ"
	if d.kind=="draft": return "風の吹く台から高くジャンプ"
	if players[0].form or players[1].form: return "変身を解いて右の踊り場で合流"
	return "右の踊り場で合流しよう"

func objective() -> String:
	var d := here()
	if power_gate:
		return "電源を一人一つ選んで、合計を%dVにしよう"%power_gate.board.target
	var prefix := "%d/%d　%s　"%[stretch+1,course.size(),NAMES[d.kind]]
	if stage<=28 or previous_journey or "unlock" in flags or d.guarded: return prefix+journey_hint()
	if d.kind in Pair.BRIDGES or d.kind=="pursuit": return prefix+Pair.objective(self,d)
	if _wired(d) and (aboard(0,d.order.back()) or aboard(1,d.order.back())):
		return prefix+"二人で右の踊り場へ"
	return prefix+Pair.GOALS[d.kind]

func read_state() -> Dictionary:
	var s := super.read_state()
	var d := here()
	for key in s.devices.keys():
		if key not in d.switches and key!="exit": s.devices.erase(key)
	s.platforms = s.platforms.filter(func(p): return p.x>=d.x-4 and p.x<d.x+LENGTH+323)
	s["crossing"] = {"index":stretch+1,"count":course.size(),"kind":d.kind,"assisted":d.guarded,
		"arrived":d.arrived,"pressure":d.pressure,"cracks":d.cracks.duplicate()}
	if d.has("window"):
		s.crossing.merge({"holder":d.holder,"window":d.window,"remaining":d.remaining,"paired":d.rider})
	if d.get("sustain",false):
		s.crossing.supply = {"keeper":Hold.keeper(d) if Hold.active(d) else -1,"hold":d.press,
			"feeding":d.feeding,"grace":d.charge,"returning":d.returning,"secured":d.secured}
	if power_gate: s.crossing.power = power_gate.snapshot()
	if d.has("route"): s.crossing.route = d.route
	return s

func _camera_step(dt: float) -> void:
	var p: Vector2 = players[0].position
	var q: Vector2 = players[1].position
	var z := minf(1.38 if close_up else 1.08,1672.0/(absf(p.x-q.x)+315))
	z = minf(z,940.0/(absf(p.y-q.y)+428))
	camera.zoom = Vector2.ONE*lerpf(camera.zoom.x,z,minf(1.0,dt*6))
	var half := MAP_CENTER.x/camera.zoom.x
	var ahead := clampf(half-absf(p.x-q.x)*0.5-112,0,224)
	var target := Vector2((p.x+q.x)*0.5+ahead,clampf((p.y+q.y)*0.5-105,415,500))
	camera.position = camera.position.lerp(target,minf(1.0,dt*6))
	camera.position.x = clampf(camera.position.x,half,course.size()*LENGTH+322-half)
