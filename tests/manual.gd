extends SceneTree

const STAGE := preload("res://scenes/power_hall.tscn")
var game
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, why: String) -> void:
	if not value:
		failures += 1
		push_error("%s   %s" % [why, game.read_state()])

func event(code: Key, down: bool) -> void:
	var key := InputEventKey.new()
	key.pressed = down
	key.keycode = code
	key.physical_keycode = code
	Input.parse_input_event(key)

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func tap(code: Key) -> void:
	event(code,true)
	await frames(2)
	event(code,false)
	await frames(2)

func near(id: int, target: float) -> void:
	var p = game.players[id]
	var right: bool = p.position.x < target
	var code: Key = (KEY_D if right else KEY_A) if id == 0 else (KEY_RIGHT if right else KEY_LEFT)
	var n := 0
	event(code,true)
	while (target-p.position.x if right else p.position.x-target) > 12 and n < 330:
		await physics_frame
		n += 1
	event(code,false)
	await frames(22)
	check(absf(p.position.x-target)<24, "%s failed to reach %d" % [p.name, target])

func jump_onto(id: int) -> void:
	await near(id,1185.0)
	var code := KEY_D if id == 0 else KEY_RIGHT
	event(code,true)
	await tap(KEY_W if id == 0 else KEY_UP)
	await frames(11 if id == 0 else 26)
	event(code,false)
	await frames(60)
	check(game.riding(game.players[id]) or game.lift_up,"jump onto lift")

func play(idx: int) -> void:
	if idx:
		await tap(KEY_R)
		await tap(KEY_TAB)
	await frames(20)
	check(idx==game.mode,"selected mode")
	if idx!=2:
		await tap(KEY_E)
	await frames(95)
	check(game.feed==game.Feed.CHANNEL, "charge")
	if idx!=1:
		await near(1,1085)
		await tap(KEY_ENTER)
	else:
		await frames(240)
	check(game.feed==game.Feed.LATCHED, "latch")
	if idx == 0:
		await frames(26)
		await tap(KEY_ENTER)
		await frames(50)
		check(game.feed==game.Feed.LIFT and game.extension==0.0,"early switch")
		await tap(KEY_ENTER)
		await frames(50)
		check(game.feed==game.Feed.LATCHED and game.extension==1.0,"recover early switch")
	if idx!=2:
		await near(0,1002)
	else:
		await frames(220)
	if idx!=1:
		await tap(KEY_ENTER)
	await frames(75)
	check(game.feed == game.Feed.LIFT, "route lift")
	if idx!=1:
		await jump_onto(1)
	if idx==0:
		await frames(75)
		check(not game.lift_up, "no solo rise")
	if idx!=2:
		await jump_onto(0)
	await frames(180)
	check(game.lift_y <= 286, "lift at exit")
	if idx!=1:
		await near(1,1570)
	if idx!=2:
		await near(0,1502)
	await frames(122)
	check(game.cleared and game.attempts==0,"clear")
	print("Mode %d: cleared=%s, falls=%d" % [idx, game.cleared, game.attempts])

func run() -> void:
	game = STAGE.instantiate()
	root.add_child(game)
	game.audio.set_muted(true)
	for i in 3:
		await play(i)
	print("Input tests: %d failed" % failures)
	quit(int(failures != 0))
