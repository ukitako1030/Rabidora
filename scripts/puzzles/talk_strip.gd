extends Control
## The two players' answers and their latest words, below the puzzle.
const AREA := Rect2(52, 764, 1568, 128)
const NAMES := ["ルナ", "アテナ"]
const IDS := "ABCDEF"
const DARK := Color("071321")
const PANEL := Color("0c1d2b")
const EDGE := Color("334c59")
const PAPER := Color("fff4dc")
const LABEL := Color("c4d6dc")
const MUTED := Color("6f8a97")
const AMBER := Color("ffcf64")
const RED := Color("ffad91")
const TINTS := [Color("68edde"), Color("ffaccb")]

var _view := {}
var _font := SystemFont.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_font.font_names = PackedStringArray(["Meiryo", "Yu Gothic UI", "Noto Sans CJK JP", "Sans Serif"])
	_font.font_weight = 600


func present(view: Dictionary) -> void:
	_view = view
	queue_redraw()


func status() -> String:
	if str(_view.message).begins_with("スキップ中"): return _view.message
	if _view.phase != "play": return ""
	var waiting: Array = _view.get("mcp_waiting", [false,false])
	if waiting.has(true) and not _view.deciding:
		var names: String = "ルナとアテナ" if not waiting.has(false) else NAMES[waiting.find(true)]
		return names+"の MCP 接続待ち　　担当のAIに依頼文を送ってください"
	if not _view.open:
		if _view.errors[0] and _view.errors[1]:
			if _view.errors[0]=="画像を取得できませんでした": return "画像を取得できませんでした。S 長押しで先へ進めます"
			return "二人から回答がありません。S 長押しで先へ進めます"
		return "まずはそれぞれ考えます" + ("　　相談開始まで最短 %d 秒" % _view.wait if _view.wait else "")
	if _view.deciding:
		var picks: Array = _view.picks
		if picks[0] == picks[1]: return "二人の答えは %s。提出します" % IDS[picks[0]]
		return "話し合いはここまで。一方の案を提出します"
	var stage := "相談中" if _view.attempt==1 else "再相談中　%d 回目" % _view.attempt
	if _view.speaker >= 0: return stage+"　　%s が考えています" % NAMES[_view.speaker]
	return stage


func _draw() -> void:
	if _view.is_empty(): return
	draw_rect(Rect2(40, 758, 1592, 138), DARK)
	draw_rect(Rect2(52, 902, 900, 34), Color("091724"))
	_text(status(), Vector2(56, 920), 19, LABEL, 880)
	if _view.phase != "play":
		_result()
		return
	for slot in 2: _card(slot)


func _card(slot: int) -> void:
	var box := Rect2(AREA.position + Vector2(790 * slot, 0), Vector2(778, AREA.size.y))
	var tint: Color = TINTS[slot]
	var active: bool = _view.speaking == slot
	_box(box, Color("16303d") if active else PANEL, tint if active else EDGE, 3 if active else 1)
	var side := Rect2(box.position, Vector2(124, box.size.y))
	_text(NAMES[slot], Vector2(side.position.x, side.position.y + 25), 21, tint, side.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	var pick: int = _view.picks[slot]
	var letter: String = IDS[pick] if pick >= 0 else "？"
	_text(letter, Vector2(side.position.x, side.position.y + 74), 58, AMBER if pick >= 0 else MUTED, side.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	if _view.open and pick >= 0:
		var first: int = _view.opening_picks[slot]
		var label := "提出OK" if _view.settled[slot] else "検討中"
		if first >= 0 and first != pick: label = "%s→%s  %s" % [IDS[first], letter, label]
		_text(label, Vector2(side.position.x, side.position.y + 113), 16, tint if _view.settled[slot] else LABEL, side.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	draw_line(box.position + Vector2(124, 14), box.position + Vector2(124, box.size.y - 14), EDGE)
	var words: String = _view.latest[slot]
	var ink := PAPER if active else LABEL
	if not _view.open:
		words = "回答なし" if _view.errors[slot] else "仮回答を決めました" if _view.ready[slot] else "考え中…"
	elif words.is_empty(): words = "もう一度考え中…" if _view.attempt>1 else "相棒の答えを確認中…"
	if _view.get("mcp_waiting", [false,false])[slot] and not _view.deciding: words = "MCP 接続待ち"
	_paragraph(words, Rect2(box.position + Vector2(146, 10), Vector2(616, box.size.y - 20)), ink)


func _result() -> void:
	var won: bool = _view.phase == "won"
	var held: bool = _view.phase == "unresolved"
	var tint := AMBER if won else LABEL if held else RED
	_box(AREA, Color("101f2b").lerp(tint, 0.10), tint, 3)
	_text("正解" if won else "保留" if held else "はずれ", Vector2(AREA.position.x, AREA.get_center().y), 46, tint, 250, HORIZONTAL_ALIGNMENT_CENTER)
	draw_line(AREA.position + Vector2(250, 18), AREA.position + Vector2(250, 110), EDGE)
	_paragraph(_view.reason, Rect2(AREA.position + Vector2(280, 10), Vector2(1260, 108)), PAPER)


func _box(box: Rect2, fill: Color, edge: Color, width: int) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(width)
	style.set_corner_radius_all(8)
	draw_style_box(style, box)


# Shrinks long text until all of it fits.
func _paragraph(text: String, box: Rect2, ink: Color) -> void:
	var flags := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	var pixels := 27
	var size := _font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, box.size.x, pixels, -1, flags)
	while pixels > 13 and size.y > box.size.y:
		pixels -= 1
		size = _font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, box.size.x, pixels, -1, flags)
	var top := box.position.y + (box.size.y - size.y) / 2 + _font.get_ascent(pixels)
	draw_multiline_string(_font, Vector2(box.position.x, top), text, HORIZONTAL_ALIGNMENT_LEFT, box.size.x, pixels, -1, ink, flags)


func _text(value: String, at: Vector2, pixels: int, ink: Color, width: float, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var drop := (_font.get_ascent(pixels) - _font.get_descent(pixels)) * 0.5
	draw_string(_font, (at + Vector2(0, drop)).round(), value, align, width, pixels, ink)
