extends RefCounted
## Cooling water brings the same three slag panels back, one footfall at a time.
const Walk := preload("res://scripts/extra/extra_guide.gd")
const HEIGHTS := [434.0,506.0,578.0]
const STEPS := ["echo_west","echo_middle","echo_east"]

static func build(g) -> void:
	g.exit = Vector2(167,362)
	g.devices.exit.x = g.exit.x
	g.devices.exit.y = g.exit.y
	g._device("echo_bell","hack",656,296,1)
	g.devices.echo_bell.enabled = false
	g.signal_point = Vector2(709,168)

static func start(g) -> void:
	g.phase = "echo"
	for id in ["rescue_left","rescue_right","catch_deck"]:
		g._enable(id,false)
	for id in ["tile_anchor","island_feed","finish_anchor","safety_west","safety_east"]:
		g.devices[id].enabled = false
	for id in g.TILES:
		g._enable(id,false)
		g.tiles[id] = {"phase":"awaiting","left":0.0}
	g.checkpoints[0] = Vector2(1240,647)
	g.checkpoints[1] = Vector2(1060,400)
	g.audio.cue("lift")

static func step(g,dt: float) -> void:
	g._vertical("west_dock",362,208,dt)
	g._vertical("relay_perch",296,150,dt)
	var active: bool = "echo_bell" in g.flags
	g.devices.echo_bell.enabled = g.decks.relay_perch.y==296
	if g.aboard(1,"relay_perch") and g.devices.echo_bell.enabled:
		g.checkpoints[1] = Vector2(682,293)
	for j in [2,1,0]:
		var id: String = g.TILES[j]
		var d: Dictionary = g.decks[id]
		var ready: bool = j==2 or (j==1 and active and "echo_east" in g.flags) or (j==0 and "echo_middle" in g.flags)
		if not ready: continue
		if not d.enabled: g._stabilize(id)
		g._vertical(id,HEIGHTS[j],224,dt)
		if d.y!=HEIGHTS[j] or STEPS[j] in g.flags or not g.aboard(0,id): continue
		g.checkpoints[0] = Vector2(d.x+d.w*0.5,d.y-3)
		g.flags[STEPS[j]] = true
		g._event(STEPS[j],0)
		g.audio.cue("signal",1.0+(2-j)*0.14)
		g.art.burst(Vector2(d.x+d.w*0.5,d.y-6),Color("a0fff3"),18)
		if j==0:
			g._say(0,"三つの音がつながった！　左の矢印へ行こう！")
			g._unlock()
		elif j==2 and not active:
			g._say(0,"一音目、届いた？　上から返して！")

static func hint(g) -> String:
	if "echo_bell" not in g.flags: return "アテナは左上の受信器へ。ルナは右岸から一段目に跳ぼう"
	if "echo_east" not in g.flags: return "ルナは右岸から左へ。浮いた一段目に着地しよう"
	if "echo_middle" not in g.flags: return "足音で次の床が浮くよ。ルナは真ん中の段へ"
	return "ルナは最後の一段へ。左上の合流地点に音を届けよう"

static func climb(g) -> Dictionary:
	var a = g.players[0]
	var mem: Dictionary = g.ai_memory[0]
	if not a.grounded: return Walk._go(a,mem.get("echo_x",a.position.x))
	if g.aboard(0,"west_dock"): return Walk._go(a,g.exit.x-34)
	var next := 2
	for j in 3:
		if g.aboard(0,g.TILES[j]):
			if STEPS[j] not in g.flags: return Walk.STILL
			next = j-1
			break
	var dest: Dictionary = g.decks[g.TILES[next]] if next>=0 else g.decks.west_dock
	if dest.y!=(HEIGHTS[next] if next>=0 else g.exit.y): return Walk.STILL
	var x: float = dest.x+dest.w*0.5
	mem.echo_x = x
	return Walk._go(a,x,a.position.x < dest.x+dest.w+105.0)
