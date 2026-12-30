extends SceneTree

const Campaign := preload("res://scenes/campaign.tscn")
const Fixtures := preload("res://tests/link_integration.gd")
const Link := preload("res://scripts/link/link.gd")
const Cloud := preload("res://scripts/link/cloud_partner.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, label: String) -> void:
	if condition:
		print("ok ", label)
	else:
		failures += 1
		push_error(label)

func pulse(clients: Array, count := 10) -> void:
	for n in count:
		await process_frame
		for client in clients:
			client.read()

func run() -> void:
	if "--verify" not in OS.get_cmdline_user_args():
		quit(1)
		return
	await loopback()
	await cloud_relay()
	print("Control link failures: ", failures)
	quit(int(failures != 0))

func loopback() -> void:
	var app := Campaign.instantiate()
	root.add_child(app)
	app.mode = 3
	app.launch(1)
	var reservation := TCPServer.new()
	reservation.listen(0, "127.0.0.1")
	var port := reservation.get_local_port()
	reservation.stop()
	check(app.link.apply_settings([{"provider":"atlas"}, {"provider":"atlas"}], true, port).is_empty(), "loopback accepts two ATLAS slots")
	var clients := [Fixtures.Client.new(), Fixtures.Client.new()]
	for client in clients:
		client.socket.connect_to_host("127.0.0.1", port)
	await pulse(clients)
	for i in 2:
		var client = clients[i]
		client.send({"op":"hello", "token":app.link.settings_state().token, "id":"auth"})
		client.send({"op":"subscribe", "id":"sub"})
		client.send({"op":"claim", "player":i, "id":"claim"})
	await pulse(clients)
	clients[0].send({"op":"state", "id":"state"})
	await pulse(clients)
	var epoch: int = clients[0].replies.get("state", {}).get("run", -1)
	clients[0].send({"op":"speak", "player":0, "run":epoch - 1, "text":"古いラン", "to_partner":true, "id":"stale"})
	clients[0].send({"op":"speak", "player":0, "run":epoch, "text":"右のスイッチをお願い", "to_partner":true, "id":"relay"})
	clients[1].send({"op":"act", "player":1, "run":epoch, "action":{"cmd":"hold_at", "target":"b"}, "id":"hold"})
	await pulse(clients, 285)
	check(clients[0].replies.get("stale", {}).get("error") == "stale_run", "stale run blocks directed speech")
	var received: Array = clients[1].events.filter(func(item): return item.event == "chat")
	check(received.size() == 1 and received[0].get("speaker") == 0 and received[0].get("player") == 1, "an addressed Atlas utterance reaches only the recipient")
	var done: Array = clients[0].events.filter(func(item): return item.event == "action" and item.player == 1 and item.result.cmd == "hold_at" and item.result.status == "done")
	check(clients[1].replies.get("hold", {}).get("ok", false) and done.size() == 1 and app.room.devices.b.on, "an accepted high-level action emits the actual in-game completion")
	for client in clients:
		client.socket.disconnect_from_host()
	app.queue_free()
	await pulse([])

func cloud_relay() -> void:
	var host := Fixtures.FakeHost.new()
	root.add_child(host)
	var link := Link.new()
	var cloud := Fixtures.MockCloud.new()
	link._cloud.free()
	link._cloud = cloud
	host.add_child(link)
	link.configure(host)
	var configured := [{"provider":"openrouter", "key":"mock-only", "budget":3},
		{"provider":"gemini", "key":"mock-only", "budget":3}]
	check(link.apply_settings(configured, false, 47643).is_empty(), "two offline mock providers configured")
	host.stage_state.players[0].last_action = {"cmd":"hold_at", "status":"done", "target":"a"}
	check(link.chat(0, "アテナに右側をお願いと伝えて"), "manual request asks Luna to relay")
	var response := JSON.stringify({"choices":[{"message":{"content":JSON.stringify({"say":"アテナ、右側をお願い", "to_partner":true, "action":null})}}]})
	cloud.reply(0, Cloud.parse_reply("openrouter", response))
	await pulse([])
	check(cloud.requests.size() == 2 and cloud.requests[1].slot == 1, "only Athena receives the second provider request")
	if cloud.requests.size() == 2:
		var body := JSON.stringify(cloud.requests[1].specification.body)
		check("右側をお願い" in body and "hold_at" in body and not "mock-only" in body, "partner sees the message and action result without keys")
		cloud.reply(1, {"say":"了解", "to_partner":true, "action":{"cmd":"hold_at", "target":"b"}})
		await pulse([])
		check(cloud.requests.size() == 2 and host.actions[-1] == [1, {"cmd":"hold_at", "target":"b"}], "recipient acts in its own slot without an automatic reply loop")
		var slots: Array = link.settings_state().slots
		check(slots[0].used == 1 and slots[1].used == 1, "relayed turns are charged to each slot's stage budget")
	host.queue_free()
	await pulse([])
