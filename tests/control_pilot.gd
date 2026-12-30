extends SceneTree

const Campaign := preload("res://scenes/campaign.tscn")
const Link := preload("res://scripts/link/link.gd")
var app
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, label: String) -> void:
	if condition:
		print("ok ", label)
	else:
		failures += 1
		push_error(label + " | " + JSON.stringify(app.snapshot().get("players", [])))

func frames(count: int) -> void:
	for n in count:
		await physics_frame

func room(stage: int) -> void:
	app.mode = 3
	app.launch(stage)
	for slot in 2:
		app.pilot.accept(app.room, slot, {"cmd":"stop"})
	await frames(8)

func result(slot: int) -> Dictionary:
	return app.pilot.results[slot]

func submit(slot: int, action: Dictionary) -> Dictionary:
	return app.pilot.accept(app.room, slot, action)

func run() -> void:
	if "--verify" not in OS.get_cmdline_user_args():
		quit(1)
		return
	app = Campaign.instantiate()
	root.add_child(app)
	await room(1)
	app.pilot.local_chat(app.room, 1, "アテナ、私の右にある板の上に乗って")
	check(result(1).target=="a","relative board means nearest switch on the speaker's right")
	app.pilot.local_chat(app.room, 1, "右のスイッチに乗って待って")
	var wrong := submit(1, {"cmd":"use_device", "target":"unknown"})
	check(not wrong.ok and result(1).status == "running" and result(1).last_rejection.reason == "unknown_target", "reject an unknown ID without interrupting current order")
	await frames(290)
	check(result(1).status == "done" and app.room.devices.b.on and not app.room.devices.a.on, "reach the right switch with a jump and wait")
	check(app.pilot.held[1] and app.room.players[1].position.x < 840, "completed orders do not resume local guide")
	app.pilot.local_chat(app.room, 0, "左のスイッチに乗って待って")
	await frames(235)
	check(app.room.devices.a.on and app.room.devices.b.on and app.room.flags.has("pads"), "two distinct plates cooperate without advancing to the exit")
	check(not app.room.cleared, "holding plates does not authorize level completion")
	await room(4)
	app.pilot.local_chat(app.room, 1, "そこの端末ハッキングして")
	await frames(150)
	check(result(1).status == "done" and app.room.devices.lock.on and not app.room.devices.cell.on, "approach and hack only the requested terminal")
	app.pilot.local_chat(app.room, 0, "こっちに来て")
	await frames(120)
	check(result(0).status == "done" and absf(app.room.players[0].position.x - app.room.players[1].position.x) < 34, "come to the partner")
	app.pilot.local_chat(app.room, 0, "そこにいて")
	check(result(0).cmd == "stop" and app.pilot.held[0], "stay put replaces the current request")
	await room(8)
	submit(0, {"cmd":"use_device", "target":"socket"})
	await frames(80)
	check(result(0).status == "done" and app.snapshot().feed == "CHANNEL", "Luna approaches the power socket and channels")
	submit(1, {"cmd":"use_device", "target":"terminal"})
	await frames(290)
	check(result(1).status == "done" and app.snapshot().feed == "LATCHED", "Athena crosses the supported bridge and latches it")
	app.pilot.local_chat(app.room, 1, "私が渡ったら切り替えて。")
	await frames(100)
	check(result(1).status == "running" and result(1).step_cmd == "wait_until" and app.snapshot().feed == "LATCHED", "conditional switch waits for Luna")
	submit(0, {"cmd":"go_to", "target":"terminal"})
	await frames(250)
	check(result(1).status == "done" and app.snapshot().feed == "LIFT" and app.snapshot().luna_across, "switch feed only after Luna has crossed")
	await room(5)
	submit(0, {"cmd":"go_to", "target":"valve", "seconds":0.5})
	await frames(40)
	check(result(0).status == "failed" and result(0).reason == "no_safe_route" and app.room.players[0].position.x < 180, "blocked route stops short of the solid duct")
	var blocked := submit(0, {"cmd":"use_device", "target":"valve"})
	await frames(4)
	check(blocked.ok and result(0).reason == "form_required", "device reports missing form")
	var bad := Link.clean_action({"cmd":"sequence", "steps":[{"cmd":"wait"}, {"cmd":"sequence", "steps":[{"cmd":"jump"}]}]})
	check(bad.is_empty(), "nested plans are rejected in the shared validator")
	var timeout := submit(0, {"cmd":"sequence", "steps":[{"cmd":"wait_until", "seconds":0.2,
		"condition":{"kind":"device_on", "target":"valve"}}, {"cmd":"transform"}]})
	await frames(20)
	check(timeout.ok and result(0).reason == "timeout" and result(0).step == 1 and not app.room.players[0].form, "a condition timeout aborts the remaining plan")
	await room(6)
	app.pilot.local_chat(app.room, 1, "上に飛んで")
	await frames(60)
	check(result(1).status == "done" and app.room.players[1].form and app.room.players[1].position.y < 600, "Athena flies upward on request")
	await room(6)
	submit(1, {"cmd":"use_device", "target":"lock"})
	await frames(465)
	check(result(1).status == "done" and app.room.devices.lock.on and not app.room.players[1].form, "Athena stages a flight to the upper terminal, lands, and uses it")
	await room(9)
	submit(0, {"cmd":"sequence", "steps":[{"cmd":"transform"}, {"cmd":"use_device", "target":"valve"}]})
	await frames(255)
	check(result(0).status == "done" and app.room.devices.valve.on, "a short plan transforms Luna for a restricted device")
	submit(1, {"cmd":"use_device", "target":"lock"})
	await frames(500)
	check(result(1).status == "done" and app.room.devices.lock.on and not app.room.devices.cell.on, "Athena uses a safe intermediate landing above the duct")
	await room(7)
	submit(0, {"cmd":"move_right", "seconds":2.8})
	await frames(155)
	check(result(0).status == "failed" and result(0).reason == "fall", "a raw command reports a fall")
	check(app.room.attempts == 1 and app.pilot.held[0], "failed command neither retries nor resumes guide")
	app.queue_free()
	await frames(2)
	print("Control verification failures: ", failures)
	quit(int(failures != 0))
