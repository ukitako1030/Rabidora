extends "res://tests/flow.gd"

const Cloud := preload("res://scripts/link/cloud_partner.gd")

class FakeCloud extends Cloud:
	var sent := []
	var responses := {}

	func send(slot: int, configuration: Dictionary, prompt: String, state: Dictionary, context: Dictionary) -> bool:
		var history := [{"role": "assistant", "text": "PRIVATE_HISTORY"}]
		sent.append({"slot": slot, "request": make_request(configuration, history, slot, prompt, state), "context": context})
		responses[slot] = context
		return true

	func busy(slot: int) -> bool:
		return responses.has(slot)

	func cancel(slot: int, _clear_history := false) -> void:
		responses.erase(slot)

	func reply(slot: int, body: Dictionary) -> void:
		var context: Dictionary = responses[slot]
		responses.erase(slot)
		completed.emit(slot, body, context)


func run() -> void:
	if "--verify" not in OS.get_cmdline_user_args():
		quit(2)
		return
	app = Campaign.instantiate()
	var cloud := FakeCloud.new()
	app.link._cloud.free()
	app.link._cloud = cloud
	root.add_child(app)
	app.music.set_muted(true)
	var profile := {"provider": "openrouter", "key": "fixture-key", "autonomous": true,
		"budget": 1, "persona": "PRIVATE_PERSONA", "usd_limit": 0.1}
	for human in 2:
		var partner := 1 - human
		var profiles := [{"provider": "local"}, {"provider": "local"}]
		profiles[partner] = profile
		check(app.link.apply_settings(profiles, false, 47643).is_empty(), "fixture settings")
		app.mode = human + 1
		app._launch_puzzle("practice")
		app.dialogue = [{"actor": 0, "text": "PRIVATE_DIALOGUE"}]
		await frames(8)
		var request: Dictionary = cloud.sent[-1]
		check(cloud.sent.size() == human + 1 and request.slot == partner, "one request for the AI slot")
		var prompt: Array = request.request.body.messages
		check(prompt.size() == 2 and not JSON.stringify(prompt).contains("PRIVATE_"), "no history, dialogue or persona")
		var board: Dictionary = JSON.parse_string(prompt[1].content)
		check(board.size() == 4 and board.cells.size() == 6 and board.lines.size() == 5, "public clues only")
		app.broadcast = true
		app.broadcast_hold = true
		var private_answer := {"choice": "D", "say": "PRIVATE_ANSWER", "usage": {"usd": 0.1, "total": 38}}
		cloud.reply(partner, private_answer)
		await frames(8)
		check(not app.puzzle.ready[partner] and cloud.sent.size() == human + 1, "pause holds the existing reply")
		app.broadcast_hold = false
		await frames(8)
		check(app.puzzle.ready[partner] and app.puzzle.view().picks[partner] == -1, "resumed private reservation")
		check(not JSON.stringify(app.dialogue).contains("PRIVATE_ANSWER"), "private speech discarded")
		check(app.link.settings_state().slots[partner].usage.tokens == 38, "usage recorded")
		app.broadcast = false
		app.run_id += 1
		app.puzzle.retry()
		app.link._next_request[partner] = 0
		await frames(8)
		check(cloud.sent.size() == human + 1 and not app.puzzle.errors[partner].is_empty(), "cap enforced on retry")
		cloud.completed.emit(partner, private_answer, request.context)
		check(not app.puzzle.ready[partner], "stale response discarded")
		app._finish_puzzle(true)
	var raw := {"choices": [{"message": {"content": '{"choice":"F","say":"PRIVATE_ANSWER"}'}}], "usage": {"cost": 0.01}}
	check(Cloud.parse_reply("openrouter", JSON.stringify(raw), true) == {"choice": "F", "usage": {"usd": 0.01}}, "private parser strips free text")
	for candidates in [["F","D","A"],"F, D, A","FDA"]:
		raw.choices[0].message.content = JSON.stringify({"choice":"F","candidates":candidates})
		check(Cloud.parse_reply("openrouter",JSON.stringify(raw),true).get("candidates")=="FDA","hints in array or legacy string")
	raw.choices[0].message.content = '{"choice":["A","B"]}'
	check(Cloud.parse_reply("openrouter", JSON.stringify(raw), true).has("error"), "one A–F choice required")
	print("Emergency cloud checks: both human slots, private reply, pause, caps, stale reply, failures: ", errors)
	app.close_game(int(errors > 0))
