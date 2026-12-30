extends Node2D

const Partner := preload("res://scripts/partner.gd")
const FaceArt := preload("res://scripts/duo/partner_expression.gd")
const PALE := Color("fff9e9")
const GOLD := Color("ffc64b")
const PINK := Color("ff98bf")
const AQUA := Color("9ffff0")

var age := 0.0
var forms := [false, false]
var halo: Texture2D

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	hide()

func present(seconds: float, actors: Array, light: Texture2D) -> void:
	age = seconds
	for i in 2:
		forms[i] = actors[i].form
	halo = light
	show()
	queue_redraw()

func _draw() -> void:
	var appear := smoothstep(0.17, 0.43, age)
	var accents := (1.0 - smoothstep(1.08, 1.71, age)) * appear
	for id in 2:
		var tint := GOLD if id == 0 else PINK
		var center := Vector2(326 if id == 0 else 1346, 471)
		var lift := Partner.victory_hop(age)
		var base := center + Vector2(0, 87)
		if halo != null:
			draw_texture_rect(halo, Rect2(center - Vector2(133, 145), Vector2(266, 290)), false, Color(tint, appear * 0.44))
		var plate := PackedVector2Array([base+Vector2(-68,2), base+Vector2(-46,-11), base+Vector2(46,-11),
			base+Vector2(68,2), base+Vector2(46,15), base+Vector2(-46,15), base+Vector2(-68,2)])
		draw_colored_polygon(plate, Color("091426", appear * 0.83))
		draw_polyline(plate, Color(tint, appear * 0.81), 2.0)
		draw_line(base + Vector2(-34, 9), base + Vector2(34, 9), Color(AQUA, appear * 0.57), 2.0)
		_portrait(id, (base - Vector2(0, roundf(lift * 43.0))).round(), lift, appear)
		for j in 7:
			var ray := Vector2.from_angle(j*2.4 + id*0.4)
			var p := (center - Vector2(0, 8) + ray * (83.0 + j%3*5 + age*11.0)).round()
			var opacity := accents * (0.68 + 0.32 * sin(age * 8.0 + j * 2.1))
			if j % 3 == 0:
				draw_rect(Rect2(p - Vector2(9, 1), Vector2(18, 3)), Color(tint, opacity))
				draw_rect(Rect2(p - Vector2(1, 9), Vector2(3, 18)), Color(PALE, opacity))
			else:
				draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), Color(AQUA, opacity))

func _portrait(id: int, feet: Vector2, lift: float, opacity: float) -> void:
	var direction := 1 if id == 0 else -1
	var pose := 2 if lift > 0.17 else 0
	var tint := Color(Color.WHITE, opacity)
	if forms[id]:
		var index := Partner.wing_pose(age) if id == 1 and pose == 2 else 0
		var cell: Rect2 = Partner.OWL_CELLS[index] if id == 1 else Partner.MOON_CELLS[index]
		var pivot: Vector2 = Partner.OWL_PIVOTS[index] if id == 1 else Partner.MOON_PIVOTS[index]
		var sheet: Texture2D = Partner.OWL if id == 1 else Partner.MOON
		var scale_factor := 129.0 / cell.size.y
		draw_texture_rect_region(sheet, Rect2(feet - pivot * scale_factor, cell.size * scale_factor), cell, tint)
		return
	var frame: Array = Partner.FRAMES[id * 8 + pose]
	var region := Rect2(frame[0], frame[1], frame[2], frame[3])
	var boot := Vector2(frame[4], frame[5])
	var scale_factor := 0.64
	draw_set_transform(feet, 0.0, Vector2(direction, 1) * scale_factor)
	draw_texture_rect_region(Partner.SHEET, Rect2(region.position - boot, region.size), region, tint)
	if opacity > 0.97:
		FaceArt.draw_face(self, id, FaceArt.SMILE, pose, -boot, true)
	draw_set_transform(Vector2.ZERO)
