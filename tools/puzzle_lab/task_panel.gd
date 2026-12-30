extends Control
const TextTasks := preload("res://scripts/puzzles/text_tasks.gd")
const Optical := preload("res://scripts/puzzles/optical.gd")
const Crew := preload("res://scripts/puzzles/crew/crew_board.gd")
const Spatial := preload("res://scripts/puzzles/spatial.gd")
const VISUAL := ["shadow","face","space","motion","cube"]
const DIRECTIONS := ["left","up","down","right"]
const SHOTS := {
	"motion":["","","",""],
	"cube":["","left left","up"],
	"space":["","left","left","left"],
	"face":[""],"shadow":[""]
}
var ui
var task := {}
var kind := ""
var art
var description:Label
var heading:Label
var panel:Panel
var buttons := []
var nav := []
var rows := []
var language: Button
var play: Button
var preview: Button
var view_note:Label
var level:OptionButton
var compare:Button
var zoom:Control
var example:Crew
var explanation:Label
var translated := false
var samples := []
var overlay: ColorRect
var picture: TextureRect
var caption: Label
var slide := 0
var loading := false

func build(host) -> void:
	ui = host
	description = ui._label(self,"",0,0,768,40,18,ui.PAPER)
	panel = ui._panel(self,0,48,768,413)
	heading = ui._label(panel,"",20,4,535,46,22,ui.MINT)
	language = ui._btn(panel,"日本語で読む",604,8,144,38,_translate,Color.TRANSPARENT,16)
	for i in 10:
		var label:Label = ui._label(panel,"",21,0,725,36,19)
		rows.append(label)
	for i in 6:
		buttons.append(ui._btn(self,"",0,0,376,49,ui._pick.bind(i)))
	for i in 4:
		nav.append(ui._btn(panel,["←","↑","↓","→"][i],16+i*62,365,56,41,turn.bind(DIRECTIONS[i]),Color.TRANSPARENT,23))
	nav.append(ui._btn(panel,"初期位置",270,365,106,41,reset,Color.TRANSPARENT,16))
	view_note = ui._label(panel,"",18,362,560,44,16,ui.DIM)
	level = ui._options(panel,Crew.LEVELS,127,365,144)
	level.item_selected.connect(func(_index): ui._set_seed(ui.seed_id))
	ui.locked_controls.append(level)
	compare = ui._btn(panel,"違いを拡大",293,365,168,41,_compare,ui.GOLD,17)
	ui.locked_controls.append(compare)
	play = ui._btn(panel,"一時停止",16,365,123,41,_toggle,Color.TRANSPARENT,17)
	preview = ui._btn(panel,"送信画像を確認",572,365,180,41,_preview,Color.TRANSPARENT,17)
	ui.locked_controls.append(preview)
	overlay = ColorRect.new()
	overlay.color = Color("03090edf")
	ui._put(ui,overlay,0,0,1440,940)
	var dialog:Panel = ui._panel(overlay,262,167,916,606)
	caption = ui._label(dialog,"",28,12,680,46,22,ui.MINT)
	picture = TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ui._put(dialog,picture,24,72,868,414)
	ui._btn(dialog,"閉じる",758,13,130,43,overlay.hide)
	ui._label(dialog,"画像はこの順番で送ります。確認中は通信しません。",28,512,572,53,17,ui.DIM)
	ui._btn(dialog,"前へ",625,515,126,48,_slide.bind(-1))
	ui._btn(dialog,"次へ",763,515,126,48,_slide.bind(1))
	overlay.hide()
	zoom = ColorRect.new()
	zoom.color = Color("03090edf")
	ui._put(ui,zoom,0,0,1440,940)
	var box:Panel = ui._panel(zoom,324,171,792,598)
	ui._label(box,"いつもの姿",28,74,368,40,21,ui.MINT).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ui._label(box,"出題した姿",396,74,368,40,21,ui.GOLD).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var crop := Control.new()
	crop.clip_contents = true
	ui._put(box,crop,28,120,736,350)
	example = Crew.new()
	example.comparison = true
	ui._put(crop,example,0,0,736,350)
	explanation = ui._label(box,"",28,482,736,87,20)
	explanation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ui._label(box,"答え合わせ",28,14,450,50,26,ui.MINT)
	ui._btn(box,"閉じる",629,15,135,44,zoom.hide)
	zoom.hide()

func _compare() -> void:
	if kind!="face" or not ui.shown or ui.busy: return
	example.face_level = level.selected
	example.setup(kind,ui.seed_id)
	explanation.text = task.reason
	zoom.show()

func _renderer(mode:String):
	if mode in ["space","cube"]: return Spatial.new()
	if mode!="face": return Optical.new()
	var renderer := Crew.new()
	renderer.face_level = level.selected
	return renderer

func level_name() -> String:
	return Crew.LEVELS[level.selected] if kind=="face" else ""

func feature_name() -> String:
	return Crew.FEATURES[art.feature] if kind=="face" else ""

func setup(mode:String, seed_id:int) -> Dictionary:
	zoom.hide()
	compare.hide()
	samples.clear()
	kind = mode
	translated = false
	if art:
		art.queue_free()
		art = null
	visible = mode!="emergency"
	if not visible: return {}
	var visual := mode in VISUAL
	if visual:
		art = _renderer(mode)
		ui._put(panel,art,16,8,736,350)
		task = art.setup(mode,seed_id)
		if mode=="motion": task.lines = ["4枚は同じ間隔で撮影した時間順の画像です。各コマの移動は縞1本の幅未満です。"]
		if mode=="cube": task.lines = ["1〜6を各面に1個ずつ配置。同じ立方体を左に90度ずつ2回、次に上に90度回した3つの姿です。"]
		if mode=="space": task.lines = ["同じ立体を左へ90度ずつ回した4方向の画像です。"]
	else:
		task = TextTasks.make(mode,seed_id)
	heading.visible = not visual
	heading.text = task.title
	description.text = task.question
	_fit(description,19)
	language.visible = task.has("translations") and not task.translations.is_empty()
	play.visible = mode=="motion"
	level.visible = mode=="face"
	play.text = "一時停止"
	preview.visible = visual
	view_note.visible = mode in ["motion","face","shadow"]
	view_note.position.x = 160 if mode=="motion" else 18
	view_note.text = "AI には等間隔の 4 コマを送信" if mode=="motion" else "AI には上の画像を 1 枚送信"
	if mode=="face": view_note.text = "見え方"
	for i in nav.size():
		nav[i].visible = mode=="cube" or (mode=="space" and i in [0,3,4])
	nav[3].position.x = 78 if mode=="space" else 202
	nav[4].position.x = 140 if mode=="space" else 270
	for i in buttons.size():
		var b:Button = buttons[i]
		b.visible = i<task.options.size()
		if b.visible:
			var n := ceili(task.options.size()/2.0)
			var height := mini(61, int(162.0/n)-6)
			b.size = Vector2(376,height)
			b.position = Vector2((i%2)*392,473+int(i/2.0)*(height+6))
			var opt:String = task.options[i]
			b.text = opt if mode in ["shadow","face","space"] else ui.IDS[i]+"     "+opt
			_fit(b,19)
	_lines()
	return task

func _fit(item:Control, initial:int) -> void:
	var px := initial
	while px>12 and ui.font.get_string_size(item.text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>item.size.x-26:
		px -= 1
	item.add_theme_font_size_override("font_size",px)
	item.tooltip_text = item.text

func _translate() -> void:
	translated = not translated
	ui.used_translation = true
	_lines()

func _lines() -> void:
	var lines:Array = task.translations if translated else task.get("lines",[])
	language.text = "原文に戻す" if translated else "日本語で読む"
	var step := mini(62,int(352.0/maxi(1,lines.size())))
	for i in rows.size():
		var l:Label = rows[i]
		l.visible = not kind in VISUAL and i<lines.size()
		if not l.visible: continue
		l.position.y = 50+i*step
		l.size.y = step
		l.text = lines[i]
		l.add_theme_stylebox_override("normal",ui._style(Color("172c3b") if i%2==0 else Color.TRANSPARENT,Color.TRANSPARENT,4))
		l.add_theme_color_override("font_color",ui.PAPER if i%2==0 else Color("bfdae6"))
		_fit(l,21 if step>44 else 19)

func select_answer(manual:int,shown:bool) -> void:
	compare.visible = shown and kind=="face"
	if kind=="face":
		art.revealed = shown
		art.queue_redraw()
	for i in task.options.size():
		var correct:bool = i==task.solution
		ui._tint(buttons[i],ui.MINT if shown and correct else (ui.RED if shown else ui.GOLD) if i==manual else Color.TRANSPARENT)

func _toggle() -> void:
	art.pause_motion()
	play.text = "一時停止" if art.moving else "再生"

func turn(direction:String) -> void:
	if kind=="cube" or (kind=="space" and direction in ["left","right"]): art.turn(direction)

func reset() -> void:
	if kind in ["cube","space"]: art.reset_view()

func _preview() -> void:
	if loading or ui.busy: return
	overlay.show()
	caption.text = "画像を準備中…"
	picture.texture = null
	await capture(ui.seed_id)
	if samples.is_empty():
		caption.text = "画像を作成できませんでした"
		return
	slide = 0
	_slide(0)

func _slide(delta:int) -> void:
	if samples.is_empty(): return
	slide = posmod(slide+delta,samples.size())
	picture.texture = ImageTexture.create_from_image(samples[slide])
	caption.text = "送信画像     %d / %d      ・      %s"%[slide+1,samples.size(),task.title]

func capture(seed_id:int) -> Array:
	if not kind in VISUAL: return []
	var mode := kind
	if samples.is_empty():
		loading = true
		var viewport := SubViewport.new()
		viewport.size = Vector2i(736,350)
		viewport.disable_3d = true
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(viewport)
		var renderer = _renderer(mode)
		var initial_level := level.selected
		ui._put(viewport,renderer,0,0,736,350)
		renderer.setup(mode,seed_id)
		var images := []
		for i in SHOTS[mode].size():
			if mode=="motion": renderer.set_frame(i)
			for direction in SHOTS[mode][i].split(" ",false): renderer.turn(direction)
			await RenderingServer.frame_post_draw
			if ui.seed_id!=seed_id or kind!=mode or level.selected!=initial_level: break
			var image := viewport.get_texture().get_image()
			if image==null or image.is_empty(): break
			images.append(image)
		viewport.queue_free()
		loading = false
		if images.size()!=SHOTS[mode].size(): return []
		samples = images
	return samples.map(func(image): return Marshalls.raw_to_base64(image.save_png_to_buffer()))
