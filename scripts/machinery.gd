extends Node2D

const PLATE := preload("res://art/power_hall.png")
# The clean plate is the world. Only the bridge panel and car details use these
# two small atlas regions of the approved concept, drawn at the moving colliders.
const DETAILS := preload("res://docs/concepts/stage-08/stage-08-wide.png")
const PANEL := Rect2(398, 531, 69, 30)
const CAR := Rect2(1241, 613, 97, 49)
const AQUA := Color("42f8ff")
const GOLD := Color("ffc524")
const PINK := Color("ff488f")
const GAS := [Vector2(81, 229), Vector2(120, 178), Vector2(261, 795),
	Vector2(1419, 234), Vector2(1584, 132), Vector2(1370, 833)]
const TANKS := [Vector2(44, 420), Vector2(193, 294), Vector2(1563, 655),
	Vector2(185, 849)]
@onready var game = get_parent()
var plate_material := ShaderMaterial.new()
var halo := GradientTexture2D.new()
var particles: Array[Dictionary] = []
var generator := RandomNumberGenerator.new()
var motes: Array[Vector3] = []
var t := 0.0
var last_spark := 0.0
var gaze := 0.0

func _ready() -> void:
	var scenery := Sprite2D.new()
	scenery.centered = false
	scenery.texture = PLATE
	scenery.scale.y = 940.0 / 941.0
	scenery.show_behind_parent = true
	scenery.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	plate_material.shader = preload("res://art/hall.gdshader")
	scenery.material = plate_material
	add_child(scenery)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.32, 0.66, 1.0])
	ramp.colors = PackedColorArray([Color.WHITE, Color(1,1,1,0.5), Color(1,1,1,0.12), Color(1,1,1,0)])
	halo.gradient = ramp
	halo.width = 96
	halo.height = 96
	halo.fill = GradientTexture2D.FILL_RADIAL
	halo.fill_from = Vector2(0.5,0.5)
	halo.fill_to = Vector2(1,0.5)
	generator.seed = 34117
	for i in 72:
		motes.append(Vector3(generator.randf_range(90,1590), generator.randf_range(40,935), generator.randf_range(0.22,1.0)))

func reset_fx() -> void:
	particles.clear()
	t = 0.0
	gaze = 0.0
	last_spark = 0
	queue_redraw()

func advance(dt: float) -> void:
	t += dt
	var aim: float = (game.players[0].position.x + game.players[1].position.x) / 2 - 836.0
	gaze = lerpf(gaze, clampf(aim / 550.0,-1,1), dt * 3.2)
	plate_material.set_shader_parameter("seconds", t)
	plate_material.set_shader_parameter("gaze", gaze)
	plate_material.set_shader_parameter("blink", maxf(0, 1.0 - absf(fmod(t + 1.3, 6.7) - 3.35) * 6.9))
	plate_material.set_shader_parameter("power", game.extension)
	plate_material.set_shader_parameter("online", game.door)
	for i in range(particles.size() - 1, -1, -1):
		var p := particles[i]
		p.life -= dt
		if p.life <= 0:
			particles.remove_at(i)
		else:
			p.vel.y += p.gravity * dt
			p.pos += p.vel * dt
	if game.stage == 8 and game.extension > 0.18 and t - last_spark > 0.18:
		var x: float = 380.0 + generator.randf() * 580.0 * game.extension
		_add(Vector2(x,558), Vector2(generator.randf_range(-14,14),25), GOLD, 0.46, 380, 3.0)
		last_spark = t
	queue_redraw()

func _add(at: Vector2, vel: Vector2, color: Color, life: float, gravity: float, radius: float) -> void:
	particles.append({"pos":at, "vel":vel, "color":color, "life":life, "duration":life, "size":radius, "gravity":gravity})

func burst(at: Vector2, color: Color, count: int) -> void:
	for i in count:
		_add(at, Vector2.RIGHT.rotated(generator.randf() * TAU) * generator.randf_range(45,210),
			color, generator.randf_range(0.19,0.54), 260, generator.randf_range(2.0,5.3))

func dust(at: Vector2) -> void:
	for i in 6:
		_add(at, Vector2(generator.randf_range(-88,88),generator.randf_range(-68,-30)),
			Color("fff4db"), generator.randf_range(0.13,0.32), 130, generator.randf_range(4.0,9.0))

func _glow(point: Vector2, size: Vector2, tint: Color, strength: float) -> void:
	draw_texture_rect(halo,Rect2(point - size / 2, size),false,Color(tint,strength))

func _atmosphere() -> void:
	for k in GAS.size():
		var nozzle: Vector2 = GAS[k]
		for j in 6:
			var age := fmod(t * 0.53 + j / 6.0 + k * 1.27,1.0)
			var offset := Vector2(sin(age * 4.8 + k) * age * 30, -age * 66)
			var w := roundf(3 + 12 * age)
			var point := (nozzle + offset).round()
			var c := Color(0.9,0.84,0.94,0.14 * sin(PI * age))
			draw_rect(Rect2(point - Vector2(w,w*0.65), Vector2(w * 2, w * 1.3)),c)
			draw_rect(Rect2(point - Vector2(w*0.65,w), Vector2(w * 1.3, w * 2)),c)
	for k in TANKS.size():
		var tube: Vector2 = TANKS[k]
		for i in 6:
			var u := fmod(t * (0.37 + i * 0.023) + 0.16 * i + k, 1.0)
			var xy := tube + Vector2(sin(k + i * 3.4 + t + u * 3) * 13,-u * 64)
			draw_circle(xy.round(), 1.6 + (i % 3),Color(0.68,1.0,1.0,0.7 * sin(u * PI)),false,1.25)
	for m in motes:
		var xy := Vector2(m.x + sin(m.y + t * m.z) * 13, 936 - fposmod(m.y + t * 17 * m.z, 936.0))
		var a := 0.25 + 0.2 * sin(t * 1.5 + m.x)
		draw_rect(Rect2(xy.round(), Vector2.ONE * (1 + roundf(m.z * 2))),Color(0.48,0.94,1.0, a))
	_glow(Vector2(837,128),Vector2(205,118),GOLD.lerp(AQUA,game.door),0.09+0.03*sin(t * 3))

func _bridge() -> void:
	var full: float = game.BRIDGE_RIGHT - game.BRIDGE_LEFT
	var length: float = game.extension * full
	for i in 8:
		var px := full / 8.0 * i
		var w := minf(length - px, full / 8.0)
		if w <= 0.01:
			break
		var slice := PANEL
		slice.size.x *= w / (full/8.0)
		draw_texture_rect_region(DETAILS,Rect2(382 + px,531,w+0.5,30),slice)
		var a := maxf(0.0, sin(t*5.0 - i)) * 0.34
		_glow(Vector2(382+px+w/2,544),Vector2(w * 2,60),GOLD,a)
	if length > 1:
		var end := 382.0 + length
		draw_rect(Rect2(382,533,length,2), Color(1,0.98,0.75,0.85))
		for x in [384.0, end-3.0]:
			draw_rect(Rect2(x - 4,531,8,30), Color("503219"))
			draw_rect(Rect2(x - 2,532,4,28), GOLD)
		if length < full:
			_glow(Vector2(end,544),Vector2(90,85), GOLD,0.6)
	var lamp := Vector2(364,508)
	_glow(lamp,Vector2(90,95),GOLD,0.17+0.06*sin(t*4))
	if game.latched:
		draw_rect(Rect2(1018,480,48,2), Color("abfff6"))
		_glow(Vector2(1042,473),Vector2(130,93),AQUA,0.23)

func _elevator() -> void:
	var y: float = roundf(game.lift_y)
	var enabled: bool = game.feed == game.Feed.LIFT
	if enabled:
		for x in [1262,1311]:
			draw_line(Vector2(x,292), Vector2(x,653), Color(0.14,1,1,0.40), 3)
			for j in 3:
				var py := 655 - fposmod(t * 110 + j * 120,360.0)
				draw_rect(Rect2(x-1.5,py-10,3,10),Color("b9ffff"))
	var deck := Rect2(1213, y, 148, 47)
	draw_texture_rect_region(DETAILS,deck,CAR, Color.WHITE if enabled else Color(0.60,0.65,0.74))
	draw_rect(Rect2(1214,y,146,3),Color("d5ffff") if enabled else Color("a8b1b6"))
	draw_rect(Rect2(1216,y+3,142,2),AQUA if enabled else Color("5b7884"))
	if enabled:
		_glow(Vector2(1287,y+23),Vector2(182,87),AQUA,0.28 + 0.1 * sin(t * 4))
		for k in 2:
			var x := 1234 if k == 0 else 1339
			draw_rect(Rect2(x-5,y+13,11,15),Color("081b2e"))
			draw_rect(Rect2(x-3,y+15,7,11),(GOLD if k==0 else PINK) if game.riding(game.players[k]) else Color("536677"))

func _exit() -> void:
	var fraction: float = game.door
	if fraction <= 0:
		_glow(Vector2(1537,234),Vector2(93,82),PINK,0.14 + 0.09 * sin(t*3.4))
		return
	var split := roundf(fraction * 43)
	draw_rect(Rect2(1493,198,86,85),Color("092137"))
	_glow(Vector2(1536,249), Vector2(126,160),AQUA,0.63)
	for k in 7:
		var y := 279.0 - fposmod(t*44+k*12.0,78.0)
		draw_rect(Rect2(1500+k*11,y,2,7),Color(0.7,1,1,0.7))
	var width := 43 - split
	if width > 0:
		draw_texture_rect_region(PLATE,Rect2(1493,198,width,85),Rect2(1493+split,198,width,85))
		draw_texture_rect_region(PLATE,Rect2(1536+split,198,width,85),Rect2(1536,198,width,85))
	draw_rect(Rect2(1536-split,281,split*2,4),Color("b4ffff"))
	_glow(Vector2(1536,278),Vector2(176,65),AQUA,0.46*fraction)

func _draw() -> void:
	if game == null or game.players.size() < 2:
		return
	_atmosphere()
	_bridge()
	_elevator()
	_exit()
	_foreground()

func _foreground() -> void:
	if not game.signal_found:
		var point: Vector2 = game.signal_point + Vector2(0, sin(t*2.8)*5)
		var k := 0.7 + absf(cos(t*1.75))*0.3
		_glow(point, Vector2(88,88), Color("9efaff"),0.31)
		draw_set_transform(point,0.79,Vector2.ONE*k)
		draw_rect(Rect2(-14,-14,28,28), Color("09243c"))
		draw_rect(Rect2(-13,-13,26,26), Color("93fff9"), false, 3)
		draw_rect(Rect2(-6,-6,12,12), Color("fff6bc"))
		draw_set_transform(Vector2.ZERO)
	for a in game.players:
		if a.grounded:
			draw_rect(Rect2(a.position.x-20,a.position.y-2,40,4),Color(0,0.02,0.07,0.47))
	for p in particles:
		var remain: float = p.life / p.duration
		var width := maxf(1,roundf(p.size * remain))
		draw_rect(Rect2(p.pos,Vector2(width,width*1.4)),Color(p.color,remain))
