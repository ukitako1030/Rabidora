extends "res://tools/motion_trial/quick.gd"

const SHAPES = ["丸","三角","星","ハート"]
var shapes := [0,1,2,3]
var choices := []
var surface:ColorRect
var effect:ShaderMaterial

func run():
	root.title="ラビドラ　｜　動く隠し絵"
	root.content_scale_size=Vector2i(740,584)
	root.size=root.content_scale_size
	root.move_to_center()
	font.font_names=PackedStringArray(["Yu Gothic UI","Meiryo"])
	font.font_weight=650
	board=Control.new()
	root.add_child(board)
	board.size=root.content_scale_size
	board.draw.connect(paint)
	rng.randomize()
	shapes.shuffle()
	steps=[2,-2,2,-2]
	steps.shuffle()
	for i in 4: offsets.append(rng.randi_range(0,999999999))
	surface=ColorRect.new()
	surface.position=Vector2(82,80)
	surface.size=Vector2(576,324)
	effect=ShaderMaterial.new()
	effect.shader=preload("res://tools/motion_trial/dots.gdshader")
	surface.material=effect
	board.add_child(surface)
	title=label(16,27,Color("63e4c6"))
	note=label(416,17,Color("c2d7e5"))
	for i in 4:
		choices.append(button(["●  丸","▲  三角","★  星","♥  ハート"][i],26+i*174,476,165,72,choose.bind(i)))
	play=button("▶　スタート",240,210,260,64,toggle)
	back=button("戻る",18,16,100,42,previous)
	file_path="res://build/motion-blind/dots-result.json"
	reset()
	if "--check" in OS.get_cmdline_user_args():
		file_path="res://build/motion-blind/dots-check.json"
		play.pressed.emit()
		await create_timer(0.45).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://build/motion-blind/dots-check.png")
		choices[0].pressed.emit()
		previous()
		for i in 4:
			await create_timer(0.4).timeout
			choices[shapes[i]].pressed.emit()
		quit(int(picks!=shapes or not FileAccess.file_exists(file_path)))
	else: root.grab_focus()

func reset():
	start=Time.get_ticks_msec()
	var i=picks.size()
	title.text="浮かび上がる形は？　 %d / 4"%(i+1)
	back.visible=i>0
	play.visible=not active
	for b in choices: b.disabled=true
	note.text="背景と逆向きに動く点の形を選んでください。" if active else "動く点が苦手な場合は再生を控えてください。"
	effect.set_shader_parameter("kind",shapes[i])
	effect.set_shader_parameter("salt",offsets[i])
	effect.set_shader_parameter("shift",0)
	surface.visible=active

func paint():
	board.draw_rect(Rect2(0,0,740,584),Color("0c1825"))

func _process(_dt):
	if active:
		var elapsed=Time.get_ticks_msec()-start
		effect.set_shader_parameter("shift",int(elapsed*0.06)*steps[picks.size()])
		if elapsed>=300:
			for b in choices:b.disabled=false
		if elapsed>=2000:
			active=false
			surface.hide()
			play.visible=true
			play.text="▶　もう一度"
	return false

func _input(e):
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode>=KEY_1 and e.keycode<=KEY_4:choose(e.keycode-KEY_1)
		if e.keycode==KEY_SPACE and play.visible:toggle()

func choose(index):
	if choices[0].disabled or picks.size()>=4:return
	picks.append(index)
	if picks.size()<4:
		toggle()
		return
	active=false
	surface.hide()
	var score:=0
	var result:=[]
	var summary:=""
	for i in 4:
		var correct=shapes[i]==picks[i]
		score+=int(correct)
		result.append({"shape":SHAPES[shapes[i]],"seed":offsets[i],"step":steps[i],"pick":SHAPES[picks[i]],"correct":correct})
		summary+="  %d問目 %s %s  "%[i+1,SHAPES[picks[i]],"○" if correct else "×"]
	var f=FileAccess.open(file_path,FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(result))
		f.close()
	back.hide()
	for b in choices:b.hide()
	title.text="４問中 %d 問正解"%score
	note.text=summary
	play.text="閉じる"
	play.show()
