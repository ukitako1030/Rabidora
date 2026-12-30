extends "res://scripts/chamber_art.gd"

const Route := preload("res://scripts/journey/route.gd")
const FOUNDRY := preload("res://art/foundry.png")
const STEEL := Color("536476")
const ALERT := Color("ff654f")

func _backdrop() -> void:
	var region: int = game.Chapters.ROOMS[Route.scenery(game.stage)].bg
	var sheet: Texture2D = FOUNDRY if game.stage>=36 else (EXTRA_WORLD if region>=4 else WORLD)
	var frame := sheet.get_size()/2
	var origin := Vector2(region%2,(region%4)/2)*frame
	var center: Vector2 = game.camera.position
	var half: Vector2 = Vector2(841,476)/game.camera.zoom.x
	var progress: float = center.x/(game.course.size()*game.LENGTH+320)
	var src := Rect2(origin+Vector2(4+0.18*progress*frame.x,frame.y*0.075),frame*0.81-Vector2(8,8))
	var tint := Color("aa9e9d") if game.stage>=36 else Color("b7c5d4")
	draw_texture_rect_region(sheet,Rect2(center-half,half*2),src,tint)
	var theme: Color = Color("ffa049") if game.stage>=36 else THEMES[region]
	for m in motes:
		var offset := Vector2(fposmod(m.x+sin(m.z*t+m.y)*12-center.x*0.31,1672),940-fposmod(m.y+t*m.z*24,940))
		var xy: Vector2 = center+(offset-Vector2(836,470))/game.camera.zoom
		draw_rect(Rect2(xy.round(),Vector2.ONE*(2+floorf(m.z*3.5))),Color(theme,0.39+0.22*sin(t*2.5+m.x)))

func _guide_rail(from: Vector2,to: Vector2,active: bool) -> void:
	var lit := AQUA if active else LINK_RIM
	var length := from.distance_to(to)
	var n := maxi(1,roundi(length/188))
	draw_set_transform(from,from.angle_to_point(to))
	draw_rect(Rect2(-4,-13,length+8,26),INK_DARK)
	for j in n:
		var x := j*length/n
		draw_texture_rect_region(SHEET,Rect2(x,-10,length/n,21),LINK_STEEL)
		draw_rect(Rect2(x+2,-10,length/n-4,2),LINK_EDGE)
		draw_rect(Rect2(x+6,-5,length/n-12,8),INK_DARK)
		draw_rect(Rect2(x+9,-3,length/n-18,2),Color(lit,0.5))
		_rivet(Vector2(x,2))
	if active:
		for j in n*2:
			var shift := fposmod(t*108+j*length/(n*2),length-21)
			draw_rect(Rect2(shift,-3,21,3),lit)
	for x in [0.0,length]:
		var tip := Vector2(x,0)
		draw_circle(tip,18,INK_DARK)
		draw_circle(tip,15,Color("715244"))
		draw_arc(tip,14,PI,TAU,12,LINK_EDGE,2)
		draw_circle(tip,11,INK_DARK)
		_rivet(tip)
	draw_set_transform(Vector2.ZERO)

func _rig(d: Dictionary) -> void:
	var left: Dictionary = game.decks[d.order[1]]
	var right: Dictionary = game.decks[d.order[2]]
	var lit: bool = game._wired(d)
	match d.kind:
		"relay","switchlift","surge":
			_power_line(d,left,lit)
			if d.kind=="switchlift":
				for dx in [-56,56]:
					var x: float = right.x+right.w/2+dx
					_guide_rail(Vector2(x,448),Vector2(x,640),d.rider or lit)
		"pursuit":
			for slot in [1,4]:
				var base: Dictionary = game.decks[d.order[slot]]
				var x: float = base.x+base.w*0.5
				_piping(x,base.y+21,1100-base.y,85)
				_glow(Vector2(x,base.y),Vector2(207,110),ALERT if slot==1 else AQUA,0.4)
			if d.remaining>=0: _heat_front(d)
		"scale":
			_piping(d.x+618,755,395,70)
			_balance_link(left,right,660,758,GOLD if game.devices[d.switches[0]].on else STEEL,AQUA if lit else STEEL,lit)
		"hoist","wave":
			for slot in ([2] if d.kind=="hoist" else [1,3]):
				var platform: Dictionary = game.decks[d.order[slot]]
				for dir in [-1,1]:
					var x: float = platform.x+platform.w/2+dir*58
					_guide_rail(Vector2(x,380 if slot==2 else 604),Vector2(x,579 if slot==2 else 665),lit)
		"car":
			for x in [d.x+701,d.x+1295]:
				_piping(x,600,548,44)
			_guide_rail(Vector2(d.x+701,602),Vector2(d.x+1295,602),lit)
			for dir in [-1,1]:
				var bearing := Vector2(right.x+right.w/2+dir*77,right.y+42)
				_part("step",Rect2(bearing.x-33,bearing.y-14,66,24))
				_rivet(bearing)
		"lamps":
			var a := Vector2(left.x+left.w/2,left.y+33)
			var last: Dictionary = game.decks[d.order[3]]
			var b := Vector2(last.x+last.w/2,last.y+33)
			var live: bool = game.devices[d.switches[0]].on
			var curve := Curve2D.new()
			curve.add_point(a,Vector2.ZERO,Vector2(120,166))
			curve.add_point(b,Vector2(-115,243))
			var cable := curve.get_baked_points()
			draw_polyline(cable,INK_DARK,10)
			draw_polyline(cable,Color("886756"),4)
			for j in 11:
				var f := fposmod(j/11.0+t*(-0.32 if lit else 0.32),1.0)
				var pos := curve.sample_baked(curve.get_baked_length()*f)
				var col := AQUA if lit else GOLD
				draw_rect(Rect2(pos-Vector2(6,6),Vector2(12,12)),INK_DARK)
				draw_rect(Rect2(pos-Vector2(3,3),Vector2(6,6)),col if live else STEEL)
				if live: _glow(pos,Vector2.ONE*43,col,0.54)
		"draft","steam":
			var pad: Dictionary = game.decks[d.order[3 if d.kind=="steam" else 2]]
			_piping(pad.x+pad.w/2,pad.y+26,1150-pad.y,72)
			_jet(pad,d)
		"break":
			for id in d.cracks:
				var pad: Dictionary = game.decks[id]
				if not pad.enabled: continue
				var z: float = pad.x+pad.w/2
				_piping(z,pad.y+28,1080-pad.y,41)
				_glow(Vector2(z,pad.y+14),Vector2(pad.w,76),ALERT,0.32)

func _power_line(d: Dictionary,left: Dictionary,connected: bool) -> void:
	var last: Dictionary = game.decks[d.order[4]]
	var src := Vector2(left.x+left.w*0.5,left.y+28)
	var dst := Vector2(last.x+last.w*0.5,last.y+28)
	var live: bool = d.holder>=0 and (not d.sustain or d.charge>0)
	var hot: bool = (d.remaining>=0 and d.remaining<1.45) or (game.Hold.active(d) and not d.feeding)
	connected = connected or d.returning
	var c := ALERT if hot else (AQUA if connected else GOLD)
	var track := Curve2D.new()
	track.add_point(src,Vector2.ZERO,Vector2(86,200))
	track.add_point(dst,Vector2(-85,815-dst.y))
	var points := track.get_baked_points()
	draw_polyline(points,INK_DARK,15)
	draw_polyline(points,Color("91634b"),9)
	draw_polyline(points,INK_DARK,5)
	for j in 16:
		var f := fposmod(j/16.0+t*(-0.33 if connected else 0.22),1.0) if live else j/16.0
		var p := track.sample_baked(track.get_baked_length()*f)
		draw_rect(Rect2(p-Vector2(6,5),Vector2(12,10)),INK_DARK)
		draw_rect(Rect2(p-Vector2(4,3),Vector2(8,6)),c if live else STEEL)
		if live: _glow(p,Vector2(29,29),c,0.39)
func _charge_lights(d: Dictionary) -> void:
	var live: bool = d.holder>=0 and (not d.sustain or d.charge>0)
	var fading: bool = game.Hold.active(d) and not d.feeding
	var hot: bool = (d.remaining>=0 and d.remaining<1.45) or fading
	var c := ALERT if hot else AQUA if game._wired(d) or d.returning else GOLD
	for slot in [2,3]:
		var deck: Dictionary = game.decks[d.order[slot]]
		var center := Vector2(deck.x+deck.w/2,deck.y+18)
		var n: int = ceili(10.0*d.remaining/d.window) if d.remaining>=0 else 10
		if fading: n = ceili(10*d.charge/game.Hold.GRACE)
		draw_rect(Rect2(center-Vector2(64,6),Vector2(128,13)),INK_DARK)
		for k in 10:
			draw_rect(Rect2(center+Vector2(k*12-59,-2),Vector2(9,5)),c if live and k<n else STEEL)
		if hot: _glow(center,Vector2(180,78),ALERT,0.45+0.25*sin(t*15))

func _heat_front(d: Dictionary) -> void:
	var x: float = game.Pair.wave_x(d)
	var edge := Vector2(x,540)
	draw_rect(Rect2(x-350,185,350,620),Color(0.88,0.16,0.04,0.09))
	_glow(edge,Vector2(172,730),ALERT,0.67)
	_glow(edge-Vector2(85,0),Vector2(251,520),Color("ff963d"),0.34)
	for j in 53:
		var f := fposmod(j*0.237+t*(0.82+0.2*(j%3)),1.0)
		var p := Vector2(x-9-(j*37%79)-33*sin(f*PI),814-604*f)
		_glow(p,Vector2(85,145),ALERT,0.48*sin(f*PI))
		draw_rect(Rect2(p.round(),Vector2(3+j%5,11+j%21)),Color(GOLD,sin(f*PI)))
	for j in 8:
		var p := Vector2(x,263+j*68)
		var chevron := PackedVector2Array([p-Vector2(19,26),p,p+Vector2(-19,26)])
		draw_polyline(chevron,Color("871f1d"),11)
		draw_polyline(chevron,Color("fff7ac"),4)

func _jet(pad: Dictionary,d: Dictionary) -> void:
	var steam: bool = d.kind=="steam"
	var hot: bool = steam and d.pressure>=2.45 and not d.guarded
	var warning: bool = steam and not d.guarded and d.pressure>=1.65
	var on: bool = hot or (not steam and game._wired(d))
	var c := ALERT if warning else (AQUA if steam or on else STEEL)
	var mid := Vector2(pad.x+pad.w/2,pad.y)
	_glow(mid,Vector2(222,103),c,0.42)
	if on:
		for j in 16:
			var f := fposmod(t*(2.2 if steam else 0.82)+j*0.21,1.0)
			var p := mid+Vector2((j%7-3)*15+sin(t*6+j+f*7)*7,-f*(90 if steam else 255))
			_glow(p,Vector2(40+f*20,70),c,(1-f)*0.44)
			draw_rect(Rect2(p.round(),Vector2(3,12+j%5)),Color(Color.WHITE,0.8-f*0.74))
	for j in 3:
		var pos := mid+Vector2(0,-47-j*22-fposmod(t*36,22))
		var points := PackedVector2Array([pos+Vector2(-11,7),pos,pos+Vector2(11,7)])
		draw_polyline(points,INK_DARK,8)
		draw_polyline(points,c,4)
	if warning:
		var pulse := 0.72+0.28*sin(t*21)
		_glow(mid-Vector2(0,57),Vector2(152,195),ALERT,pulse*0.7)
		for dx in [-54,54]:
			draw_dashed_line(mid+Vector2(dx,0),mid+Vector2(dx,-85),Color(ALERT,pulse),4,9)

func _surface_details(d: Dictionary) -> void:
	if d.kind in ["relay","surge"]: _charge_lights(d)
	if game.Hold.active(d):
		var i: int = game.Hold.keeper(d)
		var post: Dictionary = game.devices[d.switches[int(d.returning)]]
		var tint := ALERT if not d.feeding else GOLD if i==0 else AQUA
		var origin := Vector2(post.x,post.y-4)
		var reach: float = game.Hold.RANGE
		for dir in [-1,1]:
			var edge := origin+Vector2(dir*reach,0)
			var path := PackedVector2Array([edge-Vector2(0,17),edge,edge-Vector2(19*dir,0)])
			draw_polyline(path,INK_DARK,9)
			draw_polyline(path,tint,4)
			_glow(edge,Vector2(45,36),tint,0.55)
	if d.kind=="pursuit":
		for slot in [1,4]:
			var edge: Dictionary = game.decks[d.order[slot]]
			for k in 6:
				var center := Vector2(edge.x+31+k*26,edge.y+14)
				var points := PackedVector2Array([center-Vector2(7,7),center,center+Vector2(-7,7)])
				draw_polyline(points,INK_DARK,9)
				draw_polyline(points,ALERT if slot==1 else AQUA,4)
	if d.kind=="switchlift" and d.holder>=0 and not game._wired(d) and not d.rider:
		var carriage: Dictionary = game.decks[d.order[2]]
		var color := AQUA if game.aboard(1-d.holder,carriage.id) else GOLD
		var p := Vector2(carriage.x+carriage.w*0.5,carriage.y+20)
		draw_rect(Rect2(p-Vector2(46,6),Vector2(92,12)),INK_DARK)
		draw_rect(Rect2(p-Vector2(42,3),Vector2(84,6)),color)
		_glow(p,Vector2(134,58),color,0.53)
	for id in d.cracks:
		var deck: Dictionary = game.decks[id]
		if not deck.enabled: continue
		var heat: float = clampf(d.cracks[id]/1.4,0,1)
		for side in [-1,1]:
			var p := Vector2(deck.x+deck.w/2+side*28,deck.y)
			var points := PackedVector2Array([p,p+Vector2(side*14,12),p+Vector2(side*6,21),p+Vector2(side*20,37)])
			draw_polyline(points,INK_DARK,9)
			draw_polyline(points,AQUA if d.guarded else GOLD.lerp(ALERT,heat),3+heat*3)
			_glow(p,Vector2(78,60),ALERT,heat*0.55)
	for id in d.switches:
		var panel: Dictionary = game.devices[id]
		if not game.decks[d.order[panel.slot]].enabled: continue
		_terminal(panel)
		var lift_ready: bool = game.can_raise(panel)
		if (panel.on and not lift_ready) or not panel.enabled or d.k!=game.stretch: continue
		var c := GOLD if panel.who==0 else AQUA
		var p := Vector2(panel.x,panel.y-(55 if panel.kind=="pad" else 101)+3*sin(5*t))
		if panel.kind=="mini": p.x-=76; p.y=panel.y-23
		# One gold notch / two cyan notches remain distinguishable without colour.
		for j in maxi(1,panel.who+1):
			var q := p-Vector2(0,11*j)
			var points := PackedVector2Array([q+Vector2(-10,-7),q,q+Vector2(10,-7)])
			draw_polyline(points,INK_DARK,10)
			draw_polyline(points,Color("fff3ce") if panel.who<0 else c,5)
		_glow(p,Vector2(64,66),c,0.23)
	if d.kind in ["steam","draft"]:
		var pad: Dictionary = game.decks[d.order[3 if d.kind=="steam" else 2]]
		var light := ALERT if d.kind=="steam" and not d.guarded and d.pressure>=1.65 else AQUA
		var pos := Vector2(pad.x+pad.w/2,pad.y)
		for i in range(-4,5):
			draw_rect(Rect2(pos+Vector2(i*12-5,-2),Vector2(10,10)),INK_DARK)
			draw_rect(Rect2(pos+Vector2(i*12-3,0),Vector2(6,5)),light)

func _draw() -> void:
	if not is_instance_valid(game) or game.players.size()<2: return
	_backdrop()
	var cx: float = game.camera.position.x
	var near: Array = []
	for d in game.passages:
		if d.x>cx+1120 or d.x+game.LENGTH<cx-1120: continue
		near.append(d)
		_rig(d)
	for deck in game.decks.values():
		if deck.x>cx+1120 or deck.x+deck.w<cx-1120: continue
		if not deck.enabled:
			_part("step",Rect2(deck.x-2,deck.y-4,deck.w+4,47),Color(0.42,0.87,0.94,0.25))
			draw_dashed_line(Vector2(deck.x,deck.y),Vector2(deck.x+deck.w,deck.y),Color(AQUA,0.6),3,14)
		else:
			_walkable(deck)
	for d in near: _surface_details(d)
	if game.exit.x<cx+1250: _terminal(game.devices.exit)
	_foreground()
