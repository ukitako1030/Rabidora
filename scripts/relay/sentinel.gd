extends RefCounted
## The eye targets a point, not a moving player. Every shot has a visible warning.
## Link progress comes from standing at two real stations, never a damage meter.
const Walk := preload("res://scripts/extra/extra_guide.gd")
const WARN := 1.35
const FIRE := 0.31
const WIDTH := 60.0
const FLOOR := 700.0
var part := 1
var attack := ""
var lanes: Array[float] = []
var countdown := 0.0
var shot := 0
var after := 0.0
var hits := [false,false]

func begin(g) -> void:
	_set_part(g,1)

func _set_part(g,n:int) -> void:
	part = n
	after = 0.94
	shot = 0
	attack = ""
	lanes.clear()
	g.link_fill = 0.0
	g.phase = "sync" if part==3 else "repair"
	match n:
		1: g._sync_units(315,FLOOR,1245,FLOOR)
		2: g._sync_units(1190,FLOOR,389,FLOOR)
		3: g._sync_units(728,602,944,602)
	g._event("circuit_"+str(n))

func _warn(g) -> void:
	shot += 1
	lanes.clear()
	hits = [false,false]
	if part == 2 and shot % 2 == 1:
		attack = "pulse"
	else:
		attack = "laser"
		for i in 2:
			lanes.append(clampf(g.players[i].position.x,110,1540))
	countdown = WARN
	g.audio.cue("warning")
	g._event("warn_"+attack)

func hazard() -> Array:
	if attack == "":
		return []
	return [{"type":attack, "active":countdown<=0, "time_to_fire":maxf(0,countdown),
		"duration_left":FIRE+minf(0,countdown), "x":lanes.duplicate(), "half_width":WIDTH, "pulse_y":661}]

func unsafe(x: float, margin := 0.0) -> bool:
	for lane in lanes:
		if absf(x-lane) < WIDTH+margin:
			return true
	return false

func _hit(g,i: int) -> void:
	var a = g.players[i]
	if hits[i] or a.respawn>0:
		return
	hits[i] = true
	g.attempts += 1
	g.audio.cue("fall")
	g._event("beam_hit",i)
	g.art.burst(a.position-Vector2(0,35),Color("ff5996"),24)
	g.devices[g.STATIONS[i]].on = false
	g.link_fill = 0.0
	a.visible = false
	a.grounded = false
	a.respawn = 0.5
	g._say(1-i,"大丈夫？　つないだ回路は残ってるよ！",1.55)

func advance(g,dt:float) -> void:
	if g.link_age >= 0:
		return
	if attack != "":
		var was_warning := countdown > 0
		countdown -= dt
		if was_warning and countdown <= 0:
			g._event("fire_"+attack)
			g.audio.cue("ray")
		if countdown <= 0:
			for i in 2:
				var p: Vector2 = g.players[i].position
				if (attack=="pulse" and p.y>661) or (attack=="laser" and unsafe(p.x)):
					_hit(g,i)
		if countdown <= -FIRE:
			attack = ""
			lanes.clear()
			after = 3.95 if part!=3 else 3.4
		return
	after -= dt
	if after <= 0:
		_warn(g)
		return
	if shot == 0:
		return
	if part == 3:
		g._charge(dt)
		return
	var paired := true
	for i in 2:
		var slot: String = g.STATIONS[i]
		if not g.near_device(i,slot) or not g.devices[slot].on:
			paired = false
	g.link_fill = move_toward(g.link_fill,1 if paired else 0,dt)
	if g.link_fill>=1:
		g.flags["repaired_"+str(part)] = true
		g._event("repaired")
		g.audio.cue("link")
		g.art.burst(g.BEACON,Color("69ffe8"),34)
		g._say(1 if part==1 else 0,"回路が入れ替わった！　反対側に行こう！" if part==1 else "ラスト！　中央で力を合わせよう！",2.05)
		_set_part(g,part+1)

func hint(g) -> String:
	if g.link_age>=0:
		return "パンドラリンク！　ATLASの中枢を再起動中"
	if attack=="laser":
		return "赤い照準から離れよう！　光線が消えたら装置へ"
	if attack=="pulse":
		return "床に電流が来る！　ジャンプでかわすか中央の台へ"
	if part==1: return "ルナは左、アテナは右の装置を操作し、二人でその場に立とう"
	if part==2: return "左右を交代！　反対側の装置を起動して回路を直そう"
	return "中央の台へジャンプ。二人の装置を起動してパンドラリンク！"

func guide(g,i:int) -> Dictionary:
	var a = g.players[i]
	var d: Dictionary = g.devices[g.STATIONS[i]]
	var x: float = a.position.x
	var jump := false
	var dest: float = d.x
	var press: bool = not d.on
	if attack=="laser":
		press = false
		# Pick a safe, reachable side and stay there until the beam dissipates.
		var best := INF
		for n in range(70,1620,30):
			if unsafe(n,50) or absf(n-x)>320:
				continue
			var score := absf(n-x)*0.2 + absf(n-d.x)
			if score < best:
				dest = n
				best = score
	elif attack=="pulse":
		press = false
		jump = countdown < 0.235 and countdown > 0.0
	if part==3 and a.position.y>641 and absf(dest-x)<158 and not a.cast:
		jump = true
	return Walk._go(a,dest,jump,press)
