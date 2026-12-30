extends "res://scripts/hud.gd"

const Archive := preload("res://scripts/archive.gd")
const JourneyMap := preload("res://scripts/journey/map.gd")
const FoundryMenu := preload("res://scripts/foundry_menu.gd")
const RelayMenu := preload("res://scripts/relay_menu.gd")
const TITLE := preload("res://art/title.png")
const END := preload("res://art/ending.png")
const PLATES := preload("res://art/sectors.png")
const ICONS := preload("res://art/equipment.png")
const ACTORS := preload("res://scripts/partner.gd")
const ART := preload("res://scripts/chamber_art.gd")
const SCREEN := Rect2(0,0,1672,940)
const DEEP := Color("04162b")
const OUTLINE := Color("375b69")
var host
var page_time := 0.0
var sound_room := preload("res://scripts/sound_room.gd").new()
const RelaySky := preload("res://art/relay_skies.png")
const relay_zone := preload("res://art/relay_zone.png")
const atlas_eye := preload("res://art/atlas_eye.png")

func _ready() -> void:
	super._ready()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

func _process(dt: float) -> void:
	if visible:
		mouse = get_local_mouse_position()
		toast_time = maxf(0,toast_time-dt)
		page_time += dt
		if host.page == "sound":
			sound_room.preview_left = maxf(0,sound_room.preview_left-dt)
		queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if not host.link.is_open():
		if host.page == "settings" and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			for i in 2:
				if Rect2(1098,315+i*64,240,48).has_point(event.position):
					var target := clampi(1 + floori((event.position.x-1098)/24.0),1,10)*10
					var level: int = host.bgm_level if i==0 else host.sfx_level
					var which := "bgm" if i==0 else "sfx"
					focus_key = which+("_down" if target<level else "_up")
					host._adjust_level(which,target-level)
					accept_event()
					return
		if event is InputEventMouseMotion and _hit(event.position).is_empty():
			return
		super._gui_input(event)

func _label(txt: String, x: float, y: float, sz: int, tint: Color = WHITE) -> void:
	draw_string(jp,Vector2(x,y),txt,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,tint)

func _selected(key: String, rect: Rect2) -> bool:
	regions[key] = rect
	return key==focus_key if focus_key!="" else rect.has_point(mouse)

func _title_option(key: String, title: String, y: int, note := "", highlight := false) -> void:
	var rect := Rect2(137,y,554,63)
	var hot := _selected(key,rect)
	var tint := YELLOW if highlight else MINT
	var x := 142.0+roundf(6.0+sin(page_time*4)*5) if hot else 137.0
	var shape := PackedVector2Array([Vector2(x,y),Vector2(x+552,y),Vector2(x+525,y+61),Vector2(x-20,y+61)])
	draw_colored_polygon(shape,tint if hot else Color("041629ec"))
	if not hot:
		draw_polyline(PackedVector2Array([shape[3],shape[0],shape[1]]),Color(tint,0.62 if highlight else 0.32),2)
		draw_line(shape[3],shape[0],tint,7)
	for i in 2:
		var point := Vector2(x+23+i*12,y+31)
		draw_polyline(PackedVector2Array([point+Vector2(-6,-10),point+Vector2(2,0),point+Vector2(-6,10)]),INK if hot else tint,4)
	_label(title,x+66,y+42,29,INK if hot else WHITE)
	if note!="":
		_text(note,Vector2(x+441,y+31),19,INK if hot else PALE)

func _motes() -> void:
	for j in 60:
		var a := float(j)
		var x := fposmod(a*518.38+sin(page_time*0.7+a)*27,1672)
		var y := 941-fposmod(a*69.3 + page_time*(11+posmod(j,13)),941)
		var k := 0.25+0.4*absf(sin(a*19+page_time*1.53))
		draw_rect(Rect2(roundf(x),roundf(y),2+j%3,2+j%3),Color(MINT if j%2 else YELLOW,k))

func _title() -> void:
	draw_texture_rect(TITLE,SCREEN,false)
	_motes()
	var resume: int = host.journey.checkpoint
	var next: int = Route.level_of(resume) if resume else 1
	var note := Route.label(next)+Route.section(resume) if resume else "第 1 章"
	if host.puzzle_pending: note = "謎解き・"+host.puzzle_name(true)
	_title_option("start","つづきから" if resume else "物語をはじめる",487,note,true)
	var total := 0
	for n in range(1,13): total += int(str(n) in host.journey.completed)
	_title_option("journey_map","物語マップ",561,"復旧  %02d / 12" % total)
	_title_option("quiz","相棒クイズ",635,"全 12 種")
	_title_option("settings","オプション",709,"音量・操作")
	_button("more",Rect2(112,806,268,62),"練習・観戦・記録",WHITE,22)
	_button("link",Rect2(394,806,171,62),"AI設定",MINT,22)
	_button("quit",Rect2(579,806,119,62),"終了",PALE,20)
	if host.link.visual_external(0) or host.link.visual_external(1):
		_ink_rect(Rect2(112,878,586,45),Color("041629ed"))
		_text("AI 設定済み    ・    AI参加時は利用料がかかる場合があります",Vector2(405,900),17,MINT)

func _more() -> void:
	draw_texture_rect(TITLE,SCREEN,false)
	_motes()
	_title_option("select","練習ステージを選ぶ",487,"全 25 面",true)
	_title_option("practice","練習のつづき",561,"再開")
	_title_option("watch","物語を観戦する",635,"F2")
	_title_option("records","リプレイ",709,"プレイ記録")
	_button("back",Rect2(112,806,180,62),"Esc   戻る",WHITE,21)
	_button("journey_ex",Rect2(307,806,200,62),"EX  5面",YELLOW,21)
	_button("archive",Rect2(522,806,176,62),"記憶庫",PINK,21)

func _plate(bg: int, dest: Rect2, tint: Color, crop := 1.0) -> void:
	var atlas: Texture2D = ART.EXTRA_WORLD if bg>=4 else PLATES
	var half := atlas.get_size()*0.5
	var corner := Vector2(bg%2,(bg%4)/2)*half
	var width := minf(half.x-6.0, (half.y-6)*dest.size.aspect())*crop
	var size := Vector2(width, width/dest.size.aspect())
	var src := Rect2(corner+(half-size)*0.5,size)
	draw_texture_rect_region(atlas,dest,src,tint)

func _scene(bg := 0) -> void:
	_plate(bg,SCREEN,Color("536477"))
	draw_rect(SCREEN,Color("03102561"))
	_motes()

func _stage_plate(stage: int, dest: Rect2, tint: Color) -> void:
	stage = Route.scenery(stage)
	if stage < Data.FIRST_RELAY or relay_zone == null:
		_plate(Data.ROOMS[stage].bg,dest,tint)
		return
	var area: Texture2D = relay_zone
	var rect := Rect2(Vector2.ZERO,area.get_size())
	if stage >= Data.FIRST_FOUNDRY:
		var k := stage-Data.FIRST_FOUNDRY
		area = FoundryMenu.SKY
		var quad := area.get_size()*0.5
		rect = Rect2(Vector2(k%2,k/2)*quad,quad).grow(-3)
	elif stage in [18,19,20,22]:
		var k := 3 if stage==22 else stage-18
		area = RelaySky
		var quad := area.get_size()*0.5
		rect = Rect2(Vector2(k%2,k/2)*quad,quad).grow(-2)
	elif stage==21:
		tint *= Color("eb99ff")
	var crop := minf(rect.size.x,dest.size.aspect()*rect.size.y)
	var source := Vector2(crop,crop/dest.size.aspect())
	draw_texture_rect_region(area,dest,Rect2(rect.get_center()-source*0.5,source),tint)

func _relay_scene(strength := 0.73) -> void:
	_stage_plate(Data.FIRST_RELAY,SCREEN,Color.WHITE)
	draw_rect(SCREEN,Color(DEEP,strength))
	_motes()

func _face(i:int, pos:Vector2, h:float, frame:=0, flip:=false) -> void:
	var r: Array = ACTORS.FRAMES[8*i+frame]
	var w: float = h*r[2]/r[3]
	draw_set_transform(pos,0,Vector2(-1 if flip else 1,1))
	draw_texture_rect_region(ACTORS.SHEET,Rect2(-w/2,-h,w,h),Rect2(r[0],r[1],r[2],r[3]))
	draw_set_transform(Vector2.ZERO)

func _heading(title: String, subtitle:String) -> void:
	_label(subtitle,115,100,22,MINT)
	_label(title,110,169,54,WHITE)
	for i in 4:
		var x := 118+i*27
		draw_line(Vector2(x,199),Vector2(x+14,186),YELLOW if i==0 else PINK if i==1 else MINT,6)
	draw_line(Vector2(241,194),Vector2(1556,194),Color("3c626e"),2)

var quiz_choices := false

func _puzzles() -> void:
	_scene(0)
	_heading("問題を選ぶ","相棒クイズ    /    物語の進行には影響しません")
	_button("tour",Rect2(976,91,577,81),"全12問チャレンジ     ▶",YELLOW,27)
	_label("資料を読み解く",123,257,26,MINT)
	_label("目で見て確かめる",865,257,26,PINK)
	var notes := ["5か国語の手がかり","配線とスイッチ","記録に潜むルール","断片の並べ替え","6人の席順","点検と導通",
		"光の向き","4人を見比べる","浮いた部品","左右の動き","反対面の合計","点の動き"]
	for row in 6:
		for side in 2:
			var i := side*6+row
			var task: String = host.Course.TITLES.keys()[i]
			var col := MINT if side==0 else PINK
			var x := 111+side*741
			var y := 282+row*86
			var rect := Rect2(x,y,703,74)
			var active := _selected(task,rect)
			_ink_rect(rect,col if active else OUTLINE,10)
			_ink_rect(rect.grow(-2),SURFACE if active else Color("04182bf3"),8)
			_label("%02d"%(i+1),x+26,y+46,21,col)
			_label(host.Course.TITLES[task],x+91,y+47,26,WHITE)
			_label(notes[i],x+380,y+45,20,PALE)
			_label("▶",x+643,y+45,19,col if active else OUTLINE)
	_button("back",Rect2(110,831,267,59),"Esc   戻る",WHITE)
	_button("link",Rect2(1322,831,237,59),"AI設定",MINT)

func _quiz_results() -> void:
	_scene(0)
	var solved: int = host.course_results.filter(func(item): return item.won).size()
	_heading("全12問の記録","相棒クイズ    /    チャレンジ終了")
	_text("正解    %d  /  12"%solved,Vector2(1300,134),40,YELLOW)
	for i: int in host.course_results.size():
		var item: Dictionary = host.course_results[i]
		var x := 112+737*(i/6)
		var y := 241+91*(i%6)
		var col := MINT if item.won else PALE
		_ink_rect(Rect2(x,y,700,76),Color("04182bf3"),9)
		_label("%02d"%(i+1),x+30,y+48,23,col)
		_label(host.Course.TITLES[item.kind],x+106,y+49,27,WHITE)
		var result := "スキップ"
		if item.won: result = "一発正解" if item.attempts==1 else "%d 回目で正解"%item.attempts
		_text(result,Vector2(x+556,y+39),22,col)
	_button("title",Rect2(110,831,261,59),"タイトルへ",WHITE)
	_button("puzzles",Rect2(848,831,327,59),"問題を選ぶ",MINT)
	_button("tour",Rect2(1196,831,356,59),"もう一度挑戦",YELLOW)

func _quiz_start() -> void:
	_scene(0)
	_heading(host.puzzle_name(),"相棒クイズ    /    ひとりで遊ぶ")
	_button("puzzles",Rect2(1220,99,331,65),"問題を選ぶ",MINT,23)
	var visual: bool = host.quiz_topic not in host.Emergency.TOPICS and host.quiz_topic not in ["emergency","tour"]
	_ink_rect(Rect2(264,240,1144,517),Color("04182bf2"),24)
	_face(0,Vector2(480,515),222,2)
	_face(1,Vector2(1192,515),222,0,true)
	_text("あなた  ・  ルナ",Vector2(480,569),26,YELLOW)
	_text("相棒  ・  アテナ",Vector2(1192,569),26,PINK)
	var connected: bool = host.link.visual_external(1)
	var state: Dictionary = host.link.settings_state()
	var quick: bool = not state.listening and state.slots[0].provider=="local" and state.slots[1].provider=="local" and not host.link.router_env_key().is_empty()
	if quick:
		_text("AIと一緒に解く？",Vector2(836,341),36,WHITE)
		_text("OpenRouter のキーを確認済み",Vector2(836,403),21,MINT)
		_button("quiz_connect",Rect2(610,443,452,75),"ふたりに Muse Ember 1.1 を設定",MINT,22)
		_text("プレイ開始後にAPI利用料がかかります",Vector2(836,563),19,PALE)
	else:
		_text("ふたりで答えを選ぼう" if connected else "ひとりで挑戦",Vector2(836,341),36,WHITE)
		var line1 := "相棒が答えを提案します"
		var line2 := "提案の理由も聞けます"
		if visual:
			line1 = "まずは自分の目で観察"
			line2 = "迷ったら「相棒に聞く」で画像を送信"
		elif host.quiz_topic=="tour":
			line1 = "読解は相棒が提案、観察はあなたの出番"
			line2 = "途中でスキップもできます"
		if not connected:
			line1 = "AI設定から相棒を追加できます"
			line2 = "接続しなくても遊べます"
		_text(line1,Vector2(836,413),22,PALE)
		_text(line2,Vector2(836,456),22,PALE)
	if connected:
		var profile: Dictionary = state.slots[1]
		var model: String = profile.model.get_slice("/",1) if "/" in profile.model else profile.model
		_text(("Muse Ember 1.1" if model=="muse-ember-1.1" else model.left(22))+("  ・  API利用料がかかります" if profile.provider in ["openrouter","gemini"] else ""),Vector2(836,557),19,MINT)
	_button("play1",Rect2(598,620,476,82),"アテナと始める" if connected else "自分だけで始める",YELLOW,30)
	_button("back",Rect2(110,831,240,59),"Esc   戻る",WHITE)
	_button("quiz_choices",Rect2(627,831,418,59),"キャラ変更・ふたりで遊ぶ・観戦",WHITE,21)
	_button("link",Rect2(1322,831,237,59),"AI設定",MINT)

func _modes() -> void:
	if host.puzzle_entry=="quiz" and not quiz_choices and not host.link.mcp_quiz_pair():
		_quiz_start()
		return
	var source := Route.scenery(host.selected)
	if source >= Data.FIRST_FOUNDRY:
		FoundryMenu.scene(self,source)
	elif source >= Data.FIRST_RELAY:
		_relay_scene()
	else:
		_scene(Data.ROOMS[source].bg)
	var subtitle: String = Data.label(source)+"    /    "+Data.ROOMS[source].title
	if host.journey.active:
		subtitle = Route.label(host.journey.level)+"    /    "+Route.title(host.journey.level)+Route.section(host.selected)
	if host.puzzle_entry: subtitle = "謎解き    /    "+host.puzzle_name() + ("    ・    練習" if host.puzzle_entry in ["practice","quiz"] else "")
	if host.puzzle_entry=="quiz":
		subtitle = host.puzzle_name()+"    /    外部AIの利用には料金がかかる場合があります"
	_heading("遊び方を選ぶ",subtitle)
	var rows := [
		["ふたりで遊ぶ","ルナとアテナをそれぞれ操作","キーボード・ゲームパッド"],
		["ルナで遊ぶ","アテナに相棒を任せる","A   D    /    W    /    E    /    Q"],
		["アテナで遊ぶ","ルナに相棒を任せる","← →   /   ↑   /   Enter   /   右Shift"],
		["観戦する","ふたりの冒険を見守る","F2  でいつでも操作に参加"]
	]
	if host.puzzle_entry:
		rows[0][1] = "二人で同じ電源を選んで決定"
		rows[0][2] = "P1   A D  /  E       P2   ← →  /  Enter"
		for slot in 2:
			rows[slot+1][1] = "相棒の提案を聞く　T" if host.link.puzzle_external(1-slot) else "日本語の点検記録で挑戦"
			if host.link.visual_external(1-slot): rows[slot+1][1] = "AIが提案　／　H で解説"
			rows[slot+1][2] = "← →  選択     /     Enter  送電"
		rows[3][1] = "回答は8秒後から公開"
		var pair: bool = host.link.quiz_pair()
		if pair: rows[3][1] = "AIふたりが相談して答える"
		rows[3][2] = "補助ありの未接続枠は内蔵ガイド"
		var kind: String = host.puzzle_kind()
		if kind!="emergency":
			rows[0][1] = "二人で同じ答えを選んで決定"
			for slot in 2:
				if not host.link.visual_external(1-slot): rows[slot+1][1] = "自分で挑戦（相棒AI未接続）"
				elif kind=="tour": rows[slot+1][1] = "読解はAIが提案・観察は自分で"
				elif kind in host.Course.VISUAL: rows[slot+1][1] = "T で相棒に画像を送信"
				rows[slot+1][2] = "← →  選択     /     Enter  決定"
			rows[3][2] = "外部の自律AIが二人必要"
		if host.link.mcp_quiz_pair(): rows[3][2] = "答えが一致し、二人が同意すると提出"
		if host.puzzle_entry=="resume":
			if kind in host.Emergency.TOPICS:
				rows[0][1] = "ふたりで解ける問題に切り替え"
				for slot in 2:
					if not host.link.visual_external(1-slot): rows[slot+1][1] = "ひとりで解ける問題に切り替え"
			if pair:
				rows[3][2] = "観戦用に出題・記録はそのまま"
			elif host.puzzle_from==host.Course.INTRO:
				rows[3][1] = "「非常電源」を観戦"
			else:
				rows[3][1] = "次の面から観戦"
				rows[3][2] = "プレイ中の記録はそのまま"
	for i in 4:
		var x := 109+369*i
		var rect := Rect2(x,255,345,460)
		var active := _selected("play%d"%i,rect)
		var col: Color = [MINT,YELLOW,PINK,MINT][i]
		_ink_rect(rect,col if active else OUTLINE,15)
		_ink_rect(rect.grow(-3),Color("0b2c3ef7") if active else Color("04182bf0"),13)
		var xx := x+172
		var pos := Vector2(xx,502+roundf(sin(page_time*3+i)*3))
		if i==1 or i==2:
			_face(i-1,pos,188,2 if active else 0,i==2)
		else:
			_face(0,pos+Vector2(-69,-7),150,0 if i==0 else 6)
			_face(1,pos+Vector2(62,0),151,0 if i==0 else 5,true)
		_text(rows[i][0],Vector2(xx,553),32,col)
		_text(rows[i][1],Vector2(xx,610),19,WHITE)
		_text(rows[i][2],Vector2(xx,660),16,PALE)
		if active:
			draw_rect(Rect2(xx-78,701,156,7),col)
	var help := "操作するキャラを選んでください。相棒の変更は「AI設定」から。"
	if not host.puzzle_entry and (host.link.visual_external(0) or host.link.visual_external(1)):
		help = "外部AI 設定済み    ・    AIが参加するとプレイ中に通信します。API利用料がかかる場合があります。"
	if host.link.mcp_quiz_pair():
		help = "「観戦する」でAI同士が相談します。開始後に各AIへ依頼文を送ってください。通信には利用料がかかる場合があります。"
	_label(help,115,789,21,PALE)
	_button("back",Rect2(110,831,240,59),"Esc   戻る",WHITE)
	_button("link",Rect2(1247,831,312,59),"AI設定",MINT)

func _map() -> void:
	_scene(0)
	_heading("ステージ選択","ATLAS    /    復旧状況")
	_text("復旧    %02d / 10          記憶のかけら    %02d / 10" % [host.count_entries(host.finished),host.count_entries(host.shards)],Vector2(1271,130),24,YELLOW)
	var focus: int = mini(10,host.selected)
	for i in 10:
		var id := i+1
		var info: Dictionary = Data.ROOMS[id]
		var x := 110+(i%5)*294
		var y := 240+(i/5)*242
		var box := Rect2(x,y,275,220)
		var hot := _selected("s%d"%id,box)
		var done: bool = host.finished.has(str(id))
		if hot:
			focus = id
		var accent := YELLOW if hot else MINT if done else OUTLINE
		_ink_rect(box,accent,10)
		_ink_rect(box.grow(-3),Color("051627"),9)
		var bg: int = info.bg
		draw_texture_rect_region(PLATES,Rect2(x+6,y+6,263,134),Rect2((bg%2)*836+5,(bg/2)*470+3,826,463),
			Color.WHITE if hot else Color("cacdde"))
		var part: String = ["pad","step","power","hack","pipe","eye","power","hack","gate","eye"][i]
		var src: Rect2 = ART.PARTS[part]
		var w := minf(178,111*src.size.x/src.size.y)
		var h := w*src.size.y/src.size.x
		if id == 5:
			draw_texture_rect_region(ACTORS.MOON,Rect2(x+94,y+13,89,120),ACTORS.MOON_CELLS[0])
		elif id == 6:
			ACTORS.draw_owl(self,Vector2(x+137,y+75),122)
		elif id == 9:
			draw_texture_rect_region(ACTORS.MOON,Rect2(x+48,y+16,84,114),ACTORS.MOON_CELLS[0])
			ACTORS.draw_owl(self,Vector2(x+189,y+79),96)
		else:
			draw_texture_rect_region(ICONS,Rect2(x+137-w/2,y+81-h/2,w,h),src)
		_ink_rect(Rect2(x+13,y+13,63,36),YELLOW if hot else INK,5)
		_text("%02d"%id,Vector2(x+44,y+31),22,INK if hot else WHITE)
		if host.shards.has(str(id)):
			_text("◆",Vector2(x+244,y+34),28,YELLOW)
		_text(info.title,Vector2(x+137,y+167),25,YELLOW if hot else WHITE)
		_text("復旧済み" if done else info.zone,Vector2(x+137,y+198),16,MINT if done else PALE)
	var item: Dictionary = Data.ROOMS[focus]
	_label(item.zone+"   /   "+item.hint,112,796,21,WHITE)
	if host.best.has(str(focus)):
		_label("BEST    "+Data.time_text(host.best[str(focus)]),1330,796,21,YELLOW)
	_button("back",Rect2(110,832,242,59),"Esc   戻る")
	_button("ex_map",Rect2(385,832,354,59),"Tab　EXステージへ",YELLOW)
	_button("relay_map",Rect2(759,832,274,59),"通信区域へ",MINT)
	_button("foundry_map",Rect2(1053,832,242,59),"動力炉へ",FoundryMenu.COPPER)
	_label("Enter で決定",1406,871,20,PALE)

func _story() -> void:
	_scene(3)
	draw_texture_rect_region(ICONS,Rect2(648,-5,376,309),ART.PARTS.eye)
	_ink_rect(Rect2(270,314,1132,473),Color("031222ee"),20)
	_text("ATLAS   /   緊急信号",Vector2(836,382),25,YELLOW)
	_text("迷宮に変わった司令塔",Vector2(836,460),47)
	_text("ある夜、ATLASから街の灯りが消えた。",Vector2(836,542),26,PALE)
	_text("制御回路は迷路になり、記憶はかけらになって散らばった。",Vector2(836,593),25,PALE)
	_text("「行こう、アテナ。二人で明かりを取り戻すんだ！」",Vector2(836,674),26,YELLOW)
	_face(0,Vector2(217,809),266,1)
	_face(1,Vector2(1456,814),261,0,true)
	_button("begin",Rect2(600,753,472,80),"迷宮へ入る     ▶",MINT,27)
	_button("back",Rect2(47,45,162,55),"Esc   戻る",PALE,19)

func _settings() -> void:
	_scene(2)
	_heading("オプション","ATLAS    /    システム設定")
	var options := [["music","BGM",host.bgm],["mute","消音",host.muted],["voice","吹き出しの読み上げ",host.speech],
		["keys","操作ガイド",host.show_keys],["replay_setting","クリア時にリプレイを保存",host.library.enabled],["zoom","追従カメラ",host.close_up],["fullscreen","フルスクリーン",get_window().mode==Window.MODE_FULLSCREEN]]
	for i in options.size():
		var item: Array = options[i]
		var rect := Rect2(108,245+i*72,683,60)
		var active := _selected(item[0],rect)
		_ink_rect(rect, MINT if active else OUTLINE)
		_ink_rect(rect.grow(-2),SURFACE if active else GLASS)
		_label(item[1],140,rect.position.y+39,24)
		_text("オン" if item[2] else "オフ", Vector2(710,rect.position.y+30),23,MINT if item[2] else PALE)
	_ink_rect(Rect2(851,245,700,492),GLASS,13)
	_text("音量",Vector2(1201,286),28)
	for i in 2:
		var prefix := "bgm" if i==0 else "sfx"
		var level: int = host.bgm_level if i==0 else host.sfx_level
		var accent := MINT if i == 0 else YELLOW
		var y := 315+i*64
		_label("BGM" if i==0 else "効果音",900,y+33,22)
		_button(prefix+"_down",Rect2(1025,y,55,48),"−",accent,26)
		for j in 10:
			var lit := level >= (j+1)*10
			_ink_rect(Rect2(1101+j*24,y+14,19,20),accent if lit else CAP,3)
		_button(prefix+"_up",Rect2(1359,y,55,48),"＋",accent,23)
		_text("%d%%" % level,Vector2(1471,y+24),22,WHITE)
	draw_line(Vector2(896,452),Vector2(1506,452),OUTLINE,2)
	_text("操作方法",Vector2(1201,490),27)
	_label("ルナ　　 A D  移動　 /　 W  ジャンプ　 /　 E  操作",900,538,20,YELLOW)
	_label("アテナ　 ← →  移動　/　 ↑  ジャンプ　 /　 Enter  操作",900,577,20,PINK)
	_label("Q で月、右 Shift または / でフクロウに変身。↑ ↓ で飛行",900,617,19)
	_label("パッド　 A  ジャンプ　 X  操作　 Y  変身",900,658,19,PALE)
	_label("T  相棒に話す　 R  やり直す　 Esc  一時停止",900,698,20,MINT)
	var adjusting := focus_key in ["bgm_down","bgm_up","sfx_down","sfx_up"]
	_label("← → で音量を調整　　↑ ↓ で項目を選択" if adjusting else "F4 で音声入力　　F6 でハンズフリー会話（ひとり操作）",112,795,19,PALE)
	_button("back",Rect2(110,831,240,59),"Esc   戻る",WHITE)
	_button("voice_settings",Rect2(377,831,450,59),"ふたりの声・試聴",PINK)
	_button("sound",Rect2(856,831,343,59),"サウンドルーム",YELLOW)
	_button("link",Rect2(1224,831,330,59),"AI設定",MINT)

func _ending() -> void:
	draw_texture_rect(END,SCREEN,false)
	_motes()
	_label("LABYRINTH   OF   PANDORA      /      END",102,163,20,MINT)
	_label("おかえり、ATLAS。",95,263,55)
	_label("「聞こえる？　アテナ」",102,363,26,YELLOW)
	_label("「うん。いつもの音がする」",102,413,26,PINK)
	_label("二人の声にこたえるように、",102,500,25)
	_label("街の灯りがひとつずつ、戻っていく。",102,548,25)
	var count: int = host.count_entries(host.shards)
	if host.mode!=3:
		_label("復旧  %02d / 10      記憶のかけら  %02d / 10" % [host.count_entries(host.finished),count],102,637,21,MINT)
		if count==10:
			_label("ATLAS「ふたりの声、全部覚えているよ」",102,682,21,YELLOW)
	_label("PROJECT   PANDORA     •     LUNA  &  ATHENA",103,754,16,PALE)
	_button("title",Rect2(99,800,290,67),"タイトルへ",MINT,23)
	_button("ex_map",Rect2(407,800,263,67),"EXステージへ",YELLOW,22)
	_button("relay_map",Rect2(688,800,286,67),"通信区域へ",MINT,22)

func _draw() -> void:
	if host==null:
		return
	regions.clear()
	match host.page:
		"title": _title()
		"more": _more()
		"puzzles": _puzzles()
		"quiz_results": _quiz_results()
		"modes": _modes()
		"story": _story()
		"select":
			if host.journey.active: JourneyMap.draw(self)
			elif host.selected >= Data.FIRST_FOUNDRY: FoundryMenu.draw_map(self)
			elif host.selected >= Data.FIRST_RELAY: RelayMenu.draw_map(self)
			elif host.selected >= Data.FIRST_EX: _extra_map()
			else: _map()
		"archive": Archive.draw(self,host.relay_archive,true)
		"records": _records()
		"erase": _confirm_erase()
		"settings": _settings()
		"sound": sound_room.draw(self)
		"end":
			if host.journey.active: JourneyMap.ending(self)
			elif host.current_stage >= Data.FIRST_FOUNDRY: FoundryMenu.draw_end(self)
			elif host.current_stage >= Data.FIRST_RELAY: RelayMenu.draw_end(self)
			elif host.current_stage >= Data.FIRST_EX: _afterglow()
			else: _ending()
		"game":
			if host.mic_confirmation: _mic_prompt()
			elif host.chat.visible: _conversation()
	if toast_time>0:
		_tag(toast,Vector2(836,817),WHITE)
	if page_time < 0.28 and host.page!="game":
		draw_rect(SCREEN,Color(DEEP,(1-page_time/0.28)*0.75))

func _extra_map() -> void:
	_scene(4)
	_heading("EXステージ","ATLAS    /    空の搬送線")
	_text("復旧    %02d / 05          記憶のかけら    %02d / 05" % [host.count_entries(host.finished,true),host.count_entries(host.shards,true)],Vector2(1270,130),24,YELLOW)
	var focus: int = host.selected
	var names := ["台車","貨物と感圧床","時限足場","隔壁の固定","変身と昇降床"]
	for i in 5:
		var n := i+12
		var x := 110+294*i
		var box := Rect2(x,254,274,413)
		var info: Dictionary = Data.ROOMS[n]
		var hot := _selected("s%d"%n,box)
		var done: bool = host.finished.has(str(n))
		var col := YELLOW if hot else MINT if done else OUTLINE
		if hot:
			focus = n
			box.position.y -= 10
		_ink_rect(box,col,12)
		_ink_rect(box.grow(-3),SURFACE if hot else Color("051526"),9)
		var y := box.position.y
		_plate(info.bg,Rect2(x+7,y+7,260,231),Color.WHITE if hot else Color("c0c4d5"),0.71 if i==3 else 1.0)
		if i in [0,1,2,3]:
			var part: String = ["step","pad","power","gate"][i]
			var src: Rect2 = ART.PARTS[part]
			var w := 211.0 if i!=3 else 132.0
			var h := w*src.size.y/src.size.x
			draw_texture_rect_region(ICONS,Rect2(x+137-w/2,y+226-h,w,h),src)
			if i == 0:
				_face(0,Vector2(x+94,y+192),95,1)
				_face(1,Vector2(x+180,y+192),98,0,true)
			if i == 1: _face(0,Vector2(x+142,y+189),104,2)
		else:
			draw_texture_rect_region(ACTORS.MOON,Rect2(x+35,y+83,104,140),ACTORS.MOON_CELLS[0])
			ACTORS.draw_owl(self,Vector2(x+192,y+107),110)
		_ink_rect(Rect2(x+16,y+17,99,38),YELLOW if hot else INK)
		_text(Data.label(n),Vector2(x+65,y+36),21,INK if hot else WHITE)
		if host.shards.has(str(n)):
			_text("◆",Vector2(x+235,y+39),28,YELLOW)
		_text(info.title,Vector2(x+137,y+282),27,YELLOW if hot else WHITE)
		_text(names[i],Vector2(x+137,y+327),19,PALE)
		var status := "BEST  "+Data.time_text(host.best[str(n)]) if done and host.best.has(str(n)) else "未クリア"
		_text(status,Vector2(x+137,y+377),18,MINT if done else Color("9fb6c5"))
		if hot:
			draw_rect(Rect2(x+72,y+407,130,6),YELLOW)
	_label(Data.ROOMS[focus].zone,114,735,21,MINT)
	_label(Data.ROOMS[focus].hint,114,780,23)
	_button("back",Rect2(110,832,242,59),"Esc   戻る")
	_button("main_map",Rect2(385,832,354,59),"本編ステージへ",MINT)
	_button("relay_map",Rect2(759,832,274,59),"Tab   通信区域へ",MINT)
	_button("foundry_map",Rect2(1053,832,242,59),"動力炉へ",FoundryMenu.COPPER)
	_label("Enter で決定",1406,871,20,PALE)

func _afterglow() -> void:
	_plate(7,SCREEN,Color("c9b8db"))
	draw_rect(SCREEN,Color("160c3444"))
	_motes()
	_ink_rect(Rect2(174,160,1324,578),Color("090f27e8"),25)
	_text("EX    /    搬送線の復旧完了",Vector2(836,250),25,YELLOW)
	_text("空の向こうまで、つながった。",Vector2(836,343),49)
	_text("「アテナ、見て！　あの灯り、全部そうだよね？」",Vector2(836,450),25,YELLOW)
	_text("「うん。ふたりで直した線路だよ」",Vector2(836,506),25,PINK)
	_face(0,Vector2(242,733),255,6)
	_face(1,Vector2(1420,733),251,5,true)
	var amount: int = host.count_entries(host.shards,true)
	if host.mode!=3:
		_text("EX 復旧    %d / 5         記憶のかけら    %d / 5" % [host.count_entries(host.finished,true),amount],Vector2(836,592),23,MINT)
	_button("title",Rect2(510,678,305,71),"タイトルへ",MINT,23)
	_button("ex_map",Rect2(853,678,305,71),"EXステージ選択",YELLOW,23)
	_button("relay_map",Rect2(1191,768,302,65),"通信区域へ",MINT,22)

func _stamp(seconds: int) -> String:
	var local_time := seconds + int(Time.get_time_zone_from_system().bias)*60
	var time := Time.get_datetime_dict_from_unix_time(local_time)
	return "%02d/%02d   %02d:%02d" % [time.month,time.day,time.hour,time.minute]

func _records() -> void:
	_scene(4)
	_heading("リプレイ","ATLAS    /    プレイ記録")
	var lib = host.library
	var begin: int = lib.page*lib.PAGE_SIZE
	_label("新しい順      %02d / 15 件"%lib.rows.size(),1273,145,22,MINT)
	if lib.rows.is_empty():
		_face(0,Vector2(735,485),182,0)
		_face(1,Vector2(937,485),186,0,true)
		_text("まだプレイ記録がありません",Vector2(836,555),34)
		_text("観戦以外でクリアすると、ここから再生できます。" if lib.enabled else "オプションで「クリア時にリプレイを保存」をオンにできます。",Vector2(836,616),22,PALE)
	else:
		for i in range(begin,mini(lib.rows.size(),begin+lib.PAGE_SIZE)):
			var row: Dictionary = lib.rows[i]
			var stage: int = row.stage
			var y := 227+(i-begin)*107
			var box := Rect2(110,y,1292,94)
			var active := _selected("view_%d"%i,box)
			_ink_rect(box,MINT if active else OUTLINE,9)
			_ink_rect(box.grow(-2),SURFACE if active else INK,8)
			_stage_plate(stage,Rect2(118,y+7,152,80),Color.WHITE)
			var story: bool = row.get("journey",false)
			var n := Route.level_of(stage)
			_label(Route.label(n)+Route.section(stage) if story else Data.label(stage),302,y+38,20,YELLOW)
			_label(Route.title(n) if story else Data.ROOMS[stage].title,302,y+72,23)
			_label(lib.LABELS[lib.MODES.find(row.mode)],583,y+56,21,PINK if row.mode=="athena" else WHITE)
			_label(Data.time_text(row.summary.seconds),752,y+56,23)
			if row.summary.shard: _label("◆",872,y+55,23,YELLOW)
			_label("落下  %d"%row.summary.falls,943,y+56,19,PALE)
			_label(_stamp(row.created_at),1090,y+56,20,PALE)
			_text("▶  再生",Vector2(1321,y+47),21,MINT)
			_button("erase_%d"%i,Rect2(1420,y+16,136,62),"削除",PALE,19)
		_label("クリアした区間ごとに保存　・　新しい15件を保持",113,795,19,PALE)
	_button("back",Rect2(110,832,242,59),"Esc   戻る")
	if lib.page>0:
		_button("prev_tape",Rect2(1026,832,180,59),"前のページ",WHITE,19)
	if lib.last_page()>0:
		_text("%d  /  %d" % [lib.page+1,lib.last_page()+1],Vector2(1284,861),22,MINT)
	if lib.page<lib.last_page():
		_button("next_tape",Rect2(1363,832,188,59),"次のページ",WHITE,19)

func _confirm_erase() -> void:
	_scene(4)
	var row: Dictionary = host.library.rows[host.library.chosen]
	_ink_rect(Rect2(333,255,1006,430),INK,17)
	_text("このリプレイを削除しますか？",Vector2(836,355),35)
	var n := Route.level_of(row.stage)
	var description: String = (Route.label(n)+Route.section(row.stage)+"　"+Route.title(n)) if row.get("journey",false) else (Data.label(row.stage)+"　"+Data.ROOMS[row.stage].title)
	_text(description+"　 "+_stamp(row.created_at),Vector2(836,437),23,YELLOW)
	_text("ステージのクリア状況とベストタイムは残ります。",Vector2(836,495),21,PALE)
	_button("cancel_erase",Rect2(496,560,320,66),"キャンセル",MINT,22)
	_button("confirm_erase",Rect2(856,560,320,66),"削除する",PINK,22)

func _mic_prompt() -> void:
	draw_rect(SCREEN,Color("02091cc7"))
	var panel := Rect2(331,214,1010,513)
	_ink_rect(panel,MINT,20)
	_ink_rect(panel.grow(-3),INK,18)
	_face(host.chat_id,Vector2(488,492),201,0,host.chat_id==1)
	_label("ハンズフリー会話",624,302,38)
	var name := "アテナ" if host.chat_id==1 else "ルナ"
	_label(name+"に、聞き取れた言葉を自動で送ります。",624,371,24,MINT)
	_label("認識が曖昧なときは内容を確認できます。",624,417,23)
	_label("有料の相棒や音声を使うと料金が発生します。",624,461,22,YELLOW)
	_label("F6 か一時停止で終了します。最長 2 分間です。",624,505,21,PALE)
	_label("周囲の声も入ります。ヘッドホンの利用をおすすめします。",414,565,20,PALE)
	_button("mic_off",Rect2(413,606,340,66),"Esc　戻る",WHITE,22)
	_button("mic_on",Rect2(782,606,474,66),"Enter　マイクを使って開始",MINT,23)

func _conversation() -> void:
	var tint := PINK if host.chat_id==1 else YELLOW
	var voice = host.voice
	var i: int=host.chat_id
	var talk=host.link.talk
	var enabled: bool=talk.active(i)
	var picking: bool=talk.picking==i
	if picking or enabled:
		draw_rect(SCREEN,Color("020c1e75"))
		_talk_panel(i,tint)
	elif is_instance_valid(host.room) and "power_gate" in host.room and host.room.power_gate:
		PowerDisplay.paint(self,host.room,true)
	_ink_rect(Rect2(302,481,1068,384),Color("416573"),16)
	_ink_rect(Rect2(305,484,1062,378),Color("041525fa"),13)
	_label(("アテナ" if host.chat_id==1 else "ルナ")+"に話しかける",341,549,29,tint)
	var mode_label := "Tab  宛先変更" if host.mode==3 else "定型文・指示" if host.link.talk_provider(i)=="local" else "AIに指示・相談"
	_label("自由会話中" if enabled and host.mode!=3 else mode_label,643,545,19,MINT if enabled else PALE)
	if host.link.talk_provider(i) not in ["atlas","mcp"]:
		_button("talk_toggle",Rect2(854,506,278,58),"F5　会話を終了" if enabled else "F5　選択をやめる" if picking else "F5　AIと自由会話",MINT,21)
	_button("chat_back",Rect2(1151,506,179,58),"Esc    閉じる",PALE,18)
	var x := 340
	for j in host.quick_lines.size():
		var w: int = 236 if host.quick_lines.size()==4 else [119,181,288,116,226][j]
		var sz := 20
		while sz>15 and jp.get_string_size(host.quick_lines[j],HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x>w-18: sz-=1
		var active: bool = host.quick_focus==j and host.chat.text==host.quick_lines[j]
		_button("phrase_%d"%j,Rect2(x,591,w,57),host.quick_lines[j],tint if active else MINT if j==4 else WHITE,sz)
		x += w+15
	var sending: bool=not talk.waiting[i].is_empty() and not host._direct_order(host.chat.text)
	_button("chat_send",Rect2(1131,680,199,66),"開始　Enter" if picking else "返事待ち" if sending else "送信　Enter",MINT if not voice.active and not sending and (picking or not host.chat.text.is_empty()) else PALE,20)
	_button("dictate",Rect2(340,772,237,60),"F4　聞き取りを中止" if voice.active else "F4　音声入力",PINK if voice.active else MINT,20)
	var hint := "F4 で一言聞き取り、Enter で送信。"
	if host.mode in [1,2]: hint += "プレイ中の F6 で連続会話。"
	if enabled: hint="Enter で会話を続ける　／　定型文を送るとプレイ再開"
	if enabled and not talk.offer[i].is_empty() and talk.offset[i]==0: hint="「それお願い」と伝えても、提案した行動を頼めます。"
	if picking: hint="モデルを選んで開始。F5 で指示に戻れます。"
	if not voice.message.is_empty(): hint = voice.message
	_label(hint,607,809,19,WHITE if voice.active else PALE)

func _talk_lines(s: String,x: int,y: int,w: int,sz: int,color: Color,rows: int) -> void:
	var line:=""
	for c in s:
		var limit:=w+sz if c in "、。！？）」" else w
		if jp.get_string_size(line+c,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x>limit:
			if rows==1:
				_label(line.left(-1)+"…",x,y,sz,color)
				return
			_label(line,x,y,sz,color)
			line=""
			y+=sz+8
			rows-=1
		line+=c
	_label(line,x,y,sz,color)

func _talk_panel(i: int,tint: Color) -> void:
	var talk=host.link.talk
	var who: String=talk.NAMES[i]
	_ink_rect(Rect2(302,71,1068,396),Color("416573"),16)
	_ink_rect(Rect2(305,74,1062,390),Color("041525fc"),13)
	_ink_rect(Rect2(338,104,164,330),Color("122638"),10)
	_ink_rect(Rect2(338,104,164,5),tint,2)
	_face(i,Vector2(420,325),154,0,i==1)
	_text(who,Vector2(420,382),25,tint)
	var provider: String=host.link.talk_provider(i)
	if talk.picking==i:
		_label(who+"と自由会話",538,145,31,WHITE)
		var local: bool=provider in ["local","ollama"]
		_label("このPCの Ollama を使います。" if local else "設定中の "+provider+" に会話と場面を送ります。",538,193,22,MINT)
		var msg: String="モデルの追加や外部APIへの自動接続はありません。" if provider=="local" else "送信ごとにステージの回数枠を使います。"+("" if local else "料金がかかる場合があります。")
		_label(msg,538,230,20,PALE)
		if not talk.setup_message.is_empty():
			_talk_lines(talk.setup_message,538,293,783,21,YELLOW,2)
			if not talk.lookup: _button("talk_retry",Rect2(1054,364,276,64),"もう一度確認",MINT)
			return
		var multiple: bool=talk.available.size()>1
		_ink_rect(Rect2(538,262,792,70),Color("112e3c"))
		if multiple:
			_button("talk_prev",Rect2(538,262,68,70),"◀",MINT)
			_button("talk_next",Rect2(1262,262,68,70),"▶",MINT)
		_talk_lines(talk.available[talk.selected],628 if multiple else 562,305,610 if multiple else 728,24,WHITE,1)
		_label("PgUp / PgDn　モデルを選ぶ" if multiple else "発言は直近6往復まで参照します",538,405,19,PALE)
		_button("talk_enable",Rect2(1006,364,324,64),"Enter　会話を始める",MINT,22)
		return
	var n: int=talk.turns[i].size()
	var index: int=n-1-talk.offset[i]
	var pending: bool=not talk.waiting[i].is_empty()
	_talk_lines(host.link.talk_limit(i)+"   /   "+talk.models[i],538,139,546,19,MINT,1)
	if n>1 and not pending:
		_button("talk_prev",Rect2(1110,102,55,48),"◀",PALE,18)
		_text("%d / %d"%[index+1,n],Vector2(1220,126),18,WHITE)
		_button("talk_next",Rect2(1275,102,55,48),"▶",PALE,18)
	draw_line(Vector2(538,167),Vector2(1328,167),OUTLINE,2)
	if pending:
		_talk_lines("あなた　"+talk.waiting[i],538,209,784,21,PALE,2)
		_label(who+"が考えています"+"…".repeat(1+int(page_time*2)%3),538,305,26,tint)
		_label("初回はモデルの読み込みに時間がかかることがあります。",538,411,19,PALE)
	elif n>0:
		var pair: Dictionary=talk.turns[i][index]
		_talk_lines("あなた　"+pair.ask,538,206,784,21,PALE,2)
		_talk_lines(pair.say,538,289,784,24,WHITE,4)
	else:
		_label("何から話そう？",538,241,32,WHITE)
		_label("「最近ハマってることは？」　「ここのヒントだけ教えて」",538,299,22,PALE)
		_label("ゲームを止めたまま、続けて話せます。",538,350,21,PALE)
	if not talk.notice[i].is_empty():
		_talk_lines(talk.notice[i],538,436,784,20,YELLOW,1)
	elif not pending and talk.offset[i]==0 and not talk.offer[i].is_empty():
		var proposal: String=talk.offer_text[i]
		if not proposal.is_empty():
			_button("talk_offer",Rect2(538,395,792,52),"F8　頼む　／　"+proposal.left(29),tint,20)
	elif not pending:
		_label("直近6往復を参照　／　F5 で終了すると会話履歴を消去",538,432,18,PALE)
