extends RefCounted

const ADDRESS := "127.0.0.1"
const MAX_PEERS := 8
const MAX_FRAME := 8192
const MAX_OUT := 262144
const IDLE_MS := 30000
const AUTH_MS := 5000

var listener := TCPServer.new()
var peers: Array[Dictionary] = []
var token := ""
var port := 0
var request_handler: Callable
var disconnect_handler: Callable


func start(requested_port: int) -> Error:
	if listener.is_listening():
		return ERR_ALREADY_IN_USE
	var secret := Crypto.new().generate_random_bytes(24)
	if secret.size() != 24:
		return ERR_UNAVAILABLE
	var result := listener.listen(requested_port, ADDRESS)
	if result == OK:
		token = secret.hex_encode()
		port = listener.get_local_port()
	return result


func stop() -> void:
	listener.stop()
	for peer in peers.duplicate():
		_close(peer)
	token = ""
	port = 0


func disconnect_peer(peer_id: int) -> void:
	for peer in peers.duplicate():
		if peer.id == peer_id:
			_close(peer)
			return


func tick() -> void:
	if not listener.is_listening():
		return
	var now := Time.get_ticks_msec()
	for i in 4:
		if not listener.is_connection_available():
			break
		var socket := listener.take_connection()
		if socket == null:
			break
		if peers.size() >= MAX_PEERS:
			socket.disconnect_from_host()
			continue
		socket.set_no_delay(true)
		peers.append({"id": socket.get_instance_id(), "socket": socket, "authorized": false,
			"subscribe": false, "input": PackedByteArray(), "output": PackedByteArray(), "opened": now, "last": now,
			"credit": 24.0, "refill": now})
	for peer in peers.duplicate():
		var socket: StreamPeerTCP = peer.socket
		socket.poll()
		var expired := now - int(peer.last) > IDLE_MS if peer.authorized else now - int(peer.opened) > AUTH_MS
		if socket.get_status() != StreamPeerTCP.STATUS_CONNECTED or expired:
			_close(peer)
			continue
		peer.credit = minf(24.0, float(peer.credit) + (now - int(peer.refill)) * 0.024)
		peer.refill = now
		if not _read(peer, socket, now) or not _flush(peer, socket):
			_close(peer)


func broadcast(item: Dictionary, peer_id := 0) -> bool:
	var sent := false
	for peer in peers.duplicate():
		if not peer.authorized or not peer.subscribe or (peer_id != 0 and peer.id != peer_id):
			continue
		if _queue(peer, item):
			sent = true
		else:
			_close(peer)
	return sent


func _read(peer: Dictionary, socket: StreamPeerTCP, now: int) -> bool:
	var available := socket.get_available_bytes()
	var input: PackedByteArray = peer.input
	if available > 0:
		var received := socket.get_partial_data(mini(available, MAX_FRAME + 1))
		if received[0] != OK:
			return false
		input.append_array(received[1])
	var count := 0
	while count < 8:
		var end := input.find(10)
		if end == -1:
			break
		if end > MAX_FRAME:
			return false
		if peer.credit < 1.0 or not _handle(peer, input.slice(0, end).get_string_from_utf8()):
			return false
		peer.credit -= 1.0
		peer.last = now
		input = input.slice(end + 1)
		count += 1
	peer.input = input
	return input.size() <= MAX_FRAME


func _handle(peer: Dictionary, line: String) -> bool:
	var parser := JSON.new()
	if parser.parse(line) != OK or not parser.data is Dictionary:
		return _queue(peer, {"ok": false, "error": "invalid_json"})
	var message: Dictionary = parser.data
	var envelope := {}
	var id: Variant = message.get("id")
	if (id is String and id.length() <= 80) or (id is float and is_finite(id)):
		envelope.id = id
	if not peer.authorized:
		var supplied: Variant = message.get("token")
		if message.get("op") != "hello" or not supplied is String or not _same_token(supplied):
			# Closing without a reply keeps failed handshakes and tokens out of the protocol stream.
			return false
		peer.authorized = true
		return _queue(peer, envelope.merged({"ok": true, "protocol": 1}))
	if message.get("op") == "subscribe":
		var enabled: Variant = message.get("enabled", true)
		if not enabled is bool:
			return _queue(peer, envelope.merged({"ok": false, "error": "invalid_subscription"}))
		peer.subscribe = enabled
		return _queue(peer, envelope.merged({"ok": true, "subscribed": enabled}))
	var response: Dictionary = request_handler.call(peer.id, message)
	return _queue(peer, envelope.merged(response))


func _same_token(value: String) -> bool:
	if value.length() != token.length() or token.is_empty():
		return false
	var mismatch := 0
	for i in token.length():
		mismatch |= value.unicode_at(i) ^ token.unicode_at(i)
	return mismatch == 0


func _queue(peer: Dictionary, message: Dictionary) -> bool:
	var output: PackedByteArray = peer.output
	output.append_array((JSON.stringify(message) + "\n").to_utf8_buffer())
	if output.size() > MAX_OUT:
		return false
	peer.output = output
	return true


func _flush(peer: Dictionary, socket: StreamPeerTCP) -> bool:
	var output: PackedByteArray = peer.output
	if output.is_empty():
		return true
	var result := socket.put_partial_data(output)
	if result[0] != OK:
		return false
	peer.output = output.slice(result[1])
	return true


func _close(peer: Dictionary) -> void:
	var socket: StreamPeerTCP = peer.socket
	socket.disconnect_from_host()
	peers.erase(peer)
	if peer.authorized:
		disconnect_handler.call(peer.id)
