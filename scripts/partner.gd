extends CharacterBody2D

# Atlas cells use a boot pivot. Animation never changes the collision body.
const SHEET := preload("res://art/partners.png")
const OWL := preload("res://art/athena_owl.png")
const MOON := preload("res://art/tsugihagi_moon.png")
const FaceArt := preload("res://scripts/duo/partner_expression.gd")
# Irregular cells use the same physical scale and the midpoint of the crescent.
const MOON_CELLS := [
	Rect2(121, 9, 439, 590), Rect2(667, 9, 518, 567),
	Rect2(63, 636, 500, 600), Rect2(663, 636, 514, 549)
]
const MOON_PIVOTS := [Vector2(220,582), Vector2(264,559), Vector2(269,592), Vector2(267,541)]
const MOON_SCALE := 0.073
# The owl faces the camera. Align the eyes above the feet across all wing spans.
const OWL_CELLS := [
	Rect2(164, 0, 524, 476), Rect2(786, 0, 696, 476),
	Rect2(18, 511, 796, 476), Rect2(814, 511, 642, 476)
]
const OWL_PIVOTS := [Vector2(262,466), Vector2(348,466), Vector2(408,466), Vector2(320,466)]
const OWL_SCALE := 0.14
const MASCOT_STEPS := [1, 2, 3, 2]
const FRAMES := [
	[54, 31, 218, 264, 175, 290], [355, 30, 234, 268, 465, 287],
	[665, 0, 225, 249, 783, 238], [972, 19, 231, 276, 1096, 286],
	[54, 329, 227, 277, 160, 598], [363, 332, 225, 284, 480, 605],
	[679, 330, 221, 275, 775, 589], [989, 329, 226, 284, 1090, 604],
	[23, 653, 250, 274, 180, 917], [329, 648, 264, 276, 458, 914],
	[632, 621, 269, 258, 799, 863], [940, 645, 265, 277, 1107, 917],
	[23, 953, 265, 277, 182, 1218], [326, 953, 274, 281, 483, 1222],
	[627, 953, 272, 267, 782, 1205], [950, 952, 266, 280, 1094, 1222],
]
const SPEED := 278.0
var right_boundary := 1648.0
const GRAVITY := 1640.0
const JUMP := 589.0
const SOLE := Vector2(0, -32)
const NORMAL_SIZE := Vector2(34, 64)
const LUNA_SIZE := Vector2(30, 30)
const FLIGHT_DURATION := 3.0
const FLIGHT_SPEED := 235.0
const FLIGHT_CEILING := 110.0
const FORM_FLASH := 0.46

var who := 0
var facing := 1
var cast := false
var grounded := false
var surface: Object
var grace := 0.0
var buffer := 0.0
var clock := 0.0
var stride := 0.0
var sprite := Sprite2D.new()
var jump_started := false
var hard_landing := false
var respawn := 0.0
var form := false
var flight_left := FLIGHT_DURATION
var collider := CollisionShape2D.new()
var normal_shape := RectangleShape2D.new()
var luna_shape := RectangleShape2D.new()
var form_clock := 0.0
var form_flash_left := 0.0
var expression := FaceArt.new()
var pose_index := 0
var idle_time := 0.0
var joy_left := 0.0
var concern_left := 0.0

func initialize(id: int, start: Vector2) -> void:
	who = id
	name = "Luna" if id == 0 else "Athena"
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 16.0
	floor_max_angle = deg_to_rad(62)
	floor_stop_on_slope = true
	floor_constant_speed = true
	normal_shape.size = NORMAL_SIZE
	luna_shape.size = LUNA_SIZE
	add_child(collider)
	sprite.texture = SHEET
	sprite.centered = false
	sprite.region_enabled = true
	sprite.region_filter_clip_enabled = true
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(sprite)
	sprite.add_child(expression)
	spawn(start)

func spawn(at: Vector2) -> void:
	sprite.position.x = 0
	position = at
	velocity = Vector2.ZERO
	facing = 1
	grounded = false
	cast = false
	surface = null
	clock = 0
	stride = 0
	buffer = 0
	grace = 0
	jump_started = false
	hard_landing = false
	respawn = 0
	flight_left = FLIGHT_DURATION
	_set_form(false)
	form_flash_left = 0.0
	idle_time = 0.0
	joy_left = 0.0
	concern_left = 0.0
	queue_redraw()
	visible = true
	modulate = Color.WHITE
	sprite.modulate = Color.WHITE
	_pose(0)

func _pose(index: int, mood := FaceArt.REST, direction := 0) -> void:
	pose_index = index
	sprite.rotation = 0.0
	var region: Array = FRAMES[who * 8 + index]
	sprite.region_rect = Rect2(region[0], region[1], region[2], region[3])
	var scale_factor := 0.35 if who == 0 else 0.336
	sprite.scale = Vector2((facing if direction == 0 else direction) * scale_factor, scale_factor)
	sprite.offset = Vector2(region[0] - region[4], region[1] - region[5])
	sprite.position.y = 0.0
	expression.show_pose(who, mood, index, Vector2(region[4], region[5]))

func toggle_form() -> bool:
	if cast or respawn > 0:
		return false
	if who == 0 and form and not _can_stand():
		return false
	if who == 1 and not form and flight_left <= 0.0:
		return false
	_set_form(not form)
	return true

func _can_stand() -> bool:
	var clearance := PhysicsShapeQueryParameters2D.new()
	clearance.shape = normal_shape
	# A small lift keeps the query clear of the floor the feet already touch.
	clearance.transform = global_transform * Transform2D(0.0, SOLE + Vector2(0.0, -safe_margin))
	clearance.collision_mask = collision_mask
	clearance.exclude = [get_rid()]
	return get_world_2d().direct_space_state.intersect_shape(clearance, 1).is_empty()

func _set_form(active: bool) -> void:
	form = active
	form_clock = 0.0
	form_flash_left = FORM_FLASH
	stride = 0.0
	if who == 0 and form:
		collider.shape = luna_shape
		collider.position.y = -LUNA_SIZE.y * 0.5
	else:
		collider.shape = normal_shape
		collider.position = SOLE
	if form:
		expression.hide()
		sprite.texture = MOON if who == 0 else OWL
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_mascot_pose(0)
	else:
		expression.show()
		sprite.texture = SHEET
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_pose(0 if grounded else (2 if velocity.y < 0.0 else 3))

func _is_flying() -> bool:
	return who == 1 and form

func _mascot_pose(index: int) -> void:
	if who == 0:
		sprite.region_rect = MOON_CELLS[index]
		sprite.offset = -MOON_PIVOTS[index]
		sprite.scale = Vector2(facing,1) * MOON_SCALE
		sprite.position.y = -1 if index in [1,3] or (index == 0 and sin(form_clock*5) > 0.45) else 0
		return
	sprite.region_rect = OWL_CELLS[index]
	sprite.offset = -OWL_PIVOTS[index]
	sprite.scale = Vector2.ONE * OWL_SCALE
	sprite.rotation = 0.0 if grounded else deg_to_rad(4.0) * velocity.x / SPEED
	sprite.position.y = -1.0 if index == 1 else 0.0

static func wing_pose(seconds: float) -> int:
	return MASCOT_STEPS[int(seconds * 15.0) % MASCOT_STEPS.size()]

static func draw_owl(canvas: CanvasItem, center: Vector2, height: float, index := 0) -> void:
	var cell: Rect2 = OWL_CELLS[index]
	var factor := height / cell.size.y
	var origin := center - Vector2(OWL_PIVOTS[index].x, cell.size.y * 0.5) * factor
	canvas.draw_texture_rect_region(OWL, Rect2(origin.round(), cell.size * factor), cell)

func _idle_pose(dt: float) -> void:
	idle_time += dt
	var blink := fposmod(idle_time + who * 0.91, 3.8)
	var mood := FaceArt.REST
	if joy_left > 0.0:
		mood = FaceArt.SMILE
	elif blink > 2.9 and blink < 3.04:
		mood = FaceArt.BLINK
	_pose(0, mood)
	# The sole stays anchored while the shoulders rise by two pixels.
	var breath := roundf(sin(idle_time * 3.5 + who) * 1.15)
	sprite.scale.y *= 1.0 + breath * 0.021
	if concern_left > 0.0:
		sprite.rotation = -facing * deg_to_rad(5.0) * smoothstep(0.0, 0.25, concern_left)

func show_link(direction: int) -> bool:
	if not visible or form or (not cast and (not grounded or absf(velocity.x) > 65.0)):
		return false
	_pose(1, FaceArt.REST, direction)
	return true

static func victory_hop(age: float) -> float:
	var first := clampf((age - 0.14) / 0.56, 0.0, 1.0)
	var second := clampf((age - 0.82) / 0.39, 0.0, 1.0)
	return sin(first * PI) + sin(second * PI) * 0.41

func celebrate(age: float, toward: int, foreground: bool) -> void:
	var lift := victory_hop(age)
	if form:
		_mascot_pose(wing_pose(age) if who == 1 and lift > 0.1 else 0)
	else:
		_pose(2 if lift > 0.17 else 0, FaceArt.SMILE, toward)
	sprite.position.y -= roundf(lift * 28.0)
	if foreground:
		sprite.modulate.a = 1.0 - smoothstep(0.23, 0.54, age)
	if form_flash_left > 0.0:
		form_flash_left = minf(form_flash_left, maxf(0.0, FORM_FLASH - age))
		queue_redraw()

func _draw() -> void:
	if form_flash_left <= 0.0:
		return
	var progress := 1.0 - form_flash_left / FORM_FLASH
	var tint := Color(1.0, 0.76, 0.32) if who == 0 else Color(1.0, 0.64, 0.84)
	tint.a = 1.0 - progress
	var center := Vector2(0, -24 if form and who == 0 else -36)
	for j in 2:
		var start := j*PI + progress*4.5
		draw_arc(center, 19+progress*40, start, start+2.4, 22, tint, 2.8, true)
	for i in 12:
		var ray := Vector2.from_angle(float(i) * TAU / 12.0 + 0.18 + progress*0.55)
		var point := center + ray * lerpf(19.0, 82.0, progress)
		var size := 6.0 if i % 2 == 0 else 3.0
		if i%3 == 0:
			draw_line(point - Vector2(0,11),point+Vector2(0,11),tint,3)
			draw_line(point - Vector2(8,0),point+Vector2(8,0),tint,3)
		draw_rect(Rect2(point - Vector2.ONE * size / 2.0, Vector2.ONE * size), tint)

func simulate(axis: float, jump: bool, dt: float, vertical := 0.0) -> void:
	jump_started = false
	hard_landing = false
	clock += dt
	joy_left = maxf(0.0, joy_left - dt)
	concern_left = maxf(0.0, concern_left - dt)
	form_clock += dt
	if form_flash_left > 0.0:
		form_flash_left = maxf(0.0, form_flash_left - dt)
		queue_redraw()
	var flying := _is_flying()
	grace = 0.10 if grounded else maxf(0.0, grace - dt)
	buffer = 0.13 if jump else maxf(0.0, buffer - dt)
	if cast:
		axis = 0.0
		vertical = 0.0
		buffer = 0.0
	if flying:
		buffer = 0.0
		grace = 0.0
	if absf(axis) > 0.01:
		facing = 1 if axis > 0 else -1
	velocity.x = move_toward(velocity.x, axis * SPEED, (3400.0 if grounded else 2300.0) * dt)
	if flying:
		velocity.y = clampf(vertical, -1.0, 1.0) * FLIGHT_SPEED
		if grounded and is_zero_approx(vertical):
			velocity.y = GRAVITY * dt
		if velocity.y < 0.0:
			velocity.y = maxf(velocity.y, (FLIGHT_CEILING - position.y) / dt)
			velocity.y = minf(0.0, velocity.y)
	else:
		velocity.y = minf(1150, velocity.y + GRAVITY * dt)
		if buffer > 0 and grace > 0:
			velocity.y = -JUMP
			jump_started = true
			buffer = 0
			grace = 0
	var previous := position
	var landing_speed := velocity.y
	move_and_slide()
	surface = null
	var was_grounded := grounded
	grounded = is_on_floor()
	if grounded:
		for i in get_slide_collision_count():
			var hit := get_slide_collision(i)
			if hit.get_normal().y < -0.42:
				surface = hit.get_collider()
				break
		hard_landing = not was_grounded and landing_speed > 345
		if who == 1:
			flight_left = FLIGHT_DURATION
	elif flying:
		flight_left = maxf(0.0, flight_left - dt)
		if flight_left <= 0.0001:
			flight_left = 0.0
			velocity.y = maxf(0.0, velocity.y)
			_set_form(false)
	position.x = clampf(position.x, 24.0, right_boundary)
	if form:
		var moved := absf(position.x - previous.x)
		if flying and not grounded:
			_mascot_pose(wing_pose(form_clock))
		elif who == 0 and moved > 0.15:
			stride = fmod(stride + moved / 16.0, 4.0)
			_mascot_pose(MASCOT_STEPS[int(stride)])
		else:
			stride = 0.0
			_mascot_pose(0)
		idle_time = 0.0
	elif cast:
		idle_time = 0.0
		_pose(1)
	elif not grounded:
		idle_time = 0.0
		var alarm := velocity.y > 650.0
		_pose(2 if velocity.y < 0 else 3, FaceArt.ALARM if alarm else FaceArt.REST)
		if alarm:
			sprite.rotation = -facing * deg_to_rad(8.0) * smoothstep(650.0, 1000.0, velocity.y)
	elif absf(position.x - previous.x) > 0.15:
		idle_time = 0.0
		stride = fmod(stride + absf(position.x - previous.x) / 20.0, 4.0)
		_pose(4 + int(stride))
	else:
		stride = 0
		_idle_pose(dt)

func observe() -> Dictionary:
	return {"x": position.x, "y": position.y, "vx": velocity.x, "vy": velocity.y,
		"grounded": grounded, "can_jump": (grounded or grace > 0) and not cast and not _is_flying(),
		"acting": cast, "recovering": respawn > 0, "form": form, "flight_left": flight_left}
