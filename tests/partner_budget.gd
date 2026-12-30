extends SceneTree

const Fixtures := preload("res://tests/link_integration.gd")
const Link := preload("res://scripts/link/link.gd")
const Campaign := preload("res://scenes/campaign.tscn")

class QuietMusic extends "res://scripts/stage_audio.gd":
	func music(_stage: int, _restart := false) -> void:
		pass

var host := Fixtures.FakeHost.new()
var link := Link.new()
var cloud := Fixtures.MockCloud.new()
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if "--verify" not in OS.get_cmdline_user_args():
		quit(2)
		return
	root.add_child(host)
	link._cloud.free()
	link._cloud = cloud
	host.add_child(link)
	link.configure(host)
	_move(1, 1, 1)
	var profiles := [{"provider": "openrouter", "key": "mock-router", "autonomous": true, "budget": 1, "usd_limit": 0.01},
		{"provider": "gemini", "key": "mock-gemini", "autonomous": true, "budget": 1}]
	_check(link.apply_settings(profiles, false, 47643).is_empty(), "枠ごとに上限を設定")
	link.set_process(false)
	_check(link.chat(0, "ルナの手順を教えて"), "会話が回数枠を使う")
	_turn()
	_check(cloud.requests.size() == 2 and _slot(0).used == 1 and _slot(1).used == 1, "別枠で自律運転の送信を数える")
	cloud.reply(0, {"say": "費用を報告", "usage": {"usd": 0.012, "total": 35}})
	_turn()
	_check(host.actions.is_empty(), "金額上限はガイドに切り替えず、保留中の応答を待つ")
	cloud.reply(1, {"action": {"cmd": "jump"}, "usage": {"total": 20}})
	host.stage_state.players[1].last_action.status = "running"
	_turn()
	_check(host.actions == [[1, {"cmd": "jump"}]], "最後のAI操作の終了を待って引き継ぐ")
	host.stage_state.players[1].last_action.status = "done"
	_check(link.chat(1, "待って"), "停止指示を受け付ける")
	_turn()
	_check(link.player_status(1) == "指示待ち" and link.controlled(1), "停止指示が内蔵ガイドより優先")
	link.chat(1, "進んで")
	_turn()
	_check(link.player_status(1) == "内蔵ガイド" and not link.controlled(1) and host.actions[-1] == [1, {"cmd": "guide"}],
		"回数上限では内蔵ガイドへ操作を移し、再開指示を反映")
	link.chat(1, "止まって")
	_turn()
	_check(link.player_status(1) == "指示待ち" and link.controlled(1) and host.actions[-1] == [1, {"cmd": "stop"}],
		"内蔵ガイドに引き継いだ後も停止指示を優先")
	_check(_slot(0).reason.begins_with("OpenRouter") and link.controlled(0), "金額上限を優先して自律運転を停止")

	_move(2, 1, 2)
	_turn()
	_check(_slot(1).used == 1 and _slot(1).usage.calls == 1 and link.player_status(1) == "内蔵ガイド",
		"同じ面の次の区間では回数枠とガイドを引き継ぐ")
	_move(1, 1, 1)
	_turn()
	_check(_slot(1).used == 1 and cloud.requests.size() == 2, "同じ面を最初からやり直しても回数枠を引き継ぐ")
	var stage: Dictionary = host.stage_state
	host.stage_state = {}
	_turn()
	host.stage_state = stage
	_turn()
	_check(_slot(1).used == 1 and cloud.requests.size() == 2, "メニューを経由して同じ面に戻っても回数を保持")

	_move(3, 2, 1)
	link._observe()
	_check(_slot(0).used == 0 and _slot(1).used == 0 and _slot(0).suspended and not _slot(1).suspended,
		"別の面では回数枠だけ回復し、報告額上限を維持")
	_turn()
	_check(cloud.requests.size() == 3 and cloud.requests[-1].slot == 1 and link.controlled(1), "次の面でAIの自律運転を再開")
	_move(5, 3, 1)
	_turn()
	var action_count: int = host.actions.size()
	var speech_count: int = host.utterances.size()
	cloud.reply(2, {"say": "旧区間の返答", "action": {"cmd": "jump"}, "usage": {"total": 900}})
	_check(cloud.requests.size() == 4 and host.actions.size() == action_count and host.utterances.size() == speech_count
		and _slot(1).used == 1 and _slot(1).usage.tokens == 20, "中断済みの旧応答を新しい面の操作や集計に適用しない")
	cloud.reply(3, {"action": {"cmd": "jump"}, "usage": {"total": 30}})
	_check(host.actions.size() == action_count + 1 and _slot(1).usage.calls == 3 and _slot(1).usage.tokens == 50
		and _slot(1).usage.recent.size() == 3 and _slot(0).usage.usd == 0.012, "新しい面の応答と起動中の合計・履歴を保持")

	_move(5)
	host.stage_state.players[1].auto = false
	_turn()
	_check(_slot(1).used == 0 and cloud.requests.size() == 4 and not link.controlled(1), "同じ部屋でも練習は別枠で、人が操作する枠を尊重")
	host.stage_state.players[1].auto = true
	host.stage_state.broadcast = true
	_turn()
	cloud.reply(4, {"action": {"cmd": "jump"}})
	action_count = host.actions.size()
	_turn()
	_check(host.actions.size() == action_count and link.player_status(1) == "上限到達", "配信中は回数上限で内蔵ガイドに移行しない")
	host.stage_state.broadcast = false
	_move(5)
	_turn()
	_check(_slot(1).used == 1 and cloud.requests.size() == 5, "練習のリトライも同じ回数枠を使う")
	_move(6)
	_turn()
	_check(_slot(1).used == 1 and cloud.requests.size() == 6, "別の練習ステージで回数枠が回復")
	profiles[1].autonomous = false
	link.apply_settings(profiles, false, 47643)
	link.set_process(false)
	action_count = host.actions.size()
	_turn()
	_check(host.actions.size() == action_count and link.player_status(1) == "上限到達", "会話専用の枠は回数上限で動き出さない")
	host.stage_state.chapter = "relay"
	_move(6)
	link._observe()
	_check(_slot(1).used==0, "章を替えて同じ番号の練習を選んでも回数枠が回復")

	link.stop_connections()
	host.queue_free()
	await _check_campaign()
	await process_frame
	await process_frame
	print("ステージのAI呼び出し上限テスト: %d件失敗" % failures)
	quit(int(failures > 0))


func _check_campaign() -> void:
	var app := Campaign.instantiate()
	var model := Fixtures.MockCloud.new()
	app.link._cloud.free()
	app.link._cloud = model
	app.music.free()
	app.music = QuietMusic.new()
	app.muted = true
	root.add_child(app)
	app.mode = 3
	app.freeze_after_clear = true
	app.launch(app.journey.select(1))
	var profiles := [{"provider": "openrouter", "key": "mock-router", "autonomous": true, "budget": 1, "usd_limit": 1.0},
		{"provider": "ollama", "model": "mock", "autonomous": true, "budget": 1}]
	_check(app.link.apply_settings(profiles, false, 47643).is_empty(), "実ゲームに模擬接続を適用")
	for frame in 4:
		await process_frame
	_check(model.requests.size() == 2, "観戦の両枠がAIで開始")
	for request in model.requests.size():
		model.reply(request, {"error": "模擬応答", "usage": {"total": 20}})
	for frame in 4:
		await process_frame
	_check(app.link.player_status(0) == "内蔵ガイド" and app.link.player_status(1) == "内蔵ガイド"
		and app.pilot.results[0].cmd == "guide" and app.pilot.results[1].cmd == "guide",
		"観戦の両枠が内蔵ガイドに引き継ぎ")
	if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await _capture("partner-budget-guide")
		app.link.open_settings()
		await _capture("partner-budget-settings")
		app.link.close_settings()
	for frame in 1800:
		if app.room.cleared:
			break
		await process_frame
	_check(app.room.cleared and model.requests.size() == 2, "上限到達後も内蔵ガイドが区間をクリア")
	app.link.stop_connections()
	app.queue_free()


func _capture(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var file := "res://build/qa-v16/quota/%s.png" % name
	_check(root.get_texture().get_image().save_png(file) == OK, "画面を保存 " + ProjectSettings.globalize_path(file))


func _move(stage: int, level := 0, section := 0) -> void:
	host.stage_state.stage = stage
	host.stage_state.run_id += 1
	host.stage_state.players[0].last_action = {"status": "idle"}
	host.stage_state.players[1].last_action = {"status": "idle"}
	if level > 0:
		host.stage_state.journey = {"level": level, "section": section}
	else:
		host.stage_state.erase("journey")


func _turn() -> void:
	link._next_request.fill(0)
	link._process(0.0)


func _slot(slot: int) -> Dictionary:
	return link.settings_state().slots[slot]


func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		printerr("FAILED: ", description)
