extends "res://scripts/machinery.gd"

const WORLD := preload("res://art/sectors.png")
const EXTRA_WORLD := preload("res://art/sectors_ex.png")
const SHEET := preload("res://art/equipment.png")
const PARTS := {
	"base":Rect2(27,91,494,232), "step":Rect2(554,163,524,97),
	"goal":Rect2(1112,15,400,310), "pad":Rect2(54,471,435,125),
	"hack":Rect2(619,372,349,230), "power":Rect2(1144,390,303,209),
	"pipe":Rect2(24,762,498,142), "eye":Rect2(604,661,408,334),
	"gate":Rect2(1141,640,303,354)
}
const THEMES := [Color("39eee9"), Color("ff9740"), Color("36e6ff"), Color("ec80ff"),
	Color("60ffb4"), Color("ffc159"), Color("689fff"), Color("ff8eae")]
const LINK_STEEL := Rect2(637,218,376,34)
const LINK_RIM := Color("ba8a5d")
const LINK_EDGE := Color("efd09d")

func _ready() -> void:
	super._ready()
	get_child(0).hide()

func _part(id: String, dest: Rect2, tint := Color.WHITE) -> void:
	draw_texture_rect_region(SHEET, dest, PARTS[id], tint)

func _piping(x: float, y: float, length: float, width: float) -> void:
	draw_set_transform(Vector2(x,y),PI/2)
	_part("pipe", Rect2(-6,-width/2,length+6,width), Color("a1a5b5"))
	draw_set_transform(Vector2.ZERO)

func _rivet(at: Vector2) -> void:
	draw_rect(Rect2(at-Vector2(4,3),Vector2(8,8)),INK_DARK)
	draw_rect(Rect2(at-Vector2(3,3),Vector2(6,6)),LINK_RIM)
	draw_rect(Rect2(at-Vector2(3,3),Vector2(3,2)),LINK_EDGE)

func _link_arm(axle: Vector2, socket: Vector2, lamp: Color) -> void:
	var length := axle.distance_to(socket)
	var angle := axle.angle_to_point(socket)
	var flipped := socket.x < axle.x
	if flipped: angle += PI
	draw_set_transform(socket if flipped else axle,angle)
	var arm := PackedVector2Array([Vector2(0,-11),Vector2(10,-16),Vector2(length-10,-16),
		Vector2(length,-11),Vector2(length,11),Vector2(length-10,17),Vector2(10,17),Vector2(0,11)])
	draw_colored_polygon(arm,INK_DARK)
	draw_texture_rect_region(SHEET,Rect2(5,-12,length-10,27),LINK_STEEL,Color("afb5c1"))
	draw_rect(Rect2(12,-12,length-24,3),LINK_RIM)
	draw_rect(Rect2(14,-12,length-28,1),LINK_EDGE)
	draw_rect(Rect2(9,10,length-18,4),Color("4d3436"))
	draw_rect(Rect2(18,-5,length-36,9),Color("101e2b"))
	for i in range(40, int(length)-29, 27):
		draw_rect(Rect2(i,-3,14,2),lamp)
		_rivet(Vector2(i+8,8))
	draw_set_transform(Vector2.ZERO)

	draw_set_transform(socket)
	var clevis := PackedVector2Array([Vector2(-35,-17),Vector2(35,-17),Vector2(35,1),
		Vector2(22,18),Vector2(-22,18),Vector2(-35,1)])
	draw_colored_polygon(clevis,INK_DARK)
	draw_texture_rect_region(SHEET,Rect2(-31,-13,62,22),LINK_STEEL)
	draw_rect(Rect2(-21,10,42,4),LINK_RIM)
	for x in [-23,23]:
		_rivet(Vector2(x,2))
	draw_rect(Rect2(-10,1,20,3),lamp)
	draw_set_transform(Vector2.ZERO)

func _balance_link(left: Dictionary, right: Dictionary, height: float, footing: float,
		left_signal: Color, right_signal: Color, settled: bool) -> void:
	var a := Vector2(left.x+left.w*0.5,left.y+31)
	var b := Vector2(right.x+right.w*0.5,right.y+31)
	var axle := Vector2(roundf((a.x+b.x)*0.5),height)
	var r := 28.0 if game.stage == 1 else 35.0
	var plinth := PackedVector2Array([axle+Vector2(-23,3),axle+Vector2(23,3),
		Vector2(axle.x+32,footing-16),Vector2(axle.x+48,footing-7),
		Vector2(axle.x+48,footing+9),Vector2(axle.x-48,footing+9),
		Vector2(axle.x-48,footing-7),Vector2(axle.x-32,footing-16)])
	draw_colored_polygon(plinth,INK_DARK)
	_piping(axle.x,axle.y+11,footing-axle.y-12,45)
	draw_texture_rect_region(SHEET,Rect2(axle.x-43,footing-10,86,15),LINK_STEEL)
	draw_rect(Rect2(axle.x-38,footing-10,76,2),LINK_RIM)
	for side in [-1,1]:
		draw_line(axle+Vector2(side*20,12),Vector2(axle.x+side*33,footing-7),Color("464b5b"),5)
		_rivet(Vector2(axle.x+side*35,footing-5))

	_link_arm(axle,a,left_signal)
	_link_arm(axle,b,right_signal)

	# Follow the actual pan angle so the spindle stays still while its teeth engage the arms.
	var angle := (a.angle_to_point(b) * 1.7) if game.stage != 1 else a.angle_to_point(b)
	draw_set_transform(axle,angle)
	var teeth := PackedVector2Array()
	var faces := PackedVector2Array()
	for i in 40:
		var tip := i % 4 in [1,2]
		var radius := r if tip else r-5
		var direction := Vector2.from_angle(i*TAU/40)
		teeth.append((direction*radius).round())
		faces.append((direction*(radius-3)).round())
	draw_colored_polygon(teeth,INK_DARK)
	draw_colored_polygon(faces,Color("79513e"))
	for i in 10:
		var edge := Vector2.from_angle((i*4+1.5)*TAU/40)
		var metal := LINK_EDGE if edge.rotated(angle).y < -0.2 else LINK_RIM
		draw_line((edge*(r-7)).round(),(edge*(r-2)).round(),metal,4)
	draw_set_transform(axle)
	draw_circle(Vector2.ZERO,r-9,Color("141d2b"))
	draw_arc(Vector2.ZERO,r-12,PI,TAU,20,LINK_RIM,2)
	draw_arc(Vector2.ZERO,r-12,0,PI,20,Color("354045"),3)
	draw_circle(Vector2.ZERO,r-17,Color("0b2934"))
	var status := AQUA if settled else Color("ba802e")
	draw_rect(Rect2(-5,-3,10,6),status)
	draw_rect(Rect2(-3,-2,6,2),Color("fff1be"))
	draw_set_transform(Vector2.ZERO)
	_glow(axle,Vector2.ONE*r*2.1,status,0.21 if settled else 0.08)

func _backdrop() -> void:
	var region: int = game.Chapters.ROOMS[game.stage].bg
	var theme: Color = THEMES[region]
	var sheet: Texture2D = EXTRA_WORLD if region >= 4 else WORLD
	var quadrant := sheet.get_size() / 2.0
	var corner := Vector2(region % 2, (region % 4) / 2) * quadrant
	draw_texture_rect_region(sheet, Rect2(0,0,1672,940), Rect2(corner+Vector2(3,3), quadrant-Vector2(6,6)),
		Color("b1b3c8") if region != 0 else Color("c9d4db"))
	for m in motes:
		var xy := Vector2(m.x+sin(m.z*t + m.y)*14,938-fposmod(m.y+t*m.z*24,940.0))
		draw_rect(Rect2(xy.round(),Vector2.ONE*(2+floorf(m.z*3.5))),Color(theme,0.39+0.27*sin(t*2.5+m.x)))
	var x := 836.0 if game.stage != 11 else 705.0
	var pos := Vector2(x,93 + roundf(2.5*sin(t*1.35)))
	_part("eye",Rect2(pos.x-128,pos.y-106,256,210))
	var light := GOLD.lerp(AQUA,game.door)
	if game.door > 0:
		draw_circle(pos+Vector2(0,5),49,Color("141528",game.door))
		draw_arc(pos+Vector2(0,-1),24,0,PI,22,Color(AQUA,game.door),8)
		draw_rect(Rect2(pos+Vector2(-39,-7),Vector2(78,6)),Color(AQUA,game.door))
	_glow(pos+Vector2(gaze*19,11),Vector2(133,92),light,0.29+0.07*sin(4*t))
	if game.stage in [2,10] and not "lock" in game.flags:
		var balanced: bool = game.balance >= 0.98
		var left_signal := Color("df9d4b") if game.balance > 0.02 else Color("536476")
		_balance_link(game.decks.west,game.decks.east,589.0,game.decks.rescue.y,left_signal,
			AQUA if balanced else Color("536476"),balanced)
	for d in game.decks.values():
		if d.id == "elevator":
			for side in [-1,1]:
				var rx: float = d.x+d.w*0.5+side*66
				var y1 := 338 if game.stage==3 else 318
				draw_rect(Rect2(rx-9,y1,18,715-y1),INK_DARK)
				draw_rect(Rect2(rx-6,y1,12,715-y1),Color("815857"))
				draw_rect(Rect2(rx-4,y1,3,715-y1),Color("f6c995"))
				draw_rect(Rect2(rx+1,y1,2,715-y1),AQUA if game.rise else Color("7c7393"))
				for j in 6:
					draw_rect(Rect2(rx-8,y1+j*71,16,7),Color("493d45"))
		elif d.id == "ferry":
			var sx := 1024 if game.stage == 7 else 1215
			draw_dashed_line(Vector2(sx,d.y+14),Vector2(game.decks.goal.x,d.y+14),Color(AQUA,0.6),3,13)

const INK_DARK := Color("041223")

func _base(d: Dictionary) -> void:
	var n := maxi(1, roundi(d.w / 285))
	var w: float = d.w / n
	for j in n:
		var x: float = d.x + j*w
		draw_rect(Rect2(x, d.y+37, w+1, 985-d.y),Color("061926"))
		for k in maxi(2,ceili((994-d.y-119)/188.0)):
			draw_texture_rect_region(SHEET, Rect2(x+3,d.y+119+188*k,w-5,190), Rect2(41,165,462,151), Color("676881") if k==0 else Color("454458"))
		_piping(x+w*0.48,d.y+111,maxf(419,894-d.y),51)
		_part("base", Rect2(x-2,d.y-3,w+4,140))
		draw_rect(Rect2(x,d.y,w,2),Color("ffebbb"))
		_glow(Vector2(x+w*0.5,d.y+29),Vector2(w,44),AQUA,0.13+sin(t*2+j)*0.045)

func _walkable(d: Dictionary) -> void:
	if not d.enabled:
		return
	match d.style:
		"base": _base(d)
		"step", "car", "lift", "pan":
			var width: float = d.w
			var n := maxi(1,roundi(width/245.0))
			for j in n:
				var x: float = d.x+j*width/n
				_part("step",Rect2(x-2,d.y-4,width/n+4,47))
				draw_rect(Rect2(x,d.y,width/n,3),Color("d7fafd"))
				if d.style != "step":
					var col := GOLD if d.style in ["pan","car"] else AQUA
					var mid := Vector2(x+width/n/2,d.y+20)
					draw_rect(Rect2(mid-Vector2(34,12),Vector2(68,24)),Color("0b1524"))
					for k in [-1,0,1]:
						var arrow := mid+Vector2(k*16,0)
						var way := 1 if d.id == "west" else -1
						if d.style == "car":
							draw_polyline(PackedVector2Array([arrow+Vector2(-4,-7),arrow+Vector2(3,0),arrow+Vector2(-4,7)]),col,3)
						else:
							draw_polyline(PackedVector2Array([arrow+Vector2(-6,-4*way),arrow+Vector2(0,3*way),arrow+Vector2(6,-4*way)]),col,3)
					_glow(mid,Vector2(160,41),col,0.15)
		"span":
			var size: float = d.w*game.extension
			for j in ceili(size/68.0):
				var x: float = d.x + 68*j
				var w := minf(68,size-j*68)
				draw_texture_rect_region(DETAILS,Rect2(x,d.y-3,w+0.5,30),PANEL)
				_glow(Vector2(x+w/2,d.y+9),Vector2(127,63),GOLD,0.2+0.11*sin(t*5-j))
			draw_rect(Rect2(d.x,d.y-1,size,3), Color("ffed9c"))
		"wall":
			if d.h < 80:
				draw_rect(Rect2(d.x,d.y,d.w,d.h),Color("28142d"))
				for k in 4:
					draw_rect(Rect2(d.x+4+k*14,d.y,5,d.h),PINK)
			else:
				_part("gate",Rect2(d.x-40,d.y,136,d.h))
		"pipe":
			var p := Vector2(d.x,d.y)
			var w: float = d.w
			draw_rect(Rect2(p, Vector2(w,d.h)),Color("112837"))
			var n := maxi(1,roundi((d.h-26)/83))
			for k in n:
				_part("pipe",Rect2(p.x,p.y+8+k*((d.h-12)/n),w,(d.h-12)/n+2))
			_part("step",Rect2(p.x-5,p.y-4,w+10,40))
			for x in [p.x+12,p.x+w-25]:
				draw_rect(Rect2(x,p.y+35,13,d.h-41),Color("152235"))
				draw_rect(Rect2(x+4,p.y+35,5,d.h-42),Color("458395"))
			draw_rect(Rect2(p.x,p.y+d.h-6,w,6),INK_DARK)
			draw_rect(Rect2(p.x,p.y+d.h-5,w,3),GOLD)
			_glow(Vector2(p.x+w*0.5,p.y+d.h+10),Vector2(w*1.5,47),GOLD,0.22)
		"box":
			_part("base", Rect2(d.x,d.y-2,d.w,d.h+2))
			var center := Vector2(d.x + 45, d.y + 44)
			draw_rect(Rect2(center-Vector2(37,22),Vector2(74,44)),INK_DARK)
			for i in 2:
				var k := center + Vector2(-16+i*32,0)
				var glow := GOLD if i==0 else PINK
				var c := glow if game.push[i] or "weight" in game.flags else Color("637988")
				draw_polyline(PackedVector2Array([k+Vector2(-6,-11),k+Vector2(5,0),k+Vector2(-6,11)]),c,6)

func _crossing_marker(pos: Vector2, direction: Vector2) -> void:
	var open: bool = game.door >= 0.9
	var lit := AQUA if open else Color("748098")
	# Two recessed lamps in the deck track the actual pair, in either order.
	_part("step",Rect2(pos.x-83,pos.y-7,166,26),Color("adbcc9"))
	for i in 2:
		var p := pos+Vector2(68*i-34,1)
		var ready: bool = open and game.at_exit(game.players[i])
		var color := GOLD if i==0 else AQUA
		draw_rect(Rect2(p-Vector2(31,6),Vector2(62,12)),INK_DARK)
		draw_rect(Rect2(p-Vector2(27,3),Vector2(54,6)),color if ready else Color(color,0.30))
		if ready: _glow(p,Vector2(103,50),color,0.65)
	var origin := pos-Vector2(0,115)
	_glow(origin,Vector2(130,95),lit,0.36 if open else 0.1)
	for i in 3:
		var tip: Vector2 = origin+direction*(23*(i-1)+6*sin(t*4) if open else 23*(i-1))
		var wing: Vector2 = tip-direction*13
		var v := direction.orthogonal()*15
		var path := PackedVector2Array([wing+v,tip,wing-v])
		draw_polyline(path,INK_DARK,13)
		draw_polyline(path,Color(lit,0.73+0.27*cos(t*6-i*1.6) if open else 0.55),6)

func _terminal(d: Dictionary) -> void:
	var pos := Vector2(d.x,d.y)
	var tint := AQUA if d.on else GOLD
	match d.kind:
		"goal":
			var direction: Vector2 = game.passage_direction()
			if direction!=Vector2.ZERO:
				_crossing_marker(pos,direction)
				return
			_part("goal", Rect2(pos.x-115,pos.y-176,230,178))
			if game.door > 0.0:
				var w: float = roundf(44*game.door)
				draw_rect(Rect2(pos.x-w,pos.y-100,2*w,99),Color("062834"))
				_glow(pos-Vector2(0,47),Vector2(155,188),AQUA,0.6*game.door)
				for k in 7:
					var y := pos.y-6-fposmod(t*42+k*14,84.0)
					draw_rect(Rect2(pos.x+(k-3)*12,y,3,7),Color("c1fff5"))
				draw_rect(Rect2(pos.x-w,pos.y-6,2*w,6),Color("b6fff7"))
			else:
				_glow(pos-Vector2(0,61),Vector2(129,117),PINK,0.27+0.08*sin(t*3.0))
		"pad":
			var h := 16 if d.on else 34
			_part("pad",Rect2(pos.x-70,pos.y-h+5,140,h))
			draw_rect(Rect2(pos.x-41,pos.y-h+6,82,4),tint)
			_glow(pos-Vector2(0,8),Vector2(172,71),tint,0.31+0.13*sin(t*3))
		"lever", "mini":
			var small: bool = d.kind == "mini"
			var scale_factor := 0.57 if small else 1.0
			draw_set_transform(pos,0,Vector2.ONE*scale_factor)
			_part("power", Rect2(-51,-72,102,72))
			draw_rect(Rect2(-17,-63,34,34),INK_DARK)
			draw_circle(Vector2(0,-46),12,tint)
			draw_circle(Vector2(0,-46),6,Color("fffbe0"))
			draw_set_transform(Vector2.ZERO)
			_glow(pos-Vector2(0,46*scale_factor),Vector2(115,92)*scale_factor,tint,0.26)
		"hack", "power":
			var is_hack: bool = d.kind == "hack"
			var light := AQUA if is_hack else GOLD
			_part(d.kind,Rect2(pos.x-62,pos.y-81,124,82))
			_glow(pos-Vector2(0,51),Vector2(148,119),light,0.24 if d.on else 0.13+sin(t*4)*0.06)
			if d.on:
				draw_rect(Rect2(pos.x-38,pos.y-4,76,4),AQUA)

func _draw() -> void:
	if not is_instance_valid(game) or game.players.size()<2:
		return
	_backdrop()
	for d in game.decks.values():
		if d.style!="box":
			_walkable(d)
	for d in game.devices.values():
		_terminal(d)
	if "crate" in game.decks:
		_walkable(game.decks.crate)
	_foreground()
