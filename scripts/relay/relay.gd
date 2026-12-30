extends "res://scripts/chamber.gd"
## Only the reader sees the current packet. The operator follows what was said.
## A seed belongs to one attempt and is fixed before the recorder starts.
const Guide := preload("res://scripts/relay/relay_guide.gd")
const Sentinel := preload("res://scripts/relay/sentinel.gd")
const SYMBOLS := ["circle","triangle","square"]
const NAMES := {"circle":"丸","triangle":"三角","square":"四角"}
const STATIONS := ["solar","lunar"]
const BOSS := 22
const BEACON := Vector2(836,250)
var signal_seed := 0
var radio := RandomNumberGenerator.new()
var reader := 0
var packet: Array[String] = []
var received: Array[String] = []
var presses: Array[String] = []
var uses := {}
var phase := "scan"
var cycle := 1
var mistakes := 0
var signal_age := 0.0
var feedback_time := 0.0
var bad_key := ""
var link_fill := 0.0
var link_age := -1.0
var sentinel := Sentinel.new()

func reset_level(with_sound := true) -> void:
	var is_retry := run_seq > 0
	var last := signal_seed
	var previous_packet := packet.duplicate()
	if signal_seed == 0 or is_retry:
		signal_seed = randi_range(1, 2147483646)
	radio.seed = signal_seed
	sentinel = Sentinel.new()
	cycle = 1
	mistakes = 0
	link_age = -1
	link_fill = 0
	uses.clear()
	# On re-entry super rebuilds the room. Initially _ready has already built it.
	if stage == BOSS:
		phase = "repair"
	else:
		_new_packet()
		# A different RNG seed alone can still draw the same combination.
		while is_retry and (signal_seed == last or previous_packet == packet):
			signal_seed = randi_range(1,2147483646)
			radio.seed = signal_seed
			_new_packet()
	super.reset_level(with_sound)
	if stage == BOSS:
		sentinel.begin(self)

func _new_packet() -> void:
	phase = "scan"
	signal_age = 0
	feedback_time = 0
	bad_key = ""
	presses.clear()
	received.clear()
	packet.clear()
	reader = 1 if stage == 18 or (stage == 20 and cycle == 2) else 0
	var options := SYMBOLS.duplicate()
	for j in 3:
		packet.append(options.pop_at(radio.randi_range(0,options.size()-1)))
	if stage == 18:
		packet[2] = packet[0]
	if stage in [19,21]:
		packet.append(packet[radio.randi_range(0,1 if stage == 19 else 2)])
	if stage == 21:
		packet[2] = packet[1]

func _build_bodies() -> void:
	starts = [Vector2(119,657),Vector2(225,657)]
	exit = Vector2(1546,660)
	match stage:
		17:
			_floor("shore",-18,1092,660)
			_floor("far",1404,1696,660)
			_bridge_slot(1082,1414,660)
			_device("reader","lever",318,660,0)
			_keys(559,660,201,1)
			signal_point = Vector2(1232,528)
		18:
			starts = [Vector2(138,693),Vector2(231,693)]
			_floor("quay",-12,1060,696)
			_floor("observatory",270,537,362,"step")
			_floor("elevator",1055,1298,696,"lift",30)
			_floor("far",1292,1690,400)
			_device("reader","lever",394,362,1)
			_keys(495,696,202,0)
			exit.y = 400
			signal_point = Vector2(792,311)
		19,21:
			var tandem := stage == 21
			starts = [Vector2(113,697),Vector2(222,697)]
			_floor("conduit",-12,1690,700)
			_floor("duct",410,702 if tandem else 1054,475 if tandem else 378,"pipe",177 if tandem else 274)
			_device("reader","mini",555 if tandem else 654,700,0)
			if tandem:
				_floor("antenna",695,1348,327,"step")
				_keys(768,327,171,1)
				_sync_units(923,700,1277,327)
				# Above the fully raised duct so the fragment stays within reach.
				signal_point = Vector2(548,243)
			else:
				_keys(516,378,214,1)
				signal_point = Vector2(1208,317)
			exit.y = 700
		20:
			starts = [Vector2(110,657),Vector2(1360,657)]
			_floor("west",-12,745,660)
			_floor("east",921,1690,660)
			_bridge_slot(735,931,660)
			_half()
			signal_point = Vector2(835,528)
		BOSS:
			starts = [Vector2(110,697),Vector2(1400,697)]
			_floor("reactor",-12,1690,700)
			_floor("dais",621,1051,602,"step")
			exit = Vector2(1543,700)
			signal_point = Vector2(835,479)
	_device("exit","goal",exit.x,exit.y)

func _keys(x: float,y: float,spacing: float,who: int) -> void:
	for k in 3:
		var symbol: String = SYMBOLS[k if cycle == 1 else 2-k]
		_device(symbol,"lever",x+spacing*k,y,who)

func _half() -> void:
	if cycle == 1:
		_device("reader","lever",198,660,0)
		_keys(1000,660,157,1)
	else:
		_device("reader","lever",1280,660,1)
		_keys(194,660,208,0)

func _sync_units(x0: float,y0: float,x1: float,y1: float) -> void:
	_device(STATIONS[0],"power",x0,y0,0)
	_device(STATIONS[1],"hack",x1,y1,1)
	for id in STATIONS:
		devices[id].enabled = stage == BOSS or phase=="sync"

func can_change(i: int) -> bool:
	return stage in [19,21] or (stage == 18 and i == 1)

func near_device(i: int, id: String) -> bool:
	if not devices.has(id) or not devices[id].get("enabled",true):
		return false
	if devices[id].who not in [-1,i]:
		return false
	return super.near_device(i,id) and absf(players[i].position.x - devices[id].x) <= (61.0 if id in SYMBOLS else 73.0)

func _use(i: int) -> void:
	if cooldown[i] > 0 or phase == "exit":
		return
	for d in devices.values():
		if d.id == "exit" or not near_device(i,d.id):
			continue
		if d.id == "reader" and phase in ["scan","input"]:
			if d.kind == "mini" and not players[i].form:
				return
			if phase == "scan":
				phase = "input"
				signal_age = 0
				d.on = true
				_accept(d,i,"select")
				_event("scan",i)
				# External controllers must actually communicate their observation.
				if not is_auto(i):
					_say(i,"読めた！　もう一度押すと伝えられるよ。",1.45)
			elif not _external(i):
				_transmit(i)
				cooldown[i] = 0.38
			return
		if d.id in SYMBOLS:
			if phase != "input":
				_say(i,"先に相棒の読取機を起動しよう。",1.5)
				return
			if players[i].form:
				hud.notify("変身を解除してから端末を操作しよう")
				return
			_press(i,d)
			return
		if d.id in STATIONS and not d.on and phase in ["sync","repair"]:
			if players[i].form:
				hud.notify("変身を解除して二人で回路をつなごう")
				return
			d.on = true
			effects.activate(i,d)
			_accept(d,i,d.kind)
			_event(d.id,i)
			return

func _external(i: int) -> bool:
	return unassisted_watch() or (host != null and is_auto(i) and host.link.controlled(i))

func _accept(d: Dictionary, i: int, sound: String) -> void:
	uses[d.id] = int(uses.get(d.id,0)) + 1
	cooldown[i] = 0.32
	audio.cue(sound)
	art.burst(Vector2(d.x,d.y-44),Color("ffcf40") if i==0 else Color("63ffff"),13)

func _press(i: int, d: Dictionary) -> void:
	if packet[presses.size()] != d.id:
		mistakes += 1
		presses.clear()
		bad_key = d.id
		feedback_time = 0.8
		cooldown[i] = 0.4
		audio.cue("denied")
		_event("wrong_signal",i)
		_say(i,"順番が違った！　最初の記号からもう一回。",1.9)
		return
	presses.append(d.id)
	bad_key = ""
	feedback_time = 0.47
	_accept(d,i,"plate")
	audio.cue("signal", [1.0,1.12246,1.33484][SYMBOLS.find(d.id)])
	_event("input_"+d.id,i)
	if presses.size() == packet.size():
		_finish_packet(i)

func _finish_packet(i: int) -> void:
	flags["signal_"+str(cycle)] = true
	audio.cue("link")
	_event("signal_locked",i)
	if stage == 20 and cycle == 1:
		cycle = 2
		_new_packet()
		_half()
		_say(1,"今度は私が読むよ。ルナ、そっちの端末をお願い！",2.6)
		return
	for id in SYMBOLS:
		devices[id].on = true
		devices[id].enabled = false
	devices.reader.enabled = false
	if stage == 21:
		phase = "sync"
		for id in STATIONS:
			devices[id].enabled = true
		_say(0,"二つの同期装置を起動して、そこで待とう！",2.4)
		return
	_say(i,"信号がつながった！　出口で合流しよう。",1.9)
	_open_exit()

func _open_exit() -> void:
	phase = "exit"
	_unlock()

func _transmit(i: int) -> void:
	if i != reader or phase != "input":
		return
	var words := PackedStringArray()
	for name in packet:
		words.append(NAMES[name])
	_say(i,"、".join(words)+" の順だよ！",2.95)
	_event("sent",i)
	audio.cue("signal")

func _say(id: int, line: String, duration := 2.2, external := false) -> void:
	if unassisted_watch() and not external: return
	# The local receiver consumes the same words as the viewer and remote models.
	if id == reader and phase == "input" and (external or host == null or not host.broadcast):
		var clean := line.to_lower().replace("triangle","三角").replace("circle","丸").replace("square","四角")
		clean = clean.replace("まる","丸").replace("さんかく","三角").replace("しかく","四角").replace("マル","丸").replace("サンカク","三角").replace("シカク","四角")
		clean = clean.replace("三角","△").replace("四角","□")
		var heard: Array[String] = []
		for c in clean:
			if c in ["丸","○","〇","◯","●"]: heard.append("circle")
			if c in ["△","▲"]: heard.append("triangle")
			if c in ["□","■"]: heard.append("square")
		if heard.size() == packet.size():
			received = heard
	super._say(id,line,duration,external)

func _machine_step(dt: float) -> void:
	signal_age += dt
	feedback_time = maxf(0.0,feedback_time-dt)
	if phase == "exit":
		door = move_toward(door,1.0,dt*2)
	if stage == BOSS and phase != "exit" and started:
		sentinel.advance(self,dt)
	elif stage == 21 and phase == "sync":
		_charge(dt)
	if link_age >= 0:
		link_age += dt
		if link_age > 1.36 and phase != "exit":
			_open_exit()
	if stage in [19,21] and phase in ["sync","exit"]:
		_vertical("duct",203 if stage == 19 else 305,186,dt)
	if phase != "exit":
		return
	if decks.has("span"):
		extension = move_toward(extension,1.0,dt*1.1)
		var d: Dictionary = decks.span
		_enable("span",true)
		d.shape.shape.size.x = maxf(1,d.w*extension)
		d.body.position.x = d.x + d.w*extension*0.5
	if stage == 18:
		var on_lift := aboard(0,"elevator") or aboard(1,"elevator")
		if decks.elevator.y >= 693 and not rise:
			charge_time = charge_time+dt if on_lift else 0.0
			if charge_time >= 0.46:
				rise = true
				audio.cue("lift")
		if not on_lift and (decks.elevator.y < 402 or players[0].position.y > decks.elevator.y+75):
			rise = false
			charge_time = 0
		_vertical("elevator",400 if rise else 696,187,dt)

func _charge(dt: float) -> void:
	if link_age >= 0:
		return
	var paired := true
	for i in 2:
		if not devices[STATIONS[i]].on or not near_device(i,STATIONS[i]):
			paired = false
	link_fill = move_toward(link_fill,1.0 if paired else 0.0,dt*(0.9 if paired else 0.56))
	if link_fill >= 1.0:
		link_age = 0
		flags.pandora_link = true
		_event("pandora_link")
		audio.cue("pandora")
		effects.pandora_link(BEACON)
		_say(1,"ふたりの声、届いたよ！",1.6)

func _guide(i: int, _snapshot: Dictionary) -> Dictionary:
	return Guide.decide(self,i)

func _camera_step(dt: float) -> void:
	# Both signal stations and the boss telegraphs must stay visible at all times.
	if phase != "exit" or stage == BOSS:
		camera.zoom = Vector2.ONE
		camera.position = MAP_CENTER
	else:
		super._camera_step(dt)

func objective() -> String:
	if phase == "exit":
		if stage == 18 and players[0].position.y > 415:
			return "ルナは右のリフトで上へ。二人で出口に入ろう"
		return "通信復旧！　二人で右の出口へ" if stage != BOSS else "ATLASが目を覚ました！　二人で出口へ"
	if stage == BOSS:
		return sentinel.hint(self)
	if phase == "sync":
		return "二人の力を同期中…" if link_age >= 0 else "月とフクロウを解除。上下の装置を操作し、二人でその場に立とう"
	if phase == "scan":
		match stage:
			18: return "アテナはフクロウで左上の読取機へ。ルナは下で受信"
			19,21: return "ルナは月で配管の中へ。アテナはフクロウで上の端末へ"
			20: return "送受交代！　アテナは右で読み取り、ルナは左で入力" if cycle == 2 else "ルナは左の読取機で信号を受信。アテナは右で待機"
		return "ルナが金色の読取機を操作し、記号の順番をアテナに伝えよう"
	if is_auto(1-reader) and not is_auto(reader) and received.is_empty():
		return "もう一度、読取機を操作して相棒に記号の順番を伝えよう"
	var name := "ルナ" if reader == 1 else "アテナ"
	if feedback_time > 0 and bad_key != "":
		return "順番が違うよ！　信号は同じ。ひとつ目からやり直そう"
	if players[1-reader].form:
		return name + "は端末の前で変身を解除してから入力しよう"
	return name + "は図形の順に端末まで移動して操作しよう　%d / %d" % [presses.size(),packet.size()]

func read_state() -> Dictionary:
	var state := super.read_state()
	var relay := {"phase":phase,"reader":reader,"operator":1-reader,"round":cycle,
		"length":packet.size(),"progress":presses.size(),"pressed":presses.duplicate(),
		"mistakes":mistakes,"uses":uses.duplicate(),"link":link_fill}
	if phase == "input" and not received.is_empty():
		# Public transcript, kept even if the speech bubble has already faded.
		relay.heard = received.duplicate()
	if stage == BOSS:
		relay = {"phase":phase,"round":sentinel.part,"link":link_fill,"uses":uses.duplicate()}
		state.hazards = sentinel.hazard()
	state.relay = relay
	state.room = stage
	state.chapter = "relay"
	return state

func private_signal(slot: int) -> Array:
	if phase == "input" and slot == reader:
		return packet.duplicate()
	return []
