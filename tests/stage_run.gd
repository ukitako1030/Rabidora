extends SceneTree

const PACKED := preload("res://scenes/power_hall.tscn")
var game
var images := false
var errors := 0
var taken := {}

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, why: String) -> void:
	if not value:
		push_error(why)
		errors += 1

func key(code: Key, down := true) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)

func tap(code: Key) -> void:
	key(code)
	await physics_frame
	key(code,false)
	await physics_frame

func tick(count: int) -> void:
	for i in count:
		await physics_frame

func capture(label: String) -> void:
	if images and not taken.has(label):
		taken[label] = true
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		check(frame.save_png("res://build/" + label + ".png") == OK, label)

func run() -> void:
	images = "--capture" in OS.get_cmdline_user_args()
	game = PACKED.instantiate()
	root.add_child(game)
	if DisplayServer.get_name() == "headless":
		game.audio.set_muted(true)
	await tick(14)
	await capture("start")
	await tap(KEY_ESCAPE)
	var time: float = game.elapsed
	await tick(6)
	check(game.ui_paused and time == game.elapsed, "pause")
	await capture("menu")
	await tap(KEY_ESCAPE)
	await tap(KEY_F2)
	var i := 0
	while not game.cleared and i < 1250:
		i += 1
		await physics_frame
		var p = game.players[0]
		var q = game.players[1]
		if i % 60 == 0 or game.cleared:
			print("%4d  %s   L%s  A%s   riders%d  y%d" % [i, game.Feed.keys()[game.feed], p.position.round(), q.position.round(), game.passengers(), game.lift_y])
		if q.position.x > 729 and q.position.x < 766 and game.feed == game.Feed.CHANNEL:
			await capture("crossing")
		if game.feed == game.Feed.LATCHED and p.position.x > 510:
			await capture("hold")
		if game.feed == game.Feed.LIFT and game.lift_y < 490:
			await capture("elevator")
		if game.door > 0.85:
			await capture("exit")
	print(game.event_log)
	check(game.cleared and game.attempts == 0, "watch mode must clear without falling")
	await tick(40)
	await capture("clear")
	await tap(KEY_R)
	check(not game.cleared and game.extension == 0 and game.lift_y == game.LIFT_BOTTOM, "restart")
	await tap(KEY_F2)
	check(game.mode == 0, "stop watching")
	await tap(KEY_E)
	await tick(52)
	check(game.extension == 1.0, "manual charge")
	key(KEY_RIGHT)
	await tick(115)
	key(KEY_RIGHT,false)
	await tap(KEY_E)
	await tick(115)
	check(game.attempts == 1 and game.players[1].position.x < 386 and game.players[1].grounded, "recover after bridge loss")
	await tap(KEY_R)
	await tap(KEY_C)
	await tick(70)
	await capture("close")
	check(game.camera.zoom.x > 1.35, "follow camera")
	await tap(KEY_C)
	await tap(KEY_H)
	check(not game.show_keys, "clean screen")
	await tap(KEY_R)
	await tap(KEY_F2)
	await tick(707)
	check(game.lift_up and game.passengers() == 2, "in transit")
	await tap(KEY_F2)
	key(KEY_A)
	await tick(42)
	key(KEY_A,false)
	await tick(210)
	check(absf(game.lift_y - game.LIFT_BOTTOM) < 1, "lift returns for a stranded player")
	await tap(KEY_F2)
	await tick(450)
	check(game.cleared, "can reboard after leaving the rising lift")
	print("Stage checks: %d failed" % errors)
	quit(int(errors != 0))
