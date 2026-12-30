extends SceneTree

const Cloud := preload("res://scripts/link/cloud_partner.gd")
const Link := preload("res://scripts/link/link.gd")

var errors := 0


class Host extends Node:
	var board := {"run_id": 1, "puzzle": {"kind": "dots", "phase": "play", "ready": [false, false], "frames": []},
		"players": [{"auto": false}, {"auto": true}]}
	var reservations := []
	var messages := []

	func snapshot() -> Dictionary:
		return board

	func submit(slot: int, action: Dictionary) -> Dictionary:
		reservations.append({"slot": slot, "action": action})
		board.puzzle.ready[slot] = true
		return {"ok": true}

	func puzzle_error(slot: int, reason: String) -> void:
		messages.append({"slot": slot, "message": reason})


class StubCloud extends Cloud:
	var calls := []

	func send(slot: int, configuration: Dictionary, prompt: String, state: Dictionary, context: Dictionary) -> bool:
		calls.append({"slot": slot, "request": make_request(configuration, [], slot, prompt, state), "context": context})
		return true


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, reason: String) -> void:
	if not condition:
		push_error(reason)
		errors += 1


func make_frames() -> Array[String]:
	var pngs: Array[String] = []
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGB8)
	for color in [Color.RED, Color.BLUE]:
		image.fill(color)
		pngs.append(Marshalls.raw_to_base64(image.save_png_to_buffer()))
	return pngs


func run() -> void:
	var pngs := make_frames()
	var puzzle := {"kind": "face", "question": "映像の人物を選んでください", "rules": "上の画像から順に見る",
		"options": ["赤", "青", "緑", "白"], "rejected": ["A"], "frames": pngs,
		"ready": [true, false], "phase": "play", "solution": "PRIVATE_SOLUTION"}
	var state := {"puzzle": puzzle, "dialogue": "PRIVATE_DIALOGUE"}
	var history := [{"role": "assistant", "text": "PRIVATE_HISTORY"}]
	var reply := JSON.stringify({"choice": "D", "candidates": ["A", "B", "C"], "say": "PRIVATE_REPLY"})
	for provider in ["openrouter", "gemini", "ollama"]:
		var spec := Cloud.make_request({"provider": provider, "model": "fixture", "key": "fixture-key", "persona": "PRIVATE_PERSONA"},
			history, 1, "PRIVATE_PROMPT", state)
		var body: Dictionary = spec.body
		check(not JSON.stringify(body).contains("PRIVATE_"), provider + " includes private material")
		var prompt := ""
		var raw := {}
		match provider:
			"openrouter":
				var parts: Array = body.messages[1].content
				prompt = parts[0].text
				check(body.messages.size() == 2 and parts.size() == 3, "OpenRouter message count")
				for i in pngs.size():
					check(parts[i + 1] == {"type": "image_url", "image_url": {"url": "data:image/png;base64," + pngs[i]}}, "OpenRouter image order or encoding")
				raw = {"choices": [{"message": {"content": reply}}]}
			"gemini":
				var parts: Array = body.contents[0].parts
				prompt = parts[0].text
				check(body.contents.size() == 1 and parts.size() == 3, "Gemini message count")
				check(body.generationConfig.responseSchema == Cloud.VISUAL_SCHEMA, "Gemini visual schema")
				for i in pngs.size():
					check(parts[i + 1] == {"inlineData": {"mimeType": "image/png", "data": pngs[i]}}, "Gemini image order or encoding")
				raw = {"candidates": [{"content": {"parts": [{"text": "PRIVATE_THOUGHT", "thought": true}, {"text": reply}]}}]}
			"ollama":
				prompt = body.messages[1].content
				check(body.messages.size() == 2 and body.messages[1].images == pngs, "Ollama image order or encoding")
				check(body.format == Cloud.VISUAL_SCHEMA, "Ollama visual schema")
				raw = {"message": {"content": reply}}
		check(JSON.parse_string(prompt) == {"kind": "face", "question": puzzle.question, "rules": puzzle.rules,
			"options": {"A": "赤", "B": "青", "C": "緑", "D": "白"}, "rejected": ["A"]}, provider + " public prompt")
		check(not prompt.contains(pngs[0]) and not prompt.contains(pngs[1]), provider + " includes image bytes in text")
		var envelope := JSON.stringify(raw)
		check(Cloud.parse_reply(provider, envelope, true, true) == {"choice": "D", "usage": {}}, provider + " valid sealed answer")
		for invalid in ["E", "F", "d", "AB", ["D"]]:
			var replaced := envelope.replace(JSON.stringify(reply), JSON.stringify(JSON.stringify({"choice": invalid})))
			check(Cloud.parse_reply(provider, replaced, true, true).has("error"), provider + " invalid visual choice accepted")

	var host := Host.new()
	root.add_child(host)
	var link := Link.new()
	var stub := StubCloud.new()
	link._cloud.free()
	link._cloud = stub
	host.add_child(link)
	link.configure(host)
	var profiles := [{"provider": "atlas"}, {"provider": "openrouter", "model": "fixture", "key": "fixture-key", "autonomous": true}]
	check(link.apply_settings(profiles, false, 47643).is_empty(), "fixture profile settings")
	check(link.puzzle_external(0) and not link.visual_external(0) and link.visual_external(1), "visual provider eligibility")
	link._process(0)
	check(stub.calls.is_empty() and link.settings_state().slots[1].used == 0, "image wait charged a request")
	host.board.puzzle.merge({"question": puzzle.question, "options": puzzle.options, "rules": puzzle.rules, "frames": pngs}, true)
	link._process(0)
	link._process(0)
	check(stub.calls.size() == 1 and stub.calls[0].slot == 1 and stub.calls[0].context.visual_puzzle, "send exactly one request after frames")
	var socket_state: Dictionary = link._request(2, {"op": "state"}).state
	check(socket_state.puzzle == {"kind": "dots", "phase": "play", "ready": [false, false], "visual_supported": false}, "socket state includes image data or private fields")
	if not stub.calls.is_empty():
		stub.completed.emit(1, {"choice": "D", "candidates": "ABC", "usage": {"total": 8}}, stub.calls[0].context)
	check(host.reservations == [{"slot": 1, "action": {"cmd": "reserve", "choice": "D"}}], "private visual reservation")
	check(link.settings_state().slots[1].usage.tokens == 8 and host.messages.is_empty(), "visual usage or reply errors")
	check(link._submit(1, {"cmd": "reserve", "choice": "F"}).error == "invalid_action", "invalid visual choice reached game")
	print("Visual API fixtures checked, errors: ", errors)
	quit(int(errors > 0))
