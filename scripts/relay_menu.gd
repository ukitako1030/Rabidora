extends RefCounted

const Data := preload("res://scripts/chapters.gd")
const TOPICS := ["図形の順番を伝える", "空と地上をつなぐ", "配管から屋根へ", "送信役と受信役を交代", "パンドラリンクを起動", "巨大単眼ATLASとの決戦"]
const DEVICES := ["hack","step","pipe","gate","power","eye"]

static func draw_map(menu) -> void:
	var host = menu.host
	menu._relay_scene()
	menu._heading("通信区域", "ATLAS    /    SIGNAL RELAY")
	menu._text("復旧   %02d / 06      記憶のかけら   %02d / 06" % [host.count_relay(host.finished),host.count_relay(host.shards)],Vector2(1269,132),23,menu.YELLOW)
	var focus: int = host.selected
	for i in TOPICS.size():
		var stage := Data.FIRST_RELAY+i
		var box := Rect2(110+(i%3)*493,235+(i/3)*246,466,223)
		var hot: bool = menu._selected("s%d" % stage,box)
		if hot:
			focus = stage
		_card(menu,box,stage,i,hot)
	menu._label(Data.ROOMS[focus].hint,112,769,22,menu.WHITE)
	if host.best.has(str(focus)):
		menu._label("BEST   "+Data.time_text(host.best[str(focus)]),1322,769,21,menu.YELLOW)
	menu._button("back",Rect2(110,832,210,59),"Esc   戻る")
	menu._button("main_map",Rect2(349,832,253,59),"本編ステージへ",menu.MINT,20)
	menu._button("ex_map",Rect2(625,832,245,59),"EXステージへ",menu.YELLOW)
	menu._button("foundry_map",Rect2(893,832,245,59),"Tab　動力炉へ",Color("ffae6d"))
	menu._label("矢印キーで選択　　Enter で決定",1206,871,21,menu.PALE)

static func _card(menu, box: Rect2, stage: int, index: int, hot: bool) -> void:
	var x := box.position.x
	var y := box.position.y
	var boss := stage == Data.FINAL_RELAY
	var done: bool = menu.host.finished.has(str(stage))
	var tint: Color = menu.PINK if boss else menu.MINT
	menu._ink_rect(box,menu.YELLOW if hot else tint if done or boss else menu.OUTLINE,12)
	menu._ink_rect(box.grow(-3),menu.SURFACE if hot else menu.INK,9)
	var artwork := Rect2(x+6,y+6,454,108)
	menu._stage_plate(stage,artwork,Color("a0bbc8") if hot else Color("697f99"))
	menu.draw_rect(artwork,Color("08152955"))
	var art_center := Vector2(x+343,y+62)
	if boss and menu.atlas_eye != null:
		menu.draw_texture_rect(menu.atlas_eye,Rect2(art_center-Vector2(54,54),Vector2(108,108)),false)
	elif index == 1:
		menu.ACTORS.draw_owl(menu,art_center,92)
	elif index == 2:
		menu.draw_texture_rect_region(menu.ACTORS.MOON,Rect2(art_center-Vector2(39,51),Vector2(78,102)),menu.ACTORS.MOON_CELLS[0])
	else:
		var source: Rect2 = menu.ART.PARTS[DEVICES[index]]
		var height := minf(94,183/source.size.aspect())
		var size := Vector2(source.size.aspect()*height,height)
		menu.draw_texture_rect_region(menu.ICONS,Rect2(art_center-size*0.5,size),source)
	menu._ink_rect(Rect2(x+20,y+18,120,40),tint if hot else menu.INK)
	menu._text(Data.label(stage),Vector2(x+80,y+38),20,menu.INK if hot else tint)
	if menu.host.shards.has(str(stage)):
		menu._text("◆",Vector2(x+429,y+38),27,menu.YELLOW)
	menu._label(Data.ROOMS[stage].title,x+22,y+157,29,menu.YELLOW if hot else menu.WHITE)
	menu._label(TOPICS[index],x+22,y+193,18,menu.PALE)
	menu._text("復旧済み" if done else "未クリア",Vector2(x+392,y+184),17,tint if done else menu.PALE)
	if hot:
		menu.draw_rect(Rect2(x+27,y+216,142,5),menu.YELLOW)

static func draw_end(menu) -> void:
	menu._relay_scene(0.47)
	var panel := Rect2(237,164,1198,617)
	menu._ink_rect(panel,menu.MINT,24)
	menu._ink_rect(panel.grow(-3),Color("071628f4"),22)
	if menu.atlas_eye != null:
		menu.draw_texture_rect(menu.atlas_eye,Rect2(756,174,160,160),false)
		menu.draw_circle(Vector2(836,248),30,Color("061b26"))
		menu.draw_arc(Vector2(836,254),17,PI+0.18,TAU-0.18,28,menu.MINT,4.5,true)
	else:
		menu.draw_texture_rect_region(menu.ICONS,Rect2(764,189,144,128),menu.ART.PARTS.eye)
	menu._text("ATLAS   /   COMMUNICATIONS RESTORED",Vector2(836,350),20,menu.MINT)
	menu._text("「聞こえるよ、ふたりの声」",Vector2(836,429),47,menu.WHITE)
	menu._text("「おかえり、ATLAS！」",Vector2(836,520),28,menu.YELLOW)
	menu._text("「うん。今度は三人でお話ししよう」",Vector2(836,572),25,menu.PINK)
	menu._face(0,Vector2(298,702),241,6)
	menu._face(1,Vector2(1374,702),243,5,true)
	if menu.host.mode != 3:
		menu._text("復旧   %d / 6      記憶のかけら   %d / 6" % [menu.host.count_relay(menu.host.finished),menu.host.count_relay(menu.host.shards)],Vector2(836,644),22,menu.MINT)
	menu._button("title",Rect2(529,698,286,56),"タイトルへ",menu.MINT,22)
	menu._button("relay_map",Rect2(856,698,286,56),"通信区域のステージ選択",menu.YELLOW,21)
