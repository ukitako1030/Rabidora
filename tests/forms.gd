extends SceneTree

const Partner := preload("res://scripts/partner.gd")
const Controls := preload("res://scripts/partner_input.gd")
const STEP := 1.0 / 60.0

var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_add_platform(Vector2(500, 724), Vector2(1000, 48))
	_add_platform(Vector2(370, 638), Vector2(144, 28))
	var luna := _add_partner(0, Vector2(265, 700))
	var athena := _add_partner(1, Vector2(610, 700))
	await _check_luna(luna)
	await _check_athena(athena)
	_check_bindings()
	if failures == 0:
		print("Transformation tests passed.")
	quit(failures)

func _add_platform(center: Vector2, size: Vector2) -> void:
	var body := StaticBody2D.new()
	body.position = center
	var collision := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = size
	collision.shape = rectangle
	body.add_child(collision)
	root.add_child(body)

func _add_partner(id: int, start: Vector2) -> CharacterBody2D:
	var actor := Partner.new()
	actor.initialize(id, start)
	root.add_child(actor)
	return actor

func _check_luna(luna: CharacterBody2D) -> void:
	for i in 20:
		await physics_frame
		luna.simulate(1.0, false, STEP)
	_check(luna.position.x < 290.0, "Luna's normal form cannot enter the 48px passage")
	_check(luna.toggle_form(), "Luna transforms near the entrance")
	for i in 19:
		await physics_frame
		luna.simulate(1.0, false, STEP)
	_check(luna.observe().form and luna.position.x > 330.0, "Luna fits inside the passage")
	_check(not luna.toggle_form(), "Luna stays transformed when the ceiling blocks standing")
	for i in 30:
		await physics_frame
		luna.simulate(1.0, false, STEP)
	_check(luna.toggle_form() and not luna.observe().form, "Luna can stand after leaving the passage")

func _check_athena(athena: CharacterBody2D) -> void:
	await physics_frame
	athena.simulate(0.0, false, STEP)
	_check(athena.observe().grounded and athena.toggle_form(), "Athena transforms on the floor")
	_check(athena.sprite.texture == Partner.OWL and athena.sprite.region_rect == Partner.OWL_CELLS[0],
		"Athena folds her wings on the ground")
	var wings := {}
	for i in 60:
		await physics_frame
		athena.simulate(0.0, i == 0, STEP, -1.0)
		wings[Partner.OWL_CELLS.find(athena.sprite.region_rect)] = true
	_check(wings.size() == 3 and wings.has(1) and wings.has(2) and wings.has(3), "Three airborne wing poses")
	_check(absf(athena.position.y - 465.0) < 1.0 and not athena.jump_started,
		"Athena ascends at flight speed without a normal jump")
	_check(absf(athena.flight_left - 2.0) < 0.01, "One second airborne spends one second of flight")
	var before_hover := athena.position.y
	for i in 12:
		await physics_frame
		athena.simulate(0.0, false, STEP)
	_check(absf(athena.position.y - before_hover) < 0.05, "Neutral input hovers")
	await physics_frame
	athena.simulate(1.0, false, STEP, 1.0)
	_check(athena.position.y > before_hover, "Positive vertical input descends")
	var remaining: float = athena.flight_left
	_check(athena.sprite.rotation > 0.0, "Owl banks when moving right")
	_check(athena.toggle_form(), "Athena can cancel flight")
	_check(athena.sprite.texture == Partner.SHEET and is_zero_approx(athena.sprite.rotation),
		"Reverting restores the normal texture and pose")
	await physics_frame
	athena.simulate(0.0, false, STEP)
	_check(athena.toggle_form() and is_equal_approx(athena.flight_left, remaining),
		"An airborne transformation preserves the remaining flight time")
	for i in 107:
		await physics_frame
		athena.simulate(0.0, false, STEP, -1.0)
	_check(absf(athena.position.y - 110.0) < 0.1, "Flight stops at the map ceiling")
	_check(not athena.observe().form and athena.flight_left == 0.0 and not athena.toggle_form(),
		"Three airborne seconds force reversion and prevent another flight")
	await physics_frame
	athena.simulate(0.0, false, STEP, -1.0)
	_check(athena.velocity.y > 0.0, "Athena falls once flight runs out")
	for i in 60:
		await physics_frame
		athena.simulate(0.0, false, STEP)
	_check(athena.observe().grounded and athena.flight_left == 3.0 and athena.toggle_form(),
		"Landing restores flight")

func _check_bindings() -> void:
	Controls.bind()
	var key := InputEventKey.new()
	key.physical_keycode = KEY_DOWN
	_check(InputMap.event_is_action(key, "ath_down") and not InputMap.event_is_action(key, "ath_use"),
		"Down controls Athena's flight")
	key.physical_keycode = KEY_SHIFT
	key.location = KEY_LOCATION_LEFT
	_check(not InputMap.event_is_action(key, "ath_form"), "Left Shift leaves Athena unchanged")
	key.location = KEY_LOCATION_RIGHT
	_check(InputMap.event_is_action(key, "ath_form"), "Right Shift transforms Athena")

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
