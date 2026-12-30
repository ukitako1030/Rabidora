extends RefCounted
## The two sockets are positions, not character IDs. Whoever plugs in first
## powers the outbound run. Input alone determines the roles, even in a replay.
const Walk := preload("res://scripts/partner_plan.gd")
const Hold := preload("res://scripts/journey/maintain.gd")
const BRIDGES := ["relay","switchlift","surge"]
const GOALS := {
	"steps":"二つの足場に重みを届けよう", "lamps":"対岸から光を返そう",
	"scale":"二枚の皿を釣り合わせよう", "hoist":"上の軌道に乗り換えよう",
	"car":"二人乗りの台車で対岸へ", "duct":"屋根と配管、二つの回路をつなごう",
	"draft":"風に乗って高台へ", "wave":"波の先まで電力を届けよう",
	"steam":"噴き出す蒸気を越えよう", "break":"崩れる前に次の足場へ",
	"soar":"空と地上、両方の留め金を外そう"
}

static func build(g,d: Dictionary) -> void:
	d.merge({"holder":-1,"remaining":-1.0,"window":0.0,"caught":0,"retrying":0})
	if d.kind=="pursuit":
		d.window = 4.55 if g.stage==36 else (4.05 if g.stage==37 else 3.70)
		g._enable(d.order[2],false)
		return
	Hold.build(g,d)
	g._switch(d,1,0,false)
	g._switch(d,4,1,false)
	for id in d.switches:
		g.devices[id].who = -1
		g.devices[id].kind = "lever"
	g._enable(d.order[2],false)
	g._enable(d.order[3],false)
	if d.kind=="relay": d.window = 5.2 if g.stage==29 else 4.35
	if d.kind=="surge": d.window = 3.9 if g.stage==37 else 3.55

static func operate(g,d: Dictionary,i: int) -> bool:
	var source: String = d.switches[0]
	var socket: String = d.switches[1]
	if d.sustain and d.secured: return true
	if d.holder==-1 and g.near_device(i,source):
		if d.sustain and not Hold.at_post(g,d,i,0):
			if not d.press: g.hud.notify("レバーのすぐそばで操作しよう")
			return true
		d.holder = i
		g.devices[source].who = i
		g.devices[socket].who = 1-i
		g.devices[socket].kind = "hack" if i==0 else "power"
		g.cooldown[i] = 0.3
		g._enable(d.order[2],true)
		g._enable(d.order[3],true)
		var line := "乗ったら合図して！" if d.kind=="switchlift" else "送るよ！ 向こうから電気を返してね。"
		if d.sustain:
			Hold.begin(d)
			if d.press: line = "押さえてるよ！　向こうで交代ね。"
			elif d.kind!="switchlift": line = "ここに残るよ。向こうの端末をお願い！"
		g._mark(source,i,line,"power")
		g._light_controls()
		return true
	if d.sustain and (d.returning or d.holder==i and d.kind!="switchlift"): return true
	if d.sustain and (d.holder<0 or d.charge<=0 or not Hold.feeding(g,d)): return true
	if d.holder==i and d.kind=="switchlift" and not d.rider and not g._wired(d) and g.near_device(i,source):
		if not g.aboard(1-i,d.order[2]):
			g.hud.notify("相棒の足元にランプが点いたら、もう一度操作")
			return true
		d.rider = true
		g._event("hoist_out",i)
		g.audio.cue("lift")
		g._say(i,"上げるよ！",1.1)
		return true
	if d.holder==1-i and not g._wired(d) and g.near_device(i,socket):
		if d.sustain and not Hold.at_post(g,d,i,1): return true
		g.cooldown[i]=0.3
		if d.press:
			d.returning = true
			Hold.begin(d)
			g._event("feed_swap",i)
		elif d.sustain:
			d.secured = true
			d.feeding = false
		g._mark(socket,i,"交代！　こっちで押さえるね。" if d.press else "つないだよ！ こっちへ！","link")
		d.remaining = -1.0
		if d.kind=="switchlift":
			d.rider = false
			d.arrived = false
		return true
	return false

static func _hoist(g,d: Dictionary,dt: float) -> void:
	var lift: String = d.order[2]
	if g._wired(d) and not d.rider and g.aboard(d.holder,lift):
		d.rider = true
		g.audio.cue("lift")
	var goal := 444.0 if d.rider else 601.0
	g._vertical(lift,goal,165,dt)
	d.arrived = d.rider and g.decks[lift].y<=444.0
	# A premature dismount must not strand anyone underneath the carriage.
	var passenger: int = d.holder if g._wired(d) else 1-d.holder
	if d.rider and g.aboard(passenger,d.order[1]):
		d.rider = false
		d.arrived = false

static func tick(g,d: Dictionary,dt: float) -> void:
	if d.kind in BRIDGES:
		Hold.tick(g,d,dt)
		if d.returning: return
		if d.sustain and d.charge<=0 and d.kind!="switchlift": return
	if d.kind=="switchlift":
		if d.holder>=0: _hoist(g,d,dt)
		return
	var chase: bool = d.kind=="pursuit"
	if chase and not d.rider:
		if not g.aboard(0,d.order[1]) or not g.aboard(1,d.order[1]): return
		d.rider = true
		g._enable(d.order[2],true)
		g.audio.cue("link")
		g._say(1,"熱波が来る！ 一気に走ろう！",1.5)
	if not chase and (d.holder<0 or g._wired(d)): return
	if d.get("route","")=="low":
		g._vertical(d.order[3],613+sin(g.station_time*2.7)*16,50,dt)
	elif d.kind=="surge" and not d.has("route"):
		g._vertical(d.order[3],504+sin(g.station_time*3.0)*17,55,dt)
	var active := 0
	for i in 2:
		if not chase and d.holder==i: continue
		var a = g.players[i]
		if a.respawn>0 or g.rest[i]>=4 or d.retrying&(1<<i): continue
		if a.position.x>d.x+584 or (d.remaining>=0 and chase):
			active |= 1<<i
	if active==0:
		d.remaining = -1.0
		d.retrying = 0
		return
	if d.remaining<0:
		d.remaining = d.window
		g._event("heat_front" if chase else "bridge_drain")
	d.remaining = maxf(0.0,d.remaining-dt)
	if chase:
		var front: float = wave_x(d)
		for i in 2:
			if active&(1<<i) and (g.players[i].position.x<front or d.remaining<=0):
				d.caught |= 1<<i
	elif d.remaining<=0:
		d.caught = active

static func wave_x(d: Dictionary) -> float:
	return d.x+300.0+865.0*(1.0-d.remaining/d.window)

static func recover(g,d: Dictionary,i: int) -> void:
	if g.rest[i]>=4: return
	if d.kind=="switchlift":
		d.rider = false
		d.arrived = false
		return
	if d.remaining<0: return
	# Only reset the failed run. A partner already across keeps the far bank.
	d.retrying |= 1<<i
	if not g.unassisted_watch() and g.misses[i] in [2,4]:
		if d.kind=="pursuit": d.remaining *= (d.window+1.25)/d.window
		d.window += 1.25
		g._say(1-i,"少し時間を稼いだよ。次はいける！")

static func guide(g,d: Dictionary,i: int,slot: int) -> Dictionary:
	if slot<1: return {}
	var a = g.players[i]
	var source: Dictionary = g.devices[d.switches[0]]
	var support := Hold.guide(g,d,i,slot)
	if not support.is_empty(): return support
	if slot==1 and d.holder<0:
		# A solo player can take the lever or volunteer to run by moving
		# to the lip. In a duet, alternate the default on successive panels.
		var partner = g.players[1-i]
		var volunteer: bool = i==d.k%2
		if d.has("requested"):
			volunteer = d.requested==i
		elif g.is_auto(i) and not g.is_auto(1-i):
			volunteer = partner.position.x>=source.x+36
			return Walk._go(a,source.x,false,volunteer)
		return Walk._go(a,source.x if volunteer else source.x+58,false,volunteer)
	if d.kind=="switchlift":
		if slot==1 and i==d.holder and not g._wired(d):
			return Walk._go(a,source.x,false,not d.rider and g.aboard(1-i,d.order[2]))
		var deck: Dictionary = g.decks[d.order[2]]
		if slot==1 and deck.y<600: return Walk._go(a,source.x+31)
		if slot==2 and not d.arrived: return Walk._go(a,deck.x+deck.w*0.5)
	return {}

static func order_label(g,d: Dictionary,i: int) -> String:
	if g._wired(d): return "戻った電力で右岸へ"
	if Hold.active(d):
		if Hold.keeper(d)==i: return "端末を長押しして橋を維持" if d.press else "持ち場に残って支える"
		if d.returning: return "相棒の送電で対岸まで渡る"
		if d.press: return "対岸で長押しして送電を引き継ぐ"
	if d.holder==-1: return "先に進む相棒を支えるか、自分が先に渡る"
	if d.holder==i: return "相棒を持ち上げてから追いかける" if d.kind=="switchlift" else "相棒が対岸をつなぐまで送電"
	return "渡って右の端末から電力を返す"

static func objective(g,d: Dictionary) -> String:
	if d.kind=="pursuit":
		if not d.rider: return "最初の台に二人で集まろう"
		if d.retrying: return "熱波が抜けたら、手前の台からもう一度"
		if g.rest[0]>=4 and g.rest[1]>=4: return "熱波を抜けた！ 右で合流"
		return "熱波より先に、右の冷却台へ"
	if g._wired(d): return "送電完了！ 右の踊り場で合流"
	if d.sustain: return Hold.objective(g,d)
	if d.holder<0: return "最初の台で操作して支えるか、台の右端で走る役に"
	if g.rest[1-d.holder]>=4: return "対岸の端末から電力を返そう"
	if d.kind=="switchlift":
		if d.rider: return "上の端末からリフトを呼び戻そう"
		return "搭乗確認　手前のレバーで上昇" if g.aboard(1-d.holder,d.order[2]) else "昇降機に一人、手前のレバーに一人"
	return "残り %.1f 秒　対岸の端末へ！"%d.remaining if d.remaining>=0 else "踏み切ると放電開始　対岸まで %.1f 秒"%d.window

static func hint(g,d: Dictionary) -> String:
	if d.kind=="pursuit": return "二人で最初の台に乗り、熱波が追いつく前に三つの足場を跳ぼう"
	if g._wired(d): return "手前の相棒も同じ道で追いかけて右端へ"
	if d.sustain: return Hold.hint(g,d)
	if d.holder<0: return "手前のレバーを操作した方が支え役。相棒に任せるなら台の右端に立とう"
	var holder := "ルナ" if d.holder==0 else "アテナ"
	var runner := "アテナ" if d.holder==0 else "ルナ"
	if d.kind=="switchlift" and not d.rider:
		return runner+"がリフトに乗ったら、"+holder+"が手前のレバーをもう一度操作"
	return holder+"は手前を支え、"+runner+"は右端の端末まで跳んで操作"
