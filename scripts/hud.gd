extends Control

const Rules := preload("res://scripts/basic_rules.gd")
const INK := Color("061623")
const SURFACE := Color("092332")
const WHITE := Color("fff4dc")
const PALE := Color("cbdee5")
const MINT := Color("5af5ed")
const PINK := Color("ffa3c7")
const YELLOW := Color("ffca3c")
const GLASS := Color(0.014,0.060,0.112,0.90)
const CAP := Color("284351")
const DISPLAY := {
	"X": [17,17,10,4,10,17,17],
	"S": [31,16,16,31,1,1,31], "T": [31,4,4,4,4,4,4], "A": [14,17,17,31,17,17,17],
	"G": [15,16,16,23,17,17,15], "E": [31,16,16,30,16,16,31], " ": [0,0,0,0,0,0,0],
	"L": [16,16,16,16,16,16,31], "I": [14,4,4,4,4,4,14], "N": [17,25,25,21,19,19,17],
	"K": [17,18,20,24,20,18,17], "B": [30,17,17,30,17,17,30], "O": [14,17,17,17,17,17,14],
	"1":[4,12,4,4,4,4,14], "2":[30,1,1,14,16,16,31], "3":[30,1,1,14,1,1,30],
	"4":[18,18,18,31,2,2,2], "5":[31,16,16,30,1,1,30], "6":[14,16,16,30,17,17,14],
	"7":[31,1,2,4,8,8,8], "9":[14,17,17,15,1,1,14], "0": [14,17,19,21,25,17,14], "8": [14,17,17,14,17,17,14]
}
@onready var game = get_parent().get_parent()
var jp := SystemFont.new()
var regions := {}
var mouse := Vector2(-100,-100)
var toast := ""
var toast_time := 0.0
var reply_text := ""
var reply_actor := 0
var reply_left := 0.0
var celebration := 0.0
var focus_key := ""

const Data := preload("res://scripts/chapters.gd")
const Route := preload("res://scripts/journey/route.gd")
const PowerDisplay := preload("res://scripts/journey/power_display.gd")

func _has_power_gate() -> bool:
	return "power_gate" in game and game.power_gate!=null

func _in_journey() -> bool:
	return game.host != null and "journey" in game.host and game.host.journey.active

func _room_name() -> String:
	if _in_journey():
		var n := Route.level_of(game.stage)
		return Route.label(n)+"    "+Route.title(n)+Route.section(game.stage)
	return Data.label(game.stage)+"　 "+Data.ROOMS[game.stage].title

func navigate(key: int, default_key: String) -> bool:
	var keys := regions.keys()
	if keys.is_empty():
		return false
	if key in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN]:
		var step := 1 if key in [KEY_DOWN,KEY_RIGHT] else -1
		if key in [KEY_UP,KEY_DOWN]:
			if keys.has("j1"): step *= 4
			elif keys.has("j13"): step *= 3
			elif keys.has("s1"): step *= 5
			elif keys.has("s23"): step *= 2
			elif keys.has("memory_1") or keys.has("memory_23") or keys.has("memory_17") or keys.has("s17"): step *= 3
			elif keys.any(func(item): return item.begins_with("view_")): step *= 2
		if focus_key not in keys:
			focus_key = default_key if default_key in keys else keys[0]
		else:
			focus_key = keys[posmod(keys.find(focus_key)+step,keys.size())]
		return true
	if key in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:
		game.command(focus_key if focus_key in keys else default_key if default_key in keys else keys[0])
		return true
	return false

func clear_focus() -> void:
	focus_key = ""
	toast_time = 0

func pad_press(code: int) -> void:
	var keys := regions.keys()
	if keys.is_empty():
		return
	if code == JOY_BUTTON_B and game.ui_paused:
		game.command("pause")
	elif code == JOY_BUTTON_A:
		if focus_key in keys:
			game.command(focus_key)
		else:
			game.command("pause" if game.ui_paused else "next" if game.host != null else "restart")
	elif code in [JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN,JOY_BUTTON_DPAD_RIGHT]:
		var step := 1 if code in [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT] else -1
		focus_key = keys[posmod(keys.find(focus_key) + step, keys.size())]

func _ready() -> void:
	jp.font_names = PackedStringArray(["Meiryo", "Yu Gothic UI", "Noto Sans CJK JP", "Noto Sans JP", "BIZ UDGothic", "Sans Serif"])
	jp.font_weight = 700
	jp.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	mouse_filter = Control.MOUSE_FILTER_STOP

func _process(dt: float) -> void:
	mouse = get_local_mouse_position()
	toast_time = maxf(0,toast_time-dt)
	if reply_left>0 and not game.ui_paused:
		reply_left=maxf(0,reply_left-dt)
	celebration = minf(celebration+dt,1.0) if game.cleared else 0.0
	queue_redraw()

func _hit(pos: Vector2) -> String:
	for key in regions:
		if regions[key].has_point(pos):
			return key
	return ""

func _get_cursor_shape(pos: Vector2) -> CursorShape:
	return CURSOR_POINTING_HAND if not _hit(pos).is_empty() else CURSOR_ARROW

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		focus_key = ""
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var key := _hit(event.position)
		if key != "":
			game.command(key)
			accept_event()

func notify(txt: String, system_notice := false) -> void:
	# Room notifications can include solution steps on failed interactions.
	if not system_notice and game and game.unassisted_watch(): return
	toast = txt
	toast_time = 1.6

func _ink_rect(box: Rect2, color: Color, cut := 6.0) -> void:
	var a := box.position
	var b := box.end
	draw_colored_polygon(PackedVector2Array([
		Vector2(a.x+cut,a.y),Vector2(b.x-cut,a.y),Vector2(b.x,a.y+cut),
		Vector2(b.x,b.y-cut),Vector2(b.x-cut,b.y),Vector2(a.x+cut,b.y),
		Vector2(a.x,b.y-cut),Vector2(a.x,a.y+cut)]),color)

func _text(txt: String, midpoint: Vector2, font_size := 22, color := WHITE) -> void:
	var width := jp.get_string_size(txt,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
	var dy := (jp.get_ascent(font_size) - jp.get_descent(font_size)) * 0.5
	draw_string(jp, (midpoint + Vector2(-width/2,dy)).round(), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func _display(txt: String, start: Vector2) -> void:
	var x := start.x
	for letter in txt:
		var grid: Array = DISPLAY[letter]
		for row in 7:
			for col in 5:
				if grid[row] & (1 << (4-col)):
					draw_rect(Rect2(x+col*3,start.y+row*3,3.95,3.95),INK)
		x += 18 if letter != " " else 10

func _button(key: String, rect: Rect2, title: String, accent := WHITE, font_size := 21) -> void:
	regions[key] = rect
	var hover := focus_key == key if focus_key != "" else rect.has_point(mouse)
	_ink_rect(rect, accent if hover else Color("355563"))
	_ink_rect(rect.grow(-2),Color("163e4b") if hover else GLASS,5)
	_text(title,rect.get_center(),font_size,accent)

func _key(text: String, x: float, y: float, w := 34.0, accent := WHITE) -> void:
	_ink_rect(Rect2(x-w/2,y-17,w,36),Color("486273"),4)
	_ink_rect(Rect2(x-w/2+1,y-16,w-2,31),CAP,3)
	_text(text,Vector2(x,y-1),19,accent)

func _header() -> void:
	draw_colored_polygon(PackedVector2Array([Vector2(0,0),Vector2(554,0),Vector2(512,70),Vector2(0,70)]),GLASS)
	_ink_rect(Rect2(22,16,162,41),YELLOW,7)
	for x in [185,196]:
		draw_colored_polygon(PackedVector2Array([Vector2(x,57), Vector2(x+7,57),Vector2(x+25,38),Vector2(x+21,33)]), YELLOW)
	var n := Route.level_of(game.stage)
	if _in_journey():
		_text(Route.label(n),Vector2(103,36),25,INK)
	elif game.stage >= Data.FIRST_FOUNDRY:
		_text(Data.label(game.stage),Vector2(103,36),27,Color("091422"))
	elif game.stage == Data.FINAL_RELAY:
		_display(Data.label(game.stage),Vector2(69,26))
	elif game.stage >= Data.FIRST_RELAY:
		_display(Data.label(game.stage),Vector2(35,26))
	elif game.stage >= Data.FIRST_EX:
		_display(Data.label(game.stage),Vector2(63,26))
	else:
		_display("STAGE %02d" % Data.number(game.stage),Vector2(37,26))
	var title: String = Data.ROOMS[Route.scenery(game.stage)].title
	if _in_journey():
		draw_string(jp,Vector2(222,46),Route.title(n),HORIZONTAL_ALIGNMENT_LEFT,-1,26,WHITE)
		_text(Route.section(game.stage).strip_edges(), Vector2(486,36),18,MINT)
	else:
		draw_string(jp,Vector2(223,49),title,HORIZONTAL_ALIGNMENT_LEFT,-1,34,WHITE)
	if not _in_journey() and game.stage in [10,11]:
		_text("前半" if game.stage==10 else "後半", Vector2(483,36),19,MINT)
	var signal_tint := YELLOW if game.signal_found else Color("8ec6d3")
	_ink_rect(Rect2(1430,12,142,52),GLASS)
	var diamond := Vector2(1459,38)
	draw_polyline(PackedVector2Array([diamond+Vector2.UP*13,diamond+Vector2.RIGHT*11,diamond+Vector2.DOWN*13,diamond+Vector2.LEFT*11,diamond+Vector2.UP*13]),signal_tint,3)
	if game.signal_found:
		draw_circle(diamond,4,YELLOW)
	var clock: float = game.play_time
	if _in_journey() and not game.host.library.playing: clock += game.host.journey.carried_time
	_text("%d:%02d" % [int(clock/60),int(clock)%60],Vector2(1524,38),24,WHITE)
	var pause_rect := Rect2(1594,10,64,60)
	regions["pause"] = pause_rect
	_ink_rect(pause_rect,CAP if pause_rect.has_point(mouse) else GLASS,9)
	for x in [1611,1631]:
		_ink_rect(Rect2(x,23,11,34),WHITE,2)
	if pause_rect.has_point(mouse):
		_tag("Esc　メニュー",Vector2(1558,106),WHITE)
	if game.muted:
		_text("消音",Vector2(1388,40),18,PALE)

func _action_cue() -> void:
	# Keep the action readable in stream captures even with guides or speech off.
	var row := 0
	for i in 2:
		for pulse in game.effects.pulses:
			if pulse.who != i:
				continue
			var color := YELLOW if i == 0 else MINT
			var move_in := smoothstep(0.0,0.09,pulse.age)
			var move_out := 0.0 if pulse.hold else smoothstep(1.08,1.25,pulse.age)
			var y := 103.0+row*54.0
			if game.players[0].form and game.players[0].form_clock < 1.62:
				y += 138.0
			var x := roundf((move_in-move_out-1.0)*302.0)
			var delta := Vector2(x,y)
			draw_set_transform(delta)
			var panel := PackedVector2Array([Vector2(0,-23),Vector2(290,-23),Vector2(264,23),Vector2(0,23)])
			draw_colored_polygon(panel,GLASS)
			draw_line(panel[1],panel[2],color,5)
			draw_rect(Rect2(19,-15,5,30),color)
			_text("LUNA" if i==0 else "ATHENA",Vector2(80,0),19,color)
			var action := "送電中" if pulse.hold else "放電" if i==0 else "ハッキング"
			_text(action,Vector2(194,0),21,WHITE)
			draw_set_transform(Vector2.ZERO)
			row += 1
			break

func _form_intro() -> void:
	for i in 2:
		var actor = game.players[i]
		if not actor.visible or not actor.form or actor.form_clock > 1.62:
			continue
		var t: float = actor.form_clock
		var x := 0.0 if i == 0 else 1250.0
		var amount := smoothstep(0,0.14,t) * (1.0 - smoothstep(1.38,1.62,t))
		var base := Vector2(x + (amount-1.0)*(435 if i==0 else -435), 147).round()
		var color := YELLOW if i == 0 else PINK
		draw_set_transform(base)
		var wedge := PackedVector2Array([Vector2(0,-40),Vector2(423,-40),Vector2(375,41),Vector2(0,41)])
		if i == 1:
			for j in wedge.size():
				wedge[j].x = 422-wedge[j].x
		draw_colored_polygon(wedge, Color("061120ee"))
		draw_line(wedge[0],wedge[1],color,3)
		draw_line(wedge[1],wedge[2],color,8)
		draw_line(wedge[2],wedge[3],color,2)
		var xpos := 244 if i==0 else 171
		_text("L U N A" if i==0 else "A T H E N A",Vector2(xpos,-16),16,color)
		_text("つぎはぎムーン" if i==0 else "白フクロウに変身",Vector2(xpos,13),27,WHITE)
		if i == 0:
			draw_texture_rect_region(game.Partner.MOON, Rect2(22,-64,95,128), game.Partner.MOON_CELLS[0])
		else:
			game.Partner.draw_owl(self,Vector2(347,0),108)
		draw_set_transform(Vector2.ZERO)

func _tag(title: String, at: Vector2, color: Color) -> void:
	var w := jp.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,21).x + 32
	var box := Rect2(at.x-w/2,at.y-21,w,42)
	_ink_rect(box.grow(2),Color(INK,0.86))
	_ink_rect(box,color)
	_ink_rect(box.grow(-2),GLASS,5)
	_text(title,at,21,color)

func _bubble() -> void:
	var actor = game.players[game.speaker]
	if not actor.visible or game.message_left <= 0:
		return
	var pos: Vector2 = game.get_canvas_transform() * actor.position
	var above := (57 if game.speaker==0 else 76) if actor.form else 103
	if game.stage >= Data.FIRST_RELAY and game.stage <= Data.FINAL_RELAY and game.phase != "exit" and game.link_age < 0:
		for panel in game.devices.values():
			if panel.kind=="goal" or not panel.get("enabled",true):
				continue
			if absf(panel.x-actor.position.x)<240 and absf(panel.y-actor.position.y)<108:
				var clearance := 157 if panel.id in game.STATIONS else 188
				above = maxi(above,int(actor.position.y - panel.y)+clearance)
	for pulse in game.effects.pulses:
		var dev: Dictionary = pulse.device
		if absf(dev.x - actor.position.x) < 238 and absf(dev.y - actor.position.y) < 96:
			above = maxi(above, int(actor.position.y - dev.y) + 191)
	if game.unassisted_watch() and game.stage in [17,18,19,20,21] and game.phase in ["scan","input"]:
		above = maxi(above,235)
	var anchor := pos - Vector2(0, above*game.camera.zoom.x)
	var lines := PackedStringArray()
	var line := ""
	var w := 0.0
	for c in game.message:
		line += c
		var length := jp.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,23).x
		w = maxf(length+38,w)
		if length>570:
			lines.append(line)
			line = ""
	if not line.is_empty():
		lines.append(line)
	var h := 49.0 + maxi(0,lines.size()-1)*32
	var center := clampf(anchor.x + 30,w/2+15,1657-w/2)
	var top := 12.0 if center-w/2 > 565 and center+w/2 < 1405 else 83.0
	if game.stage>=Data.FIRST_RELAY and game.stage<Data.FINAL_RELAY and game.phase in ["scan","input"] and absf(center-836.0)<258+w*0.5:
		top = 136.0
	var y := maxf(top,anchor.y-h-22)
	if game.speaker == 1 and actor.position.x < 256 and game.feed == game.Feed.OFF:
		y = maxf(top,y-17)
	var box := Rect2(roundf(center-w/2),roundf(y),ceilf(w),h)
	var x := clampf(anchor.x,box.position.x+18,box.end.x-24)
	_ink_rect(box.grow(3),Color("07111a"),8)
	draw_colored_polygon(PackedVector2Array([Vector2(x-7,box.end.y),Vector2(x+22,box.end.y),Vector2(x-11,box.end.y+23)]),Color("07111a"))
	_ink_rect(box,WHITE,6)
	draw_colored_polygon(PackedVector2Array([Vector2(x-4,box.end.y-1),Vector2(x+15,box.end.y-1),Vector2(x-7,box.end.y+16)]),WHITE)
	for k in lines.size():
		_text(lines[k], Vector2(box.get_center().x,box.position.y+24+k*32),23,Color("191617"))

func keep_reply(i: int, line: String) -> void:
	reply_text=line
	reply_actor=i
	reply_left=clampf(1.8+line.length()*0.1,3.2,8.0)

func _reply_note() -> void:
	# Machinery chatter and respawns can replace or hide an immediate answer.
	if reply_left<=0 or reply_text.is_empty(): return
	if game.message==reply_text and game.speaker==reply_actor and game.message_left>0 and game.players[reply_actor].visible: return
	var label := ("ルナ　" if reply_actor==0 else "アテナ　")+reply_text.replace("\n"," ")
	var clipped := jp.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,21).x>708
	if clipped:
		while label.length()>1 and jp.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,21).x>680:
			label=label.left(-1)
		label+="…"
	_tag(label,Vector2(954,38),YELLOW if reply_actor==0 else PINK)

func _guide() -> void:
	var cam: Transform2D = game.get_canvas_transform()
	var lift_pos: Vector2 = cam * Vector2(game.LIFT_X,game.lift_y)
	var terminal: Vector2 = cam * game.TERMINAL
	var socket: Vector2 = cam * game.SOCKET
	var zoom: float = game.camera.zoom.x
	var offset := Vector2(0,133*zoom)
	var blink := sin(game.elapsed * 3.0) * 2
	if not game.latched:
		if game.feed == game.Feed.OFF and not game.is_auto(0):
			if game.message_left <= 0 or game.speaker == 1:
				var hint := "E  送電" if game.near_socket() else "ルナ  →  電源"
				_tag(hint, socket-offset+Vector2(17,blink), YELLOW)
		elif game.feed == game.Feed.CHANNEL:
			if game.near_terminal() and not game.is_auto(1):
				_tag("Enter  回路を固定",terminal-offset,MINT)
			elif not game.is_auto(1) and game.message_left <= 0:
				_tag("アテナ  →  端末",terminal-offset,MINT)
	elif game.feed == game.Feed.LATCHED:
		if game.message_left <= 0:
			if game.crossed[0] and not game.is_auto(1):
				_tag("Enter  リフトに切替",terminal-offset,MINT)
			elif not game.crossed[0] and not game.is_auto(0):
				_tag("ルナも渡ろう  →",cam * Vector2(654,475),YELLOW)
	elif not game.crossed[0]:
		if game.message_left <= 0 and not game.is_auto(1):
			_tag("Enter  橋に戻す",terminal-offset,MINT)
	elif game.lift_y >= game.LIFT_BOTTOM - 2:
		if game.message_left <= 0 and not game.lift_up:
			var hint := "ジャンプで乗る" if game.passengers() == 0 else "あと一人"
			if game.passengers() < 2:
				_tag(hint,lift_pos-offset+Vector2(0,blink),MINT)
	elif game.door >= 0.9 and game.message_left <= 0 and not game.at_exit(game.players[0]) and not game.at_exit(game.players[1]):
		var exit: Vector2 = cam * Vector2(game.EXIT_X,128)
		_tag("二人で出口へ",exit,MINT)

func _bindings(i: int, x: float) -> void:
	var accent := YELLOW if i==0 else PINK
	var player = game.players[i]
	var y := 884.0
	_text("ルナ" if i==0 else "アテナ",Vector2(x+42,y),22,accent)
	if game.is_auto(i):
		var linked: bool = game.host!=null and game.host.link.controlled(i)
		var label := "外部接続" if linked else "ローカル相棒"
		if game.host:
			label = _action_label(i,label)
		_text(label,Vector2(x+215,y),20,PALE)
		if game.host:
			_button("chat",Rect2(x+340,y-21,181,43),"T  話しかける",MINT,18)
		return
	_key("A" if i==0 else "←",x+112,y)
	_key("D" if i==0 else "→",x+150,y)
	if _has_power_gate():
		_text("電源を選択",Vector2(x+227,y),19,PALE)
		_key("E" if i==0 else "Enter",x+339,y,49 if i==0 else 72,accent)
		_text("取消" if game.power_gate.locked[i] else "決定",Vector2(x+415,y),19,PALE)
		return
	_text("移動",Vector2(x+194,y),18,PALE)
	_key("W" if i==0 else ("↑↓" if player.form else "↑"),x+249,y,46)
	_text("飛行" if player.form and i==1 else "跳ぶ",Vector2(x+300,y),18,PALE)
	_key("E" if i==0 else "Enter",x+368,y,49 if i==0 else 72,accent)
	_text("操作",Vector2(x+432,y),18,PALE)
	if game.stage != 8 and game.can_change(i):
		_key("Q" if i==0 else "/",x+489,y,36,accent)
		_text("戻る" if player.form else "変身",Vector2(x+541,y),18,PALE)

func _action_label(i: int, fallback: String) -> String:
	var result: Dictionary = game.host.pilot.results[i]
	var cmd: String = result.get("step_cmd", result.cmd)
	var connection: String = game.host.link.player_status(i)
	if cmd=="collect_memory":
		if result.status!="running": return connection if not connection.is_empty() else fallback
		match result.phase:
			"returning": return "回収して合流中"
			"waiting_route": return "回収ルートを待機"
		return "かけらを回収中"
	if connection in ["考え中…","返事を考え中","自律停止","指示待ち","上限到達"]: return connection
	if result.status=="running":
		if cmd=="task":
			var label:String=game.host.pilot.Tasks.LABELS.get(result.get("target",""),"装置へ移動中")
			return label if label.length()<12 else "目標に向かっています"
		match result.get("phase",""):
			"waiting": return "条件を待っています"
			"waiting_route": return "通路が開くのを待機"
			"flying": return "飛行中"
			"interacting": return "装置を操作中"
		return {"hold_at":"持ち場へ移動中","use_device":"装置へ移動中","wait_until":"待機中","hack":"ハッキング中","discharge":"送電中"}.get(cmd,"移動中")
	if result.status=="failed":
		return "指示を完了できず"
	if not connection.is_empty(): return connection+"　相棒"
	if game.host.pilot.held[i]:
		return "持ち場をキープ" if cmd=="hold_at" else "待機中"
	return fallback

func _flight() -> void:
	var owl = game.players[1]
	if not owl.form:
		return
	var loc: Vector2 = game.get_canvas_transform()*owl.position + Vector2(0,27)
	var other: Vector2 = game.get_canvas_transform()*game.players[0].position
	if absf(other.x-loc.x)<89 and loc.y>other.y-87 and loc.y<other.y+18:
		loc.x = clampf(other.x+(-103 if other.x>836 else 103),60,1610)
	var power: float = owl.flight_left/3.0
	draw_rect(Rect2(loc.x-51,loc.y-4,102,12),INK)
	draw_rect(Rect2(loc.x-48,loc.y-1,96*power,6),PINK if power>0.33 else YELLOW)

func _controls() -> void:
	if game.mode == 3:
		var y := 902 if game.unassisted_watch() else 883
		_ink_rect(Rect2(432,y-31,808,62), GLASS,10)
		_text("補助なし" if game.unassisted_watch() else "観戦中",Vector2(514,y),23,MINT)
		var pair := "二人のプレイを自動で進行"
		if game.host:
			var labels:=PackedStringArray()
			var show_status := false
			for i in 2:
				var status:String=game.host.link.player_status(i)
				var order: Dictionary = game.host.pilot.results[i]
				if order.cmd=="collect_memory" and order.status=="running": status="回収中"
				var linked: bool = game.host.link.controlled(i)
				show_status = show_status or linked or not status.is_empty()
				if status.is_empty(): status="接続中" if linked else "ローカル"
				labels.append(("ルナ " if i==0 else "アテナ ")+status)
			if show_status: pair="  /  ".join(labels)
		_text(pair,Vector2(751,y),19,PALE)
		_button("watch",Rect2(936,y-23,292,46),"F2   自分で操作する",WHITE,20)
		return
	_ink_rect(Rect2(30,850,1172,67),GLASS,10)
	_bindings(0,39)
	draw_line(Vector2(619,865),Vector2(619,902),Color("39515c"),2)
	_bindings(1,630)
	_button("mode",Rect2(1215,850,240,67),"Tab   " + game.MODES[game.mode],MINT,20)
	_button("watch",Rect2(1468,850,171,67),"F2   観戦",WHITE,20)

func _basic_rules(compact: bool) -> void:
	var rules := Rules.for_room(game)
	var y := 811 if compact else 850
	var half := 53 if compact else 65
	var box := Rect2(100,y-half,1472,2*half)
	_ink_rect(box.grow(2),Color("497380"),14)
	_ink_rect(box,Color("051523f7"),12)
	_ink_rect(Rect2(106,box.position.y+6,466,box.size.y-12),Color("103141"),9)
	_text("目的",Vector2(213,y-21),23,MINT)
	draw_line(Vector2(259,y-30),Vector2(259,y-12),Color("608391"),2)
	_text(rules.finish,Vector2(372,y-21),23,PALE)
	_text(rules.goal,Vector2(339,y+18),31,WHITE)
	for i in 2:
		var cy := y + (1 if i else -1) * (23 if compact else 26)
		var tint := PINK if i else YELLOW
		_ink_rect(Rect2(604,cy-19,114,38),tint,6)
		_text("アテナ" if i else "ルナ",Vector2(661,cy),25,INK)
		var line: String = rules.athena if i else rules.luna
		var baseline := (jp.get_ascent(31)-jp.get_descent(31))*0.5
		draw_string(jp,Vector2(742,roundf(cy+baseline)),line,HORIZONTAL_ALIGNMENT_LEFT,-1,31,WHITE)

func _mission() -> void:
	if game.unassisted_watch(): return
	var hint: String = game.objective()
	var pad := not Input.get_connected_joypads().is_empty()
	var key := "Y" if pad else "Q"
	var fly := "Y" if pad else "右Shift または /"
	if _in_journey():
		hint = game.host.journey.mission(game)
		if game.host.intermediate() and game.door>=0.95:
			var waiting: bool = game.at_exit(game.players[0]) or game.at_exit(game.players[1])
			hint = ("あと一人　" if waiting else "")+"二人で矢印に集まろう　・　"+Route.area(Route.next_room(game.stage))+"へ"
		if game.mode != 3:
			_button("hint",Rect2(36,780,182,48),"ヒント" if pad else "F1   ヒント",MINT,18)
	elif game.stage in [5,9,11,16] and (game.stage!=16 or "roof" in game.flags) and not game.is_auto(0) and not game.players[0].form and not "valve" in game.flags:
		hint = key+" で月に変身して配管に入ろう"
	elif game.stage in [6,9,11,16] and (game.stage!=16 or not "roof" in game.flags) and not game.is_auto(1) and not game.players[1].form and game.players[1].position.y > 373:
		hint = fly+" でフクロウに変身　↑ で上昇　↓ で下降"
	var size := 23
	while size > 15 and jp.get_string_size(hint,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x > 1130: size -= 1
	var w := jp.get_string_size(hint,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x + 76.0
	_ink_rect(Rect2(836-w/2,779,w,50),GLASS)
	_text(hint,Vector2(836,804),size,WHITE)
	if game.stage >= Data.FIRST_RELAY and game.stage < Route.NEW_WINGS:
		return
	if game.stage==8:
		_guide()
		return
	for d in game.devices.values():
		var repeat_lift: bool = d.on and d.kind=="lever" and game.has_method("can_raise") and game.can_raise(d)
		if d.kind in ["goal","pad"] or (d.on and not repeat_lift) or not d.get("enabled",true):
			continue
		var i: int = d.who
		if i<0:
			i = 0 if not game.is_auto(0) and game.near_device(0,d.id) else 1
		if game.is_auto(i) or not game.near_device(i,d.id):
			continue
		if game.message_left>0 and game.speaker==i:
			continue
		var act := "X" if pad else "E" if i==0 else "Enter"
		var label := "上昇" if repeat_lift else "送電" if d.kind=="power" else "ハック" if d.kind=="hack" else "操作"
		if game.has_method("keeping_post") and game.here().get("sustain",false) and d.id in game.here().switches:
			var bridge: Dictionary = game.here()
			if not game.Hold.at_post(game,bridge,i,int(d.slot==4)):
				act = "→" if game.players[i].position.x < d.x else "←"
				label = "端末のそばへ"
			elif bridge.press:
				label = "長押し" if d.slot==1 or bridge.returning else "長押しで交代"
			elif game.Hold.active(bridge) and game.Hold.keeper(bridge)==i and not repeat_lift:
				continue
		var position_on_screen: Vector2 = game.get_canvas_transform()*Vector2(d.x,d.y-128)
		_tag(act+"  "+label,position_on_screen,YELLOW if i==0 else MINT)

func _overlay() -> void:
	draw_rect(Rect2(0,0,1672,940),Color(0,0.027,0.066,0.67))
	var box := Rect2(393,92,886,757)
	_ink_rect(box.grow(3),Color("417384"),18)
	_ink_rect(box,INK,16)
	draw_rect(Rect2(442,92,145,5),YELLOW)
	draw_rect(Rect2(593,92,54,5),PINK)
	_text(_room_name(),Vector2(836,153),23,YELLOW)
	_text("一時停止",Vector2(836,212),43)
	if game.unassisted_watch():
		var rules := Rules.for_room(game)
		_text(rules.goal + "　／　" + rules.finish,Vector2(836,285),24,WHITE)
	else:
		var hint: String = game.objective() if game.stage >= Data.FIRST_RELAY else Data.ROOMS[game.stage].hint
		if _in_journey(): hint = game.host.journey.hint(game)
		_text(hint,Vector2(836,285),19 if hint.length()>36 else 22,WHITE)
	_text("ルナ    A D  移動　 W  ジャンプ　 E  操作　 Q  月に変身",Vector2(836,344),20,YELLOW)
	_text("アテナ    ← →  移動　 ↑  ジャンプ　 Enter  操作　 右Shift  飛行",Vector2(836,382),20,PINK)
	_text("パッド    左スティック  移動　  A  跳ぶ　  X  操作　  Y  変身",Vector2(836,420),19,PALE)
	_button("pause",Rect2(444,460,383,60),"Esc   再開",MINT)
	_button("restart",Rect2(845,460,383,60),"R   区間をやり直す" if _in_journey() else "R   やり直す",YELLOW)
	_button("mode",Rect2(444,534,383,56),"Tab   " + game.MODES[game.mode],MINT)
	_button("watch",Rect2(845,534,383,56),"F2   " + ("操作に戻る" if game.mode==3 else "観戦する"))
	_button("view",Rect2(444,605,184,52),"C   " + ("全景" if game.close_up else "拡大"),WHITE,19)
	_button("keys",Rect2(644,605,184,52),"H   " + ("案内オフ" if game.show_keys else "案内オン"),WHITE,19)
	_button("mute",Rect2(845,605,184,52),"M   " + ("消音解除" if game.muted else "消音"),WHITE,19)
	_button("fullscreen",Rect2(1044,605,184,52),"F11   画面切替",WHITE,19)
	if game.host != null:
		_button("music",Rect2(444,673,383,53),"BGM  "+("オン" if game.host.bgm else "オフ"),PALE)
		_button("link",Rect2(845,673,383,53),"相棒の接続設定",PALE)
		_button("map",Rect2(444,749,383,58),"物語マップ" if _in_journey() else "ステージ選択",WHITE)
		_button("title",Rect2(845,749,383,58),"タイトルに戻る",WHITE)
		if _in_journey():
			if not game.unassisted_watch():
				_button("guidance",Rect2(444,854,383,55),"攻略案内   "+("常に表示" if game.host.journey.guidance else "段階的に表示"),MINT,20)
			_button("restart_level",Rect2(845,854,383,55),"この面の最初から",YELLOW,20)
	else:
		_button("quit",Rect2(700,706,272,58),"終了",PALE)

func _success() -> void:
	if _in_journey() and game.host.intermediate():
		if game.host.delay<0.14 and not game.host.freeze_after_clear: return
		_ink_rect(Rect2(370,699,932,126),GLASS,14)
		_text(Route.HANDOFF[game.stage],Vector2(836,742),29,WHITE)
		var note := "次の区間へ" if game.host.watched else ("ここまで保存しました" if game.host.saved else "保存できませんでした")
		_text(note+"    ▶    "+Route.area(Route.next_room(game.stage)),Vector2(836,792),19,MINT)
		return
	draw_rect(Rect2(0,0,1672,940),Color(0,0.02,0.055,0.53*celebration))
	var ctr := Vector2(836,470+13*(1-celebration))
	_ink_rect(Rect2(ctr-Vector2(386,244),Vector2(772,488)),MINT,19)
	_ink_rect(Rect2(ctr-Vector2(383,241),Vector2(766,482)),INK,16)
	for k in [-1,1]:
		var tint := PINK if k==1 else YELLOW
		for i in 3:
			var a := ctr+Vector2(k*353,-196+i*13)
			var b := a-Vector2(k*90,0)
			var c := b+Vector2(k*17,17)
			var d := c+Vector2(-k*50,0)
			draw_polyline(PackedVector2Array([a,b,c,d]),Color(tint,0.65),3)
			draw_rect(Rect2(d-Vector2(3,3),Vector2(7,7)),tint)
		for i in 15:
			var angle := i*2.39
			var ray := Vector2(k*(390+absf(cos(angle))*180),sin(angle)*287)
			var spark := ctr+ray*(0.72+0.36*ease(celebration,0.5))
			draw_rect(Rect2(spark,Vector2(7,8)),Color(tint,1.0-celebration))
	var n := Route.level_of(game.stage)
	var label := Route.label(n) if _in_journey() else Data.label(game.stage)
	var result: String = Data.ROOMS[Route.scenery(game.stage)].done
	if _in_journey(): result = Route.OUTCOMES.get(n,result)
	_text(label+"   CLEAR",ctr-Vector2(0,180),26,YELLOW)
	_text(result,ctr-Vector2(0,99),40 if result.length()>14 else 45)
	var host = game.host
	var seconds: float = host.success_time if host and host.completed else game.play_time
	var falls: int = host.success_falls if host and host.completed else game.attempts
	var count_label := "被弾" if game.stage in [Data.FINAL_RELAY,Data.FINAL_FOUNDRY] else "落下"
	_text("タイム   %s      %s    %d 回" % [Data.time_text(seconds),count_label,falls],ctr-Vector2(0,25),23,PALE)
	var caption := "記憶のかけら　回収済み" if game.signal_found else "記憶のかけら　未回収"
	if _in_journey(): caption = "記憶のかけら  %d / %d" % [host.journey.carried_count, Route.ROOMS[n].size()]
	if host and host.record:
		caption += "　　自己ベスト！"
	if host and host.watched:
		caption = "観戦中の記録は保存されません"
	elif host and host.library.failed:
		caption = "リプレイを保存できませんでした"
	elif host and not host.library.saved_id.is_empty() and host.saved:
		caption += "　 リプレイ保存済み"
	elif host and not host.saved:
		caption = "保存できませんでした。空き容量をご確認ください。"
	_text(caption,ctr+Vector2(0,24),20,YELLOW if game.signal_found else PALE)
	if host != null:
		var next := "エンディングへ" if game.stage in [11,16,Data.FINAL_RELAY,Data.FINAL_FOUNDRY] else "最深部へ" if game.stage==10 else "ATLASの瞳へ" if game.stage==Data.FINAL_RELAY-1 else "次のステージへ"
		if _in_journey(): next = "エンディングへ" if n in [12,17] else "次へ    "+Route.title(n+1)
		if _in_journey() and host.puzzle_follows():
			next = "謎解きへ    "+(host.puzzle_name(true) if host.puzzle_pending and not host.watched else "相棒クイズ")
		_button("next",Rect2(ctr+Vector2(-327,78),Vector2(654,64)),next+"   "+("  %d" % maxi(1,ceili(host.delay)) if game.mode==3 and not host.freeze_after_clear else "  Enter  ▶"),MINT,24)
		_button("restart",Rect2(ctr+Vector2(-327,157),Vector2(208,53)),"R  もう一度",PALE,19)
		_button("watch",Rect2(ctr+Vector2(-105,157),Vector2(210,53)),"F2  "+("自分で遊ぶ" if game.mode==3 else "観戦する"),PALE,19)
		_button("map",Rect2(ctr+Vector2(119,157),Vector2(208,53)),"ステージ選択",PALE,19)
	else:
		_button("restart",Rect2(ctr+Vector2(-153,96),Vector2(306,62)),"R  もう一度",MINT)

func _diagnostics() -> void:
	_ink_rect(Rect2(14,91,410,201),GLASS)
	for i in 2:
		var a = game.players[i]
		_text("%s   (%d, %d)   %s" % [a.name, a.position.x, a.position.y, "接地" if a.grounded else "空中"],Vector2(217,119+i*33),18,YELLOW if i==0 else PINK)
		var size := Vector2(34,30 if i==0 and a.form else 64)
		draw_set_transform_matrix(game.get_canvas_transform())
		draw_rect(Rect2(a.position-Vector2(size.x/2,size.y),size),MINT,false,2.0)
		draw_set_transform_matrix(Transform2D.IDENTITY)
	var events: Array = game.event_log
	for j in mini(3,events.size()):
		var ev: Dictionary = events[events.size()-1-j]
		_text("%.2f   %s" % [ev.time, ev.event],Vector2(214,192+j*32),17,PALE)

func _playback(lib) -> void:
	if lib.ended:
		draw_rect(Rect2(0,0,1672,940),Color("030e20a3"))
		_ink_rect(Rect2(372,258,928,409),MINT if lib.matches else PINK,16)
		_ink_rect(Rect2(375,261,922,403),INK,14)
		_text(_room_name(),Vector2(836,329),24,YELLOW)
		_text("リプレイ終了" if lib.matches else "再生が記録と一致しません",Vector2(836,413),42)
		var caption := "タイム    %s      %s    %d 回" % [Data.time_text(game.play_time),"被弾" if game.stage in [Data.FINAL_RELAY,Data.FINAL_FOUNDRY] else "落下",game.attempts]
		_text(caption if lib.matches else "途中で再生を停止しました。プレイ記録はそのままです。",Vector2(836,488),23,PALE)
		_button("records",Rect2(465,549,354,66),"一覧へ戻る　Enter",MINT,21)
		_button("restart",Rect2(852,549,354,66),"もう一度再生　R",WHITE,21)
		return
	_header()
	_action_cue()
	_form_intro()
	_bubble()
	_flight()
	if game.ui_paused or game.show_keys:
		_ink_rect(Rect2(122,817,1428,104),INK,12)
		_text("リプレイ",Vector2(227,868),24,YELLOW)
		var ratio := clampf(float(lib.frames)/maxf(lib.tape.frame_count,1),0,1)
		draw_rect(Rect2(332,853,411,6),CAP)
		draw_rect(Rect2(332,853,411*ratio,6),MINT)
		draw_circle(Vector2(332+411*ratio,856),6,MINT)
		_text(Data.time_text(lib.frames/60.0)+"   /   "+Data.time_text(lib.tape.frame_count/60.0),Vector2(539,886),19,PALE)
		_button("pause",Rect2(779,840,208,56),"Space　"+("再開" if game.ui_paused else "一時停止"),MINT,18)
		_button("rate",Rect2(996,840,136,56),["1 ×","2 ×","0.5 ×"][lib.speed]+"   X",WHITE,19)
		_button("restart",Rect2(1142,840,171,56),"R　最初から",WHITE,18)
		_button("records",Rect2(1323,840,199,56),"Esc　一覧へ",YELLOW,18)

func _draw() -> void:
	if game == null or game.players.size()!=2:
		return
	regions.clear()
	if game.host and game.host.library.playing:
		_playback(game.host.library)
		if _has_power_gate() and not game.host.library.ended: PowerDisplay.paint(self,game)
		return
	if game.cleared:
		_success()
		return
	if game.ui_paused:
		_overlay()
		return
	_header()
	_action_cue()
	_form_intro()
	if _has_power_gate(): PowerDisplay.paint(self,game)
	elif not game.unassisted_watch() and game.has_method("keeping_post"): game.Hold.paint(self,game,game.here())
	var waiting: bool = game.host and game.host.broadcast and game.host.broadcast_hold
	var raw: bool = game.unassisted_watch()
	if raw: _basic_rules(game.show_keys or waiting)
	if waiting:
		_ink_rect(Rect2(387,869,898,66) if raw else Rect2(387,787,898,105),GLASS,14)
		var notice := "ATLAS    /    一時停止中" if game.host.broadcast_started else "ATLAS    /    実況の開始を待っています"
		_text(notice,Vector2(836,888 if raw else 821),25,MINT)
		_text("ATLASの運転席から開始・再開できます　　F2 で自分で操作",Vector2(836,918 if raw else 863),19,PALE)
	elif game.show_keys:
		_mission()
		_controls()
	_bubble()
	_reply_note()
	_flight()
	if game.host and game.host.voice.hands_free:
		var label := "聞き取り中" if game.host.voice.listening else "待機中"
		_tag("マイク  "+label+"　F6 で停止",Vector2(1325,105),PINK if game.host.voice.listening else MINT)
	if game.host and game.host.show_debug:
		_diagnostics()
	if toast_time>0:
		_tag(toast,Vector2(836,698 if raw else 739),WHITE)
