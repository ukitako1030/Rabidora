extends Control

signal picked(index: int)

const IDS := ["A", "B", "C", "D", "E", "F"]
const BG := Color("0a121b")
const CARD := Color("142532")
const EDGE := Color("314757")
const TEXT := Color("edf5f2")
const MINT := Color("58e5c2")
const AMBER := Color("ffca66")
const PURPLE := Color("baa6ff")

var _cells: Array = []
var _picks: Array = []
var _solution := -1
var _hover := -1
var _font := SystemFont.new()


func _ready() -> void:
	custom_minimum_size = Vector2(768, 270)
	mouse_filter = MOUSE_FILTER_STOP
	_font.font_names = PackedStringArray(["Cascadia Mono", "Consolas", "Noto Sans Mono", "Monospace"])
	_font.font_weight = 700
	mouse_exited.connect(_on_mouse_exited)


func present(cells: Array, picks: Array, solution: int = -1) -> void:
	_cells = cells.duplicate(true)
	_picks = picks.duplicate()
	_solution = solution
	queue_redraw()


func _box(index: int) -> Rect2:
	return Rect2((index % 3) * 260, int(index / 3.0) * 141, 248, 129)


func _at(point: Vector2) -> int:
	for i in mini(6, _cells.size()):
		if _box(i).has_point(point):
			return i
	return -1


func _get_cursor_shape(at: Vector2) -> CursorShape:
	return CURSOR_POINTING_HAND if _at(at) >= 0 else CURSOR_ARROW


func _on_mouse_exited() -> void:
	_hover = -1
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover = _at(event.position)
		queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var index := _at(event.position)
		if index >= 0:
			picked.emit(index)
			accept_event()


func _cut(box: Rect2, color: Color, corner: float = 5.0) -> void:
	var a := box.position
	var b := box.end
	draw_colored_polygon(PackedVector2Array([
		a + Vector2(corner, 0), Vector2(b.x - corner, a.y), Vector2(b.x, a.y + corner),
		b - Vector2(0, corner), b - Vector2(corner, 0), Vector2(a.x + corner, b.y),
		Vector2(a.x, b.y - corner), a + Vector2(0, corner),
	]), color)


func _text(value: String, pos: Vector2, size: int, color: Color) -> void:
	draw_string(_font, pos, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	for i in mini(6, _cells.size()):
		_module(i, _cells[i])


func _module(index: int, cell: Dictionary) -> void:
	var box := _box(index)
	var o := box.position
	var solved := _solution == index
	_cut(box, AMBER if solved else EDGE, 7)
	_cut(box.grow(-2 if solved else -1), CARD.lightened(0.06) if _hover == index else CARD, 6)
	draw_line(o + Vector2(9, 2), o + Vector2(70, 2), AMBER if solved else Color("54727a"), 2)
	_cut(Rect2(o + Vector2(10, 9), Vector2(32, 25)), Color("294350"), 4)
	_text(IDS[index], o + Vector2(19, 28), 20, TEXT)
	for j in 3:
		draw_line(o + Vector2(51, 14 + j * 5), o + Vector2(101, 14 + j * 5), EDGE, 2)
	# Independent badges remain visible together, including on the correct answer.
	var colors := [MINT, AMBER, PURPLE]
	var names := ["YOU", "AI1", "AI2"]
	for slot in 3:
		if slot < _picks.size() and _picks[slot] == index:
			var badge := Rect2(o + Vector2(107 + slot * 44, 10), Vector2(40, 22))
			_cut(badge, colors[slot], 3)
			_text(names[slot], badge.position + Vector2(4, 16), 12, BG)
	_cut(Rect2(o + Vector2(10, 40), Vector2(228, 30)), Color("071724"), 4)
	draw_line(o + Vector2(122, 44), o + Vector2(122, 66), EDGE)
	_text("%d V" % int(cell.get("v", 0)), o + Vector2(20, 62), 19, TEXT)
	_text("%d A" % int(cell.get("amps", 0)), o + Vector2(137, 62), 19, TEXT)
	_wire(o + Vector2(10, 76), bool(cell.get("ok", false)), index, solved)


func _wire(origin: Vector2, connected: bool, variant: int, powered: bool) -> void:
	# Same terminal shapes, grid and alternating bends as the game panel.
	draw_set_transform(origin, 0.0, Vector2.ONE * 0.814)
	_cut(Rect2(0, 0, 280, 62), Color("050f19"), 6)
	draw_line(Vector2(8, 8), Vector2(272, 8), Color("2c424b"))
	for x in range(22, 260, 12):
		draw_line(Vector2(x, 13), Vector2(x, 51), Color("253842"))
	for y in [17, 31, 45]:
		draw_line(Vector2(11, y), Vector2(268, y), Color("1a2e37"))
	var bend := 21.0 if variant % 2 == 0 else 40.0
	var left := PackedVector2Array([Vector2(29, 31), Vector2(67, 31), Vector2(78, bend), Vector2(129, bend)])
	var right := PackedVector2Array([Vector2(151, bend), Vector2(199, bend), Vector2(210, 31), Vector2(251, 31)])
	var color := AMBER if powered else Color("a0beb8")
	_trace(left, color)
	_trace(right, color)
	if connected:
		_trace(PackedVector2Array([left[-1], right[0]]), color)
	else:
		for tip in [left[-1], right[0]]:
			draw_line(tip - Vector2(0, 4), tip + Vector2(0, 4), Color("edd0a0"), 2, true)
	_cut(Rect2(17, 19, 24, 24), Color("253a46"), 3)
	draw_rect(Rect2(21, 23, 16, 16), Color("8aa3ab"), false, 2)
	draw_rect(Rect2(26, 28, 6, 6), Color("071119"))
	draw_circle(Vector2(251, 31), 12, Color("253a46"), true, -1, true)
	draw_circle(Vector2(251, 31), 9, Color("8aa3ab"), false, 2, true)
	draw_circle(Vector2(251, 31), 3, Color("071119"), true, -1, true)
	draw_set_transform(Vector2.ZERO)


func _trace(points: PackedVector2Array, color: Color) -> void:
	draw_polyline(points, Color("1b3b3b"), 9, true)
	draw_polyline(points, color, 4, true)
