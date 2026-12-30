extends Control
## A standalone lab. Never load Campaign, Link, the pilot or a game save.
const Puzzle := preload("res://scripts/puzzles/emergency.gd")
const Board := preload("res://tools/puzzle_lab/board.gd")
const Client := preload("res://tools/puzzle_lab/client.gd")
const Catalog := preload("res://scripts/link/model_catalog.gd")
const ICON := preload("res://art/atlas.svg")
const BG := Color("0a121b")
const PANEL := Color("101e2b")
const HIGH := Color("1b3040")
const BORDER := Color("314757")
const PAPER := Color("f1f6f8")
const DIM := Color("a3b8c9")
const MINT := Color("58e5c2")
const GOLD := Color("ffca66")
const PINK := Color("baa6ff")
const RED := Color("ff998e")
const COLORS := [MINT,PINK]
const PROVIDERS := ["openrouter","gemini","ollama"]
const NAMES := ["OpenRouter","Gemini","Ollama"]
const COUNTS := [1,3,5,10]
const IDS := "ABCDEF"
const LIMIT := 2147483647
var font := SystemFont.new()
var board := Board.new()
var puzzle: Puzzle
var number: LineEdit
var language: Button
var notes := []
var person: Label
var verdict: Label
var reveal: Button
var translate := false
var manual := -1
var shown := false
var seed_id := 0
var setup_page: Control
var result_page: Control
var tabs := []
var forms := []
var clients := [Client.new(),Client.new()]
var catalog := Client.new()
var comparison: CheckButton
var explain: OptionButton
var count: OptionButton
var run_button: Button
var rerun: Button
var stop: Button
var status: Label
var settings_note: Label
var headline: Label
var score: Label
var history: OptionButton
var entries := []
var csv: Button
var picker: Control
var search: LineEdit
var models_list: ItemList
var model_note: Label
var model_rows := []
var catalog_slot := -1
var output: FileDialog
var locked_controls := []
var busy := false
var generation := 0
var records := []
var current := -1
var batch := 0
var progress_text := ""
var start_ms := 0
var next_btn: Button
const TaskPanel := preload("res://tools/puzzle_lab/task_panel.gd")
const KINDS := ["language","circuit","logs","restore","logic","shadow","face","space","motion","cube","emergency"]
const TYPES := ["多言語読解","電気回路","通信ログの規則","文章復元","論理推理","違和感探し","人物の違和感","立体認識","動体認識","立方体の回転","非常電源（本編）"]
var category: OptionButton
var kind := "language"
var detail := TaskPanel.new()
var task := {}
var legacy := []
var help_text := []
var human_start := 0
var human_ms := -1
var history_open := false
var viewed := false
var self_score: Label
var start_again: Button
var stats:ColorRect
var stats_list:VBoxContainer
var stats_scroll:ScrollContainer
var human_trial := 0
var stats_button:Button
var trial := 0
var used_translation := false

func _ready() -> void:
	get_window().content_scale_size = Vector2i(1440,940)
	get_window().min_size = Vector2i(1008,658)
	font.font_names = PackedStringArray(["Yu Gothic UI","Meiryo","Noto Sans JP","Malgun Gothic","Nirmala UI","Microsoft YaHei UI"])
	font.font_weight = 550
	theme = Theme.new()
	theme.default_font = font
	theme.default_font_size = 18
	theme.set_stylebox("panel","PopupMenu",_style(HIGH,BORDER))
	theme.set_color("font_color","PopupMenu",PAPER)
	theme.set_stylebox("hover","PopupMenu",_style(Color("275368"),MINT))
	for c in clients: add_child(c)
	add_child(catalog)
	_build_board()
	_build_setup()
	_build_results()
	_put(self,detail,32,143,768,638)
	detail.build(self)
	_build_picker()
	_build_stats()
	_set_seed(randi_range(1000,99999))
	_tab(0)
	_refresh_setup()

func _draw() -> void:
	draw_rect(Rect2(0,0,1440,940),BG)
	draw_rect(Rect2(0,0,1440,76),PANEL)
	draw_texture_rect(ICON,Rect2(30,13,50,50),false)
	draw_line(Vector2(0,76),Vector2(1440,76),BORDER,1)
	draw_line(Vector2(815,102),Vector2(815,907),BORDER,1)

func _style(fill: Color,edge: Color,radius:=9) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	box.content_margin_left = 11
	box.content_margin_right = 11
	box.content_margin_top = 2
	box.content_margin_bottom = 2
	return box

func _put(parent: Node, item: Control, x: float,y: float,w: float,h: float) -> void:
	parent.add_child(item)
	item.position = Vector2(x,y)
	item.size = Vector2(w,h)

func _panel(parent: Node,x:int,y:int,w:int,h:int,color:=PANEL) -> Panel:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel",_style(color,BORDER,13))
	_put(parent,p,x,y,w,h)
	return p

func _label(parent: Node,value:String,x:int,y:int,w:int,h:int,px:=18,tint:=PAPER) -> Label:
	var l := Label.new()
	l.text = value
	l.add_theme_font_size_override("font_size",px)
	l.add_theme_color_override("font_color",tint)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_put(parent,l,x,y,w,h)
	return l

func _tint(button: BaseButton,accent:Color) -> void:
	var active := accent!=Color.TRANSPARENT
	button.add_theme_stylebox_override("normal",_style(accent if active else HIGH,accent if active else BORDER))
	button.add_theme_stylebox_override("hover",_style(accent.lightened(0.12) if active else Color("254255"),accent if active else DIM))
	button.add_theme_stylebox_override("pressed",_style(accent.darkened(0.14) if active else BG,MINT))
	button.add_theme_stylebox_override("disabled",_style(Color("13212d"),Color("233747")))
	button.add_theme_stylebox_override("focus",_style(Color.TRANSPARENT,GOLD))
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		button.add_theme_color_override(state,BG if active else PAPER)

func _btn(parent: Node,value:String,x:int,y:int,w:int,h:int,callback:Callable,accent:=Color.TRANSPARENT,px:=18) -> Button:
	var b := Button.new()
	b.text = value
	b.add_theme_font_size_override("font_size",px)
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	_tint(b,accent)
	_put(parent,b,x,y,w,h)
	b.pressed.connect(callback)
	return b

func _field(parent: Node,hint:String,x:int,y:int,w:int) -> LineEdit:
	var f := LineEdit.new()
	f.placeholder_text = hint
	f.add_theme_stylebox_override("normal",_style(BG,BORDER))
	f.add_theme_stylebox_override("focus",_style(Color.TRANSPARENT,MINT))
	f.add_theme_color_override("font_placeholder_color",Color("8ea6b8"))
	f.add_theme_color_override("font_color",PAPER)
	f.add_theme_font_size_override("font_size",17)
	_put(parent,f,x,y,w,42)
	return f

func _options(parent: Node,items:Array,x:int,y:int,w:int) -> OptionButton:
	var o := OptionButton.new()
	o.fit_to_longest_item = false
	o.clip_text = true
	o.add_theme_font_size_override("font_size",17)
	_tint(o,Color.TRANSPARENT)
	for v in items: o.add_item(v)
	_put(parent,o,x,y,w,42)
	return o

func _build_board() -> void:
	_label(self,"ラビドラ",91,10,103,54,24)
	_label(self,"/   謎解き検証室",199,11,300,54,23,DIM)
	status = _label(self,"",548,10,854,54,17,MINT)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	category = _options(self,TYPES,32,95,359)
	category.add_theme_font_size_override("font_size",22)
	category.item_selected.connect(_category)
	locked_controls.append(category)
	_label(self,"問題番号",410,99,82,42,17,DIM)
	number = _field(self,"1〜2147483647",493,99,139)
	number.max_length = 10
	number.text_submitted.connect(func(_s): _load_seed())
	var load_button := _btn(self,"表示",640,99,69,42,_load_seed)
	next_btn = _btn(self,"新規",718,99,82,42,_new_problem)
	locked_controls.append_array([number,load_button,next_btn])
	legacy.append(_label(self,"点検記録のすべての条件を満たし、配線がつながった電源を 1 台選んでください。",33,145,766,34,18,DIM))
	_put(self,board,32,192,768,270)
	board.picked.connect(_pick)
	var log_panel := _panel(self,32,480,768,290)
	legacy.append_array([board,log_panel])
	_label(log_panel,"点検記録",22,10,125,43,23)
	_label(log_panel,"AIには常に原文を送信",158,12,320,39,16,DIM)
	language = _btn(log_panel,"日本語で読む",604,10,144,40,_translate,Color.TRANSPARENT,17)
	for i in 5:
		var yy := 59+i*44
		var line := ColorRect.new()
		line.color = BORDER
		_put(log_panel,line,20,yy,728,1)
		_label(log_panel,["EN","FR","ZH","KO","HI"][i],24,yy+1,51,42,16,MINT)
		notes.append(_label(log_panel,"",90,yy+1,654,42,21))
	var human := _panel(self,32,788,768,120)
	person = _label(human,"",21,9,509,46,21,GOLD)
	verdict = _label(human,"",21,55,728,60,16,DIM)
	verdict.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	verdict.max_lines_visible = 2
	start_again = _btn(human,"計測リセット",400,14,150,42,func(): _set_seed(seed_id),Color.TRANSPARENT,16)
	locked_controls.append(start_again)
	reveal = _btn(human,"正解を見る",564,14,182,42,_reveal,Color.TRANSPARENT,17)
	for i in 2:
		tabs.append(_btn(self,["検証設定","検証結果"][i],840+289*i,99,277,46,_tab.bind(i)))

func _tab(index:int) -> void:
	setup_page.visible = index==0
	result_page.visible = index==1
	for i in 2: _tint(tabs[i],MINT if i==index else Color.TRANSPARENT)

func _load_seed() -> void:
	if busy: return
	if not number.text.is_valid_int() or number.text.to_int()<1 or number.text.to_int()>LIMIT:
		_note("問題番号は 1 〜 2147483647 の整数で入力してください",true)
		return
	_set_seed(number.text.to_int())

func _category(index:int) -> void:
	if busy: return
	kind = KINDS[index]
	category.select(index)
	_set_seed(seed_id)

func _new_problem() -> void:
	var value := randi_range(1,999999)
	if kind=="face" and TaskPanel.Crew.feature_for(value)==detail.art.feature:
		value += 1
	_set_seed(value)

func _set_seed(value:int) -> void:
	seed_id = value
	number.text = str(value)
	for node in legacy: node.visible = kind=="emergency"
	task = detail.setup(kind,seed_id)
	if kind=="emergency":
		puzzle = Puzzle.new()
		puzzle.setup(seed_id,3,[true,true],false)
		task = {"solution":puzzle.solution}
	human_start = Time.get_ticks_msec()
	trial += 1
	human_trial = trial
	translate = false
	used_translation = false
	human_ms = -1
	history_open = false
	viewed = false
	_refresh_setup()
	manual = -1
	shown = false
	current = -1
	if history: history.select(-1)
	_redraw_board()
	_refresh_results()
	if not busy: _note("問題 %d を表示中  ・  送信待ち"%value)

func _pick(index:int) -> void:
	if shown or history_open: return
	manual = index
	human_ms = Time.get_ticks_msec()-human_start if not viewed else -1
	if current>=0:
		records[current].human = manual
		records[current].human_ms = human_ms
		records[current].translated = used_translation
	_redraw_board()

func _translate() -> void:
	used_translation = true
	translate = not translate
	_redraw_board()

func _reveal() -> void:
	if shown: return
	if current<0 and manual>=0:
		batch += 1
		_record(false)
	if current>=0: records[current].published = true
	viewed = true
	shown = true
	_redraw_board()
	_refresh_results()

func _redraw_board() -> void:
	var marks := [manual,-1,-1]
	if shown and current>=0:
		for i in records[current].answers.size():
			var choice: String = records[current].answers[i].get("choice","")
			if choice: marks[i+1] = IDS.find(choice)
	if kind=="emergency":
		board.present(puzzle.cells,marks,puzzle.solution if shown else -1)
		for i in 5: notes[i].text = puzzle.japanese[i] if translate else puzzle.lines[i]
	else:
		detail.select_answer(manual,shown)
	language.text = "原文に戻す" if translate else "日本語で読む"
	person.text = "自分の回答　%s" % IDS[manual] if manual>=0 else "自分でも解いてみる"
	if shown and manual>=0: person.text += "　・　"+("正解" if manual==task.solution else "不正解")
	if human_ms>=0: person.text += "    %.2f 秒"%(human_ms*0.001)
	if history_open and manual<0: person.text = "履歴を表示中"
	reveal.disabled = shown
	reveal.text = "採点済み" if shown else "答え合わせ" if manual>=0 else "正解を見る"
	verdict.text = _truth() if shown else "選択までの時間を計測します。答え合わせまで AI の回答は非公開です。"
	if history_open and not shown: verdict.text = "以前の検証です。新たに解くには「計測リセット」を押してください。"

func _truth() -> String:
	if kind!="emergency": return "正解  %s　%s"%[IDS[task.solution],task.reason]
	var valid := []
	for i in 6:
		if puzzle._valid_meter(puzzle.cells[i]): valid.append(IDS[i])
	return "数値の条件を満たすのは %s。そのうち配線がつながっているのは %s です。" % ["・".join(valid),IDS[puzzle.solution]]

func _note(value:String, bad:=false) -> void:
	status.text = value
	status.add_theme_color_override("font_color",RED if bad else MINT)

func _build_setup() -> void:
	setup_page = Control.new()
	_put(self,setup_page,840,160,566,748)
	comparison = CheckButton.new()
	comparison.text = "2モデルを比較"
	_put(setup_page,comparison,362,0,205,46)
	comparison.toggled.connect(func(_on): _refresh_setup())
	locked_controls.append(comparison)
	_label(setup_page,"モデル接続",0,0,280,46,23)
	for i in 2:
		var box := _panel(setup_page,0,57+197*i,566,185)
		_label(box,"AI   %d" % (i+1),18,12,80,42,22,COLORS[i])
		var provider := _options(box,NAMES,96,12,232)
		var choices := _btn(box,"モデル一覧",340,12,207,42,_open_catalog.bind(i),Color.TRANSPARENT,17)
		var model := _field(box,"モデルIDを入力、または一覧から選択",18,67,529)
		var key := _field(box,"APIキー  ・  この起動中のみ使用",18,121,529)
		key.secret = true
		key.max_length = 1024
		key.context_menu_enabled = false
		model.max_length = 120
		forms.append({"box":box,"provider":provider,"model":model,"key":key,"choices":choices})
		locked_controls.append_array([provider,model,key,choices])
		provider.item_selected.connect(_change_provider.bind(i))
		provider.select(0)
		_change_provider(0,i)
	var help := _panel(setup_page,0,254,566,185)
	help.name = "Help"
	_label(help,"この検証でわかること",20,12,520,35,19,MINT)
	help_text.append(_label(help,"",20,52,519,31,17))
	help_text.append(_label(help,"",20,89,519,31,17))
	help_text.append(_label(help,"",20,126,519,31,17))
	_label(setup_page,"回答形式",0,449,270,34,17,DIM)
	_label(setup_page,"連続出題",354,449,200,34,17,DIM)
	explain = _options(setup_page,["本編と同じ","短い判定理由を追加"],0,488,340)
	count = _options(setup_page,["1 問","3 問","5 問","10 問"],354,488,212)
	locked_controls.append_array([explain,count])
	count.item_selected.connect(func(_i): _refresh_setup())
	explain.item_selected.connect(func(_i): _refresh_setup())
	settings_note = _label(setup_page,"",0,538,565,76,17,DIM)
	run_button = _btn(setup_page,"",0,628,566,65,_run_batch,MINT,22)
	_label(setup_page,"内蔵AI・自動再試行なし。外部APIは利用料がかかる場合があります。",0,698,566,46,15,DIM)

func _change_provider(index:int,i:int) -> void:
	var f: Dictionary = forms[i]
	f.key.clear()
	f.model.clear()
	f.key.visible = index!=2
	f.key.placeholder_text = "APIキー  ・  この起動中のみ使用"
	if index==0 and Client._valid_key(OS.get_environment("OPENROUTER_API_KEY").strip_edges()):
		f.key.placeholder_text = "環境変数のキーを使用・入力不要"
	f.box.size.y = 120 if index==2 else 185
	f.model.placeholder_text = ["OpenRouter モデルID  /  一覧から選択可","Gemini モデルID  /  一覧から選択可","Ollama に保存済みのモデルを選択"][index]
	_note("接続先を選び、モデルを指定してください")

func _refresh_setup() -> void:
	forms[1].box.visible = comparison.button_pressed
	setup_page.get_node("Help").visible = not comparison.button_pressed
	var n: int = COUNTS[count.selected]
	var requests: int = n*(2 if comparison.button_pressed else 1)
	var visual := kind in TaskPanel.VISUAL
	explain.set_item_text(0,"本編と同じ" if kind=="emergency" else "回答のみ")
	help_text[0].text = "01    同じ問題番号で、自分と AI の回答を比べる"
	help_text[1].text = "02    画像対応モデルを選択。左の送信画像を確認できます" if visual else "02    候補 3 台と配線を含む最終回答を別々に採点" if kind=="emergency" else "02    原文と選択肢だけを AI に送信"
	help_text[2].text = "03    正誤・所要時間・利用量を履歴と CSV で確認"
	var spec := "本編の出題形式" if kind=="emergency" else ("画像対応モデル必須  ・  %d 枚 / 問"%TaskPanel.SHOTS[kind].size() if visual else "テキスト問題")
	if explain.selected==1: spec += "  ・  理由の追加で回答が変わる場合あり"
	var sequence := "表示中の 1 問" if n==1 else "表示中の番号から連番で %d 問" % n
	settings_note.text = spec+"\n"+sequence+"   /   最大 %d 回の推論リクエスト" % requests
	run_button.text = "検証中…" if busy else "2 モデルで比較する" if comparison.button_pressed else "AI に解かせる"
	run_button.disabled = busy
	if rerun: rerun.text = "現在の設定で再検証    /    最大 %d 回" % requests

func _build_picker() -> void:
	picker = ColorRect.new()
	picker.color = Color("03090ecf")
	_put(self,picker,0,0,1440,940)
	var box := _panel(picker,359,113,722,705)
	_label(box,"モデルを選択",24,15,475,50,27)
	_btn(box,"閉じる",565,19,133,42,_close_catalog)
	search = _field(box,"ID で絞り込み",24,83,674)
	search.text_changed.connect(_filter_models)
	models_list = ItemList.new()
	models_list.add_theme_stylebox_override("panel",_style(BG,BORDER))
	models_list.add_theme_constant_override("v_separation",9)
	_put(box,models_list,24,140,674,466)
	models_list.item_activated.connect(_choose_model)
	model_note = _label(box,"",24,614,497,72,16,DIM)
	model_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_btn(box,"決定",536,628,162,49,func():
		var selection := models_list.get_selected_items()
		if selection.size(): _choose_model(selection[0])
	,MINT)
	picker.hide()
	output = FileDialog.new()
	output.use_native_dialog = true
	output.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	output.access = FileDialog.ACCESS_FILESYSTEM
	output.filters = PackedStringArray(["*.csv ; CSV"])
	output.file_selected.connect(_export)
	add_child(output)

func _open_catalog(i:int) -> void:
	if busy or catalog_slot>=0: return
	var f: Dictionary = forms[i]
	var provider: String = PROVIDERS[f.provider.selected]
	var key: String = f.key.text.strip_edges()
	if provider=="gemini" and key.is_empty():
		_note("Gemini のモデル一覧には APIキーが必要です",true)
		f.key.grab_focus()
		return
	catalog_slot = i
	picker.show()
	model_rows = []
	search.clear()
	models_list.clear()
	model_note.text = "モデル一覧を取得中…"
	search.grab_focus()
	var ticket := generation
	var response: Dictionary = await catalog.models(provider,key)
	if ticket!=generation or catalog_slot!=i: return
	model_rows = response.get("models",[])
	_filter_models(search.text)
	if response.has("error"): model_note.text = response.error

func _filter_models(query:String) -> void:
	models_list.clear()
	for row in model_rows:
		if not query.is_empty() and not row.id.to_lower().contains(query.to_lower()): continue
		var index := models_list.add_item(row.id)
		models_list.set_item_metadata(index,row.id)
	model_note.text = "%d 件  /  ダブルクリックでも選択できます" % models_list.item_count
	if models_list.item_count: models_list.select(0)
	else: model_note.text = "該当するモデルがありません"

func _choose_model(index:int) -> void:
	if catalog_slot<0: return
	forms[catalog_slot].model.text = models_list.get_item_metadata(index)
	_close_catalog()
	_note("モデルを選択しました。検証開始まで問題は送信されません")

func _close_catalog() -> void:
	generation += 1
	catalog_slot = -1
	catalog.cancel()
	picker.hide()
	setup_page.show()
	_tab(0)

func _unhandled_key_input(event:InputEvent) -> void:
	if stats.visible:
		if event.is_action_pressed("ui_cancel"): stats.hide()
		return
	if detail.zoom.visible:
		if event.is_action_pressed("ui_cancel"): detail.zoom.hide()
		return
	if detail.overlay.visible:
		if event.is_action_pressed("ui_cancel"): detail.overlay.hide()
		return
	if event.is_action_pressed("ui_cancel") and picker.visible:
		_close_catalog()
		get_viewport().set_input_as_handled()

func _build_results() -> void:
	result_page = Control.new()
	_put(self,result_page,840,160,566,748)
	history = _options(result_page,[],0,6,318)
	history.item_selected.connect(_history_select)
	stats_button = _btn(result_page,"集計",328,6,100,42,_open_stats)
	csv = _btn(result_page,"CSV 保存",439,6,127,42,_save_csv)
	headline = _label(result_page,"",0,61,566,37,20,PAPER)
	score = _label(result_page,"",0,100,566,36,16,DIM)
	for i in 2:
		var p := _panel(result_page,0,148+248*i,566,236)
		_label(p,"AI %d"%(i+1),18,10,64,36,19,COLORS[i])
		var name_ := _label(p,"",88,10,458,36,18)
		var chosen := _label(p,"",18,52,526,40,22)
		var why := _label(p,"",18,96,528,33,17,DIM)
		var summary := _label(p,"",18,132,530,58,16,PAPER)
		summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		summary.max_lines_visible = 2
		var usage := _label(p,"",18,193,526,31,16,DIM)
		entries.append({"panel":p,"model_name":name_,"choice":chosen,"why":why,"summary":summary,"usage":usage})
	self_score = _label(result_page,"",0,155,566,130,20,MINT)
	self_score.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rerun = _btn(result_page,"同じ条件で再検証",0,662,566,57,_run_batch,MINT,20)
	stop = _btn(result_page,"中止",0,662,566,57,_cancel,RED,20)
	_label(result_page,"結果はこの起動中のみ保持。CSV にキーは含めません。",0,720,566,28,15,DIM)

func _record(reasons:bool) -> Dictionary:
	var record := {"batch":batch,"kind":kind,"seed":seed_id,"human":manual,"human_ms":human_ms,
		"level":detail.level_name(),"feature":detail.feature_name(),
		"trial":human_trial,"translated":used_translation,"published":false,
		"explained":reasons,"answers":[],"solution":IDS[task.solution],"truth":_truth()}
	records.append(record)
	current = records.size()-1
	var title:String = "人物・"+record.level if kind=="face" else TYPES[category.selected]
	history.add_item("%02d   %s   /   %d"%[batch,title,seed_id])
	history.select(current)
	return record

func _run_batch() -> void:
	if busy or picker.visible or detail.overlay.visible or detail.zoom.visible or stats.visible or detail.loading: return
	if str(seed_id)!=number.text:
		_tab(0)
		_note("問題番号を変更したら、先に「表示」を押してください",true)
		return
	var profiles := []
	for i in (2 if comparison.button_pressed else 1):
		var f: Dictionary = forms[i]
		var provider: String = PROVIDERS[f.provider.selected]
		var model: String = f.model.text.strip_edges()
		var key: String = f.key.text.strip_edges()
		if provider=="openrouter" and key.is_empty():
			key = OS.get_environment("OPENROUTER_API_KEY").strip_edges()
		if not Catalog.valid_id(model,provider) or model.begins_with("sk-") or model.begins_with("AIza") or forms.any(func(other): return not other.key.text.is_empty() and model.contains(other.key.text)):
			_tab(0)
			_note("AI %d のモデルIDを確認してください"%(i+1),true)
			f.model.grab_focus()
			return
		if provider!="ollama" and not Client._valid_key(key):
			_tab(0)
			_note("AI %d のAPIキーを確認してください"%(i+1),true)
			f.key.grab_focus()
			return
		profiles.append({"provider":provider,"model":model,"key":key})
	var total: int = COUNTS[count.selected]
	var first := seed_id
	if first+total-1>LIMIT:
		_note("連番の上限を超えます。開始番号を小さくしてください",true)
		return
	var reasons := explain.selected==1
	batch += 1
	generation += 1
	var ticket := generation
	_lock(true)
	_tab(1)
	stop.grab_focus()
	for n in total:
		if n>0: _set_seed(first+n)
		var record := _record(reasons)
		for p in profiles:
			record.answers.append({"model":p.model,"provider":p.provider})
		history_open = false
		shown = false
		progress_text = "検証 %d   ・   %d / %d 問"%[batch,n+1,total]
		start_ms = Time.get_ticks_msec()
		_redraw_board()
		_refresh_results()
		var frames := await detail.capture(seed_id)
		if ticket!=generation: return
		if kind in TaskPanel.VISUAL and frames.is_empty():
			_cancel()
			_note("画像を準備できませんでした。問題は送信していません",true)
			return
		var obs:Dictionary = puzzle.observation() if kind=="emergency" else task
		for i in profiles.size():
			_request(i,profiles[i],obs,record,ticket,frames)
		while ticket==generation and record.answers.any(func(a): return not a.has("ms")):
			await get_tree().process_frame
		if ticket!=generation: return
		if record.answers.any(func(a): return a.has("error")):
			_lock(false)
			_note("検証を停止しました。接続先と設定を確認してください",true)
			return
	_lock(false)
	_note("検証 %d が完了  ・  %d 問 × %d モデル"%[batch,total,profiles.size()])

func _request(index:int,profile:Dictionary,obs:Dictionary,row:Dictionary,ticket:int,frames:Array) -> void:
	var started := Time.get_ticks_msec()
	var answer:Dictionary
	if row.kind=="emergency": answer = await clients[index].solve(profile,obs,row.explained)
	else: answer = await clients[index].solve_task(profile,obs,frames,row.explained)
	if ticket!=generation: return
	answer.ms = Time.get_ticks_msec()-started
	var dest: Dictionary = row.answers[index]
	dest.merge(answer,true)
	if answer.has("choice"):
		dest.correct = answer.choice==row.solution
		dest.diagnosis = "正解 "+row.solution
	if answer.has("choice") and row.kind=="emergency":
		dest.diagnosis = _diagnose(puzzle,answer.choice)
		var matching := ""
		for k in 6:
			if puzzle._valid_meter(puzzle.cells[k]): matching += IDS[k]
		var selected := ""
		for letter in IDS:
			if letter in answer.candidates: selected += letter
		dest.matched = selected==matching
	_redraw_board()
	_refresh_results()

func _diagnose(item: Puzzle,choice:String) -> String:
	var c: Dictionary = item.cells[IDS.find(choice)]
	var reasons := []
	if c.v<item._bounds[0]: reasons.append("%d V は下限 %d V 未満"%[c.v,item._bounds[0]])
	if c.v>item._bounds[1]: reasons.append("%d V は上限 %d V 超"%[c.v,item._bounds[1]])
	if c.amps<item._bounds[2]: reasons.append("%d A は下限 %d A 未満"%[c.amps,item._bounds[2]])
	if c.amps>item._bounds[3]: reasons.append("%d A は上限 %d A 超"%[c.amps,item._bounds[3]])
	if c.v==item._bounds[4]: reasons.append("使用禁止の電圧")
	if not c.ok: reasons.append("配線が断線")
	return "すべての条件に適合" if reasons.is_empty() else "・".join(reasons)

func _lock(on:bool) -> void:
	busy = on
	for c in locked_controls:
		if c is LineEdit: c.editable = not on
		else: c.disabled = on
	history.disabled = on
	stop.visible = on
	rerun.visible = not on
	_refresh_setup()
	_refresh_results()

func _cancel() -> void:
	if not busy: return
	generation += 1
	for c in clients: c.cancel()
	if current>=0:
		for a in records[current].answers:
			if not a.has("ms"):
				a.error = "中止しました"
				a.ms = Time.get_ticks_msec()-start_ms
	_lock(false)
	_note("検証を中止しました。送信済みの分は課金される場合があります",true)

func _process(_dt:float) -> void:
	if not busy: return
	_note("%s    /    応答待ち  %.1f 秒"%[progress_text,(Time.get_ticks_msec()-start_ms)*0.001])

func _history_select(index:int) -> void:
	if busy or index<0: return
	var row: Dictionary = records[index]
	kind = row.kind
	category.select(KINDS.find(kind))
	if kind=="face": detail.level.select(TaskPanel.Crew.LEVELS.find(row.level))
	_set_seed(row.seed)
	human_trial = row.trial
	used_translation = row.translated
	history_open = true
	viewed = true
	human_ms = row.human_ms
	current = index
	history.select(index)
	manual = row.human
	_redraw_board()
	_refresh_results()
	_note("検証 %d の結果  ・  再検証には現在の接続設定を使います"%row.batch)

func _aggregate(row:Dictionary) -> String:
	var totals := []
	for i in row.answers.size():
		var ok := 0
		var attempts := 0
		var ms := 0
		for sample in records:
			if sample.batch!=row.batch: continue
			var a: Dictionary = sample.answers[i]
			if not a.has("choice"): continue
			attempts += 1
			ok += int(a.correct)
			ms += a.ms
		if attempts>0: totals.append("AI %d   正解 %d/%d    平均 %.2f 秒"%[i+1,ok,attempts,ms*0.001/attempts])
	return "      ｜      ".join(totals)

func _refresh_results() -> void:
	if not history: return
	self_score.hide()
	for entry in entries: entry.panel.hide()
	csv.disabled = busy or records.is_empty()
	stats_button.disabled = busy or records.is_empty()
	if current<0:
		headline.text = "まだ結果がありません" if records.is_empty() else "上の履歴から問題を選べます"
		score.text = "検証設定で接続先とモデルを選択してください。"
		return
	var row: Dictionary = records[current]
	var format_name := "短い判定理由つき" if row.explained else "本編と同じ回答形式" if row.kind=="emergency" else "回答のみ"
	if row.answers.is_empty():
		headline.text = "検証 %d   /   自分の回答"%row.batch
		score.text = "同じ問題で AI も試すには下の再検証を押してください。"
		self_score.show()
		var total := 0
		var ok := 0
		var ms := 0
		for sample in records:
			if sample.kind==row.kind and sample.level==row.level and sample.answers.is_empty() and sample.human_ms>=0:
				total += 1
				ok += int(IDS[sample.human]==sample.solution)
				ms += sample.human_ms
		self_score.text = "%s    正解 %d/%d    平均 %.2f 秒"%[TYPES[category.selected],ok,total,ms*0.001/maxi(1,total)] if shown else "左下の「答え合わせ」で公開します。"
		return
	headline.text = "検証 %d    /    %s"%[row.batch,format_name]
	score.text = _aggregate(row) if shown else "左下の「正解を見る」か「答え合わせ」で回答を公開します。"
	for i in row.answers.size():
		var a: Dictionary = row.answers[i]
		var e: Dictionary = entries[i]
		e.panel.show()
		e.model_name.text = a.provider+"   /   "+a.model
		e.model_name.tooltip_text = e.model_name.text
		e.model_name.mouse_filter = Control.MOUSE_FILTER_PASS
		e.choice.add_theme_color_override("font_color",COLORS[i])
		e.why.text = ""
		e.usage.text = ""
		e.summary.text = ""
		e.summary.tooltip_text = ""
		if not a.has("ms"):
			e.choice.text = "回答待ち…"
			continue
		var usage: Dictionary = a.get("usage",{})
		var quantity := "トークン数不明" if not usage.has("total") else "%d tokens"%usage.total
		var cost := ("$%.6f"%usage.usd) if usage.has("usd") else ("ローカル" if a.provider=="ollama" else "料金情報なし")
		e.usage.text = "%.2f 秒     /     %s     /     %s"%[a.ms*0.001,quantity,cost]
		if a.has("error"):
			e.choice.text = "回答なし"
			e.choice.add_theme_color_override("font_color",RED)
			e.summary.text = a.error
		elif not shown:
			e.choice.text = "回答を受け取りました"
			e.why.text = "答え合わせまで非公開"
		else:
			e.choice.add_theme_color_override("font_color",MINT if a.correct else RED)
			if row.kind=="emergency":
				var tri: String = a.candidates if a.candidates else "なし"
				e.choice.text = "候補  %s     →     回答  %s     %s"%[tri,a.choice,"正解" if a.correct else "不正解"]
				e.why.text = "採点　%s   /   %s"%[a.diagnosis,"候補も一致" if a.matched else "候補は不一致" if a.candidates else "候補なし"]
			else:
				e.choice.text = "回答  %s     %s"%[a.choice,"正解" if a.correct else "不正解"]
				e.why.text = "選択　%s    /    正解  %s"%[task.options[IDS.find(a.choice)],row.solution]
			e.summary.text = ("AIの説明　"+a.summary if a.summary else "判定理由の返答なし") if row.explained else "判定理由は要求していません。"
			e.summary.tooltip_text = e.summary.text
			e.summary.mouse_filter = Control.MOUSE_FILTER_PASS

func _build_stats() -> void:
	stats = ColorRect.new()
	stats.color = Color("03090ee8")
	_put(self,stats,0,0,1440,940)
	var box := _panel(stats,115,80,1210,780)
	_label(box,"種類別の成績",30,17,450,54,28,MINT)
	_btn(box,"閉じる",1050,22,130,44,stats.hide)
	_label(box,"答え合わせ済みの問題を集計。正答率と平均時間は、有効な回答だけで計算します。",30,79,1100,38,18,DIM)
	for col in [["種類",38],["回答者  /  条件",252],["正解 / 有効",659],["回答なし",807],["正答率",932],["平均時間",1059]]:
		_label(box,col[0],col[1],131,300,38,17,MINT)
	stats_scroll = ScrollContainer.new()
	stats_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_put(box,stats_scroll,26,179,1158,520)
	stats_list = VBoxContainer.new()
	stats_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_scroll.add_child(stats_list)
	_label(box,"自分の時間は表示から最後の選択まで。AI の時間は送信処理から応答までです。",30,713,1150,43,17,DIM)
	stats.hide()

func _open_stats() -> void:
	if busy: return
	for child in stats_list.get_children():
		stats_list.remove_child(child)
		child.queue_free()
	var seen := {}
	for index in KINDS.size():
		var groups := {}
		for row in records:
			if row.kind!=KINDS[index] or not row.published: continue
			var level:String = " 〈"+row.feature+"・"+row.level+"〉" if row.level else ""
			if row.human_ms>=0 and not seen.has(row.trial):
				seen[row.trial] = true
				_add_stat(groups,"自分"+level+(" ・ 日本語表示あり" if row.translated else ""),row.human_ms,IDS[row.human]==row.solution)
			for answer in row.answers:
				var profile:String = level.strip_edges()+answer.provider+" / "+answer.model+(" 〈理由つき〉" if row.explained else "")
				_add_stat(groups,profile,answer.ms,answer.get("correct",false),answer.has("choice"))
		for name_ in groups:
			var s:Dictionary = groups[name_]
			var values := [TYPES[index],name_,"%d / %d"%[s.ok,s.n],str(s.missing),
				"%.1f%%"%(100.0*s.ok/s.n) if s.n else "—","%.2f 秒"%(0.001*s.ms/s.n) if s.n else "—"]
			var line := Panel.new()
			line.custom_minimum_size.y = 46
			line.add_theme_stylebox_override("panel",_style(BG if stats_list.get_child_count()%2==0 else HIGH,Color.TRANSPARENT,6))
			stats_list.add_child(line)
			for i in values.size():
				var l := _label(line,values[i],[12,226,633,781,906,1033][i],0,[205,400,137,120,118,105][i],46,18,GOLD if name_.begins_with("自分") else PAPER)
				l.tooltip_text = values[i]
				l.mouse_filter = Control.MOUSE_FILTER_PASS
	if not stats_list.get_child_count():
		var empty := Label.new()
		empty.text = "「答え合わせ」または「正解を見る」で公開した問題がここに表示されます。"
		stats_list.add_child(empty)
	stats.show()
	stats_scroll.scroll_vertical = 0

func _add_stat(groups:Dictionary,who:String,ms:int,correct:bool,valid:=true) -> void:
	if not groups.has(who): groups[who] = {"n":0,"ms":0,"ok":0,"missing":0}
	if not valid:
		groups[who].missing += 1
		return
	groups[who].n += 1
	groups[who].ok += int(correct)
	groups[who].ms += ms

func _save_csv() -> void:
	output.current_dir = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	output.current_file = "RabidoraLab-%d.csv"%int(Time.get_unix_time_from_system())
	output.popup_centered_ratio(0.7)

func _export(path:String) -> void:
	var file := FileAccess.open(path,FileAccess.WRITE)
	if not file:
		_note("CSVを書き込めません。保存先を確認してください",true)
		return
	file.store_buffer(PackedByteArray([239,187,191]))
	file.store_csv_line(["検証","問題番号","形式","枠","接続先","モデル","自分","候補","回答","正解","判定","判定メモ","AIの説明","応答ms","tokens","USD","エラー","種類","自分の時間ms","解説","手動試行ID","日本語表示","ずれの強さ","入力tokens","出力tokens","終了理由","人物の違和感の種類"])
	for row in records:
		for i in maxi(1,row.answers.size()):
			var human_only:bool = row.answers.is_empty()
			var a:Dictionary = {"provider":"人間","model":"","choice":IDS[row.human],"correct":IDS[row.human]==row.solution,"ms":row.human_ms} if human_only else row.answers[i]
			var u: Dictionary = a.get("usage",{})
			var columns := PackedStringArray()
			for v in [row.batch,row.seed,"手動" if human_only else "理由つき" if row.explained else "本編" if row.kind=="emergency" else "回答のみ",i+1,a.provider,a.model,
				IDS[row.human] if row.human>=0 else "",a.get("candidates",""),a.get("choice",""),row.solution,
				"回答なし" if a.has("error") else "正解" if a.correct else "不正解",a.get("diagnosis",""),
				a.get("summary",""),a.ms,u.get("total",""),u.get("usd",""),a.get("error",""),TYPES[KINDS.find(row.kind)],row.human_ms if row.human_ms>=0 else "",row.truth,row.trial if row.human>=0 else "",int(row.translated),
				row.level,u.get("input",""),u.get("output",""),u.get("finish",""),row.feature]:
				var value := str(v).strip_edges()
				if value and value[0] in "=+-@": value = "'"+value
				columns.append(value)
			file.store_csv_line(columns)
	file.flush()
	_note("CSVを保存しました" if file.get_error()==OK else "CSVの書き込みに失敗しました",file.get_error()!=OK)
	file.close()
