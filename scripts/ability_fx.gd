extends Node2D
## Draw behind the partners, with only a fingertip highlight in front of them.
## A pulse keeps its device reference so both terminals follow a moving rail car.

const GOLD := Color("ffce27")
const HOT := Color("ff781a")
const WHITE := Color("ffffde")
const AQUA := Color("3dfff5")
const CYAN := Color("0dafff")
const DARK := Color("05142b")
const DURATION := 1.25
const LinkFX := preload("res://scripts/duo/link_fx.gd")
const ClearCut := preload("res://scripts/duo/clear_cut.gd")

var pulses: Array[Dictionary] = []
var channeling := false
var contact: Node2D
var link := LinkFX.new()
var clear_cut := ClearCut.new()
var clear_age := 0.0
var recovering := [false, false]
var memory_seen := false
var last_concern := false
@onready var room = get_parent()

func _ready() -> void:
	contact = Node2D.new()
	contact.z_index = 2
	contact.draw.connect(_draw_contact)
	add_child(contact)
	add_child(link)
	var overlay := CanvasLayer.new()
	overlay.layer = 2
	add_child(overlay)
	overlay.add_child(clear_cut)

func _refresh() -> void:
	queue_redraw()
	contact.queue_redraw()

func reset() -> void:
	pulses.clear()
	channeling = false
	link.reset()
	clear_cut.hide()
	clear_age = 0.0
	recovering = [false, false]
	memory_seen = false
	last_concern = false
	_refresh()

func pandora_link(target_world: Vector2) -> void:
	link.begin(link.to_local(target_world), room.art.halo)

func activate(who: int, device: Dictionary, continuous := false) -> void:
	# Same terminal can be switched several times while the previous flash is fading.
	for old in pulses.duplicate():
		if old.device.id == device.id:
			pulses.erase(old)
	var caster = room.players[who]
	pulses.append({"who":who, "device":device, "age":0.0, "hold":continuous,
		"from":caster.position.x - device.x, "facing":caster.facing})
	if continuous:
		channeling = true
	_refresh()

func finish_power() -> void:
	if not channeling:
		return
	channeling = false
	for pulse in pulses:
		if pulse.hold:
			pulse.hold = false
			pulse.age = DURATION - 0.27

func advance(dt: float) -> void:
	link.advance(room.players, dt)
	var reacted := false
	for i in 2:
		var actor = room.players[i]
		var is_recovering: bool = actor.respawn > 0.0
		if is_recovering and not recovering[i]:
			room.players[1 - i].concern_left = 0.57
		elif not is_recovering and recovering[i]:
			actor.joy_left = 0.40
		recovering[i] = is_recovering
		reacted = reacted or actor.concern_left > 0.0
	if room.signal_found and not memory_seen:
		memory_seen = true
		for actor in room.players:
			actor.joy_left = 0.64
	# Also redraw the last frame after a reaction has fully faded.
	if reacted or last_concern:
		contact.queue_redraw()
	last_concern = reacted
	if pulses.is_empty():
		return
	for i in range(pulses.size() - 1, -1, -1):
		var pulse := pulses[i]
		pulse.age += dt
		if not pulse.hold and pulse.age >= DURATION:
			pulses.remove_at(i)
	_refresh()

func _process(dt: float) -> void:
	if not room.cleared or clear_age >= 1.72:
		return
	clear_age = minf(1.72, clear_age + dt)
	link.advance(room.players, dt)
	var side := 1 if room.players[0].position.x <= room.players[1].position.x else -1
	var foreground: bool = room.host == null or not room.host.library.playing
	var passing: bool = room.host and room.host.has_method("intermediate") and room.host.intermediate()
	if passing: foreground = false
	for i in 2:
		room.players[i].celebrate(clear_age, side if i == 0 else -side, foreground)
		if passing:
			var actor = room.players[i]
			var spot: float = room.exit.x+(-side if i==0 else side)*36.0
			actor.sprite.position.x = move_toward(actor.sprite.position.x,spot-actor.position.x,dt*320)
	if foreground:
		clear_cut.present(clear_age, room.players, room.art.halo)

func _draw_contact() -> void:
	for actor in room.players:
		if actor.concern_left <= 0.0 or not actor.visible:
			continue
		var mark := Vector2(actor.position).round() + Vector2(-34, -111)
		var tint := Color(WHITE, smoothstep(0.0, 0.27, actor.concern_left))
		contact.draw_rect(Rect2(mark - Vector2(5, 4), Vector2(10, 25)), Color(DARK, tint.a * 0.72))
		contact.draw_rect(Rect2(mark, Vector2(3, 10)), tint)
		contact.draw_rect(Rect2(mark + Vector2(0, 14), Vector2(3, 3)), tint)
	for p in pulses:
		var actor = room.players[p.who]
		if not actor.cast or not actor.visible or (p.age > 0.26 and not p.hold):
			continue
		var at := Vector2(actor.position) + Vector2(39 * actor.facing,-42)
		var hue := GOLD if p.who == 0 else AQUA
		var radius := 19.0 + 4.0*sin(p.age*24.0)
		contact.draw_texture_rect(room.art.halo,Rect2(at-Vector2.ONE*radius,Vector2.ONE*radius*2),false,hue)
		contact.draw_circle(at,4,WHITE)
		for j in 4:
			var v := Vector2.from_angle(p.age*4+j*PI/2)
			contact.draw_line(at+v*3,at+v*radius*0.66,WHITE,2,true)

func _glow(p: Vector2, radius: Vector2, color: Color, opacity: float) -> void:
	draw_texture_rect(room.art.halo, Rect2(p - radius, 2.0 * radius), false, Color(color, opacity))

func _stroke(points: PackedVector2Array, color: Color, width: float, alpha: float) -> void:
	draw_polyline(points, Color(color, alpha), width, true)

func _spark(center: Vector2, size: float, color: Color, alpha: float) -> void:
	if size < 1.25:
		return
	var thin := size * 0.23
	draw_colored_polygon(PackedVector2Array([center + Vector2(-size,0), center + Vector2(-thin,-thin),
		center + Vector2(0,-size*1.28), center + Vector2(thin,-thin), center + Vector2(size,0),
		center + Vector2(thin,thin), center + Vector2(0,size*1.28), center + Vector2(-thin,thin)]), Color(color,alpha))

func _draw() -> void:
	for pulse in pulses:
		var d: Dictionary = pulse.device
		var t: float = pulse.age
		var rail: bool = d.id in ["drive", "pilot"]
		var centered := Vector2(d.x, d.y)
		var actor = room.players[pulse.who]
		var fade := 1.0 if pulse.hold else smoothstep(0.0, 0.31, DURATION - t)
		var side := (1 if pulse.who == 1 else -1) if rail else 0
		var terminal := centered - Vector2(0, 32 if rail else 50)
		var crest := (centered + Vector2(36 * side, -136 - 6 * sin(t * 4))).round()
		var hand := centered + Vector2(pulse.from + 39 * pulse.facing, -42)
		if actor.cast and actor.visible:
			hand = actor.position + Vector2(39 * actor.facing, -42)
		var tether := 1.0 if pulse.hold else 1.0 - smoothstep(0.22,0.46,t)
		if pulse.who == 0:
			_discharge(hand, terminal, crest, t, fade, tether, pulse.facing, pulse.hold)
		else:
			_hack(hand, terminal, crest, t, fade, tether)

# The plasma splits on its way out of Luna's hand. One arc is always tall
# enough to see, even when her fingers and the socket are at the same pixel.
func _arc(a: Vector2, b: Vector2, bend: float, seed_value: float, alpha: float, thickness: float) -> void:
	var points := PackedVector2Array([a])
	var normal := (b - a).normalized().orthogonal()
	for i in range(1, 12):
		var p := i / 12.0
		var noise := sin(seed_value * 1.71 + i * 12.89) * 6 + cos(seed_value * 2.17 + i * 8.87) * 9
		var point := a.lerp(b,p) + normal * (sin(PI*p) * bend + noise)
		points.append(point.round())
	points.append(b)
	_stroke(points, HOT, thickness * 3.2, alpha * 0.22)
	_stroke(points, GOLD, thickness * 1.7, alpha * 0.90)
	_stroke(points, WHITE, thickness * 0.72, alpha)
	var joint := points[5]
	_stroke(PackedVector2Array([joint,joint+Vector2(9,-11),joint+Vector2(16,-8),joint+Vector2(31,-23)]),
		GOLD,2.0,alpha*0.90)

func _discharge(hand: Vector2, socket: Vector2, crest: Vector2, t: float, a: float, tether: float, direction: int, hold: bool) -> void:
	var cycle := floorf(t * 15)
	var impact := 1.0 - smoothstep(0.06,0.58,t)
	var pulse := 0.78 + 0.16*sin(t*14)
	_glow(socket,Vector2(108,78), HOT, a * (0.42 + impact*0.36))
	_glow(crest,Vector2(108,95), GOLD, a * (0.38 + impact*0.40))
	if tether > 0.0:
		_glow(hand,Vector2(49,49),GOLD,0.95*tether)
		_arc(hand,crest,-26.0 * direction,cycle,a*tether,4.8)
		_spark(hand,12.0+impact*9,WHITE,tether)
	_arc(crest,socket,16.0*direction,cycle+7,a*pulse,4.7)
	if impact > 0.0 or hold:
		_arc(socket,crest,43.0 * direction,cycle+32,a*(0.46+0.43*impact),2.3)
	for j in 16:
		var phase := fposmod(t * (1.65 + (j % 4) * 0.25) + j * 0.67, 1.0)
		var dir := Vector2.from_angle(-PI*phase*0.13 - j*2.4)
		var where := (socket if j%2 == 0 else crest) + dir*(21.0 + phase * (45 + (j%3)*16))
		if where.y > socket.y + 44:
			continue
		draw_line(where,where+dir*(6+9*impact),Color(WHITE if j%3 else GOLD,a*(1.0-phase)),3.0)
		if j%4 == 1:
			_spark(where,7.0*(1.0-phase),GOLD,a)
	# A bold bolt in a broken induction ring identifies the active source.
	var size := (0.68 + 0.32 * smoothstep(0.0,0.11,t) + impact*0.09)*a
	draw_set_transform(crest,0,Vector2.ONE*maxf(0.01,size))
	draw_circle(Vector2.ZERO,30,Color("321426",a*0.92))
	for i in 3:
		var theta := t * 2.6 + i * TAU / 3.0
		draw_arc(Vector2.ZERO,33,theta,theta+1.7,15,Color(GOLD,a),3.0,true)
		draw_arc(Vector2.ZERO,39,-theta,-theta+0.85,9,Color(WHITE,a*pulse),2,true)
	var bolt := PackedVector2Array([Vector2(1,-24),Vector2(15,-24),Vector2(4,-5),Vector2(18,-5),
		Vector2(-10,25),Vector2(-4,5),Vector2(-17,5)])
	draw_colored_polygon(bolt,Color(GOLD,a))
	_stroke(PackedVector2Array([bolt[0],bolt[6],bolt[5],bolt[4]]),WHITE,3,a)
	draw_set_transform(Vector2.ZERO)

func _signal(path: PackedVector2Array, t: float, a: float) -> void:
	_stroke(path, CYAN, 9, 0.19*a)
	_stroke(path, AQUA, 2, 0.82*a)
	var n := path.size() - 1
	for i in 3:
		var off := fposmod(t*2.5+i/3.0,1.0)*n
		var index := mini(n-1, int(off))
		var p := path[index].lerp(path[index+1],off-index)
		draw_rect(Rect2(p-Vector2(3,3),Vector2(6,6)),Color(WHITE,a))

func _hack(hand: Vector2, terminal: Vector2, crest: Vector2, t: float, a: float, tether: float) -> void:
	var unlock := smoothstep(0.28,0.47,t)
	var flash := maxf(0.0,1.0-absf(t-0.47)*3.8)
	var ink := CYAN.lerp(AQUA,unlock)
	_glow(terminal,Vector2(105,77),CYAN,a*0.52)
	_glow(crest,Vector2(137,99),ink,a*(0.52+flash*0.40))
	if tether > 0.0:
		_glow(hand,Vector2(50,49),AQUA,tether*0.81)
		_signal(PackedVector2Array([hand,hand+Vector2(0,-16),Vector2(crest.x,hand.y-16),crest]),t,tether)
		_spark(hand,11,AQUA,tether)
	for side in [-1,1]:
		var mid := terminal + Vector2(side*39,-21)
		_signal(PackedVector2Array([terminal,terminal+Vector2(side*18,0),mid,Vector2(mid.x,crest.y+35),crest+Vector2(19*side,15)]),t,a)
		# Small streams of data distributed over both sides of the lock.
		for k in 6:
			var u := fposmod(t*1.6+k*0.173,1.0)
			var p := crest + Vector2(side*(52 + (k%3)*11),40-u*80)
			draw_rect(Rect2(p.round(),Vector2(side*(6 + k%3*5),3)),Color(AQUA,a*sin(u*PI)))
	var scale_factor := (0.61 + 0.39*smoothstep(0.0,0.1,t) + flash*0.13)*a
	draw_set_transform(crest,0,Vector2.ONE*maxf(0.01,scale_factor))
	var border := PackedVector2Array([Vector2(-36,-22),Vector2(-26,-32),Vector2(26,-32),Vector2(36,-22),
		Vector2(36,22),Vector2(26,32),Vector2(-26,32),Vector2(-36,22),Vector2(-36,-22)])
	draw_colored_polygon(border,Color(DARK,a*0.92))
	_stroke(border,AQUA,2.3,a)
	for side in [-1,1]:
		for up in [-1,1]:
			var corner := Vector2(side*44,up*35)
			_stroke(PackedVector2Array([corner-Vector2(0,11*up),corner,corner-Vector2(12*side,0)]),AQUA,3,a)
	var shackle := PackedVector2Array([Vector2(-11,1),Vector2(-11,-13),Vector2(-6,-18),Vector2(6,-18),
		Vector2(11,-13),Vector2(11,0)])
	for i in shackle.size():
		shackle[i] += Vector2(-3, -5 if i < 5 else -14) * unlock
	shackle[0].y = 0.0
	_stroke(shackle, WHITE, 5, a)
	draw_rect(Rect2(-17,-5,34,24),Color(ink,a))
	if unlock < 0.5:
		draw_circle(Vector2(0,4),4,Color(DARK,a))
		draw_rect(Rect2(-2,7,4,6),Color(DARK,a))
	else:
		_stroke(PackedVector2Array([Vector2(-9,6),Vector2(-2,13),Vector2(10,1)]),DARK,4,a)
	var scan_y := -27.0+fposmod(t*2.4,1.0)*54.0
	draw_rect(Rect2(-35,scan_y-7,70,7),Color(AQUA,0.15*a))
	draw_rect(Rect2(-37,scan_y,74,2),Color(WHITE,0.62*a))
	for i in 7:
		draw_rect(Rect2(i*11-37,40,8,4),Color(AQUA,a*(1.0 if t*18>i else 0.19)))
	draw_set_transform(Vector2.ZERO)
