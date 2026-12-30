extends "res://scripts/chamber_art.gd"

const RADIO := preload("res://art/relay_zone.png")
const SKIES := preload("res://art/relay_skies.png")
const EYE := preload("res://art/atlas_eye.png")
const Ink := Color("061320")
const Chalk := Color("fff6e1")
const Sea := Color("56fff0")
const Rose := Color("ff96c8")
const Alert := Color("ff4262")
const Muted := Color("879eaf")
const GLOW := {"circle":Color("57fcf8"),"triangle":Color("ffda53"),"square":Color("ff86bf")}

func _label(line: String, at: Vector2, px: int, shade := Chalk) -> void:
	var font: Font = game.hud.jp
	var w := font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	draw_string(font,(at + Vector2(-0.5*w,(font.get_ascent(px)-font.get_descent(px))*0.5)).round(),
		line,HORIZONTAL_ALIGNMENT_LEFT,-1,px,shade)

func _case(box: Rect2, edge: Color, fill := Ink) -> void:
	for l in 2:
		var a := box.position
		var b := box.end
		var cut := 8-2*l
		draw_colored_polygon(PackedVector2Array([Vector2(a.x+cut,a.y),Vector2(b.x-cut,a.y),
			Vector2(b.x,a.y+cut),Vector2(b.x,b.y-cut),Vector2(b.x-cut,b.y),
			Vector2(a.x+cut,b.y),Vector2(a.x,b.y-cut),Vector2(a.x,a.y+cut)]),
			edge if l==0 else fill)
		box = box.grow(-2.5)

func _symbol(key: String, at: Vector2, r: float, col: Color) -> void:
	var w := maxf(3.5,r*0.26)
	match key:
		"circle":
			draw_arc(at,r,0,TAU,36,col,w,true)
		"square":
			draw_rect(Rect2(at-Vector2.ONE*r*0.9,Vector2.ONE*r*1.8),col,false,w)
		"triangle":
			var tip := at-Vector2(0,r*1.12)
			draw_polyline(PackedVector2Array([tip,at+Vector2(r,0.8*r),at+Vector2(-r,0.8*r),tip]),col,w,true)

func _radio_icon(p: Vector2, col: Color, size: float) -> void:
	draw_circle(p,4.3*size,col)
	draw_line(p,p+Vector2(0,15*size),col,3*size)
	for n in 2:
		var r := (10.0+n*7)*size
		for side in [0.0,PI]:
			draw_arc(p,r,side-0.85,side+0.85,12,col,2.8*size,true)

func _backdrop() -> void:
	var frame := Rect2(0,0,1672,940)
	if game.stage in [17,21]:
		draw_texture_rect(RADIO,frame,false,Color("baccdf") if game.stage==17 else Color("cca7ee"))
	else:
		var k: int = 3 if game.stage==22 else game.stage-18
		var dim := [Color("d6bec1"),Color("98a9b9"),Color("b4b6e0"),Color("b89cad")][k] as Color
		var size := SKIES.get_size()/2.0
		var src := Rect2(Vector2(k%2,k/2)*size,size).grow(-2)
		draw_texture_rect_region(SKIES,frame,src,dim)
	# The glints follow the wind, in contrast with the grounded copper pipework.
	for m in motes:
		var pos := Vector2(fposmod(m.x+sin(m.z*t+m.y)*20+t*11,1672.0),938-fposmod(m.y+t*m.z*32,940.0))
		if game.stage==20:
			pos.y=940-pos.y
			draw_line(pos,pos+Vector2(-3,16),Color(AQUA,0.23),1.8)
		else:
			var color := Alert if game.stage==22 else Sea if m.z<0.57 else GOLD
			draw_rect(Rect2(pos.round(),Vector2.ONE*(2+floorf(m.z*3))),Color(color,0.33+0.23*sin(t*2.3+m.x)))
	if game.stage==18:
		for x in [1092,1260]:
			_cable(Vector2(x,401),Vector2(x,935),Color("7abbe1"),game.phase=="exit")
		for n in 4:
			var y := 670.0 - fposmod(n*68.0+t*60.0,267.0)
			var c := Color(Sea,0.8 if game.phase=="exit" else 0.27)
			draw_polyline(PackedVector2Array([Vector2(1162,y+12),Vector2(1176,y),Vector2(1190,y+12)]),c,4.5)
	if game.decks.has("span") and game.phase!="exit":
		var d: Dictionary = game.decks.span
		draw_dashed_line(Vector2(d.x,d.y+7),Vector2(d.x+d.w,d.y+7),Color(Sea,0.72),3.0,11.0)
	if game.phase in ["repair","sync"]:
		for i in 2:
			var d: Dictionary = game.devices[game.STATIONS[i]]
			var end: Vector2 = game.BEACON + Vector2(-80 if d.x<game.BEACON.x else 80,49)
			var p := Vector2(d.x,d.y-46)
			var elbow := Vector2(p.x,end.y+60)
			var color := GOLD if i==0 else Sea
			_cable(p,elbow,color,d.on)
			_cable(elbow,end,color,d.on)
	if game.stage == 22:
		_eye()
		if game.sentinel.attack!="":
			_danger()
	elif game.stage == 21 and game.phase == "sync":
		_receiver_core()

func _cable(a: Vector2,b: Vector2,col: Color,live: bool) -> void:
	draw_line(a,b,Ink,11)
	draw_line(a,b,Color("5c4051") if not live else Color(col,0.74),5)
	if live:
		var delta := b-a
		var length := maxf(1.0,delta.length())
		for n in ceili(length/65):
			var p := a + delta * fposmod((n*65+t*170)/length,1.0)
			draw_line(p,p+delta.normalized()*9,Chalk,4)

func _receiver_core() -> void:
	var at: Vector2 = game.BEACON
	for i in 3:
		var r := 51+i*11
		var start := t*(1.0 if i%2==1 else -0.7) + i*3.2
		draw_arc(at,r,start,start+4.6,52,Ink,7)
		draw_arc(at,r,start,start+4.6,52,Sea if i==1 else GOLD,3,true)
	draw_circle(at,51,Ink)
	_glow(at,Vector2(190,178),AQUA,0.33+0.14*sin(t*3))
	_radio_icon(at,Chalk,1.9)

func _terminal(d: Dictionary) -> void:
	if d.kind=="goal":
		super._terminal(d)
		return
	var p := Vector2(d.x,d.y)
	var is_reader: bool = d.id=="reader"
	var key: bool = d.id in GLOW
	var enabled: bool = d.get("enabled",true)
	var tint: Color = GOLD if d.who==0 else Rose
	var near: bool = game.near_device(d.who,d.id)
	if not enabled and (is_reader or key):
		_part("pad",Rect2(p.x-61,p.y-14,122,17),Color("74809c"))
		draw_rect(Rect2(p.x-36,p.y-12,72,4),Sea)
		return
	if d.id in game.STATIONS:
		if not enabled:
			_part(d.kind,Rect2(p.x-54,p.y-74,108,74),Color("596177"))
			return
		super._terminal(d)
		var anchor := p-Vector2(0,121)
		if d.on:
			var line := Color(Sea if near else GOLD,0.8)
			draw_rect(Rect2(p.x-69,p.y-5,138,7),line)
			_glow(p,Vector2(215,76),Sea,0.54)
		if not d.on and game.link_age < 0 and game.phase != "exit":
			_tag(anchor,"LUNA" if d.who==0 else "ATHENA",tint,95)
		if near and not d.on:
			_operate_hint(d,anchor, "送電" if d.who==0 else "ハック")
		return
	var has_input: bool = game.phase=="input"
	var pressed: bool = key and game.feedback_time>0 and not game.presses.is_empty() and game.presses[-1]==d.id
	var wrong: bool = game.feedback_time>0 and game.bad_key==d.id
	if key:
		tint = GLOW[d.id]
	if wrong:
		tint = Alert
	var color: Color = tint if enabled else Color("7aa5ab")
	if key and not has_input and enabled:
		color = color.lerp(Muted,0.38)
	_part("pad",Rect2(p.x-64,p.y-32,128,35),Color("acbfd3") if not d.on else Color.WHITE)
	draw_rect(Rect2(p.x-39,p.y-26,78,5),color)
	var face := p-Vector2(0,137)
	if is_reader and d.kind=="mini":
		face.y = p.y-121
	var r := 39.0 if near or pressed else 35.0
	if not near:
		face.y += roundf(sin(t*3+d.x)*2.0)
	_glow(face,Vector2(158,174),color,0.47 if near else 0.24)
	for side in [-1,1]:
		draw_dashed_line(p+Vector2(side*31,-32),face+Vector2(side*23,r),Color(color,0.67),2.0,6.0)
	_case(Rect2(face-Vector2.ONE*r,Vector2.ONE*r*2),color,Ink.lerp(color,0.3 if near else 0.06))
	if key:
		_symbol(d.id,face,18.0,color)
	elif is_reader:
		_radio_icon(face, color,1.37)
		if not near and not d.on and (game.speaker != d.who or game.message_left <= 0):
			_tag(face-Vector2(0,58),"ルナ" if d.who==0 else "アテナ",tint,92)
	if pressed or wrong:
		draw_arc(face,41+23*(1-game.feedback_time),0,TAU,44,Color(color,game.feedback_time),4)
	if near and (is_reader or has_input):
		var verb := "入力" if key else "伝える" if d.on else "読む"
		_operate_hint(d,face-Vector2(0,15),verb)

func _tag(at: Vector2, label: String, tint: Color, width: float) -> void:
	_case(Rect2(at.x-width/2,at.y-18,width,36),tint)
	_label(label,at,18,tint)

func _operate_hint(d: Dictionary,face: Vector2,verb: String) -> void:
	if game.is_auto(d.who) or not game.show_keys or (game.message_left>0 and game.speaker==d.who):
		return
	var pad := not Input.get_connected_joypads().is_empty()
	var key := "X" if pad else ("E" if d.who==0 else "Enter")
	var text := key + "   " + verb
	var location := face-Vector2(0,48)
	if location.y < 149 and absf(location.x-836.0)<329:
		location = face + Vector2(0,79)
	_tag(location,text,Chalk,140)

func _foreground() -> void:
	super._foreground()
	if game.phase=="exit":
		return
	if game.phase in ["repair","sync"]:
		_meter()
	else:
		_packet()

func _packet_symbol(j: int) -> String:
	if game.unassisted_watch():
		return game.presses[j] if j < game.presses.size() else ""
	return "" if game.phase == "scan" else game.packet[j]

func _packet() -> void:
	var count: int = game.packet.size()
	var col := GOLD if game.reader==0 else Rose
	var color_right := GOLD if game.reader==1 else Rose
	var y := 77.0
	var pos := Vector2(836,y)
	var half: float = 122.0 + count*32
	_case(Rect2(pos-Vector2(half,50),Vector2(half*2,100)),Color("69859e"),Color("041024ee"))
	var left := pos-Vector2(half-55,0)
	var right := pos+Vector2(half-55,0)
	_label("LUNA" if game.reader==0 else "ATHENA",left-Vector2(0,13),19,col)
	_label("送 信",left+Vector2(0,13),17,Chalk)
	_label("ATHENA" if game.reader==0 else "LUNA", right-Vector2(0,13),19,color_right)
	_label("入 力",right+Vector2(0,13),17,Chalk)
	for j in count:
		var p := pos+Vector2((j-(count-1)/2.0)*64,-3)
		var on: bool = j < game.presses.size()
		var curr: bool = j == game.presses.size() and game.phase=="input"
		var border := Sea if on else (Chalk if curr else Color("395168"))
		_case(Rect2(p-Vector2(27,30),Vector2(54,60)),border,Color("113746") if on else Ink)
		var id := _packet_symbol(j)
		if id.is_empty():
			_label("?",p,28,Muted)
		else:
			_symbol(id,p,14,GLOW[id])
		draw_rect(Rect2(p.x-21,p.y+36,42,5),Sea if on else Alert if game.bad_key!="" and game.feedback_time>0 else Color("344d67"))

func _meter() -> void:
	var boss: bool = game.stage==22
	var cx := 836 if not boss else 1199
	var y := 51
	_case(Rect2(cx-174,y-36,348,72),Color("76515b" if boss else "459da1"),Color("061123ed"))
	var line := "パンドラリンク" if game.phase=="sync" else "回路の修復　%02d / 03"%game.sentinel.part
	if game.link_age>=0:
		line = "パンドラリンク！"
	_label(line,Vector2(cx,y-9),21,Chalk)
	for i in 2:
		var active: bool = game.devices[game.STATIONS[i]].on
		var p := Vector2(cx+(-142 if i==0 else 142),y-9)
		draw_circle(p,8,GOLD if i==0 else Rose)
		if not active: draw_circle(p,5,Ink)
	draw_rect(Rect2(cx-147,y+15,294,7),Color("304052"))
	draw_rect(Rect2(cx-147,y+15,294*game.link_fill,7),Sea)

func _eye() -> void:
	var eye: Vector2 = game.BEACON + Vector2(0,7*sin(t*1.6))
	var fixed := smoothstep(0.54,1.12,game.link_age)
	var charging: bool = game.sentinel.attack!=""
	var hue := Alert.lerp(Sea,fixed)
	var size := 475.0
	# The eye in the artwork is slightly above the geometrical center.
	for sign_x in [-1,1]:
		for k in 3:
			var x: float = eye.x+sign_x*(79.0+k*23)
			var cable := PackedVector2Array([Vector2(x,eye.y-127),Vector2(x,eye.y-166-k*11),
				Vector2(x+sign_x*53,eye.y-219-k*11),Vector2(x+sign_x*53,-20)])
			draw_polyline(cable,Ink,19)
			draw_polyline(cable,Color("805047"),12)
			draw_polyline(cable,Color("ffc775") if k==1 else Color("402a3e"),3)
	for l in 3:
		var rot := (0.4+l*0.24)*t*(-1 if l%2==0 else 1)
		for n in 6:
			var a := rot+n*TAU/6
			draw_arc(eye,236+l*13,a,a+0.66,24,Color(hue,0.5 if charging else 0.24),2+l*1.5,true)
	_glow(eye,Vector2(775,680),hue,0.35 if charging else 0.16)
	draw_texture_rect(EYE,Rect2(eye-Vector2(0.5,0.46)*size,Vector2.ONE*size),false)
	if fixed>0:
		draw_circle(eye,91,Color(Ink,fixed))
		_glow(eye,Vector2.ONE*205,Sea,0.57*fixed)
		draw_arc(eye+Vector2(0,14),47,PI+0.22,TAU-0.22,32,Color(Sea,fixed),11,true)
		for j in [-1,1]:
			for i in 3:
				var p := eye + Vector2(j*55+i*7-7,23)
				draw_line(p,p+Vector2(-3,8),Color(Rose,fixed),3)
		if game.link_age<1.4:
			draw_arc(eye,100+250*fixed,0,TAU,96,Color(Sea,1-fixed),6)
	else:
		_glow(eye,Vector2(214,106),Alert,0.08+0.06*sin(t*4) if not charging else 0.32)
		if charging:
			draw_arc(eye,90,-PI*0.5,-PI*0.5+TAU*clampf(1.0-game.sentinel.countdown/1.35,0,1),60,Color("ff8455"),4)

func _danger() -> void:
	var s = game.sentinel
	var firing: bool = s.countdown<=0
	var amt := clampf(1.0-s.countdown/s.WARN,0,1)
	var tint := Color("ff3660")
	var flash := 0.13+0.13*amt
	if s.attack=="pulse":
		var y := 681.0
		draw_rect(Rect2(0,661,1672,39),Color(tint,flash if not firing else 0.73))
		for j in range(0,1672,46):
			var p := Vector2(j,y+4-sin(t*7)*6)
			draw_polyline(PackedVector2Array([p+Vector2(-10,5),p+Vector2(0,-6),p+Vector2(10,5)]),Chalk if firing else tint,5)
		for side in [-1,1]:
			draw_line(Vector2(836+side*810,655),Vector2(836+side*810*(1-amt),655),Chalk if firing else tint,6)
		for x in [353,1309]:
			_tag(Vector2(x,534),"ジャンプ！",Alert,160)
	else:
		for x in s.lanes:
			var start: Vector2 = game.BEACON
			var end := Vector2(x,700)
			draw_rect(Rect2(x-s.WIDTH,0,2*s.WIDTH,702),Color(tint,flash if not firing else 0.78))
			for dx in [-s.WIDTH,s.WIDTH]:
				draw_dashed_line(Vector2(x+dx,0),Vector2(x+dx,700),Color(tint,0.95),3,14)
			var target_y := 599.0 if x>622 and x<1050 else 694.0
			var target := Vector2(x,target_y-62)
			if firing:
				draw_line(start,Vector2(x,67),Color(Alert,0.75),10)
				draw_line(Vector2(x,0),end,Color("ffa781"),65)
				draw_line(Vector2(x,0),end,Chalk,27)
				_glow(target,Vector2(380,295),Alert,0.9)
			else:
				draw_dashed_line(start,target,Color("ff725f"),3,12)
				draw_arc(target,53-amt*30,0,TAU,40,Chalk,3)
				for side in [-1,1]:
					var p := target+Vector2(side*(81+8*sin(t*8)),0)
					draw_polyline(PackedVector2Array([p+Vector2(0,-11),p+Vector2(side*14,0),p+Vector2(0,11)]),Chalk,7)
			draw_rect(Rect2(x-s.WIDTH,target_y-8,s.WIDTH*2,12),Chalk if firing else tint)
