extends "res://tests/control_pilot.gd"

func run() -> void:
	if "--verify" not in OS.get_cmdline_user_args():
		quit(1)
		return
	app = Campaign.instantiate()
	root.add_child(app)
	app.freeze_after_clear = true
	await room(17)
	for i in 2:
		app.link._profiles[i].provider = "atlas"
		app.link._owners[i] = i+1
	app.link._observe()
	check(not app.link._request(1,{"op":"state","player":0}).state.relay.has("code"), "reader cannot see a signal before scanning")
	submit(0,{"cmd":"use_device","target":"reader"})
	await frames(130)
	app.link._observe()
	var personal: Dictionary = app.link._request(1,{"op":"state","player":0}).state.relay
	var code: Array = personal.get("code",[])
	check(code.size()==3 and code==app.room.packet, "only a successful scan reveals all symbols to the reader")
	check(not app.link._request(2,{"op":"state","player":0}).ok, "operator cannot request another controller's view")
	check(not app.link._request(2,{"op":"state","player":1}).state.relay.has("code"), "operator has no personal code")
	check(not app.link._request(3,{"op":"state"}).state.relay.has("code"), "unowned observer has no code")
	check(app.link._cloud_state(0).relay.get("code")==code and not app.link._cloud_state(1).relay.has("code"), "cloud context uses the same role boundary")
	check(app.room.received.is_empty(), "remote reader did not call out the code automatically")
	if code.size()==3:
		submit(1,{"cmd":"use_device","target":code[1]})
		await frames(260)
		check(app.room.mistakes==1 and app.room.presses.is_empty() and app.room.packet==code, "wrong first symbol keeps the original message")
		var steps := []
		for symbol in code:
			steps.append({"cmd":"use_device","target":symbol})
		submit(1,{"cmd":"sequence","steps":steps})
		await frames(540)
		app.link._observe()
		check(app.room.phase=="exit" and app.room.presses==code and result(1).status=="done", "retrying from the first symbol opens the bridge")
		check(not app.link._request(1,{"op":"state","player":0}).state.relay.has("code"), "completed signal expires")
	for i in 2:
		app.link._profiles[i].provider = "local"
		app.link._owners[i] = 0
	await room(22)
	await frames(180)
	check(app.room.attempts==0 and app.room.sentinel.shot==0, "boss waits for first input")
	submit(0,{"cmd":"move_right","seconds":0.12})
	await frames(190)
	check(app.room.attempts>0, "lingering in a marked lane causes a hit")
	app.pilot.clear()
	await frames(1620)
	check(app.room.cleared and app.room.flags.has("pandora_link"), "recover after a hit and complete the repair")
	print("Relay edge failures: ",failures)
	app.queue_free()
	await process_frame
	quit(int(failures>0))
