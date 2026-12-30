extends Control

signal command(key: String, actor: int)

const Crew := preload("res://scripts/puzzles/crew/crew_board.gd")
const Optical := preload("res://scripts/puzzles/optical.gd")
const Spatial := preload("res://scripts/puzzles/spatial.gd")
# Stripe edges are 80 px apart and move 7 px a tick. Ten ticks looked like 10 px backwards.
const SHOTS := {
	"space":["","left","left","left"], "cube":["","left left","up"],
	"motion":[0,2,4,6],"dots":[0,10,20,30],"face":[0],"shadow":[0]
}
const DOTS := preload("res://scripts/puzzles/dots.gdshader")
const IDS := "ABCD"
const SHAPES := ["丸", "三角", "星", "ハート"]
const SHAPE_MARKS := ["●", "▲", "★", "♥"]
const CREW_SIZE := Vector2i(736, 350)
const DOT_SIZE := Vector2i(576, 324)
const DURATION := 2.0
const BOARD := Rect2(52, 218, 988, 536)
const ANSWERS := Rect2(1060, 218, 560, 536)
const STIMULUS := Rect2(158, 281, 776, 436.5)
const DARK := Color("071321")
const PANEL := Color("0c1d2b")
const EDGE := Color("385361")
const PAPER := Color("fff4dc")
const LABEL := Color("c4d6dc")
const MUTED := Color("8ba7b4")
const MINT := Color("68edde")
const AMBER := Color("ffcf64")
const PINK := Color("ffaccb")
const RED := Color("ffad91")

var _kind := ""
var _seed_id := 0
var _generation := 0
var _task := {}
var _view := {}
var _crew: Crew
var _surface: Control
var _spatial: Spatial
var _turns := {}
var _advance: Button
var _skip: Button
var _again: Button
var _back: Button
var _dots: ColorRect
var _shift := 2
var _salt := 0
var _elapsed := 0.0
var _played := false
var _shown := 0
var _rest := 0.0
var _samples := []
var _font := SystemFont.new()
var _options: Array[Button] = []
var _portraits: Array[Button] = []
var _launch: Button
var _stop: Button
var _confirm: Button
var _ask: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	_font.font_names = PackedStringArray(["Meiryo", "Yu Gothic UI", "Noto Sans CJK JP", "Sans Serif"])
	_font.font_weight = 600
	_back = _button("タイトルへ", Rect2(1468, 22, 152, 40), _emit.bind("exit"), 18)
	_back.accessibility_name = "タイトルへ"
	_skip = _button("スキップ",Rect2(1042,22,190,40),_emit.bind("skip"),18)
	_advance = _button("冒険へ戻る",Rect2(1248,22,202,40),_emit.bind("adventure"),18)
	_again = _button("別の問題",Rect2(1248,22,202,40),_emit.bind("refresh"),18)
	for direction in ["left","right","up","down","reset"]:
		var title: String = {"left":"← 左","right":"右 →","up":"↑ 上","down":"↓ 下","reset":"元に戻す"}[direction]
		_turns[direction] = _button(title,Rect2(0,226,128,40),rotate_view.bind(direction),18)
	for index in 4:
		var answer := _button("", Rect2(1080, 333 + index * 91, 520, 74),
			_emit.bind(IDS[index]), 27)
		answer.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_options.append(answer)
		var portrait := _button("", Rect2(70 + index * 239.2, 274, 231, 454),
			_emit.bind(IDS[index]))
		portrait.accessibility_name = "隊員 %s を選ぶ" % IDS[index]
		for style in ["normal", "disabled", "focus"]:
			portrait.add_theme_stylebox_override(style, StyleBoxEmpty.new())
		portrait.add_theme_stylebox_override("hover", _style(Color(MINT, 0.035), Color(MINT, 0.55)))
		portrait.add_theme_stylebox_override("pressed", _style(Color(MINT, 0.08), MINT))
		_portraits.append(portrait)
	_launch = _button("▶  再生   Space", Rect2(419, 470, 254, 58), _toggle_playback)
	_stop = _button("■  停止   Space", Rect2(838, 229, 178, 36), _toggle_playback, 17)
	_ask = _button("", Rect2(1054, 828, 260, 55), _emit.bind("ask"), 19)
	_confirm = _button("", Rect2(1330, 828, 290, 55), _emit.bind("confirm"))
	set_process(false)
	_update_controls()


func setup(kind: String, seed_id: int) -> Dictionary:
	_generation += 1
	_kind = kind
	_seed_id = seed_id
	_view.clear()
	_samples = []
	_shown = 0
	_rest = 0
	_elapsed = 0.0
	_played = false
	set_process(false)
	for visual in [_crew, _dots, _spatial, _surface if _surface is Optical else null]:
		if is_instance_valid(visual):
			remove_child(visual)
			visual.queue_free()
	_crew = null
	_dots = null
	_spatial = null
	_surface = null
	if kind == "face":
		_crew = _crew_board()
		_crew.position = Vector2(68, 274)
		_crew.scale = Vector2.ONE * 1.3
		add_child(_crew)
		move_child(_crew, 0)
		_task = _crew.setup(kind, seed_id)
	elif kind in ["space","cube"]:
		_spatial = Spatial.new()
		_spatial.position = Vector2(68,274)
		_spatial.scale = Vector2.ONE * 1.3
		add_child(_spatial)
		move_child(_spatial,0)
		_task = _spatial.setup(kind,seed_id)
	elif kind in ["motion","shadow"]:
		var optical := _optical_board()
		add_child(optical)
		move_child(optical,0)
		_task = optical.setup(kind,seed_id)
		_surface = optical
		if kind=="motion":
			optical.trial_frame(0)
			optical.hide()
			_task.question = "縦縞は左右どちらへ流れている？"
	else:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_id + "dots".hash()
		var solution := rng.randi_range(0, SHAPES.size() - 1)
		_shift = 2 if rng.randi_range(0, 1) == 0 else -2
		_salt = rng.randi_range(0, 999999999)
		_task = {
			"title": "動く隠し絵",
			"question": "背景と逆向きに動く点は、何の形を作っている？",
			"options": SHAPES.duplicate(),
			"solution": solution,
			"reason": "背景と逆向きに流れる点を追うと「%s」が浮かび上がります。" % SHAPES[solution],
		}
		_dots = _dot_surface(solution, _salt, STIMULUS.size)
		_dots.position = STIMULUS.position
		_dots.hide()
		add_child(_dots)
		_surface = _dots
	_update_controls()
	queue_redraw()
	return _task.duplicate(true)


func capture() -> Array:
	if not is_inside_tree() or _task.is_empty() or DisplayServer.get_name() == "headless":
		return []
	if not _samples.is_empty():
		return _samples.duplicate()
	var generation := _generation
	var moving := _kind in ["motion","dots"]
	var viewport := SubViewport.new()
	viewport.size = DOT_SIZE if moving else CREW_SIZE
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var sample: Control
	match _kind:
		"face": sample = _crew_board()
		"dots": sample = _dot_surface(_task.solution,_salt,DOT_SIZE)
		"motion","shadow": sample = _optical_board(true)
		_: sample = Spatial.new()
	viewport.add_child(sample)
	if _kind!="dots": sample.setup(_kind,_seed_id)
	var images := []
	var frames: Array = SHOTS[_kind]
	for step in frames:
		match _kind:
			"dots": sample.material.set_shader_parameter("shift", step * _shift)
			"motion": sample.trial_frame(step)
			"space","cube":
				for direction in step.split(" ",false): sample.turn(direction)
		await RenderingServer.frame_post_draw
		if not is_inside_tree() or _generation != generation:
			break
		var image := viewport.get_texture().get_image()
		if image == null or image.is_empty():
			break
		images.append(Marshalls.raw_to_base64(image.save_png_to_buffer()))
	viewport.queue_free()
	if images.size() != frames.size():
		return []
	_samples = images
	return _samples.duplicate()


func present(view: Dictionary) -> void:
	if _view == view:
		return
	var old_phase: String = _view.get("phase", "play")
	_view = view.duplicate(true)
	var phase: String = _view.get("phase", "play")
	if _crew:
		_crew.revealed = phase == "won"
		_crew.queue_redraw()
	if _kind in ["motion","dots"] and phase != old_phase:
		_stop_playback()
	if view.get("consult",false) or (view.get("mode", "") == "watch" and _spatial): set_process(true)
	if _dots and phase == "play" and view.mode == "watch" and (not _played or old_phase != phase):
		_toggle_playback()
	_update_controls()
	queue_redraw()


func _optical_board(raw := false) -> Optical:
	var art := Optical.new()
	art.size = DOT_SIZE if _kind=="motion" else CREW_SIZE
	art.mouse_filter = MOUSE_FILTER_IGNORE
	art.clip_contents = true
	if not raw:
		art.position = STIMULUS.position if _kind=="motion" else Vector2(68,274)
		art.scale = Vector2.ONE * (STIMULUS.size.x / DOT_SIZE.x if _kind=="motion" else 1.3)
	return art


func rotate_view(direction: String) -> void:
	if not _spatial or _view.get("mode", "") == "watch": return
	if direction=="reset": _spatial.reset_view()
	else: _spatial.turn(direction)


func _crew_board() -> Crew:
	var crew := Crew.new()
	crew.size = CREW_SIZE
	crew.mouse_filter = MOUSE_FILTER_IGNORE
	return crew


func _dot_surface(shape: int, salt: int, dimensions: Vector2) -> ColorRect:
	var surface := ColorRect.new()
	surface.size = dimensions
	surface.mouse_filter = MOUSE_FILTER_IGNORE
	var effect := ShaderMaterial.new()
	effect.shader = DOTS
	effect.set_shader_parameter("kind", shape)
	effect.set_shader_parameter("salt", salt)
	effect.set_shader_parameter("shift", 0)
	surface.material = effect
	return surface


func _toggle_playback() -> void:
	if _kind not in ["motion","dots"]:
		return
	if _surface.visible:
		_stop_playback()
		return
	_elapsed = 0.0
	_played = true
	if _dots: _dots.material.set_shader_parameter("shift", 0)
	else: (_surface as Optical).trial_frame(0)
	_surface.show()
	set_process(true)
	_update_controls()
	queue_redraw()


func _stop_playback() -> void:
	_surface.hide()
	_rest = 0
	set_process(_view.get("consult",false))
	_update_controls()
	queue_redraw()


# Spectators see the same turns and movements the two players were given.
func _show_again(delta: float) -> void:
	_rest += delta
	if _spatial:
		if _rest<2.6: return
		_rest = 0
		_shown = (_shown+1)%SHOTS[_kind].size()
		if _shown==0: _spatial.reset_view()
		else:
			for direction in SHOTS[_kind][_shown].split(" ",false): _spatial.turn(direction)
		queue_redraw()
	elif _kind in ["motion","dots"] and _view.get("phase")=="play" and _rest>=1.6:
		_rest = 0
		_toggle_playback()

func _process(delta: float) -> void:
	if (_view.get("consult",false) or (_view.get("mode", "") == "watch" and _spatial)) and not (_surface and _kind in ["motion","dots"] and _surface.visible):
		_show_again(delta)
		return
	_elapsed += delta
	if _elapsed >= DURATION:
		_stop_playback()
		return
	if _dots: _dots.material.set_shader_parameter("shift", int(_elapsed * 60.0) * _shift)
	else: (_surface as Optical).trial_frame(int(_elapsed*60.0))
	queue_redraw()


func _unhandled_key_input(event: InputEvent) -> void:
	if _kind in ["motion","dots"] and is_visible_in_tree() and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		get_viewport().set_input_as_handled()
		_toggle_playback()


func _emit(key: String) -> void:
	command.emit(key, int(_view.get("human", 0)))


func _update_controls() -> void:
	if not is_node_ready():
		return
	var mode: String = _view.get("mode", "solo")
	var phase: String = _view.get("phase", "play")
	var picks: Array = _view.get("picks", [-1, -1])
	var locked: Array = _view.get("locked", [false, false])
	var options: Array = _view.get("options", _task.get("options", []))
	var slots := _slots(mode)
	var won := phase == "won"
	var spatial_keys := ["left","right","up","down","reset"] if _kind=="cube" else ["left","right","reset"]
	for direction in _turns:
		var control: Button = _turns[direction]
		control.visible = _spatial!=null and mode != "watch" and direction in spatial_keys
		control.position.x = 1020-(spatial_keys.size()-spatial_keys.find(direction))*136
	_skip.visible = not _view.get("progress","").is_empty() and not won
	_advance.visible = _view.get("story_set",false) and mode!="watch"
	_again.visible = _view.get("single",false) and mode!="watch"
	_back.text = _view.get("back_label","タイトルへ")
	for index in _options.size():
		var button := _options[index]
		button.visible = index < options.size()
		_portraits[index].visible = _kind in ["face","shadow","space"] and phase == "play" and mode != "watch"
		if not button.visible:
			continue
		var answer := str(options[index])
		if _kind=="cube": answer = "%s      合計   %s" % [IDS[index],answer]
		if _kind=="space": answer = "立体   " + answer
		if _kind=="motion":
			button.position.y = 370+index*120
			button.size.y = 96
			answer = "A      ←    左へ" if index==0 else "B      →    右へ"
		button.text = "%s     %s  %s" % [IDS[index], SHAPE_MARKS[index], answer] if _kind == "dots" else answer
		button.disabled = phase != "play" or mode == "watch"
		var missed: bool = _view.get("consult",false) and IDS[index] in _view.rejected
		if missed: button.text += "　　はずれ"
		var active := []
		for slot in slots:
			if picks[slot] == index:
				active.append(slot)
		var correct: bool = won and _view.get("solution", -1) == index
		var tint := MINT if active.is_empty() else _slot_color(active[0])
		if correct:
			tint = AMBER
		elif phase == "wrong" and not active.is_empty():
			tint = RED
		_tint(button, tint, false, correct or not active.is_empty())
	_ask.visible = phase == "play" and mode == "hybrid"
	var asked: bool = _view.get("asked", false)
	var reveal: bool = _view.get("can_reveal", false)
	_ask.disabled = asked and not reveal
	_ask.text = "相棒に聞く   T" if not asked else ("提案を表示   T" if reveal else "相棒に依頼済み")
	_tint(_ask, MINT)
	_confirm.visible = not _view.get("consult",false) and (phase != "play" or mode != "watch")
	_confirm.text = "決定する   Enter"
	if phase == "wrong":
		_confirm.text = "再挑戦   Enter"
	elif won:
		_confirm.text = _view.get("next_label","次へ")+"   Enter"
	elif mode == "pair":
		_confirm.text = "P1 決定を解除   E" if locked[0] else "P1 決定   E"
	_tint(_confirm, AMBER, true)
	_launch.visible = _kind in ["dots","motion"] and not _surface.visible
	_launch.text = "▶  もう一度   Space" if _played else "▶  再生   Space"
	_tint(_launch, MINT, true)
	_stop.visible = _kind in ["dots","motion"] and _surface.visible
	_tint(_stop, MINT)


func _button(title: String, box: Rect2, callback: Callable, text_size := 22) -> Button:
	var button := Button.new()
	button.text = title
	button.focus_mode = FOCUS_NONE
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.add_theme_font_override("font", _font)
	button.add_theme_font_size_override("font_size", text_size)
	button.position = box.position
	button.size = box.size
	button.pressed.connect(callback)
	add_child(button)
	_tint(button, LABEL)
	return button


func _style(fill: Color, border: Color, width := 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(7)
	style.content_margin_left = 23
	style.content_margin_right = 23
	return style


func _tint(button: Button, tint: Color, filled := false, selected := false) -> void:
	var background := tint if filled else Color("112635").lerp(tint, 0.16 if selected else 0.0)
	var ink := DARK if filled else (tint if selected else PAPER)
	var border := tint if filled or selected else EDGE
	button.add_theme_stylebox_override("normal", _style(background, border, 2 if selected else 1))
	button.add_theme_stylebox_override("disabled", _style(background, border, 2 if selected else 1))
	button.add_theme_stylebox_override("hover", _style(background.lightened(0.13), tint))
	button.add_theme_stylebox_override("pressed", _style(background.darkened(0.10), tint))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, ink)
	button.add_theme_color_override("font_disabled_color", tint if selected else LABEL)


func _draw() -> void:
	_backdrop()
	draw_circle(Vector2(73, 42), 19, Color("133d43"), true, -1, true)
	draw_arc(Vector2(73, 42), 10.0, 0, TAU, 32, MINT, 2.0, true)
	draw_circle(Vector2(73, 42), 3.5, MINT, true, -1, true)
	_label("ATLAS  /  光学観測", Vector2(107, 42), 20, LABEL)
	_label(_view.get("progress",""), Vector2(375,42),21,MINT)
	_label(str(_view.get("title", _task.get("title", ""))), Vector2(52, 125), 51)
	_label(str(_view.get("question", _task.get("question", ""))), Vector2(55, 183), 25, LABEL)
	var mode: String = _view.get("mode", "solo")
	var mode_label: String = {"solo": "ひとりで観測", "pair": "ふたりで観測",
		"hybrid": "相棒と観測", "watch": "AI同士の観測"}.get(mode, "")
	var mode_box := Rect2(1468, 151, 152, 38)
	_frame(mode_box, Color("132635"))
	_label(mode_label, Vector2(mode_box.position.x, mode_box.get_center().y), 17, LABEL,
		mode_box.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	_frame(BOARD, PANEL)
	_frame(ANSWERS, PANEL)
	_draw_observation()
	_label("回答を選ぶ" if mode != "watch" else "回答候補", Vector2(1080, 249), 24)
	draw_line(Vector2(1080, 271), Vector2(1600, 271), EDGE)
	var instruction := "点の動きを追うと、図形が見えてきます。"
	match _kind:
		"motion": instruction = "再生して、流れる向きを選びます。"
		"space": instruction = "左右に回して、金色の部品を確認します。"
		"cube": instruction = "回転ボタンか I・J・K・L で回せます。"
		"shadow": instruction = "カップの絵からも選べます。"
	if mode == "watch" and _kind in ["space", "cube"]:
		instruction = "角度を自動で切り替えて観察します。"
	if _kind == "face":
		instruction = "４人の姿を見比べてください。" if mode == "watch" else "写真からも隊員を選べます。"
	_label(instruction, Vector2(1080, 302), 19, LABEL)
	_draw_footer(mode)


func _backdrop() -> void:
	draw_rect(Rect2(0, 0, 1672, 940), DARK)
	for x in range(24, 1672, 32):
		draw_line(Vector2(x, 0), Vector2(x, 940), Color("19304255"))
	for y in range(10, 940, 32):
		draw_line(Vector2(0, y), Vector2(1672, y), Color("19304255"))
	draw_rect(Rect2(0, 0, 1672, 78), Color("091724"))
	draw_rect(Rect2(0, 898, 1672, 42), Color("091724"))
	draw_rect(Rect2(0, 0, 1672, 4), EDGE)
	draw_rect(Rect2(52, 0, 272, 4), MINT)
	draw_line(Vector2(52, 77), Vector2(1620, 77), EDGE)


func _draw_observation() -> void:
	var heading: String = {"face":"隊員の全身写真","space":"立体を回す","cube":"立方体を回す","shadow":"休憩室"}.get(_kind,"光学モニター")
	if _view.get("mode", "") == "watch" and _kind in ["space", "cube"]:
		heading = "立体を観察　　角度 %d / %d" % [_shown + 1, SHOTS[_kind].size()]
	_label(heading, Vector2(72, 249), 24)
	if _kind not in ["dots","motion"]:
		draw_rect(Rect2(67, 273, 959, 457), EDGE)
		return
	_frame(STIMULUS.grow(1), Color("07151f"))
	if _surface.visible:
		var progress := STIMULUS.size.x * (1.0 - _elapsed / DURATION)
		draw_rect(Rect2(STIMULUS.position.x, 725, STIMULUS.size.x, 3), EDGE)
		draw_rect(Rect2(STIMULUS.position.x, 725, progress, 3), MINT)
	else:
		_label("再生すると、縦縞が２秒間動きます。" if _kind=="motion" else "再生すると、点が２秒間動きます。", Vector2(STIMULUS.position.x, 424),
			23, PAPER, STIMULUS.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		_label("縞や点の動きが苦手な場合は、再生を控えてください。", Vector2(STIMULUS.position.x, 560),
			17, MUTED, STIMULUS.size.x, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_footer(mode: String) -> void:
	var phase: String = _view.get("phase", "play")
	var wait: int = _view.get("wait", 0)
	var status := "観測中"
	var tint := MINT
	if phase == "won":
		status = "正解"
		tint = AMBER
	elif phase == "wrong":
		status = "もう一度観測"
		tint = RED
	elif mode == "watch" and wait > 0:
		status = "回答公開まで %d 秒" % wait
	var message := str(_view.get("message", ""))
	var reason := str(_view.get("reason", ""))
	var notice := reason if phase != "play" and not reason.is_empty() and not message.begins_with("スキップ中") else message
	_frame(Rect2(52, 769, 1568, 43), Color("101f2b").lerp(tint, 0.05))
	draw_rect(Rect2(53, 779, 3, 24), tint)
	_label(status, Vector2(72, 790), 20, tint)
	var text_size := 21
	while text_size > 13 and _font.get_string_size(notice, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size).x > 1280:
		text_size -= 1
	_label(notice, Vector2(310, 790), text_size, PAPER, 1280)
	var slots := _slots(mode)
	for column in slots.size():
		_draw_slot(mode, slots[column], column)
	var shortcuts := "← → 選択・Enter 決定"
	if mode == "pair":
		shortcuts = "P1  A D 選択・E 決定      P2  ← → 選択・Enter 決定"
	elif mode == "watch" or phase != "play":
		shortcuts = ""
	_label(shortcuts, Vector2(52, 920), 17, MUTED)
	_label("Esc 戻る     /     S長押しでスキップ", Vector2(1146, 920), 17, MUTED,
		474, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_slot(mode: String, slot: int, column: int) -> void:
	var box := Rect2(52 + 244 * column, 828, 230, 55)
	var tint := _slot_color(slot)
	var picks: Array = _view.get("picks", [-1, -1])
	var locked: Array = _view.get("locked", [false, false])
	var ready: Array = _view.get("ready", [false, false])
	var id: int = picks[slot]
	var role := "P%d" % (slot + 1)
	if mode in ["solo", "hybrid"]:
		role = "あなた" if slot == _view.get("human", 0) else "相棒"
	var state := "考え中"
	if id >= 0 and id < IDS.length():
		state = IDS[id] + ("  決定済み" if locked[slot] else "  選択中")
	elif ready[slot]:
		state = "回答あり"
	_frame(box, Color("111f2d"))
	var dot := box.position + Vector2(18, 28)
	if slot == 0:
		draw_circle(dot, 5, tint, true, -1, true)
	else:
		draw_colored_polygon(PackedVector2Array([dot + Vector2.UP * 6, dot + Vector2.RIGHT * 6,
			dot + Vector2.DOWN * 6, dot + Vector2.LEFT * 6]), tint)
	_label(role, box.position + Vector2(32, 28), 18, tint)
	_label(state, box.position + Vector2(96, 28), 18, LABEL, 118, HORIZONTAL_ALIGNMENT_RIGHT)


func _slots(mode: String) -> Array:
	return [int(_view.get("human", 0))] if mode == "solo" else [0, 1]


func _slot_color(slot: int) -> Color:
	return MINT if slot == 0 else PINK


func _frame(box: Rect2, fill: Color) -> void:
	draw_style_box(_style(fill, EDGE), box)


func _label(value: String, point: Vector2, pixels: int, ink := PAPER,
		width := -1.0, alignment := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var baseline := (_font.get_ascent(pixels) - _font.get_descent(pixels)) * 0.5
	draw_string(_font, (point + Vector2(0, baseline)).round(), value, alignment, width, pixels, ink)
