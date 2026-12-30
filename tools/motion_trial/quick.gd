extends SceneTree

var board:Control
var rng:=RandomNumberGenerator.new()
var steps:=[-7,-2,2,7]
var offsets:=[]
var picks:=[]
var active:=false
var start:=0
var title:Label
var note:Label
var left:Button
var right:Button
var play:Button
var back:Button
var font:=SystemFont.new()
var file_path:="res://build/motion-blind/quick-result.json"

func _initialize():
	call_deferred("run")

func run():
	root.title="ラビドラ　｜　縦縞の方向テスト"
	root.content_scale_size=Vector2i(740,584)
	root.size=Vector2i(740,584)
	root.move_to_center()
	font.font_names=PackedStringArray(["Yu Gothic UI","Meiryo"])
	font.font_weight=650
	board=Control.new()
	root.add_child(board)
	board.size=root.content_scale_size
	board.draw.connect(paint)
	rng.randomize()
	steps.shuffle()
	for i in 4: offsets.append(rng.randi_range(0,159))
	title=label(16,28,Color("63e4c6"))
	note=label(416,17,Color("c2d7e5"))
	left=button("←　左",36,476,322,72,func(): choose(-1))
	right=button("右　→",382,476,322,72,func(): choose(1))
	play=button("▶　スタート",240,210,260,64,toggle)
	back=button("戻る",18,16,100,42,previous)
	reset()
	if "--check" in OS.get_cmdline_user_args():
		file_path="res://build/motion-blind/quick-check.json"
		await process_frame
		play.pressed.emit()
		await create_timer(0.45).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://build/motion-blind/quick.png")
		left.pressed.emit()
		previous()
		for i in 4:
			await create_timer(0.36).timeout
			if steps[i]<0:left.pressed.emit()
			else:right.pressed.emit()
		quit(int(picks.size()!=4 or not FileAccess.file_exists(file_path)))
	else: root.grab_focus()

func label(y,px,c):
	var l:=Label.new()
	l.position=Vector2(0,y)
	l.size=Vector2(740,44)
	l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font",font)
	l.add_theme_font_size_override("font_size",px)
	l.add_theme_color_override("font_color",c)
	board.add_child(l)
	return l

func button(txt,x,y,w,h,action):
	var b:=Button.new()
	b.text=txt
	b.position=Vector2(x,y)
	b.size=Vector2(w,h)
	b.focus_mode=Control.FOCUS_NONE
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font",font)
	b.add_theme_font_size_override("font_size",18 if w<130 else 25)
	for state in ["normal","hover","pressed","disabled"]:
		var style:=StyleBoxFlat.new()
		style.bg_color=Color({"normal":"225568","hover":"237f80","pressed":"37887b","disabled":"182e3d"}[state])
		style.set_corner_radius_all(12)
		b.add_theme_stylebox_override(state,style)
	b.pressed.connect(action)
	board.add_child(b)
	return b

func reset():
	start=Time.get_ticks_msec()
	title.text="縞はどっちへ流れる？　 %d / 4"%(picks.size()+1)
	back.visible=not picks.is_empty()
	play.visible=not active
	left.disabled=true
	right.disabled=true
	note.text="左右のボタンか矢印キーで回答。４問目で自動採点します。" if active else "動く縞が苦手な場合は再生を控えてください。"
	board.queue_redraw()

func paint():
	board.draw_rect(Rect2(0,0,740,584),Color("0c1825"))
	if not active:return
	var i=picks.size()
	var k=int((Time.get_ticks_msec()-start)*0.06)
	var phase=posmod(k*steps[i]-offsets[i],160)
	board.draw_rect(Rect2(82,80,576,324),Color8(80,80,80))
	for j in range(-2,5):
		var x=phase+80+160*j
		var w=mini(x+80,576)-maxi(x,0)
		if w>0:board.draw_rect(Rect2(82+maxi(x,0),80,w,324),Color8(168,168,168))

func _process(_dt):
	if active:
		var elapsed=Time.get_ticks_msec()-start
		if elapsed>=300:
			left.disabled=false
			right.disabled=false
		if elapsed>=2000:
			active=false
			play.visible=true
			play.text="▶　もう一度"
		board.queue_redraw()
	return false

func toggle():
	if picks.size()==4:
		quit()
		return
	active=true
	reset()

func previous():
	if picks.size() in [1,2,3]:
		picks.pop_back()
		toggle()

func _input(e):
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode==KEY_LEFT:choose(-1)
		if e.keycode==KEY_RIGHT:choose(1)
		if e.keycode==KEY_SPACE and play.visible:toggle()

func choose(direction):
	if left.disabled or picks.size()>=4:return
	picks.append(direction)
	if picks.size()<4:
		toggle()
		return
	active=false
	var score:=0
	var result:=[]
	var summary:=""
	for i in 4:
		var correct=sign(steps[i])==picks[i]
		score+=int(correct)
		result.append({"speed":steps[i],"phase":offsets[i],"pick":picks[i],"correct":correct})
		summary+="  %d問目 %s %s  "%[i+1,"左" if picks[i]<0 else "右","○" if correct else "×"]
	var f=FileAccess.open(file_path,FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(result))
		f.close()
	back.hide()
	left.hide()
	right.hide()
	title.text="４問中 %d 問正解"%score
	note.text=summary
	play.text="閉じる"
	play.show()
	board.queue_redraw()
