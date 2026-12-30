extends RefCounted

const Route := preload("res://scripts/journey/route.gd")
const Data := preload("res://scripts/chapters.gd")
const TINT := [Color("5af5ed"), Color("ffb6df"), Color("ffab60"), Color("ffda64")]

static func _part(m, name_: String, center: Vector2, width: float) -> void:
	var src: Rect2 = m.ART.PARTS[name_]
	var size := Vector2(width,width/src.size.aspect())
	m.draw_texture_rect_region(m.ICONS,Rect2(center-size*0.5,size),src)

static func _scene(m,n: int,p: Vector2,active: bool) -> void:
	var lift := 2.0*sin(m.page_time*3) if active else 0.0
	match n:
		1:
			m.draw_line(p+Vector2(-47,20),p+Vector2(47,11),m.YELLOW,3)
			for i in 2:
				var at := p+Vector2(-44+88*i,21-10*i)
				_part(m,"pad",at,66)
				m._face(i,at-Vector2(0,5),43,0,i==1)
		2,8:
			_part(m,"power",p+Vector2(-31,8),61)
			_part(m,"hack",p+Vector2(32,-6),64)
			if n==8:
				for i in 3: m.draw_arc(p+Vector2(0,7),10+i*6,-PI*0.60,-PI*0.25,16,m.PINK,2,true)
		3,16:
			m.draw_texture_rect_region(m.ACTORS.MOON,Rect2(p+Vector2(-58,-27),Vector2(44,59)),m.ACTORS.MOON_CELLS[0])
			m.ACTORS.draw_owl(m,p+Vector2(31,-2+lift),54)
		4,13:
			_part(m,"step",p+Vector2(0,24),124)
			_part(m,"power" if n==4 else "hack",p+Vector2(0,-7),65)
		5:
			_part(m,"eye",p,80)
		6:
			m.ACTORS.draw_owl(m,p+Vector2(0,lift),60)
		7:
			_part(m,"pipe",p+Vector2(-17,9),109)
			m.draw_texture_rect_region(m.ACTORS.MOON,Rect2(p+Vector2(13,-30),Vector2(47,63)),m.ACTORS.MOON_CELLS[0])
		9:
			m.draw_texture_rect(m.atlas_eye,Rect2(p-Vector2(34,34),Vector2(68,68)),false)
		10,14:
			_part(m,"pipe",p+Vector2(-16,16),98)
			_part(m,"gate",p+Vector2(27,0),51)
		11,15:
			for j in 3: _part(m,"step",p+Vector2(48-j*48,j*17-9),55)
			m._face(0,p+Vector2(20,8+lift),39,2,true)
		12:
			m.draw_texture_rect(m.FoundryMenu.CORE,Rect2(p-Vector2(37,34),Vector2(74,68)),false)
		17:
			m._face(0,p+Vector2(-31,39),85,3)
			m.ACTORS.draw_owl(m,p+Vector2(53,-4+lift),87)

static func _tile(n: int) -> Rect2:
	var extra := n>12
	var cols := 3 if extra else 4
	var j := n-(13 if extra else 1)
	return Rect2(110+j%cols*(488 if extra else 366),226+(j/cols)*(220 if extra else 153),462 if extra else 349,202 if extra else 137)

static func draw(m) -> void:
	var journey = m.host.journey
	var extra: bool = journey.level > 12
	var bookmark: int = journey.extra_checkpoint if extra else journey.checkpoint
	var focus: int = journey.level
	var key: String = m.focus_key
	var visible_levels: Array = range(13,18) if extra else range(1,13)
	if key.is_empty():
		for n in visible_levels:
			if _tile(n).has_point(m.mouse): focus = n
	if key.begins_with("j") and key.substr(1).is_valid_int():
		focus = key.substr(1).to_int()
	if focus < 1 or focus > 17 or (focus>12) != extra: focus = journey.level
	var area := 3 if extra else 0 if focus<=5 else 1 if focus<=9 else 2
	var stages: Array = Route.ROOMS[focus]
	m._stage_plate(stages.back(),m.SCREEN,Color("738598"))
	m.draw_rect(m.SCREEN,Color("020d20c9"))
	m._motes()
	m._heading("寄り道の試練" if extra else "物語マップ","LABYRINTH   OF   PANDORA      /      EXTRA" if extra else "LABYRINTH   OF   PANDORA      /      STORY")
	m._label(["01    起動区画","02    通信区域","03    動力炉","EX    追加試練"][area],1110,105,24,TINT[area])
	var restored := 0
	for n in visible_levels: restored += int(str(n) in journey.completed)
	m._label("復旧  %02d / %02d" % [restored,visible_levels.size()],1382,105,20,TINT[area])
	m._label("好きな面から挑戦できます",1110,154,22,m.PALE)
	for n in visible_levels:
		var rect := _tile(n)
		var active: bool = m._selected("j%d"%n,rect)
		var tint: Color = TINT[3 if extra else 0 if n<=5 else 1 if n<=9 else 2]
		var rooms: Array = Route.ROOMS[n]
		var cleared: bool = str(n) in journey.completed
		var x := rect.position.x
		var y := rect.position.y
		m._ink_rect(rect.grow(2 if active else 0),m.WHITE if active else tint if cleared else m.OUTLINE,11)
		m._ink_rect(rect.grow(-3),m.INK,9)
		var photo := rect.grow(-7)
		m._stage_plate(rooms.back(),photo,Color.WHITE if active else Color("beccd8"))
		m.draw_rect(photo,Color("02122447" if active else "02122473"))
		var marked: bool = bookmark in rooms or cleared
		var center := Vector2(x+rect.size.x*0.5, y+(73 if extra else 42))
		if marked and not extra: center.x -= 29
		_scene(m,n,center,active)
		m.draw_rect(Rect2(x+7,rect.end.y-61,rect.size.x-14,54),Color("031225de"))
		m._ink_rect(Rect2(x+13,y+12,68,37),tint)
		m._text("%02d" % (n-12 if extra else n),Vector2(x+47,y+30),24,m.INK)
		var status := Data.time_text(journey.best[str(n)]) if str(n) in journey.best else ""
		if bookmark in rooms:
			status = "つづき"+Route.section(bookmark)
		elif cleared:
			status = "復旧済み"
		if status:
			m._ink_rect(Rect2(rect.end.x-127,y+12,114,35),Color("031225eb"))
			m._text(status,Vector2(rect.end.x-70,y+29),17,tint)
		m._label(Route.title(n),x+21,rect.end.y-24,23,m.WHITE)
		for i in rooms.size():
			var p := Vector2(rect.end.x-24-16*(rooms.size()-1-i),rect.end.y-33)
			var found: bool = str(rooms[i]) in journey.collected
			m.draw_colored_polygon(PackedVector2Array([p+Vector2.UP*8,p+Vector2.RIGHT*6,p+Vector2.DOWN*8,p+Vector2.LEFT*6]),m.YELLOW if found else m.OUTLINE)
		if active: m.draw_rect(Rect2(x+14,rect.end.y-5,rect.size.x-28,5),tint)
	m._ink_rect(Rect2(110,697,1446,101),Color("031225e6"),10)
	m._label(Route.label(focus)+"    "+Route.title(focus),136,738,25,TINT[area])
	if str(focus) in journey.best:
		m._label("BEST   "+Data.time_text(journey.best[str(focus)]),800,738,22,m.YELLOW)
	var feature: int = Route.NEW_WINGS+focus-1 if focus<=12 else stages.back()
	m._label(Route.OBJECTIVES[feature],136,775,20,m.WHITE)
	if stages.back() in m.host.BREAKS:
		m._label("クリア後に謎解き1問" if focus==1 else "クリア後に謎解き",800,775,20,m.MINT)
	m._label("各面は冒頭から　　◆  記憶のかけら",1108,740,19,m.PALE)
	m._label("F2  選んだ面を観戦",1108,774,19,m.MINT)
	m._button("back",Rect2(110,830,142,61),"Esc   戻る",m.WHITE)
	m._button("journey_map" if extra else "journey_ex",Rect2(263,830,198,61),"Tab   物語へ" if extra else "Tab   EX 5面へ",m.YELLOW)
	m._button("select",Rect2(472,830,183,61),"練習・区間選択",m.PALE)
	if not extra:
		m._button("puzzles",Rect2(704,830,353,61),"謎解きを選ぶ",m.MINT,22)
	if bookmark:
		var part := Route.label(Route.level_of(bookmark))+Route.section(bookmark)
		if not extra and m.host.puzzle_pending: part = m.host.puzzle_name(true)
		m._button("resume_extra" if extra else "resume_journey",Rect2(1290,830,266,61),"続き   "+part+"  ▶",m.MINT,19)

static func ending(m) -> void:
	var route = m.host.journey
	var extra: bool = route.level > 12
	m.draw_texture_rect(m.END,m.SCREEN,false)
	m._motes()
	var fixed := 0
	for n in (range(13,18) if extra else range(1,13)):
		fixed += int(str(n) in route.completed)
	m._label("LABYRINTH   OF   PANDORA      /      "+("EX" if extra else "END"),102,160,20,m.MINT)
	m._label("天窓の向こうへ。" if extra else "おかえり、ATLAS。",97,260,52)
	m._label("「あんなに高い所まで来たんだね」" if extra else "「聞こえる？　アテナ」",102,357,26,m.YELLOW)
	m._label("「帰りも二人で、ね」" if extra else "「うん。いつもの音がする」",102,408,26,m.PINK)
	if not extra:
		m._label("街の灯りが、炉心の鼓動に合わせて",102,494,25)
		m._label("ひとつずつ夜空へと戻っていく。",102,544,25)
	if m.host.mode!=3:
		m._label(("EX  %02d / 05" if extra else "物語  %02d / 12") % fixed,102,629,22,m.MINT)
		if not extra and m.host.memory_found(26):
			m._label("「あの日、二人で配信を始めた音だ」",102,677,22,m.YELLOW)
	m._button("title",Rect2(100,803,255,62),"タイトルへ",m.MINT)
	m._button("journey_map",Rect2(373,803,240,62),"物語マップ",m.WHITE)
	m._button("journey_ex",Rect2(631,803,233,62),"EXに挑戦",m.YELLOW)
