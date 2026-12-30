extends "res://tests/campaign_inputs.gd"

const Campaign := preload("res://scenes/campaign.tscn")
const Walk := preload("res://scripts/partner_plan.gd")
const HOLDER := 0
const RUNNER := 1

var app
var room
var relay: Dictionary
var capture := false

func shot(label: String) -> void:
	if not capture: return
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png("res://build/qa-v19/"+label+".png")==OK,"screenshot "+label)
	# Resume key injection in the same phase as the headless test.
	await process_frame

func _run() -> void:
	if "--verify" not in OS.get_cmdline_user_args():
		quit(2)
		return
	capture = "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless"
	if capture: DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/qa-v19"))
	app = Campaign.instantiate()
	root.add_child(app)
	app.muted = true
	app.speech = false
	await _stay_at_lever()
	await _ride_lift()
	await _hold_and_return()
	await _legacy_latch()
	await _ask_partner()
	if not capture: await _long_wait()
	_release_keys()
	print("Journey hold failures: ", failures)
	app.close_game(int(failures > 0))

func _arrive(stage: int, crossing: int, legacy := false) -> bool:
	_release_keys()
	axis_error = [Vector2.ZERO, Vector2.ZERO]
	app.mode = 0
	app.journey.select(app.Route.level_of(stage))
	app.launch(stage)
	room = app.room
	if legacy:
		room.set("before_hold", true)
		room.reset_level(false)
	room.stretch = crossing
	relay = room.here()
	if not _check(relay.kind == ("switchlift" if stage==30 else "relay"), "expected device at the selected crossing"):
		return false
	for i in 2:
		room.players[i].spawn(Vector2(relay.x + 110 + i * 80, 676))
	room._light_controls()
	room._camera_step(1.0)
	await _frames(8)
	_check(not room.is_auto(HOLDER) and not room.is_auto(RUNNER), "both characters use local keys")
	_check(_bridge_is(false), "bridge starts retracted")
	return _check(await _drive_to_terminal(HOLDER, 0, 1), "holder reaches the near lever by keyboard")

func _stay_at_lever() -> void:
	if not await _arrive(29, 5):
		return
	await _use_key(HOLDER, true, 2)
	await _use_key(HOLDER, false, 60)
	if not _check(relay.holder == HOLDER and _bridge_is(true), "29 keeps power after a tap while holder stays"):
		return
	var lever_x: float = room.devices[relay.switches[0]].x
	var holder = room.players[HOLDER]
	var back: float = relay.x + 175
	var approach := func(): return Walk._go(holder, back)
	var takeoff := func(): return holder.position.x <= lever_x - 60
	_check(await _drive(HOLDER, approach, takeoff, 30), "29 walks to the west edge of the lever platform")
	var depart := func(): return Walk._go(holder, back, true)
	_apply_keys(HOLDER, depart.call())
	await _frames(10)
	_check(not room.near_device(HOLDER, relay.switches[0]) and _bridge_is(true), "29 keeps the bridge during a brief departure")
	var at_dock := func(): return room.aboard(HOLDER, relay.order[0])
	_check(await _drive(HOLDER, approach, at_dock, 100), "29 holder leaves the lever for the dock")
	await _frames(45)
	_check(_bridge_is(false), "29 retracts both decks after the holder leaves")
	await shot("absent")
	_check(await _drive_to_terminal(HOLDER, 0, 1), "29 holder jumps back to the lever")
	await _frames(12)
	_check(_bridge_is(true), "29 restores power on return without another press")

func _ride_lift() -> void:
	if not await _arrive(30,2): return
	await _use_key(HOLDER,true,2)
	await _use_key(HOLDER,false,30)
	var lift: Dictionary = room.decks[relay.order[2]]
	var aboard := func(): return room.aboard(RUNNER,relay.order[2])
	if not _check(await _drive(RUNNER,func(): return room._guide(RUNNER,{}),aboard),"30 partner boards the lift"): return
	await _use_key(HOLDER,true,2)
	await _use_key(HOLDER,false,72)
	_check(relay.arrived and aboard.call(),"30 second press brings the rider up")
	var lever_x: float = room.devices[relay.switches[0]].x
	var holder = room.players[HOLDER]
	var leave := func(): return Walk._go(holder,lever_x-80)
	await _drive(HOLDER,leave,func():return holder.position.x<lever_x-70,40)
	await _frames(115)
	_check(not relay.rider and not relay.arrived and lift.y>=600 and aboard.call(),"30 lift lowers safely with passenger after losing power")
	_check(not room.decks[relay.order[3]].enabled,"30 loss of power closes the upper path")
	_check(await _drive_to_terminal(HOLDER,0,1),"30 operator returns to support range")
	await _frames(40)
	_check(not relay.rider and _bridge_is(true),"30 return restores circuit and awaits second press")
	await _use_key(HOLDER,true,2)
	await _use_key(HOLDER,false,72)
	_check(relay.arrived and aboard.call() and room.attempts==0,"30 re-powered lift works with no loss of rider")

func _hold_and_return() -> void:
	if not await _arrive(31, 1):
		return
	await _use_key(HOLDER, true, 60)
	if not _check(relay.holder == HOLDER and _bridge_is(true), "31 powers both decks with a continuous E press"):
		return
	await _use_key(HOLDER, false, 20)
	await shot("warning")
	_check(_bridge_is(true), "31 tolerates a brief E release")
	await _use_key(HOLDER, true, 60)
	_check(_bridge_is(true), "31 renews power when E is held again within the grace period")
	await _use_key(HOLDER, false, 60)
	_check(_bridge_is(false), "31 drops both decks after E is released for a second")
	await shot("off")
	await _use_key(HOLDER, true, 12)
	if not _check(_bridge_is(true), "31 restores both decks when E is held again"):
		return
	var midway := func(): return room.aboard(RUNNER,relay.order[2])
	if not _check(await _drive(RUNNER,func():return room._guide(RUNNER,{}),midway),"31 partner lands on the first powered deck"): return
	await _use_key(HOLDER,false,150)
	_check(room.attempts==1 and room.aboard(RUNNER,relay.order[1]),"31 loss of power drops the runner and returns them to the safe bank")
	await _use_key(HOLDER,true,18)
	_check(_bridge_is(true),"31 the same relay can be retried immediately after a fall")
	if not _check(await _drive_to_terminal(RUNNER, 1, 4), "31 runner crosses to the return terminal while E stays held"):
		return
	await _use_key(RUNNER, true, 12)
	if not _check(relay.get("returning", false) and not room._wired(relay), "31 Enter takes over before the original holder crosses"):
		return
	await _use_key(HOLDER, false, 60)
	_check(_bridge_is(true), "31 return holder keeps the bridge after E is released")
	await shot("reverse")
	await _use_key(RUNNER, false, 60)
	_check(_bridge_is(false), "31 drops both decks when the return holder releases Enter")
	await _use_key(RUNNER, true, 12)
	if not _check(_bridge_is(true), "31 brings back both decks when the return holder resumes Enter"):
		return
	var finished := func(): return room._wired(relay)
	if not _check(await _drive(HOLDER, func(): return room._guide(HOLDER, {}), finished), "31 locks the circuit after both players reach the far side"):
		return
	await _use_key(RUNNER, false, 60)
	_check(_bridge_is(true), "31 locks both decks even after both keys are released")
	for frame in 300:
		if room.stretch > relay.k:
			break
		for i in 2:
			_apply_keys(i, room._guide(i, {}))
		await _frames(1)
	_check(room.stretch == relay.k + 1, "31 both players regroup at the next dock")

func _legacy_latch() -> void:
	if not await _arrive(31, 1, true):
		return
	await _use_key(HOLDER, true, 2)
	await _use_key(HOLDER, false, 60)
	_check(relay.holder == HOLDER and _bridge_is(true), "31 legacy rules keep both decks after a tap")

func _ask_partner() -> void:
	_release_keys()
	axis_error = [Vector2.ZERO,Vector2.ZERO]
	app.journey.select(5)
	app.mode = 1
	app.launch(31)
	room = app.room
	room.stretch = 1
	relay = room.here()
	for i in 2: room.players[i].spawn(Vector2(relay.x+111+72*i,676))
	room._light_controls()
	room._camera_step(1.0)
	await _frames(12)
	app._open_chat()
	var option: int = app.quick_lines.find("そこに留まって")
	if not _check(option>=0,"post order is offered before the relay"): return
	app._chat_action("phrase_%d"%option)
	await shot("order")
	app._chat_action("chat_send")
	await _frames(205)
	_check(relay.holder==1 and room.keeping_post(1),"Athena moves to and sustains the requested terminal")
	app._send_words(1,"そこにとどまって！")
	await _frames(77)
	_check(room.keeping_post(1) and _bridge_is(true),"asking to stay again does not cancel power")
	await shot("holding")
	if not _check(await _drive_to_terminal(0,1,4),"Luna crosses while Athena holds"): return
	await _use_key(0,true,96)
	await shot("homebound")
	await _frames(188)
	_check(room._wired(relay) and room.attempts==0,"AI hands off and follows the player after the order")
	await _use_key(0,false,2)

func _long_wait() -> void:
	# The task interface normally stops after 24 seconds. A human planning
	# the next jump must not be dropped when that timeout expires.
	_release_keys()
	axis_error = [Vector2.ZERO,Vector2.ZERO]
	app.journey.select(5)
	app.mode = 2
	app.launch(31)
	room = app.room
	room.stretch = 1
	relay = room.here()
	for i in 2: room.players[i].spawn(Vector2(relay.x+110+76*i,676))
	room._light_controls()
	await _frames(8)
	app._send_words(0,"そこに留まって")
	await _frames(144)
	if not _check(room.keeping_post(0),"Luna can take the same support order"): return
	var order: Dictionary = app.pilot.accept(room,0,{"cmd":"task","target":"cross_01"})
	if not _check(order.ok,"crossing task accepts the keeper"): return
	await _frames(1980)
	var state: Dictionary = room.read_state().crossing.supply
	_check(state.keeper==0 and state.hold and state.feeding and not state.returning and not state.secured,"supply remains live after 33 seconds of waiting")
	_check(app.pilot.results[0].status=="running","supporting the player does not time out")
	if not _check(await _drive_to_terminal(1,1,4),"Athena can cross after a long wait"): return
	await _use_key(1,true,16)
	state = room.read_state().crossing.supply
	_check(state.keeper==1 and state.returning and state.feeding,"supply reports the new keeper")
	await _frames(232)
	state = room.read_state().crossing.supply
	_check(state.secured and state.keeper==-1 and room.attempts==0,"task follows after the transfer and secures the bridge")
	await _use_key(1,false,2)

func _drive_to_terminal(i: int, terminal: int, slot: int) -> bool:
	var actor = room.players[i]
	var deck: String = relay.order[slot]
	var target: float = room.devices[relay.switches[terminal]].x
	var action := func():
		return Walk._go(actor, target) if room.aboard(i, deck) else room._guide(i, {})
	var at_terminal := func():
		return room.aboard(i, deck) and absf(actor.position.x - target) < 10.0 and absf(actor.velocity.x) < 24.0
	return await _drive(i, action, at_terminal)

func _drive(i: int, action: Callable, done: Callable, limit := 400) -> bool:
	for frame in limit:
		if done.call():
			break
		var input: Dictionary = action.call().duplicate()
		input.use = false
		_apply_keys(i, input)
		await _frames(1)
	_apply_keys(i, Walk.STILL)
	return done.call()

func _use_key(i: int, pressed: bool, frames: int) -> void:
	# One physical key-down stays held until a later key-up. _apply_keys taps use.
	_set_key(KEYS[i][3], pressed)
	await _frames(frames)

func _frames(count: int) -> void:
	Input.flush_buffered_events()
	for frame in count:
		await physics_frame
		await process_frame

func _bridge_is(active: bool) -> bool:
	for slot in [2, 3]:
		var deck: Dictionary = room.decks[relay.order[slot]]
		if deck.enabled != active or deck.shape.disabled == active:
			return false
	return true

func _check(condition: bool, message: String) -> bool:
	if condition:
		print("ok ", message)
	else:
		failures += 1
		push_error("%s | stage=%d crossing=%d player_slots=%s holder=%d returning=%s falls=%d" % [
			message, room.stage, room.stretch, [room._slot(0, relay), room._slot(1, relay)],
			relay.get("holder", -1), relay.get("returning", false), room.attempts])
	return condition
