extends SceneTree

const Link := preload("res://scripts/link/link.gd")
const Cloud := preload("res://scripts/link/cloud_partner.gd")

class FakeHost extends Node:
	var stage_state := {"stage": 1, "run_id": 1, "elapsed": 1.0, "objective": "出口へ",
		"players": [{"auto": true, "last_action": {"status": "idle"}},
			{"auto": true, "last_action": {"status": "idle"}}],
		"events": [], "dialogue": []}
	var actions: Array = []
	var utterances: Array = []
	var notices: Array = []

	func snapshot() -> Dictionary:
		return stage_state.duplicate(true)

	func submit(slot: int, action: Dictionary) -> Dictionary:
		actions.append([slot, action])
		return {"ok": true}

	func speak(slot: int, message: String) -> void:
		utterances.append([slot, message])
		stage_state.dialogue.append({"actor": slot, "text": message})

	func report(message: String) -> void:
		notices.append(message)


class MockCloud extends Cloud:
	var requests: Array = []

	func send(slot: int, configuration: Dictionary, prompt: String, state: Dictionary, context: Dictionary) -> bool:
		requests.append({"slot": slot, "context": context,
			"specification": make_request(configuration, [], slot, prompt, state)})
		return true

	func reply(index: int, answer: Dictionary) -> void:
		var request: Dictionary = requests[index]
		completed.emit(request.slot, answer, request.context)


class Client extends RefCounted:
	var socket := StreamPeerTCP.new()
	var buffer := PackedByteArray()
	var events: Array = []
	var replies: Dictionary = {}

	func send(value: Dictionary) -> void:
		raw(JSON.stringify(value) + "\n")

	func raw(value: String) -> void:
		socket.put_data(value.to_utf8_buffer())

	func read() -> void:
		socket.poll()
		if socket.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			return
		var count := socket.get_available_bytes()
		if count == 0:
			return
		var received := socket.get_data(count)
		buffer.append_array(received[1])
		var end := buffer.find(10)
		while end != -1:
			var json := JSON.new()
			if json.parse(buffer.slice(0, end).get_string_from_utf8()) == OK and json.data is Dictionary:
				var item: Dictionary = json.data
				if item.has("id"):
					replies[item.id] = item
				else:
					events.append(item)
			buffer = buffer.slice(end + 1)
			end = buffer.find(10)


var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var host := FakeHost.new()
	root.add_child(host)
	var link := Link.new()
	var cloud := MockCloud.new()
	link._cloud.free()
	link._cloud = cloud
	host.add_child(link)
	link.configure(host)
	var atlas := [{"provider": "atlas"}, {"provider": "atlas"}]
	var reservation := TCPServer.new()
	_check(reservation.listen(0, "127.0.0.1") == OK, "test port reservation")
	var port := reservation.get_local_port()
	_check(not link.settings_state().listening, "connection disabled by default")
	_check(not link.apply_settings(atlas, true, port).is_empty(), "busy port fails cleanly")
	reservation.stop()
	link.open_settings()
	var settings: CanvasLayer = link._settings
	settings._port.value = port
	await _pulse([])
	_click(settings._advanced)
	await _pulse([])
	_click(settings._enabled)
	_click(_find_button(settings, "設定を適用"))
	_check(link.settings_state().listening and link.settings_state().port == port, "settings UI starts the loopback listener")
	_click(_find_button(settings, "すべて停止"))
	_check(not link.settings_state().listening, "settings UI stops the listener")
	_click(_find_button(settings, "閉じる"))
	_check(not link.is_open(), "settings UI returns to the game")
	_check(link.apply_settings(atlas, true, port).is_empty(), "loopback starts")
	var token: String = link.settings_state().token
	_check(token.length() == 48, "cryptographic token created")
	var bad := await _connect(port)
	bad.send({"op": "hello", "token": "wrong"})
	await _pulse([bad])
	_check(bad.socket.get_status() != StreamPeerTCP.STATUS_CONNECTED, "bad token disconnected")

	var left := await _connect(port)
	var right := await _connect(port)
	for c in [left, right]:
		c.send({"op": "hello", "token": token, "id": "hello"})
		c.send({"op": "subscribe", "id": "subscribe"})
	await _pulse([left, right])
	_check(left.replies.get("hello", {}).get("protocol") == 1, "hello handshake")
	_check(right.replies.get("subscribe", {}).get("ok"), "event subscription")

	left.send({"op": "claim", "player": 0, "id": "claim"})
	right.send({"op": "claim", "player": 1, "id": "claim"})
	right.send({"op": "claim", "player": 0, "id": "busy"})
	right.send({"op": "act", "player": 0, "id": "other", "action": {"cmd": "transform"}})
	left.send({"op": "state", "id": "state"})
	await _pulse([left, right])
	_check(left.replies.get("claim", {}).get("ok") and right.replies.get("claim", {}).get("ok"), "independent claims")
	_check(right.replies.get("busy", {}).get("error") == "slot_claimed", "ownership conflict rejected")
	_check(right.replies.get("other", {}).get("error") == "not_owner", "cross-slot actions rejected")
	_check(link.controlled(0) and link.controlled(1), "claimed slots under ATLAS control")
	var state_reply: Dictionary = left.replies.get("state", {})
	_check(state_reply.get("state", {}).get("objective") == "出口へ", "current state read")
	_check(not JSON.stringify(state_reply).contains(token), "state omits the token")
	var run: int = int(state_reply.get("run", -1))

	left.raw("{broken}\n")
	left.send({"op": "act", "player": 0, "id": "bad_action", "action": {"cmd": "fly_to", "x": "oops", "y": 12}})
	left.send({"op": "act", "player": 0, "id": "bad_run", "run": run - 1, "action": {"cmd": "transform"}})
	left.raw("{\"op\":\"act\",\"player\":0,\"id\":\"jump\",")
	await _pulse([left, right])
	left.raw("\"action\":{\"cmd\":\"jump_to\",\"x\":671}}\n")
	right.send({"op": "speak", "player": 1, "id": "speak", "text": "到着！"})
	host.stage_state.events = [
		{"seq": 1, "time": 1.0, "event": "transform", "actor": 0},
		{"seq": 2, "time": 1.1, "event": "respawn", "actor": 1}]
	_check(link.chat(0, "次の足場へ"), "user chat delivered to claimed subscriber")
	await _pulse([left, right])
	_check(left.replies.get("bad_action", {}).get("error") == "invalid_action", "input validated")
	_check(left.replies.get("bad_run", {}).get("error") == "stale_run", "stale commands blocked")
	_check(left.replies.get("jump", {}).get("ok") and [0, {"cmd": "jump_to", "x": 671.0}] in host.actions, "split TCP frame delivered")
	_check(host.utterances == [[1, "到着！"]], "separate speaker delivered")
	_check(_events(left.events, "game").size() == 2 and _events(right.events, "game").size() == 2, "transform and respawn broadcast once")
	_check(_events(left.events, "chat").size() == 1 and _events(right.events, "chat").is_empty(), "chat targeted")
	_check(_events(left.events, "speech").size() == 1, "partner speech observable")

	link.open_settings()
	_check(link.is_open(), "settings can open")
	left.send({"op": "act", "player": 0, "action": {"cmd": "stop"}, "id": "modal"})
	await _pulse([left])
	_check(left.replies.get("modal", {}).get("error") == "settings_open", "modal blocks remote actions")
	link.close_settings()
	left.send({"op": "act", "player": 0, "action": {"cmd": "guide"}, "id": "guide"})
	await _pulse([left])
	_check(not link.controlled(0), "guide enables the built-in player")
	left.socket.disconnect_from_host()
	right.socket.disconnect_from_host()
	await _pulse([])
	_check(not link.controlled(1), "disconnect releases the second slot")
	_check(host.actions[-1] == [1, {"cmd": "stop"}], "disconnect cancels pending movement")

	var back := await _connect(port)
	back.send({"op": "hello", "token": token, "id": "hello"})
	back.send({"op": "claim", "player": 1, "id": "claim"})
	await _pulse([back])
	_check(back.replies.get("claim", {}).get("ok"), "reconnection can reclaim the slot")
	host.stage_state.players[1].auto = false
	back.send({"op": "act", "player": 1, "id": "human", "action": {"cmd": "stop"}})
	await _pulse([back])
	_check(back.replies.get("human", {}).get("error") == "not_playable", "human slots reject remote movement")
	host.stage_state.players[1].auto = true
	link.stop_connections()
	await _pulse([back])
	_check(back.socket.get_status() != StreamPeerTCP.STATUS_CONNECTED and link.settings_state().token.is_empty(), "stop closes listener and authenticated clients")
	_check(link.apply_settings(atlas, true, port).is_empty() and token != link.settings_state().token, "restart rotates token")
	link.stop_connections()

	var providers := [{"provider": "openrouter", "key": "mock-openrouter", "budget": 1},
		{"provider": "gemini", "key": "mock-gemini", "autonomous": true, "budget": 3}]
	_check(link.apply_settings(providers, false, port).is_empty(), "different cloud providers per slot")
	_check(link.chat(0, "ジャンプして"), "manual turn queues OpenRouter")
	await _pulse([])
	_check(cloud.requests.size() == 2, "autonomous Gemini starts; manual slot only sends once")
	_check(cloud.requests[0].specification.headers.has("Authorization: Bearer mock-openrouter"), "OpenRouter request format")
	_check(cloud.requests[1].specification.headers.has("x-goog-api-key: mock-gemini"), "Gemini request format")
	_check(not JSON.stringify(link.settings_state()).contains("mock-"), "settings state hides API keys")
	var openrouter_response := JSON.stringify({"choices": [{"message": {"content":
		JSON.stringify({"say": "跳ぶね", "action": {"cmd": "jump"}})}}]})
	cloud.reply(0, Cloud.parse_reply("openrouter", openrouter_response))
	_check(host.utterances[-1] == [0, "跳ぶね"] and host.actions[-1] == [0, {"cmd": "jump"}], "OpenRouter reply drives speech and action")
	_check(link.chat(0, "もう一度") and cloud.requests.size() == 2, "manual call budget enforced")
	var gemini_response := JSON.stringify({"candidates": [{"content": {"parts": [
		{"thought": true, "text": "hidden"}, {"text": JSON.stringify({"say": "変身する", "action": {"cmd": "transform"}})}]}}]})
	cloud.reply(1, Cloud.parse_reply("gemini", gemini_response))
	_check(host.utterances[-1] == [1, "変身する"] and host.actions[-1] == [1, {"cmd": "transform"}], "Gemini uses its own slot and excludes thoughts")
	host.stage_state.players[1].last_action.status = "running"
	link._next_request[1] = 0
	await _pulse([])
	_check(cloud.requests.size() == 2, "an active command prevents another autonomous request")
	host.stage_state.players[1].last_action.status = "done"
	await _pulse([])
	_check(cloud.requests.size() == 3, "autonomy resumes after the current command")
	_check(JSON.stringify(cloud.requests[2].specification.body).contains("跳ぶね"), "Gemini receives the other partner's recent dialogue")
	cloud.reply(2, {"error": "mock unavailable"})
	link._next_request[1] = 0
	await _pulse([])
	cloud.reply(3, {"error": "mock unavailable"})
	link._next_request[1] = 0
	await _pulse([])
	_check(cloud.requests.size() == 4, "autonomous call budget enforced even after errors")
	providers[1].budget = 10
	_check(link.apply_settings(providers, false, port).is_empty(), "reapplying settings can restart autonomous play")
	for i in 3:
		link._next_request[1] = 0
		await _pulse([])
		cloud.reply(4 + i, {"error": "mock unavailable"})
	link._next_request[1] = 0
	await _pulse([])
	_check(cloud.requests.size() == 7 and link.settings_state().slots[1].suspended, "three consecutive failures suspend autonomous requests")

	if "--capture-settings" in OS.get_cmdline_user_args():
		link.open_settings()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://link-settings-test.png")
		print(ProjectSettings.globalize_path("user://link-settings-test.png"))
		link.close_settings()
	link.stop_connections()
	if failures.is_empty():
		print("連携テスト成功")
	quit(0 if failures.is_empty() else 1)


func _connect(port: int) -> Client:
	var client := Client.new()
	_check(client.socket.connect_to_host("127.0.0.1", port) == OK, "TCP connection started")
	await _pulse([client])
	_check(client.socket.get_status() == StreamPeerTCP.STATUS_CONNECTED, "TCP connected")
	return client


func _pulse(clients: Array) -> void:
	for i in 8:
		await create_timer(0.01).timeout
		for client in clients:
			client.read()


func _events(items: Array, name: String) -> Array:
	return items.filter(func(item): return item.get("event") == name)


func _find_button(container: Node, caption: String) -> Button:
	for child in container.find_children("*", "Button", true, false):
		if child.text == caption:
			return child
	return null


func _click(control: Control) -> void:
	_check(is_instance_valid(control), "settings button is present")
	if not is_instance_valid(control):
		return
	var center := control.get_global_rect().get_center()
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = center
		event.global_position = center
		event.pressed = pressed
		root.push_input(event, true)


func _check(condition: Variant, label: String) -> void:
	if not condition:
		failures.append(label)
		printerr("FAILED: ", label)
