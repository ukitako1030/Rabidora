extends Node2D

const DURATION := 1.62
const ARRIVAL := 0.63
const GOLD := Color("ffce52")
const PINK := Color("ff87c8")
const AQUA := Color("76ffe9")
const WHITE := Color("fffde4")

var age := DURATION
var target := Vector2.ZERO
var hands := [Vector2.ZERO, Vector2.ZERO]
var sources := [false, false]
var halo: Texture2D

func reset() -> void:
	age = DURATION
	queue_redraw()

func begin(at: Vector2, light: Texture2D) -> void:
	target = at
	halo = light
	age = 0.0
	queue_redraw()

func advance(actors: Array, dt: float) -> void:
	if age >= DURATION:
		return
	if age < ARRIVAL:
		for i in 2:
			var actor = actors[i]
			var feet := to_local(actor.global_position)
			var direction := 1 if target.x >= feet.x else -1
			var casting: bool = actor.show_link(direction)
			hands[i] = feet + (Vector2(39 * direction, -42) if casting else Vector2(0, -19 if actor.form and i == 0 else -43))
			sources[i] = actor.visible
	age = minf(DURATION, age + dt)
	queue_redraw()

func _path(hand: Vector2, id: int, t: float) -> PackedVector2Array:
	var bend := clampf(hand.distance_to(target) * 0.24, 36.0, 126.0)
	var path := PackedVector2Array([hand])
	for j in range(1, 16):
		var portion := float(j) / 16.0
		var point := hand.lerp(target, portion)
		point.y -= sin(portion * PI) * bend
		if id == 0:
			point.y += sin(j * 6.3 + floorf(t * 18.0) * 2.18) * 7.0 * sin(portion * PI)
		else:
			point = point.snapped(Vector2(8, 10))
		path.append(point.round())
	path.append(target)
	return path

func _tether(id: int, alpha: float) -> void:
	var tint := GOLD if id == 0 else PINK
	var path := _path(hands[id], id, age)
	var lead := clampf((age - 0.11) / (ARRIVAL - 0.19), 0.0, 1.0)
	var tip := lead * (path.size() - 1)
	var prefix := path.slice(0, ceili(tip))
	var end := mini(int(tip), path.size() - 2)
	var head := path[end].lerp(path[end + 1], tip - end)
	prefix.append(head)
	if prefix.size() > 1:
		draw_polyline(prefix, Color(tint, alpha * 0.19), 13.0)
		draw_polyline(prefix, Color(tint, alpha * 0.88), 4.0)
		draw_polyline(prefix, Color(WHITE if id == 0 else AQUA, alpha * 0.86), 1.6)
	for j in 7:
		var travel := tip - j * 1.5 - fposmod(age * 14.0, 1.0)
		if travel < 0.0:
			break
		var index := mini(int(travel), path.size() - 2)
		var point := path[index].lerp(path[index + 1], travel - index).round()
		var size := 6.0 if j == 0 else 3.0
		draw_rect(Rect2(point - Vector2.ONE * size * 0.5, Vector2.ONE * size), Color(WHITE if j % 2 == 0 else tint, alpha))
	var charge := smoothstep(0.0, 0.17, age) * alpha
	_light(hands[id], 30, tint, charge * 0.79)
	_cross(hands[id], 5.0 + sin(age * 19.0) * 2.0, WHITE, charge)

func _light(center: Vector2, radius: float, tint: Color, alpha: float) -> void:
	if halo != null:
		draw_texture_rect(halo, Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), false, Color(tint, alpha))

func _cross(center: Vector2, radius: float, tint: Color, alpha: float) -> void:
	if radius < 1.0:
		return
	var ink := Color(tint, alpha)
	draw_rect(Rect2(center.round() - Vector2(radius, 1.5), Vector2(radius * 2.0, 3.0)), ink)
	draw_rect(Rect2(center.round() - Vector2(1.5, radius), Vector2(3.0, radius * 2.0)), ink)

func _draw() -> void:
	if age >= DURATION:
		return
	var alpha := smoothstep(0.0, 0.12, age) * (1.0 - smoothstep(ARRIVAL, 0.91, age))
	for i in 2:
		if sources[i] and alpha > 0.0:
			_tether(i, alpha)
	var align := smoothstep(0.12, ARRIVAL, age)
	var settle := smoothstep(ARRIVAL, 1.03, age)
	var fade := smoothstep(0.14, 0.38, age) * smoothstep(0.0, 0.4, DURATION - age)
	var radius := lerpf(80.0, 31.0, align) + settle * 12.0
	_light(target, 102.0, GOLD.lerp(AQUA, settle), fade * 0.6)
	for j in 4:
		var angle := j * PI * 0.5 + (1.0 - align) * 1.1 + PI / 4.0
		var outward := Vector2.from_angle(angle)
		var side := outward.orthogonal()
		var tip := (target + outward * radius).round()
		var tint := (GOLD if j % 2 == 0 else PINK).lerp(AQUA, settle)
		draw_polyline(PackedVector2Array([tip + (side - outward) * 12.0, tip, tip + (-side - outward) * 12.0]), Color(tint, fade * 0.9), 3.0)
		_cross(tip + outward * 12.0, 4.0 * (1.0 - settle), tint, fade)
	for j in 12:
		var drift := fposmod(age * 0.94 + j * 0.119, 1.0)
		var ray := Vector2.from_angle(j * 2.4)
		var point := (target + ray * lerpf(radius * 1.8, 10.0, drift)).round()
		_cross(point, (3.0 + j % 3) * sin(drift * PI), GOLD.lerp(PINK, float(j % 2)).lerp(AQUA, settle), fade * sin(drift * PI))
	var seal := smoothstep(ARRIVAL, 0.75, age) * smoothstep(0.0, 0.45, DURATION - age)
	# The brief white cross contracts to a calm turquoise trace around the eye.
	_cross(target, (1.0 - settle) * 24.0, WHITE, seal * (1.0 - settle))
	if seal > 0.0:
		draw_arc(target, radius * 0.70, 0.0, TAU, 8, Color(AQUA, seal * 0.63), 2.0)
