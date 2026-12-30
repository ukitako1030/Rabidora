extends Control

const BOARD_SIZE := Vector2(736, 350)
const BG := Color("09131e")
const MINT := Color("73f0ca")
const INK := Color("e7f5f6")
const LINE := Color("294655")
const LABELS := ["A", "B", "C", "D"]
const NORMALS := [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]
const CUBE_COLORS := [
	Color("4388a8"), Color("af8752"), Color("358571"),
	Color("517cae"), Color("a17b4c"), Color("408b9d"),
]
const CUBE_CAMERA := Vector3(0.70, 0.68, 1.0)
const SPACE_CAMERA := Vector3(0.32, 0.55, 1.0)

var _kind := ""
var _numbers: Array[int] = []
var _anomaly := 0
var _initial_quadrant := 0
var _quadrant := 0
var _orientation := Basis.IDENTITY
var _camera := Vector3.ZERO
var _right := Vector3.ZERO
var _down := Vector3.ZERO
var _font := SystemFont.new()


func _init() -> void:
	custom_minimum_size = BOARD_SIZE
	size = BOARD_SIZE
	mouse_filter = MOUSE_FILTER_IGNORE
	_font.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Noto Sans"])
	_font.font_weight = 700


func setup(kind: String, seed_id: int) -> Dictionary:
	_kind = kind
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_id
	if _kind == "space":
		_anomaly = rng.randi_range(0, 3)
		_initial_quadrant = rng.randi_range(1, 3)
		reset_view()
		return {
			"title": "立体認識",
			"question": "回転して、どこにも接していない部品がある立体を探せ。",
			"options": LABELS.duplicate(),
			"solution": _anomaly,
			"reason": "%sの金色の部品は、床・壁・天井のどれにも接していない。" % LABELS[_anomaly],
		}

	_numbers.assign([1, 2, 3, 4, 5, 6])
	_shuffle(_numbers, rng)
	# The two faces in the question can both be located from the initial view.
	var faces := [0, 2, 4]
	_shuffle(faces, rng)
	var first: int = faces[0]
	var second: int = faces[1]
	var first_back := _numbers[first + 1]
	var second_back := _numbers[second + 1]
	var answer := first_back + second_back
	var sums: Array[int] = [answer]
	var distractors: Array[int] = [
		_numbers[first] + _numbers[second],
		first_back + _numbers[second],
		_numbers[first] + second_back,
	]
	for total in range(3, 12):
		distractors.append(total)
	for total in distractors:
		if total not in sums:
			sums.append(total)
		if sums.size() == 4:
			break
	_shuffle(sums, rng)
	var options: Array[String] = []
	for total in sums:
		options.append(str(total))
	reset_view()
	return {
		"title": "回転立方体",
		"question": "「%d」と「%d」の反対面の数字を足すと？" % [_numbers[first], _numbers[second]],
		"options": options,
		"solution": sums.find(answer),
		"reason": "「%d」の反対は%d、「%d」の反対は%d。合計は%d。" % [
			_numbers[first], first_back, _numbers[second], second_back, answer,
		],
	}


func _shuffle(values: Array, rng: RandomNumberGenerator) -> void:
	for i in range(values.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var value: Variant = values[i]
		values[i] = values[j]
		values[j] = value


func reset_view() -> void:
	_orientation = Basis.IDENTITY
	_quadrant = _initial_quadrant
	queue_redraw()


func turn(direction: String) -> void:
	if _kind == "space":
		match direction:
			"left": _quadrant = posmod(_quadrant - 1, 4)
			"right": _quadrant = posmod(_quadrant + 1, 4)
	else:
		match direction:
			"left": _orientation = Basis(Vector3.UP, -PI / 2.0) * _orientation
			"right": _orientation = Basis(Vector3.UP, PI / 2.0) * _orientation
			"up": _orientation = Basis(Vector3.RIGHT, -PI / 2.0) * _orientation
			"down": _orientation = Basis(Vector3.RIGHT, PI / 2.0) * _orientation
		# Round the axes of the quarter turns to keep the 24 poses exact.
		_orientation = Basis(_orientation.x.round(), _orientation.y.round(), _orientation.z.round())
	queue_redraw()


func _draw() -> void:
	var zoom := minf(size.x / BOARD_SIZE.x, size.y / BOARD_SIZE.y)
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	draw_set_transform((size - BOARD_SIZE * zoom) * 0.5, 0.0, Vector2.ONE * zoom)
	draw_rect(Rect2(Vector2(1, 1), BOARD_SIZE - Vector2(2, 2)), LINE, false, 1.0)
	if _kind == "space":
		_draw_space()
	elif _kind == "cube":
		_draw_cube()


func _set_camera(direction: Vector3) -> void:
	_camera = direction.normalized()
	_right = Vector3.UP.cross(_camera).normalized()
	_down = _right.cross(_camera)


func _project(point: Vector3, center: Vector2, scale_of_view: float) -> Vector2:
	return center + scale_of_view * Vector2(point.dot(_right), point.dot(_down))


func _draw_cube() -> void:
	_set_camera(CUBE_CAMERA)
	var center := Vector2(368, 169)
	var scale_of_view := 87.0
	_floor(center, scale_of_view, -1.08, 1.58, 6)

	for i in range(NORMALS.size()):
		var normal: Vector3 = _orientation * NORMALS[i]
		if normal.dot(_camera) <= 0.0:
			continue
		var u := Vector3.RIGHT
		var v := Vector3.DOWN
		if normal == Vector3.UP:
			v = Vector3.BACK
		elif normal == Vector3.RIGHT:
			u = Vector3.FORWARD
		_face(normal, u, v, normal, center, scale_of_view, CUBE_COLORS[i], true)
		_cube_digit(str(_numbers[i]), normal, u, v, center, scale_of_view)


func _cube_digit(value: String, plane: Vector3, u: Vector3, v: Vector3, center: Vector2, scale_of_view: float) -> void:
	var zoom := minf(size.x / BOARD_SIZE.x, size.y / BOARD_SIZE.y)
	var offset := (size - BOARD_SIZE * zoom) * 0.5
	var origin := _project(plane, center, scale_of_view)
	var right := (_project(plane + u, center, scale_of_view) - origin) / scale_of_view
	var down := (_project(plane + v, center, scale_of_view) - origin) / scale_of_view
	draw_set_transform_matrix(Transform2D(right * zoom, down * zoom, origin * zoom + offset))
	_centered_text(value, Vector2(0, 1), 96, Color("071a23"))
	_centered_text(value, Vector2(0, -1), 96, INK)
	draw_set_transform(offset, 0.0, Vector2.ONE * zoom)


func _draw_space() -> void:
	var pose := Basis(Vector3.UP, _quadrant * PI / 2.0)
	_set_camera(pose.inverse() * SPACE_CAMERA)
	for i in range(LABELS.size()):
		var tile := Rect2(16 + 178 * i, 19, 170, 292)
		var center := Vector2(tile.get_center().x, 243)
		draw_rect(tile, Color("0d1d2a"))
		draw_rect(tile, LINE, false, 1.0)
		draw_line(tile.position + Vector2(13, 1), tile.position + Vector2(43, 1), MINT, 1.0)
		_centered_text(LABELS[i], Vector2(center.x, 52), 25, INK)
		_floor(center, 39.0, -0.31, 1.65, 4)
		_draw_structure(center, i == _anomaly)
	for i in range(4):
		var point := Vector2(347 + 14 * i, 330)
		# The first view is random. Number the views in the same order as the AI images.
		draw_circle(point, 3.0, MINT if i == posmod(_initial_quadrant - _quadrant, 4) else LINE, true, -1.0, true)


func _draw_structure(center: Vector2, has_gap: bool) -> void:
	var shell := Color("325c73")
	var panel := Color("244458")
	var scale_of_view := 39.0
	var far_side := -1.0 if _camera.x > 0.0 else 1.0
	_box(Vector3(-1.49, -0.28, -1.63), Vector3(1.49, 0.0, 1.63), center, scale_of_view, panel)
	_side(far_side, center, scale_of_view, shell)
	# Draw the rear wall before or after the cavity according to the viewing side.
	if _camera.z > 0.0:
		_back(center, scale_of_view, panel)
	if not has_gap:
		_box(Vector3(-0.32, 0.0, 0.23), Vector3(0.32, 1.43, 0.73), center, scale_of_view, Color("56988d"))
	_box(Vector3(-0.54, 1.43, -0.05), Vector3(0.54, 2.51, 0.93), center, scale_of_view, Color("c39655"))
	if _camera.z < 0.0:
		_back(center, scale_of_view, panel)
	_side(-far_side, center, scale_of_view, shell)
	_box(Vector3(-1.49, 3.48, -1.63), Vector3(1.49, 3.77, 1.63), center, scale_of_view, shell, true)


func _back(center: Vector2, scale_of_view: float, color: Color) -> void:
	_box(Vector3(-1.07, 0.0, -1.55), Vector3(1.07, 3.48, -1.23), center, scale_of_view, color, true)


func _side(side: float, center: Vector2, scale_of_view: float, color: Color) -> void:
	var x := side * 1.24
	_box(Vector3(x - 0.17, 0.0, -1.55), Vector3(x + 0.17, 3.48, 1.55), center, scale_of_view, color, true)


func _box(low: Vector3, high: Vector3, center: Vector2, scale_of_view: float, color: Color, inset := false) -> void:
	var mid := (low + high) * 0.5
	var radius := (high - low) * 0.5
	for normal: Vector3 in NORMALS:
		if normal.dot(_camera) <= 0.0:
			continue
		var u := Vector3.RIGHT
		var v := Vector3.DOWN
		if normal == Vector3.UP:
			v = Vector3.BACK
		elif absf(normal.x) > 0.0:
			u = Vector3.FORWARD if normal.x > 0.0 else Vector3.BACK
		elif normal == Vector3.FORWARD:
			u = Vector3.LEFT
		_face(mid + radius * normal, radius * u, radius * v, normal, center, scale_of_view, color, inset)


func _face(plane: Vector3, u: Vector3, v: Vector3, normal: Vector3, center: Vector2, scale_of_view: float, color: Color, inset: bool) -> void:
	var polygon := _quad(plane, u, v, center, scale_of_view)
	var brightness := normal.dot(Vector3(-0.30, 0.88, 0.34))
	var fill := color.lerp(Color("bdedf0"), maxf(0.0, brightness) * 0.37)
	fill = fill.darkened(maxf(0.0, -brightness) * 0.22)
	draw_polygon(polygon, PackedColorArray([fill, fill, fill.darkened(0.18), fill.darkened(0.18)]))
	_closed_line(polygon, fill.lerp(Color("a6cfd2"), 0.44))
	if inset and minf(u.length(), v.length()) > 0.38:
		var trim := _quad(plane, u.normalized() * (u.length() - 0.10), v.normalized() * (v.length() - 0.10), center, scale_of_view)
		_closed_line(trim, fill.lightened(0.25))


func _quad(plane: Vector3, u: Vector3, v: Vector3, center: Vector2, scale_of_view: float) -> PackedVector2Array:
	return PackedVector2Array([
		_project(plane - u - v, center, scale_of_view),
		_project(plane + u - v, center, scale_of_view),
		_project(plane + u + v, center, scale_of_view),
		_project(plane - u + v, center, scale_of_view),
	])


func _closed_line(polygon: PackedVector2Array, color: Color) -> void:
	polygon = polygon.duplicate()
	polygon.append(polygon[0])
	draw_polyline(polygon, color, 1.0, true)


func _floor(center: Vector2, scale_of_view: float, height: float, span: float, lines: int) -> void:
	var ground := Vector3(0.0, height, 0.0)
	var shell := _quad(ground, Vector3.RIGHT * span, Vector3.BACK * span, center, scale_of_view)
	draw_colored_polygon(shell, Color("102331"))
	_closed_line(shell, LINE)
	var ruler := Color("1e3747")
	for i in range(1, lines):
		var p := lerpf(-span, span, float(i) / lines)
		draw_line(_project(ground + Vector3(p, 0.0, -span), center, scale_of_view),
			_project(ground + Vector3(p, 0.0, span), center, scale_of_view), ruler, 1.0, true)
		draw_line(_project(ground + Vector3(-span, 0.0, p), center, scale_of_view),
			_project(ground + Vector3(span, 0.0, p), center, scale_of_view), ruler, 1.0, true)


func _centered_text(value: String, at: Vector2, font_size: int, color: Color) -> void:
	var width := _font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var baseline := (_font.get_ascent(font_size) - _font.get_descent(font_size)) * 0.5
	draw_string(_font, at + Vector2(-width * 0.5, baseline), value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
