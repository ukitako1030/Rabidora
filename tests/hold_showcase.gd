extends "res://tests/journey_hold.gd"
## Native 60 fps capture of one relay with a local partner. Start on the
## safe dock, then drive everything through the chat and gameplay controls.

func _run() -> void:
	if "--verify" not in OS.get_cmdline_user_args():
		quit(2)
		return
	app = Campaign.instantiate()
	root.add_child(app)
	app.muted = false
	app.speech = false
	app.show_keys = true
	app.close_up = false
	app.sfx_level = 72
	app.bgm_level = 60
	app.mode = 1
	app.journey.select(5)
	app.launch(31)
	room = app.room
	room.stretch = 1
	relay = room.here()
	for i in 2: room.players[i].spawn(Vector2(relay.x+110+76*i,676))
	room._light_controls()
	room._camera_step(1.0)
	room.message_left = 0
	await _frames(46)
	_set_key(KEY_T,true)
	await _frames(1)
	_release_keys()
	await _frames(29)
	var option: int = app.quick_lines.find("そこに留まって")
	if not _check(app.chat.visible and option>=0,"stay order offered"):
		app.close_game(1)
		return
	app._chat_action("phrase_%d"%option)
	await _frames(89)
	app._chat_action("chat_send")
	await _frames(134)
	_check(room.keeping_post(1),"AI sustains the lever")
	_check(await _drive_to_terminal(0,1,4),"player crosses")
	await _frames(48)
	await _use_key(0,true,64)
	_check(relay.returning,"player takes over")
	# A premature release while the partner is crossing, then the retry.
	await _use_key(0,false,150)
	_check(room.attempts==1 and not _bridge_is(true),"early release costs one fall")
	await _use_key(0,true,210)
	_check(room._wired(relay) and room.attempts==1,"partner crosses on retry")
	await _use_key(0,false,44)
	_check(await _drive(0,func():return room._guide(0,{}),func():return room.stretch>1,170),"joined on the right")
	_release_keys()
	await _frames(18)
	print("Hold showcase failures: ",failures)
	app.close_game(int(failures>0))
