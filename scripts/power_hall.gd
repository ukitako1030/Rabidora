extends Node2D

const Chapters := preload("res://scripts/chapters.gd")
var stage := 8
var previous_journey := false # Input replays made before the relay courses.
var before_puzzles := false # Older recordings do not contain the two-person lock inputs.
var before_hold := false # Early relays latched on a single press.
var host
var run_seq := 0
var serial := 0
var signal_found := false
var signal_point := Vector2(789, 436)

const Partner := preload("res://scripts/partner.gd")
const AbilityFX := preload("res://scripts/ability_fx.gd")
const Controls := preload("res://scripts/partner_input.gd")

enum Feed { OFF, CHANNEL, LATCHED, LIFT }
enum Mode { PAIR, AS_LUNA, AS_ATHENA, WATCH }
const MODES := ["ふたりで操作", "ルナを操作", "アテナを操作", "自動プレイ"]
const START := [Vector2(308, 533), Vector2(185, 501)]
const SOCKET := Vector2(363, 534)
const TERMINAL := Vector2(1044, 534)
const BRIDGE_LEFT := 382.0
const BRIDGE_RIGHT := 969.0
const LIFT_X := 1287.0
const LIFT_BOTTOM := 615.0
const LIFT_TOP := 285.0
const LIFT_WIDTH := 148.0
const EXIT_X := 1536.0
const MAP_CENTER := Vector2(836, 470)

@onready var camera: Camera2D = $Camera
@onready var audio = $Sound
@onready var hud = $Interface/Hud
@onready var art = $Machinery
var players: Array = []
var effects: AbilityFX
var step_distance := [0.0, 0.0]
var flap_time := 0.0
var bridge: StaticBody2D
var lift: StaticBody2D
var bridge_shape: CollisionShape2D
var feed := Feed.OFF
var extension := 0.0
var phase_time := 0.0
var lift_y := LIFT_BOTTOM
var lift_up := false
var ride_time := 0.0
var return_time := 0.0
var latched := false
var crossed := [false, false]
var door := 0.0
var mode := Mode.PAIR
var last_mode := Mode.PAIR
var elapsed := 0.0
var attempts := 0
var ui_paused := false
var cleared := false
var close_up := false
var show_keys := true
var muted := false
var play_time := 0.0
var started := false
var hack_cooldown := 0.0
var message := ""
var speaker := 1
var message_left := 0.0
var event_log: Array[Dictionary] = []
var last_inputs := [Controls.NOTHING, Controls.NOTHING]
var _prior_athena_x := 0.0
var _arrived := false
var _lift_tip := false
var _settle := 0.0
var _arrival_delay := 0.0

func _ready() -> void:
	Controls.bind()
	Input.joy_connection_changed.connect(_update_pads)
	_build_bodies()
	for id in 2:
		var actor := Partner.new()
		actor.initialize(id, start_point(id))
		actor.z_index = 1
		players.append(actor)
		add_child(actor)
	effects = AbilityFX.new()
	add_child(effects)
	reset_level(false)
	var args := OS.get_cmdline_user_args()
	if "--watch" in args:
		mode = Mode.WATCH
	if "--clean" in args:
		show_keys = false
	if not DisplayServer.get_name() == "headless":
		get_window().min_size = Vector2i(864, 486)
		get_window().focus_exited.connect(_focus_lost)

func start_point(id: int) -> Vector2:
	return START[id]

func _update_pads(_device: int, _connected: bool) -> void:
	Controls.bind(mode == Mode.AS_ATHENA)

func _focus_lost() -> void:
	# Players switch to the MCP client to send instructions. Esc still pauses.
	if mode in [Mode.AS_LUNA, Mode.AS_ATHENA] and host != null and host.link.talk_provider(2-mode) == "mcp":
		return
	if not cleared and mode != Mode.WATCH and elapsed > 0.4 and not OS.get_cmdline_user_args().has("--verify"):
		ui_paused = true

func _surface(body_name: String, points: PackedVector2Array) -> void:
	var body := StaticBody2D.new()
	body.name = body_name
	var shape := CollisionPolygon2D.new()
	shape.polygon = points
	body.add_child(shape)
	add_child(body)

func _deck(body_name: String, width: float, height: float) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.name = body_name
	var collision := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(width, height)
	collision.shape = rect
	collision.position.y = height / 2
	collision.one_way_collision = true
	collision.one_way_collision_margin = 6.0
	body.add_child(collision)
	add_child(body)
	return body

func _build_bodies() -> void:
	_surface("Generator", PackedVector2Array([Vector2(-50, 433), Vector2(65, 433),
		Vector2(226, 534), Vector2(386, 534), Vector2(386, 1040), Vector2(-50, 1040)]))
	_surface("ControlDeck", PackedVector2Array([Vector2(965, 534), Vector2(1110, 534),
		Vector2(1212, 663), Vector2(1750, 663), Vector2(1750, 1050), Vector2(965, 1050)]))
	_surface("ExitDeck", PackedVector2Array([Vector2(1342, 285), Vector2(1750, 285),
		Vector2(1750, 321), Vector2(1342, 321)]))
	bridge = _deck("Bridge", 1.0, 23.0)
	bridge_shape = bridge.get_child(0)
	lift = _deck("Lift", LIFT_WIDTH, 30.0)

func _sync_decks() -> void:
	var length := (BRIDGE_RIGHT - BRIDGE_LEFT) * extension
	bridge_shape.disabled = length < 1.0
	bridge_shape.shape.size.x = maxf(length, 1.0)
	bridge.position = Vector2(BRIDGE_LEFT + length * 0.5, SOCKET.y)
	lift.position = Vector2(LIFT_X, lift_y)

func reset_level(with_sound := true) -> void:
	_new_run()
	if with_sound:
		audio.cue("restart")
	feed = Feed.OFF
	latched = false
	extension = 0
	lift_y = LIFT_BOTTOM
	lift_up = false
	ride_time = 0
	return_time = 0
	crossed = [false, false]
	door = 0
	elapsed = 0
	play_time = 0
	started = false
	attempts = 0
	phase_time = 0
	hack_cooldown = 0
	cleared = false
	ui_paused = false
	_lift_tip = false
	_arrived = false
	_settle = 0
	_arrival_delay = 0
	hud.clear_focus()
	_prior_athena_x = START[1].x
	last_inputs = [Controls.NOTHING, Controls.NOTHING]
	event_log.clear()
	for i in 2:
		players[i].spawn(START[i])
	_sync_decks()
	_camera_step(1.0)
	art.reset_fx()
	_say(1, "ルナ、橋に電気を！", 4.0)
	_event("start")

func _new_run() -> void:
	effects.reset()
	audio.reset_cues()
	step_distance = [0.0, 0.0]
	flap_time = 0.0
	signal_found = false
	serial = 0
	if host != null:
		host.new_run()
	run_seq += 1

func _event(kind: String, actor := -1) -> void:
	serial += 1
	event_log.append({"seq": serial, "time": snappedf(elapsed, 0.01), "event": kind, "actor": actor})
	if event_log.size() > 36:
		event_log.pop_front()

func _say(id: int, text: String, duration := 2.2, external := false) -> void:
	if host != null and (host.broadcast or unassisted_watch()) and not external:
		return
	if host != null:
		host.remember(id, text)
	speaker = id
	message = text
	message_left = duration

func is_auto(id: int) -> bool:
	return mode == Mode.WATCH or (id == 1 and mode == Mode.AS_LUNA) or (id == 0 and mode == Mode.AS_ATHENA)

func at_top(actor) -> bool:
	return actor.grounded and actor.position.y < 294 and actor.position.x >= 1341

func riding(actor) -> bool:
	return actor.grounded and absf(actor.position.y - lift_y) < 3 and absf(actor.position.x - LIFT_X) < LIFT_WIDTH / 2 + 10

func passengers() -> int:
	return int(riding(players[0])) + int(riding(players[1]))

func at_exit(actor) -> bool:
	return at_top(actor) and absf(actor.position.x - EXIT_X) <= 76.0

func _near(id: int, point: Vector2, reach: float) -> bool:
	var a = players[id]
	return a.respawn <= 0 and absf(a.position.x - point.x) < reach and absf(a.position.y - point.y) < 33

func near_socket() -> bool:
	return _near(0, SOCKET, 106)

func near_terminal() -> bool:
	return _near(1, TERMINAL, 86)

func read_state() -> Dictionary:
	var actors := []
	for i in 2:
		var item: Dictionary = players[i].observe()
		item.merge({"name": "luna" if i == 0 else "athena", "auto": is_auto(i),
			"at_top": at_top(players[i]), "riding": riding(players[i]), "at_exit": at_exit(players[i]), "can_transform":false})
		actors.append(item)
	var surfaces := [
		{"id":"generator","x":0,"w":386,"y":534,"slope":[65,433,226,534]},
		{"id":"bridge","x":BRIDGE_LEFT,"w":(BRIDGE_RIGHT-BRIDGE_LEFT)*extension,"y":534,"enabled":extension>0},
		{"id":"right","x":965,"w":145,"y":534,"slope":[1110,534,1212,663]},
		{"id":"lower","x":1212,"w":460,"y":663},
		{"id":"lift","x":LIFT_X-LIFT_WIDTH/2,"w":LIFT_WIDTH,"y":lift_y},
		{"id":"upper","x":1342,"w":330,"y":285}]
	return {"stage": 8, "platforms": surfaces, "elapsed": elapsed, "since_change": phase_time, "players": actors,
		"feed": Feed.keys()[feed], "channel": feed == Feed.CHANNEL, "latched": latched,
		"bridge": extension, "luna_across": crossed[0], "lift_y": lift_y, "arrival_delay": _arrival_delay,
		"elevator_power": feed == Feed.LIFT, "door": door, "cleared": cleared,
		"paused": ui_paused, "play_time": play_time, "falls": attempts, "events": event_log.duplicate(true),
		"devices": {"socket":{"kind":"power","x":SOCKET.x,"y":SOCKET.y,"who":0,"on":feed!=Feed.OFF},
			"terminal":{"kind":"hack","x":TERMINAL.x,"y":TERMINAL.y,"who":1,"on":latched,"feed":Feed.keys()[feed]},
			"lift":{"kind":"lift","x":LIFT_X,"y":lift_y,"top":LIFT_TOP,"bottom":LIFT_BOTTOM,"on":feed==Feed.LIFT},
			"exit":{"kind":"goal","x":EXIT_X,"y":LIFT_TOP,"on":door>=1}}, "goal": "both_at_exit"}

func objective() -> String:
	if not latched:
		return "ルナが送電して橋を架ける" if not feed else "アテナが橋を渡り、端末で回路を固定"
	if not crossed[0]:
		return "ルナを対岸へ。橋が消えたら端末で戻す"
	if feed != Feed.LIFT:
		return "アテナが端末でリフトに電力を切り替える"
	return "二人でリフトに飛び乗る" if door < 1.0 else "二人で出口へ"

func _power(state: int, cue: String) -> void:
	feed = state
	phase_time = 0
	latched = state >= Feed.LATCHED
	players[0].cast = feed == Feed.CHANNEL
	if feed == Feed.CHANNEL:
		effects.activate(0, {"id":"socket", "x":SOCKET.x, "y":SOCKET.y}, true)
	else:
		effects.finish_power()
		if latched:
			effects.activate(1, {"id":"terminal", "x":TERMINAL.x, "y":TERMINAL.y})
	audio.cue("link" if latched and cue == "switch" else cue)
	_event(Feed.keys()[feed].to_lower())
	art.burst(SOCKET - Vector2(0, 35) if not latched else TERMINAL - Vector2(0, 50),
		Color("ffc434") if not latched else Color("4ff9fc"), 18)

func _luna_use() -> void:
	if latched:
		_say(0, "切り替えはアテナに任せた！")
	elif feed == Feed.CHANNEL:
		_power(Feed.OFF, "switch")
		_say(0, "送電、止めたよ！", 1.3)
	elif near_socket() and players[0].grounded:
		players[0].facing = 1 if players[0].position.x < SOCKET.x else -1
		players[0].velocity.x = 0
		_power(Feed.CHANNEL, "power")
		_say(0, "今だよ、渡って！", 1.6)
	else:
		_say(0, "左の電源まで戻ろう。")

func _athena_use() -> void:
	if hack_cooldown > 0:
		return
	if not near_terminal() or not players[1].grounded:
		_say(1, "水色の端末を操作しよう。")
		return
	hack_cooldown = 0.36
	players[1].facing = 1 if players[1].position.x < TERMINAL.x else -1
	players[1].velocity.x = 0
	if not latched:
		if feed != Feed.CHANNEL:
			audio.cue("denied")
			_say(1, "ルナ、もう一度送電して！")
			return
		_power(Feed.LATCHED, "hack")
		_say(1, "固定できたよ。ルナも渡って！", 3.2)
	elif feed == Feed.LIFT:
		_power(Feed.LATCHED, "switch")
		_say(1, "橋に戻したよ！")
	elif host != null and "journey" in host and host.journey.active and not crossed[0]:
		audio.cue("denied")
		_say(1, "ルナが渡り切るまで、橋を支えておくね。", 1.9)
	else:
		_power(Feed.LIFT, "switch")
		if crossed[0]:
			_say(1, "二人でリフトに乗ろう！")
		else:
			_say(1, "早かった！　橋に戻すね。")

func _devices(dt: float) -> void:
	var bridge_on := feed == Feed.CHANNEL or feed == Feed.LATCHED
	extension = move_toward(extension, 1.0 if bridge_on else 0.0, dt * 1.85)
	var aboard := passengers()
	var ready := true
	for actor in players:
		if not riding(actor) and not at_top(actor):
			ready = false
	if feed != Feed.LIFT:
		lift_up = false
		ride_time = 0
	elif not lift_up:
		ride_time = ride_time + dt if ready and aboard > 0 else 0.0
		if ride_time >= 0.38:
			lift_up = true
			_event("lift_start")
			audio.cue("lift")
			message_left = 0
	else:
		return_time = return_time + dt if not ready else 0.0
		if return_time > 1.0:
			lift_up = false
			ride_time = 0
			return_time = 0
			_event("lift_return")
	var next := move_toward(lift_y, LIFT_TOP if lift_up else LIFT_BOTTOM, 168 * dt)
	for actor in players:
		if riding(actor):
			actor.position.y += next - lift_y
	lift_y = next
	_sync_decks()

func _advance_player(id: int, action: Dictionary, dt: float) -> void:
	var a = players[id]
	if a.respawn > 0:
		a.respawn -= dt
		if a.respawn <= 0:
			var point: Vector2 = START[id]
			if crossed[id]:
				point = Vector2(990 + id * 95, 530)
			a.spawn(point)
			art.burst(point - Vector2(0, 35), Color("7cffff"), 20)
		return
	a.cast = feed == Feed.CHANNEL if id == 0 else hack_cooldown > 0.11
	a.simulate(action.axis, action.jump, dt)
	if a.jump_started:
		audio.cue("jump")
		art.dust(a.position)
	elif a.hard_landing:
		audio.cue("land")
		art.dust(a.position)
	if a.grounded and a.surface == $ControlDeck and a.position.x >= 976:
		crossed[id] = true
	elif a.position.x < 950 and a.grounded:
		crossed[id] = false
	if a.position.y > 995:
		attempts += 1
		audio.cue("fall")
		_event("fall", id)
		a.respawn = 0.30
		a.visible = false
		a.grounded = false
		if latched and id == 1:
			crossed[id] = true
		_say(1 - id, "もう一回いこう！", 1.5)

func _progress(dt: float) -> void:
	var ax: float = players[1].position.x
	if not latched and ax > 505 and _prior_athena_x <= 505 and feed == Feed.CHANNEL:
		_say(1, "まだ切らないで！", 1.9)
	if not latched and near_terminal() and feed == Feed.CHANNEL:
		message_left = 0
	_prior_athena_x = ax
	if feed == Feed.LATCHED and crossed[0] and not _arrived:
		_arrived = true
		_arrival_delay = 0.95
		_say(0, "渡ったよ！", 1.25)
	if feed == Feed.LIFT and passengers() == 1 and not _lift_tip and not lift_up:
		_lift_tip = true
		_say(0 if riding(players[0]) else 1, "ここで待ってるね。", 1.35)
	if door < 1.0 and lift_up and lift_y <= LIFT_TOP + 1:
		if door == 0.0:
			_event("open")
			audio.cue("door")
			art.burst(Vector2(EXIT_X, 232), Color("90fff4"), 22)
		door = move_toward(door, 1.0, dt * 1.9)
	if door >= 1 and at_exit(players[0]) and at_exit(players[1]):
		_settle += dt
		if _settle > 0.32:
			cleared = true
			hud.clear_focus()
			_event("clear")
			audio.cue("clear")
	else:
		_settle = 0

func unassisted_watch() -> bool:
	return host != null and mode == Mode.WATCH and "unassisted" in host.link and host.link.unassisted and not host.library.playing

func hold_use_enabled() -> bool:
	return false

func _player_input(i: int, snapshot: Dictionary, dt: float) -> Dictionary:
	if host != null and host.library.playing:
		return host.library.read(i)
	if unassisted_watch(): return host.link.raw.input_for(i,hold_use_enabled(),players[i])
	var command_input := _live_input(i,snapshot,dt)
	if host != null:
		host.library.keep(i,command_input)
	return command_input

func _live_input(i: int, snapshot: Dictionary, dt: float) -> Dictionary:
	if not is_auto(i):
		return Controls.local(i)
	if host != null:
		var override: Dictionary = host.pilot.input_for(self, i, dt)
		if not override.is_empty():
			return override
	return _guide(i, snapshot)

func _guide(i: int, snapshot: Dictionary) -> Dictionary:
	return Controls.guide(i, snapshot)

func check_signal() -> void:
	if signal_found:
		return
	for a in players:
		if a.respawn <= 0 and (a.position - Vector2(0, 22 if a.form else 43)).distance_to(signal_point) < 48:
			signal_found = true
			_event("memory", a.who)
			art.burst(signal_point, Color("b8fff5"), 22)
			audio.cue("select")
			hud.notify("記憶のかけらを回収！")
			break

func _physics_process(dt: float) -> void:
	if ui_paused or cleared:
		return
	elapsed += dt
	_arrival_delay = maxf(0, _arrival_delay - dt)
	phase_time += dt
	message_left = maxf(0, message_left - dt)
	hack_cooldown = maxf(0, hack_cooldown - dt)
	var snapshot: Dictionary = read_state() if mode != Mode.PAIR else {}
	for i in 2:
		last_inputs[i] = _player_input(i, snapshot, dt)
		if last_inputs[i].axis or last_inputs[i].jump or last_inputs[i].use:
			started = true
	if started:
		play_time += dt
	if last_inputs[0].use:
		_luna_use()
	if last_inputs[1].use:
		_athena_use()
	_devices(dt)
	for i in 2:
		_advance_player(i, last_inputs[i], dt)
	check_signal()
	_progress(dt)
	_camera_step(dt)
	_feedback(dt)

func _feedback(dt: float) -> void:
	art.advance(dt)
	effects.advance(dt)
	audio.set_current(effects.channeling and not cleared)
	for i in 2:
		var actor = players[i]
		if actor.grounded and actor.visible and absf(actor.velocity.x) > 40 and not actor.cast:
			step_distance[i] += absf(actor.velocity.x)*dt
			if step_distance[i] >= (44.0 if actor.form else 61.0):
				step_distance[i] = 0.0
				audio.cue("step", 1.26 if actor.form else (1.0 if i == 0 else 1.09))
		else:
			step_distance[i] = 0.0
	if players[1].form and players[1].visible and not players[1].grounded:
		flap_time += dt
		if flap_time > 0.53:
			audio.cue("fly")
			flap_time = 0.0
	else:
		flap_time = 0.0

func _camera_step(dt: float) -> void:
	var p: Vector2 = players[0].position
	var q: Vector2 = players[1].position
	var target_zoom := 1.0
	if close_up:
		target_zoom = maxf(1.0,minf(1.52, 1672.0 / (absf(p.x - q.x) + 380)))
		target_zoom = maxf(1.0,minf(target_zoom, 940.0 / (absf(p.y - q.y) + 354.0)))
	var z := lerpf(camera.zoom.x, target_zoom, minf(1.0, dt * 6))
	camera.zoom = Vector2.ONE * z
	var half := MAP_CENTER / z
	var center := (p + q) * 0.5 - Vector2(0, 105)
	var desired := center.clamp(half, MAP_CENTER * 2.0 - half)
	camera.position = camera.position.lerp(desired, minf(1.0, dt * 7)).clamp(half, MAP_CENTER * 2.0 - half)

func command(key: String) -> void:
	if host != null and host.intercept(key):
		return
	match key:
		"restart":
			reset_level()
			return
		"pause":
			if not cleared:
				ui_paused = not ui_paused
				hud.clear_focus()
		"mute":
			muted = not muted
			audio.set_muted(muted)
		"view":
			close_up = not close_up
		"keys":
			show_keys = not show_keys
		"watch":
			mode = last_mode if mode == Mode.WATCH else Mode.WATCH
			if cleared:
				reset_level(false)
			ui_paused = false
			hud.clear_focus()
		"mode":
			mode = (last_mode + 1) % 3 if mode != Mode.WATCH else last_mode
			last_mode = mode
		"fullscreen":
			var win := get_window()
			win.mode = Window.MODE_WINDOWED if win.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
		"quit":
			get_tree().quit()
			return
	if key in ["mode", "watch"]:
		Controls.bind(mode == Mode.AS_ATHENA)
		if not ui_paused and not show_keys:
			hud.notify(MODES[mode])
	if host != null:
		host.room_changed(key)
	audio.cue("ui")

func _unhandled_input(event: InputEvent) -> void:
	if host != null and host.capture_input(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var keys := {KEY_ESCAPE: "pause", KEY_P: "pause", KEY_R: "restart",
			KEY_M: "mute", KEY_C: "view", KEY_H: "keys", KEY_F2: "watch", KEY_TAB: "mode",
			KEY_F11: "fullscreen"}
		if event.keycode in keys:
			command(keys[event.keycode])
			get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_START:
			command("restart" if cleared else "pause")
		elif ui_paused or cleared:
			hud.pad_press(event.button_index)
