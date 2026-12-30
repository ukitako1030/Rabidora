extends SceneTree

const Campaign := preload("res://scenes/campaign.tscn")
const Client := preload("res://tests/link_integration.gd").Client
var app
var errors := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition:bool, label:String) -> void:
	if not condition:
		errors+=1
		push_error(label)
	else:
		print("ok ",label)

func frames(n:int) -> void:
	for i in n:
		await physics_frame

func watch_clear() -> void:
	for tick in 900:
		await physics_frame
		if app.room.cleared:
			return
	print(app.snapshot())

func key(code: Key, value: bool) -> void:
	var e := InputEventKey.new()
	e.pressed = value
	e.keycode = code
	e.physical_keycode = code
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func request(c, packet: Dictionary) -> Dictionary:
	c.send(packet)
	for i in 85:
		await process_frame
		c.read()
		if c.replies.has(packet.id):
			return c.replies[packet.id]
	return {}

func run() -> void:
	if "--verify" not in OS.get_cmdline_user_args():
		quit(1)
		return
	app = Campaign.instantiate()
	root.add_child(app)
	app.mode=0
	app.launch(2)
	await frames(8)
	key(KEY_RIGHT,true)
	await frames(51)
	key(KEY_RIGHT,false)
	await frames(85)
	check(app.room.attempts==1 and app.room.aboard(1,"east"),"return to balance after bad jump")
	app.room.command("watch")
	await watch_clear()
	check(app.room.stage==2 and app.room.cleared,"guide recovers the level")
	app.mode = 3
	app.launch(5)
	await frames(10)
	var temp := TCPServer.new()
	temp.listen(0,"127.0.0.1")
	var port := temp.get_local_port()
	temp.stop()
	var err: String = app.link.apply_settings([{"provider":"atlas"},{"provider":"atlas"}],true,port)
	check(err=="","open local API")
	var c := Client.new()
	c.socket.connect_to_host("127.0.0.1",port)
	await frames(6)
	c.read()
	var auth := await request(c,{"id":"auth","op":"hello","token":app.link.settings_state().token})
	check(auth.get("ok",false),"login")
	for i in 2:
		var reply := await request(c,{"id":"take%d"%i,"op":"claim","player":i})
		check(reply.get("ok",false),"claim %d"%i)
	var raw := await request(c,{"op":"state","id":"read"})
	check(raw.has("state") and raw.state.get("stage")==5 and raw.state.devices.has("valve"),"real room state")
	var flight := await request(c,{"op":"act","id":"reject","player":0,"action":{"cmd":"fly_to","x":900,"y":310}})
	check(not flight.get("ok",true),"Luna cannot fly")
	var shift := await request(c,{"op":"act","id":"form","player":0,"action":{"cmd":"transform"}})
	await frames(5)
	check(shift.get("ok",false) and app.room.players[0].form,"transform through API")
	var walk := await request(c,{"op":"act","id":"walk","player":0,"action":{"cmd":"move_to","x":662}})
	await frames(149)
	var state: Dictionary = app.snapshot()
	check(walk.get("ok",false) and absf(state.players[0].x-662)<10 and state.players[0].last_action.status=="done","walk through actual duct")
	var restore := await request(c,{"op":"act","id":"restore","player":0,"action":{"cmd":"revert"}})
	await frames(5)
	check(restore.get("ok",false) and app.room.players[0].form and app.snapshot().players[0].last_action.status=="failed","collision rejects revert")
	c.socket.disconnect_from_host()
	await watch_clear()
	check(app.room.stage==5 and app.room.cleared and not app.link.controlled(0),"local pair finish on disconnect")
	app.link.stop_connections()
	app.mode = 1
	app.launch(10)
	await frames(5)
	var path := "user://qa_progress_%d.cfg"%Time.get_ticks_usec()
	app.save_file = path
	app.library.enabled = false
	app.verifying = false
	app.room.play_time = 14.9
	app.room.attempts = 3
	app.room.signal_found = true
	app.complete()
	var second = Campaign.instantiate()
	second.save_file=path
	second._load_progress()
	check(second.checkpoint==11 and second.first_shard and second.part_falls==3 and second.part_one==14.9,"save and reload final checkpoint")
	app.launch(11)
	app.room.play_time=10.0
	app.room.attempts=1
	app.complete()
	second._load_progress()
	check(second.finished.has("10") and second.best.get("10")==24.9 and second.shards.has("10") and second.checkpoint==1,"combined result and shard saved")
	second.verifying = true
	root.add_child(second)
	second.queue_free()
	app.queue_free()
	await frames(6)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("Recovery failures: ",errors)
	quit(int(errors!=0))
