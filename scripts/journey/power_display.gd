extends RefCounted
## The board belongs to the game world. Keep it visible with guides hidden,
## at either camera zoom, and on the recorded-input playback path.
const DARK := Color("071826")
const RIM := Color("4c6c7b")
const COOL := Color("64ecf9")
const WARM := Color("ffcd51")
const HEAT := Color("ff9160")
const GREEN := Color("80ffc3")

static func paint(h,game,consulting := false) -> void:
	var gate = game.power_gate
	var body := Rect2(211,112,1250,304)
	var live: bool = gate.finish>0
	h._ink_rect(body.grow(6),Color("040c17"),18)
	h._ink_rect(body.grow(3),GREEN if live else RIM,16)
	h._ink_rect(body,Color("081b29"),14)
	h._ink_rect(Rect2(218,119,1236,50),Color("142f40"),9)
	for x in [234,1438]:
		for y in [141,386]:
			var p := Vector2(x,y)
			h.draw_circle(p,7,DARK)
			h.draw_circle(p,4,RIM)
			h.draw_line(p+Vector2(-2,2),p+Vector2(2,-2),DARK,2)
	h._text("配電盤　／　%s"%("放熱制御" if gate.board.limit else "分岐制御"),Vector2(404,143),23,h.WHITE)
	h._text("一人一つずつ選択",Vector2(836,143),20,h.PALE)
	if gate.board.limit:
		h._text("熱の合計　%d 以下"%gate.board.limit,Vector2(1258,143),24,HEAT)
	else:
		h._text("時間制限なし",Vector2(1258,143),20,h.PALE)
	for i in 2:
		_bank(h,game,i,consulting)
	_meter(h,gate)
	h.draw_line(Vector2(260,354),Vector2(1412,354),RIM,1)
	var note: String = gate.feedback
	if game.unassisted_watch():
		note = "送電完了" if live else "条件が合いません" if gate.error else "二人の入力を待っています"
	elif note.is_empty():
		if consulting:
			note = "渡りたい道を伝えると、相棒が二人の電圧を計算します"
		elif not game.is_auto(0) and not game.is_auto(1):
			note = "二人で電圧を合わせよう　・　決定後も左右で選び直せます"
		elif game.mode==3: note = "二人の電圧を計算中"
		else: note = "先に電源を選ぼう　・　T で相棒にルートを相談できます"
	h._text(note,Vector2(836,384),23,HEAT if gate.error else GREEN if live else h.WHITE)

static func _bank(h,game,i: int,consulting: bool) -> void:
	var gate = game.power_gate
	var x := 485.0 if i==0 else 1187.0
	var tint := WARM if i==0 else COOL
	var lock: bool = gate.locked[i]
	var actor := "ルナ" if i==0 else "アテナ"
	h.draw_rect(Rect2(x-215,181,6,23),tint)
	h._text(actor,Vector2(x-155,192),23,tint)
	var control := "A D　選択　　E　決定" if i==0 else "← →　選択　 Enter　決定"
	if not Input.get_connected_joypads().is_empty(): control = "左右　選択　　X　決定"
	if game.is_auto(i): control = "相棒" if game.mode!=3 else "自動操作"
	if consulting: control = "相棒" if game.is_auto(i) else "あなた"
	if game.host and game.host.library.playing: control = "再生中"
	if lock: control = "%d V　決定"%gate.volts(i)
	h._text(control,Vector2(x+85,192),19,GREEN if lock else h.PALE)
	var values: Array = gate.board.volts[i]
	var width := 444.0/values.size()
	for j in values.size():
		var center := Vector2(x+(j-(values.size()-1)*0.5)*width,256)
		var on: bool = gate.selected[i]==j
		var c := GREEN if on and lock else tint
		var box := Rect2(center-Vector2(width*0.5-6,42),Vector2(width-12,84))
		h._ink_rect(box.grow(2 if on else 0),c if on else RIM,7)
		h._ink_rect(box.grow(-2),DARK.lerp(c,0.16) if on else Color("102636"),6)
		if on:
			h.draw_rect(Rect2(center.x-27,212,54,5),c)
			h.draw_colored_polygon(PackedVector2Array([center+Vector2(-8,43),center+Vector2(8,43),center+Vector2(0,50)]),c)
		var y := 244.0 if gate.board.limit else 256.0
		h._text("%d V"%values[j],Vector2(center.x,y),29,c if on else h.WHITE)
		if gate.board.limit:
			h._text("熱",center+Vector2(-26,20),16,HEAT)
			for k in 3:
				h.draw_rect(Rect2(center.x-10+k*13,center.y+15,10,11),HEAT if k<gate.board.heat[i][j] else RIM)
	var rule := "ルナが高い　▲ 上の固定足場" if i==0 else "アテナが高い　▼ 下の揺れる足場 ＋1秒"
	if not game.unassisted_watch(): h._text(rule,Vector2(x,328),20,tint)

static func _meter(h,gate) -> void:
	var c := Vector2(836,258)
	h.draw_circle(c,82,Color("03111c"))
	h.draw_arc(c,81,0,TAU,84,RIM,3,true)
	for i in 2:
		var tint := WARM if i==0 else COOL
		for j in 12:
			var angle := PI/2.0+(i*12+j+0.5)*PI/12
			var v := Vector2.from_angle(angle)
			h.draw_line(c+v*66,c+v*75,tint if gate.locked[i] else tint.darkened(0.45),5,true)
	h._text("目標",c+Vector2(0,-26),19,h.PALE)
	h._text("%d V"%gate.board.target,c+Vector2(0,13),35,h.WHITE)
