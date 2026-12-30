extends RefCounted
const Data := preload("res://scripts/chapters.gd")
const SKY := preload("res://art/foundry.png")
const CORE := preload("res://art/foundry_core.png")
const COPPER := Color("ffae6d")
const TOPICS := ["搬送ベルトを反転", "ピストンで高台へ", "崩れる床の上を飛ぶ", "蒸気を避けて炉心を冷却"]

static func scene(menu, stage:int, strength:=0.74) -> void:
	menu._stage_plate(stage,menu.SCREEN,Color.WHITE)
	menu.draw_rect(menu.SCREEN,Color(menu.DEEP,strength))
	menu._motes()

static func draw_map(m) -> void:
	var host = m.host
	scene(m,Data.FIRST_FOUNDRY)
	m._heading("動力炉","ATLAS    /    THE FOUNDRY")
	m._text("復旧   %02d / 04      記憶のかけら   %02d / 04" % [host.count_foundry(host.finished),host.count_foundry(host.shards)],Vector2(1275,132),23,m.YELLOW)
	var focus:int=host.selected
	for i in 4:
		var stage:=Data.FIRST_FOUNDRY+i
		var x:=110+(i%2)*737
		var y:=233+(i/2)*245
		var box:=Rect2(x,y,716,221)
		var hot:bool=m._selected("s%d"%stage,box)
		if hot: focus=stage
		var boss:=i==3
		var accent:Color=m.PINK if boss else COPPER
		var done:bool=host.finished.has(str(stage))
		m._ink_rect(box,m.YELLOW if hot else accent if done or boss else m.OUTLINE,16)
		m._ink_rect(box.grow(-3),m.SURFACE if hot else m.INK,13)
		var art:=Rect2(x+10,y+10,315,201)
		m._stage_plate(stage,art,Color.WHITE if hot else Color("bccad6"))
		if boss:
			m.draw_texture_rect(CORE,Rect2(x+68,y+16,201,188),false)
		m._ink_rect(Rect2(x+354,y+29,129,38),accent,7)
		m._text(Data.label(stage),Vector2(x+418,y+48),19,m.INK)
		if host.shards.has(str(stage)): m._text("◆",Vector2(x+657,y+48),24,m.YELLOW)
		m._label(Data.ROOMS[stage].title,x+354,y+110,31,m.YELLOW if hot else m.WHITE)
		m._label(TOPICS[i],x+354,y+149,20,m.PALE)
		m._label("復旧済み" if done else "未クリア",x+354,y+190,18,m.MINT if done else m.PALE)
		if hot:
			m.draw_rect(Rect2(x+353,y+214,144,5),m.YELLOW)
	m._label(Data.ROOMS[focus].hint,112,769,22,m.WHITE)
	if host.best.has(str(focus)):
		m._label("BEST   "+Data.time_text(host.best[str(focus)]),1322,769,21,m.YELLOW)
	m._button("back",Rect2(110,832,210,59),"Esc   戻る")
	m._button("main_map",Rect2(349,832,253,59),"Tab   本編へ",m.MINT,20)
	m._button("ex_map",Rect2(625,832,245,59),"EXステージへ",m.YELLOW)
	m._button("relay_map",Rect2(893,832,245,59),"通信区域へ",m.MINT)
	m._label("矢印キーで選択　　Enter で決定",1206,871,21,m.PALE)

static func draw_end(m) -> void:
	scene(m,25,0.46)
	var panel:=Rect2(238,138,1196,660)
	m._ink_rect(panel,m.MINT,24)
	m._ink_rect(panel.grow(-3),Color("071628f4"),22)
	m.draw_texture_rect(CORE,Rect2(741,158,190,176),false,Color("74faff"))
	m._text("ATLAS    /    CORE STABILIZED",Vector2(836,365),20,m.MINT)
	m._text("「あ、静かになった。」",Vector2(836,439),42,m.YELLOW)
	m._text("「耳を澄ませて。まだ、小さな音がするよ」",Vector2(836,520),26,m.PINK)
	m._text("ATLAS「それが、ぼくの心臓の音だよ」",Vector2(836,581),26,m.WHITE)
	m._face(0,Vector2(299,718),242,6)
	m._face(1,Vector2(1373,718),242,5,true)
	if m.host.mode!=3:
		m._text("復旧   %d / 4      記憶のかけら   %d / 4" % [m.host.count_foundry(m.host.finished),m.host.count_foundry(m.host.shards)],Vector2(836,650),21,m.MINT)
	m._button("title",Rect2(529,703,286,56),"タイトルへ",m.MINT,22)
	m._button("foundry_map",Rect2(856,703,286,56),"動力炉のステージ選択",COPPER,21)
