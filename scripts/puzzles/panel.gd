extends Control

signal command(key: String)

const Board := preload("res://scripts/puzzles/emergency.gd")
const SCREEN := Rect2(0, 0, 1672, 940)
const BOARD := Rect2(52, 218, 988, 536)
const LOG := Rect2(1060, 218, 560, 536)
const DARK := Color("071321")
const PANEL := Color("0c1d2b")
const FRAME := Color("334c59")
const WHITE := Color("fff4dc")
const LABEL := Color("c4d6dc")
const MUTED := Color("8ba7b4")
const MINT := Color("68edde")
const AMBER := Color("ffcf64")
const PINK := Color("ffaccb")
const RED := Color("ffad91")
const IDS := ["A", "B", "C", "D", "E", "F"]

var _state := {}
var _hits := {}
var _mouse := Vector2(-1, -1)
var _zoom := -1
var _jp := SystemFont.new()
var _mono := SystemFont.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	mouse_exited.connect(_clear_hover)
	_jp.font_names = PackedStringArray([
		"Meiryo", "Yu Gothic UI", "Noto Sans CJK JP", "Noto Sans JP",
		"Nirmala UI", "Noto Sans Devanagari", "Malgun Gothic", "Microsoft YaHei UI", "Sans Serif",
	])
	_jp.font_weight = 600
	_mono.font_names = PackedStringArray(["Cascadia Mono", "Consolas", "Noto Sans Mono", "Monospace"])
	_mono.font_weight = 700


func present(data: Dictionary) -> void:
	if data == _state:
		return
	if data.get("phase", "play") == "won" and _state.get("phase", "play") != "won":
		_zoom = int(data.get("solution", -1))
	_state = data.duplicate(true)
	queue_redraw()


func _clear_hover() -> void:
	_mouse = Vector2(-1, -1)
	queue_redraw()


func _hit(at: Vector2) -> String:
	for key in _hits:
		if _hits[key].has_point(at):
			return key
	return ""


func _get_cursor_shape(at: Vector2) -> CursorShape:
	return CURSOR_POINTING_HAND if _hit(at) != "" else CURSOR_ARROW


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse = event.position
		queue_redraw()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var key := _hit(event.position)
		if key.begins_with("zoom_"):
			var index := key.trim_prefix("zoom_").to_int()
			_zoom = -1 if _zoom == index else index
			queue_redraw()
		elif key == "close_zoom":
			_zoom = -1
			queue_redraw()
		elif key != "":
			command.emit(key)
		accept_event()


func _draw() -> void:
	_hits.clear()
	_backdrop()
	if _state.get("topic",""):
		_quiz()
	else:
		_header()
		_equipment()
		_record()
	_controls()
	if _state.get("reading",false): _explanation()

func _quiz() -> void:
	var topic: String = _state.topic
	_label("ATLAS   /   相棒クイズ",Vector2(54,47),23,MINT)
	if _state.get("single",true):
		for i in Board.TOPICS.size():
			var active: bool = topic==Board.TOPICS[i]
			_button(Board.TOPICS[i],Rect2(350+i*152,23,142,49),Board.LABELS[i],MINT,active,not active,20)
	_navigation()
	_fit(_state.quiz_title,Vector2(52,124),43,1050)
	_fit(_state.question,Vector2(55,182),25,1490,LABEL)
	if _state.mode in ["hybrid","watch"] and _state.get("single",true):
		_label("問題を切り替えると AI に再送信",Vector2(1200,119),18,MUTED)
	_frame(BOARD,PANEL)
	_label("照合資料",Vector2(78,253),24,MINT)
	if _state.translate:
		_button("translate",Rect2(806,232,207,42),"原文を見る   J" if _state.translated else "日本語で読む   J",LABEL,false,true,17)
	var lines: Array = _state.lines
	var row := minf(58.0,450.0/maxi(1,lines.size()))
	for i in lines.size():
		var y := 289+i*row
		if i%2==0: draw_rect(Rect2(68,y,954,row),Color("102735"))
		_fit(lines[i],Vector2(85,y+row/2),mini(24,int(row*.72)),916,WHITE)
	_frame(LOG,PANEL)
	_label("回答候補",Vector2(1086,253),24,MINT)
	var count: int = _state.options.size()
	var spacing := minf(110.0,454.0/count)
	for i in count:
		var box := Rect2(1080,289+i*spacing,520,spacing-9)
		var tint := FRAME
		if _state.solution==i: tint = AMBER
		elif _state.proposed and _state.phase=="play":
			if _state.picks[1-_state.human]==i: tint = AMBER
		elif _state.mode!="watch" and _state.picks[_state.human]==i: tint = _slot_color(_state.human)
		elif _state.mode=="watch" and i in _state.picks: tint = _slot_color(_state.picks.find(i))
		elif box.has_point(_mouse): tint = LABEL
		_frame(box,Color("122734") if tint==FRAME else Color("19384a"),tint,8)
		if _state.phase=="play" and _state.mode!="watch": _hits[IDS[i]]=box
		_center(IDS[i],Rect2(box.position,Vector2(58,box.size.y)),24,AMBER)
		var missed: bool = _state.get("consult",false) and IDS[i] in _state.rejected
		_fit(_state.options[i],box.position+Vector2(68,box.size.y/2),22,387,MUTED if missed else WHITE)
		if missed: _label("はずれ",box.position+Vector2(424,box.size.y/2),19,RED)
		for slot in _visible_slots(_state.mode):
			if _state.proposed and _state.phase=="play" and slot==_state.human: continue
			if _state.picks[slot]==i: _slot_mark(box.position+Vector2(479+slot*21,box.size.y/2),slot,_slot_color(slot))

func _explanation() -> void:
	_hits.clear()
	draw_rect(SCREEN,Color("020914d9"))
	var box := Rect2(276,206,1120,528)
	_frame(box,PANEL,MINT,18)
	var partner := 1-int(_state.human)
	var name := "アテナ" if partner==1 else "ルナ"
	_label(name+"   /   提案の理由",Vector2(330,267),23,_slot_color(partner))
	_label("どうして "+IDS[_state.picks[partner]]+" なの？",Vector2(330,330),39)
	_label("AIの説明には誤りが含まれることがあります",Vector2(330,663),17,MUTED)
	var body: String = _state.explanation
	if _state.explaining: body = name+"が条件を確認しています。閉じても回答は受け取れます。"
	if _state.explanation_error: body = _state.explanation_error
	draw_multiline_string(_jp,Vector2(330,410),body,HORIZONTAL_ALIGNMENT_LEFT,1000,25,7,WHITE,
		TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE)
	if _state.explanation_error:
		_button("explain",Rect2(704,633,290,58),"もう一度聞く（再送信）",MINT,false,true,20)
	_button("close",Rect2(1010,633,330,58),"問題に戻る   ↵",AMBER,true)



func _cut(box: Rect2, color: Color, corner := 8.0) -> void:
	var a := box.position
	var b := box.end
	draw_colored_polygon(PackedVector2Array([
		a + Vector2(corner, 0), Vector2(b.x - corner, a.y), Vector2(b.x, a.y + corner),
		b - Vector2(0, corner), b - Vector2(corner, 0), Vector2(a.x + corner, b.y),
		Vector2(a.x, b.y - corner), a + Vector2(0, corner),
	]), color)


func _frame(box: Rect2, fill: Color, edge := FRAME, corner := 11.0) -> void:
	_cut(box, edge, corner)
	_cut(box.grow(-1), fill, corner - 1)


func _label(value: String, point: Vector2, font_size: int, color := WHITE, font: Font = _jp,
		width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var ascent := (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	draw_string(font, (point + Vector2(0, ascent)).round(), value, align, width, font_size, color)


func _center(value: String, box: Rect2, font_size: int, color := WHITE, font: Font = _jp) -> void:
	_label(value, Vector2(box.position.x, box.get_center().y), font_size, color, font,
		box.size.x, HORIZONTAL_ALIGNMENT_CENTER)


func _fit(value: String, point: Vector2, font_size: int, width: float, color := WHITE) -> void:
	while font_size > 13 and _jp.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
		font_size -= 1
	_label(value, point, font_size, color, _jp, width)


func _backdrop() -> void:
	draw_rect(SCREEN, DARK)
	for x in range(24, 1672, 32):
		draw_line(Vector2(x, 0), Vector2(x, 940), Color("19304255"))
	for y in range(10, 940, 32):
		draw_line(Vector2(0, y), Vector2(1672, y), Color("19304255"))
	draw_rect(Rect2(0, 0, 1672, 78), Color("091724"))
	draw_rect(Rect2(0, 898, 1672, 42), Color("091724"))
	draw_rect(Rect2(0, 0, 1672, 4), Color("354e60"))
	draw_rect(Rect2(52, 0, 282, 4), AMBER)
	for x in range(15, 40, 10):
		draw_line(Vector2(x, 890), Vector2(x + 8, 880), Color("446378"), 2)
	for x in range(1630, 1660, 10):
		draw_line(Vector2(x, 890), Vector2(x + 8, 880), Color("446378"), 2)


func _navigation() -> void:
	_label(_state.get("progress",""),Vector2(375,43),21,MINT)
	if _state.get("progress","") and _state.phase!="won":
		_button("skip",Rect2(1000,23,190,47),"スキップ",LABEL,false,true,18)
	if _state.get("story_set",false) and _state.mode!="watch":
		_button("adventure",Rect2(1210,23,202,47),"冒険へ戻る",LABEL,false,true,18)
	elif _state.get("single",false):
		_button("refresh",Rect2(1230,23,190,47),"別の問題へ",AMBER,false,true,19)
	_button("exit",Rect2(1440,23,180,47),_state.get("back_label","タイトルへ"),LABEL,false,true,19)

func _header() -> void:
	_cut(Rect2(52, 23, 41, 35), AMBER, 5)
	draw_colored_polygon(PackedVector2Array([
		Vector2(75, 27), Vector2(63, 42), Vector2(72, 42), Vector2(69, 54),
		Vector2(83, 37), Vector2(74, 37),
	]), DARK)
	_label("ATLAS  /  電源保守", Vector2(107, 41), 20, LABEL)
	draw_line(Vector2(52, 77), Vector2(1620, 77), FRAME, 1)
	_label("非常電源を復旧せよ", Vector2(52, 123), 51)
	_label("記録の条件を満たし、配線がつながった1台を選ぶ。", Vector2(55, 184), 25, LABEL)
	_navigation()

	var mode: String = _state.get("mode", "solo")
	var mode_labels := {"solo": "ひとりで点検", "pair": "ふたりで点検", "hybrid": "相棒と点検", "watch": "AI同士の点検"}
	var tag := Rect2(1468, 150, 152, 39)
	_frame(tag, Color("132635"), Color("46616e"), 7)
	_center(mode_labels.get(mode, ""), tag, 17, LABEL)


func _equipment() -> void:
	_frame(BOARD, PANEL)
	_label("予備電源", Vector2(72, 248), 24)
	_label("A—F", Vector2(200, 248), 18, MUTED, _mono)
	var mode: String = _state.get("mode", "solo")
	var viewing := mode == "watch"
	var cells: Array = _state.get("cells", [])
	for index in min(6, cells.size()):
		var box := Rect2(72 + (index % 3) * 319, 277 + int(index / 3.0) * 224, 310, 209)
		_module(box, index, cells[index], viewing)
	var instruction := "虫眼鏡で配線を拡大"
	if mode == "pair":
		instruction = "P1は本体をクリックして選択   /   " + instruction
	elif not viewing:
		instruction = "本体をクリックして選択   /   " + instruction
	_label(instruction, Vector2(73, 732), 16, MUTED)


func _module(box: Rect2, index: int, cell: Dictionary, viewing: bool) -> void:
	var id: String = IDS[index]
	var phase: String = _state.get("phase", "play")
	var open := phase == "play" and not viewing
	var power: bool = phase == "won" and _state.get("solution", -1) == index
	var zoom_rect := Rect2(box.end.x - 53, box.position.y + 12, 38, 38)
	_hits["zoom_" + str(index)] = zoom_rect
	if open:
		_hits[id] = box

	var hovered := open and box.has_point(_mouse) and not zoom_rect.has_point(_mouse)
	var edge := AMBER if power else Color("76999e") if hovered else FRAME
	_frame(box, Color("172a38") if hovered or power else Color("102332"), edge, 9)
	draw_line(box.position + Vector2(10, 1), box.position + Vector2(91, 1), edge, 2)
	var id_box := Rect2(box.position + Vector2(15, 13), Vector2(43, 39))
	_cut(id_box, AMBER if power else Color("243d4b"), 5)
	_center(id, id_box, 29, DARK if power else WHITE, _mono)
	for slot in 3:
		var vent := box.position + Vector2(77, 22 + slot * 7)
		draw_line(vent + Vector2.DOWN, vent + Vector2(78, 1), Color("34505e"), 2)
		draw_line(vent, vent + Vector2.RIGHT * 78, Color("061421"), 2)
	_icon_button(zoom_rect, _zoom == index, false)

	var meter := Rect2(box.position + Vector2(15, 63), Vector2(280, 43))
	_cut(meter, Color("071724"), 5)
	draw_line(meter.position + Vector2(138, 7), meter.position + Vector2(138, 36), FRAME)
	_label("%d V" % cell.get("v", 0), meter.position + Vector2(22, 22), 26, WHITE, _mono)
	_label("%d A" % cell.get("amps", 0), meter.position + Vector2(158, 22), 26, WHITE, _mono)

	var connected: bool = cell.get("ok", false)
	_wire(box.position + Vector2(15, 113), 1.0, connected, power, index)
	var picks: Array = _state.get("picks", [-1, -1])
	var mode: String = _state.get("mode", "solo")
	var indicator := box.position + Vector2(25, 191)
	if _state.get("consult",false) and id in _state.rejected:
		_label("はずれ", box.position + Vector2(236, 190), 18, RED)
	if power:
		_label("送電中", box.position + Vector2(17, 190), 16, AMBER)
	elif viewing:
		_label("接続あり" if connected else "断線あり", box.position + Vector2(17, 190), 16, LABEL)
		indicator.x += 95
	for slot in _visible_slots(mode):
		if picks[slot] == index and not power:
			_slot_mark(indicator, slot, _slot_color(slot))
			_label(_slot_name(mode, slot), indicator + Vector2(13, -1), 16, _slot_color(slot))
			indicator.x += 86


func _wire(origin: Vector2, scale: float, connected: bool, power: bool, variant: int) -> void:
	draw_set_transform(origin, 0.0, Vector2.ONE * scale)
	_cut(Rect2(0, 0, 280, 62), Color("050f19"), 6)
	draw_line(Vector2(8, 8), Vector2(272, 8), Color("2c424b"), 1)
	for x in range(22, 260, 12):
		draw_line(Vector2(x, 13), Vector2(x, 51), Color("253842"), 1)
	for y in [17, 31, 45]:
		draw_line(Vector2(11, y), Vector2(268, y), Color("1a2e37"), 1)
	var bend := 21.0 if variant % 2 == 0 else 40.0
	var left := PackedVector2Array([
		Vector2(29, 31), Vector2(67, 31), Vector2(78, bend), Vector2(129, bend),
	])
	var right := PackedVector2Array([
		Vector2(151, bend), Vector2(199, bend), Vector2(210, 31), Vector2(251, 31),
	])
	var wire_color := AMBER if power else Color("a0beb8")
	_trace(left, wire_color, power)
	_trace(right, wire_color, power)
	if connected:
		_trace(PackedVector2Array([left[-1], right[0]]), wire_color, power)
	else:
		for tip in [left[-1], right[0]]:
			draw_line(tip - Vector2(0, 4), tip + Vector2(0, 4), Color("edd0a0"), 2, true)
	_terminal(Vector2(29, 31), false, power)
	_terminal(Vector2(251, 31), true, power)
	draw_set_transform(Vector2.ZERO)


func _trace(points: PackedVector2Array, color: Color, powered: bool) -> void:
	if powered:
		draw_polyline(points, Color(AMBER, 0.24), 15, true)
	draw_polyline(points, Color("1b3b3b"), 9, true)
	draw_polyline(points, color, 4, true)


func _terminal(at: Vector2, round_socket: bool, power: bool) -> void:
	var rim := AMBER if power else Color("8aa3ab")
	if round_socket:
		draw_circle(at, 12, Color("253a46"), true, -1, true)
		draw_circle(at, 9, rim, false, 2, true)
		draw_circle(at, 3, Color("071119"), true, -1, true)
	else:
		_cut(Rect2(at - Vector2(12, 12), Vector2(24, 24)), Color("253a46"), 3)
		draw_rect(Rect2(at - Vector2(8, 8), Vector2(16, 16)), rim, false, 2)
		draw_rect(Rect2(at - Vector2(3, 3), Vector2(6, 6)), Color("071119"))


func _record() -> void:
	_frame(LOG, PANEL)
	_label("点検記録", Vector2(1080, 248), 24)
	if _state.get("translate",false):
		_button("translate", Rect2(1415,227,184,35), "原文を見る   J" if _state.translated else "日本語で読む   J", LABEL, false, true, 17)
	draw_line(Vector2(1080, 270), Vector2(1600, 270), FRAME)
	var lines: Array = _state.get("lines", [])
	var solved: bool = _state.get("phase", "") == "won"
	for index in lines.size():
		var y := 295 + index * 42
		draw_line(Vector2(1082, y + 19), Vector2(1597, y + 19), Color("2b4352"))
		var marker := AMBER if solved else MINT
		_cut(Rect2(1085, y - 4, 8, 8), marker, 2)
		_fit(str(lines[index]), Vector2(1106, y), 22, 487, WHITE if solved else LABEL)
	draw_line(Vector2(1080, 515), Vector2(1600, 515), FRAME)
	var cells: Array = _state.get("cells", [])
	if _zoom >= 0 and _zoom < cells.size():
		_zoom_record(cells[_zoom], solved and _state.get("solution", -1) == _zoom)
	else:
		_label("配線の見方", Vector2(1080, 545), 21)
		_wire(Vector2(1080, 578), 0.88, true, false, 0)
		_wire(Vector2(1353, 578), 0.88, false, false, 0)
		_label("両端がつながっている", Vector2(1084, 650), 18, LABEL)
		_label("途中で途切れている", Vector2(1357, 650), 18, LABEL)
		_label("虫眼鏡を押すと、ここに配線を拡大表示します。", Vector2(1080, 711), 17, MUTED)


func _zoom_record(cell: Dictionary, power: bool) -> void:
	_label("予備電源 %s の配線" % IDS[_zoom], Vector2(1080, 547), 22, AMBER if power else WHITE)
	var close := Rect2(1562, 528, 38, 38)
	_hits["close_zoom"] = close
	_icon_button(close, false, true)
	_wire(Vector2(1080, 580), 1.855, cell.get("ok", false), power, _zoom)
	_label("%d V     %d A" % [cell.get("v", 0), cell.get("amps", 0)], Vector2(1080, 720), 20, LABEL, _mono)
	if power:
		_label("両端がつながっている", Vector2(1374, 716), 19, AMBER)


func _icon_button(box: Rect2, active: bool, close: bool) -> void:
	var hot := box.has_point(_mouse)
	var color := MINT if active or hot else LABEL
	_frame(box, Color("234656") if active or hot else Color("132835"), color if hot or active else FRAME, 5)
	var center := box.get_center()
	if close:
		draw_line(center - Vector2(7, 7), center + Vector2(7, 7), color, 2, true)
		draw_line(center - Vector2(7, -7), center + Vector2(7, -7), color, 2, true)
	else:
		var lens := center - Vector2(2, 2)
		draw_circle(lens, 7, color, false, 2, true)
		draw_line(lens + Vector2(5, 5), lens + Vector2(11, 11), color, 2, true)


func _slot_name(mode: String, slot: int) -> String:
	if mode == "solo":
		return "あなた"
	if mode == "hybrid":
		return "あなた" if slot == _state.get("human", 0) else "相棒"
	return "P%d" % (slot + 1)


func _slot_color(slot: int) -> Color:
	return MINT if slot == 0 else PINK


func _visible_slots(mode: String) -> Array:
	return [int(_state.get("human", 0))] if mode == "solo" else [0, 1]


func _slot_mark(at: Vector2, slot: int, color: Color) -> void:
	if slot == 0:
		draw_circle(at, 5, color, true, -1, true)
	else:
		draw_colored_polygon(PackedVector2Array([
			at + Vector2.UP * 6, at + Vector2.RIGHT * 6, at + Vector2.DOWN * 6, at + Vector2.LEFT * 6,
		]), color)


func _controls() -> void:
	if _state.get("consult",false):
		_label("Esc 戻る     /     S長押しでスキップ", Vector2(1146, 921), 17, MUTED, _jp, 474, HORIZONTAL_ALIGNMENT_RIGHT)
		return
	var mode: String = _state.get("mode", "solo")
	var phase: String = _state.get("phase", "play")
	var wait: int = _state.get("wait", 0)
	var reason: String = _state.get("reason", "")
	var message: String = _state.get("message", "")
	var banner := Rect2(52, 769, 1568, 43)
	var feedback := MINT
	if phase == "wrong":
		feedback = RED
	elif phase == "won":
		feedback = AMBER
	_frame(banner, Color("101f2b").lerp(feedback, 0.055), Color("39515f"), 8)
	draw_rect(Rect2(53, 779, 3, 24), feedback)
	var status := "回答を選択" if mode != "watch" else "AIが思考中"
	if _state.proposed: status = "相棒の提案"
	if phase == "wrong":
		status = "もう一度" if _state.topic else "送電できません"
	elif phase == "won":
		status = "正解" if _state.topic else "送電を復旧"
	elif mode == "watch" and wait > 0:
		status = "回答公開まで %d 秒" % wait
	_label(status, Vector2(72, 790), 20, feedback)
	var notice := reason if phase != "play" and not reason.is_empty() else message
	if message.begins_with("スキップ中"):
		notice = message
	_fit(notice, Vector2(315, 790), 21, 1270, WHITE)
	var slots := _visible_slots(mode) if not _state.coach else []
	for slot in slots:
		_slot_status(slot, mode, slots.find(slot))

	if phase!="play" and _state.proposed:
		_button("explain",Rect2(985,828,330,55),"解説を見る   H" if _state.explanation or _state.explaining else "提案の理由を聞く   H",MINT,false,true,19)
	if phase == "wrong":
		_button("confirm", Rect2(1330, 828, 290, 55), "再挑戦   ↵", AMBER, true)
	elif phase == "won":
		_button("confirm", Rect2(1330, 828, 290, 55), _state.get("next_label","次へ")+"   ↵", AMBER, true)
	elif mode == "pair":
		var locked: Array = _state.get("locked", [false, false])
		_button("confirm", Rect2(1330, 828, 290, 55), "P1 決定を解除   E" if locked[0]
			else "P1 決定   E", AMBER, true)
	elif mode != "watch":
		if _state.get("proposed",false):
			_button("explain",Rect2(552,828,282,55),"解説を見る   H" if _state.explanation or _state.explaining else "解説を聞く   H",MINT,true,true,20)
			_button("trust",Rect2(851,828,334,55),"相棒の答えで決定   ↵",AMBER,true,true,21)
			_button("think",Rect2(292,828,241,55),"自分で考える   C",LABEL,false,true,19)
		elif _state.get("coach",false):
			if _state.thinking and _state.ready[1-_state.human]: _button("ask",Rect2(1000,828,316,55),"提案をもう一度見る   T",MINT,false,true,19)
		elif mode == "hybrid":
			var asked: bool = _state.get("asked", false)
			var more: bool = _state.get("can_reveal",false)
			var label := "相棒に聞く   T" if not asked else "提案を表示   T" if more else "相棒に確認済み"
			_button("ask", Rect2(1054, 828, 260, 55), label, MINT, false, not asked or more, 19)
		if not _state.proposed: _button("confirm", Rect2(1330, 828, 290, 55), "この答えで決定   ↵" if _state.topic or _state.coach else "送電する   ↵", AMBER, true)

	var shortcuts := "矢印キーで選択・Enter 決定     /     A D 選択・E 決定"
	if mode == "pair":
		shortcuts = "P1  A D 選択・E 決定      P2  矢印キーで選択・Enter 決定"
	elif mode == "watch":
		shortcuts = ""
	if phase != "play":
		shortcuts = "Enter で再挑戦" if phase == "wrong" else "Enter で次へ"
	if phase=="play" and _state.proposed:
		shortcuts = "選択肢を押すと自分で回答できます。解説は初回のみAIに問い合わせます。"
	_label(shortcuts, Vector2(52, 921), 17, MUTED)
	_label("Esc 戻る     /     S長押しでスキップ", Vector2(1146, 921), 17, MUTED, _jp,
		474, HORIZONTAL_ALIGNMENT_RIGHT)


func _slot_status(slot: int, mode: String, column: int) -> void:
	var picks: Array = _state.get("picks", [-1, -1])
	var locked: Array = _state.get("locked", [false, false])
	var ready: Array = _state.get("ready", [false, false])
	var tint := _slot_color(slot)
	var box := Rect2(52 + 244 * column, 828, 230, 55)
	_frame(box, Color("111f2d"))
	_slot_mark(box.position + Vector2(18, 28), slot, tint)
	_label(_slot_name(mode, slot), box.position + Vector2(32, 28), 18, tint)
	var status := "考え中"
	if picks[slot] >= 0:
		status = "%s   %s" % [IDS[picks[slot]], "決定済み" if locked[slot] else "選択中"]
	elif ready[slot]:
		status = "回答あり"
	if _state.coach and slot!=_state.human and picks[slot]>=0: status = IDS[picks[slot]]+"   提案"
	_label(status, box.position + Vector2(93, 28), 18, LABEL, _jp, 121, HORIZONTAL_ALIGNMENT_RIGHT)


func _button(key: String, box: Rect2, title: String, color: Color, filled: bool,
		enabled := true, font_size := 22) -> void:
	var hover := enabled and box.has_point(_mouse)
	var tint := color if enabled or filled else MUTED
	if enabled:
		_hits[key] = box
	if filled:
		_cut(box, tint.lightened(0.22) if hover else tint)
		_center(title, box, font_size, DARK)
	else:
		_frame(box, Color("254253") if hover else Color("112634"), tint if hover else FRAME, 7)
		_center(title, box, font_size, tint)
