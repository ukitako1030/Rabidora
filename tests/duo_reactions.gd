extends SceneTree

const Room := preload("res://scenes/power_hall.tscn")
const Faces := preload("res://scripts/duo/partner_expression.gd")

var game
var failures := 0
var capture := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL " + label)

func tick(count: int) -> void:
	for i in count:
		await physics_frame

func shot(label: String) -> void:
	if not capture:
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.save_png("res://build/Duo_" + label + ".png") == OK, label)

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--verify" not in args:
		quit(2)
		return
	capture = "--capture" in args and DisplayServer.get_name() != "headless"
	game = Room.instantiate()
	game.show_keys = false
	game.close_up = true
	root.add_child(game)
	game.audio.set_muted(true)
	var luna = game.players[0]
	var athena = game.players[1]
	var blinked := [false, false]
	for i in 260:
		await physics_frame
		for id in 2:
			blinked[id] = blinked[id] or game.players[id].expression.state == Faces.BLINK
	check(blinked == [true, true], "both human partners blink while idle")

	var luna_before: Dictionary = luna.observe()
	var athena_before: Dictionary = athena.observe()
	game.effects.pandora_link(Vector2(361, 511))
	await tick(27)
	check(luna.pose_index == 1 and athena.pose_index == 1, "both partners take visible link poses")
	check(luna.observe() == luna_before and athena.observe() == athena_before, "link pose leaves physics and ability state unchanged")
	await shot("Link")
	await tick(24)
	await shot("Settled")
	await tick(56)
	check(game.effects.link.age == game.effects.link.DURATION, "link presentation expires")

	key(KEY_RIGHT, true)
	var alarm := false
	for i in 110:
		await physics_frame
		if not alarm and athena.expression.state == Faces.ALARM:
			alarm = true
			await tick(4)
			await shot("Fall")
		if game.attempts > 0:
			break
	key(KEY_RIGHT, false)
	check(alarm and game.attempts == 1, "long fall shows alarm and keeps recovery rules")
	check(luna.concern_left > 0.0, "the partner reacts once to a fall")
	await tick(24)
	check(athena.visible and athena.respawn == 0.0 and athena.joy_left > 0.0, "return triggers relief")

	game.reset_level(false)
	game.command("watch")
	for i in 1300:
		await physics_frame
		if game.cleared:
			break
	check(game.cleared and game.attempts == 0, "watch mode still clears the room through gameplay")
	await tick(29)
	check(game.effects.clear_cut.visible and luna.sprite.position.y < -10 and athena.sprite.position.y < -10,
		"both players jump in the clear celebration")
	await shot("Clear")
	await tick(83)
	check(luna.expression.state == Faces.SMILE and athena.expression.state == Faces.SMILE, "both heroes finish with a smile")
	await shot("ClearRest")
	game.reset_level(false)
	check(not game.effects.clear_cut.visible and luna.expression.state == Faces.REST and athena.expression.state == Faces.REST,
		"restart clears the celebration and faces")
	check(luna.sprite.modulate == Color.WHITE and athena.sprite.modulate == Color.WHITE, "restart restores world sprites")
	print("Duo reaction checks: %d failed" % failures)
	quit(int(failures > 0))
