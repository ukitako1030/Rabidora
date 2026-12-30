extends "res://tests/flow.gd"

const Keys := preload("res://scripts/api_keys.gd")
const Course := preload("res://scripts/puzzles/course.gd")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var test_id := OS.get_environment("RABIDORA_MCP_TEST_ID")
	if "--verify" not in args or test_id.length() != 16 or not test_id.is_valid_hex_number(false):
		quit(2)
		return
	captures = "--capture" in args
	root.gui_embed_subwindows = true
	app = Campaign.instantiate()
	root.add_child(app)
	app.link.api_keys = Keys.new(test_id)
	app.music.set_muted(true)
	await frames(5)
	app.command("link")
	await frames(5)
	var ui = app.link._settings
	for form in ui._forms:
		var provider: OptionButton = form.provider
		var center := provider.get_global_rect().get_center()
		await click(center.x, center.y)
		var popup := provider.get_popup()
		check(popup.visible, "provider menu opened")
		await create_timer(0.32).timeout
		var point := Vector2(popup.position) + Vector2(popup.size.x / 2.0, popup.size.y - 16)
		var motion := InputEventMouseMotion.new()
		motion.position = point
		root.push_input(motion, true)
		await click(point.x, point.y)
		check(provider.selected == 5, "MCP selected")
	await frames(5)
	await _press(ui, "設定を適用")
	check(ui._status.text.begins_with("設定を適用しました"), "settings applied")
	check(app.link.settings_state().token == "" and not app.link.settings_state().listening, "no manual token")
	check(app.link.api_keys.read("mcp").key.length() == 48, "isolated Windows credential")
	await shot("mcp-setup")
	await _press(ui, "閉じる")
	if errors:
		app.close_game(1)
		return
	app.mode = 3
	app.launch(app.journey.select(1))
	await frames(8)
	check(app.link.controlled(0) and app.link.controlled(1), "neither partner advances before joining")
	print("MCP_READY")
	var deadline := Time.get_ticks_msec() + 35000
	var chatted := false
	var spoken := false
	var done := false
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if not chatted and app.link._owners[0] and app.link._owners[1]:
			chatted = true
			app._send_words(1, "右をお願い")
		if not spoken and app.room.message == "合流しよう":
			spoken = true
			await shot("mcp-play")
		if app.room.message == "おしまい":
			done = true
			await create_timer(0.3).timeout
			break
	check(done and chatted and spoken, "both clients played")
	if done:
		await _wind()
		await _consult()
	app.link.stop_connections()
	check(app.link.api_keys.read("mcp").key.is_empty(), "removed session credential")
	app.close_game(int(errors != 0))

func _wind() -> void:
	# Use the actual handoff in 03. Athena proposes a perch, then Luna chooses.
	app.journey.select(3)
	app.launch(6)
	var deadline := Time.get_ticks_msec() + 30000
	var proposed := false
	while Time.get_ticks_msec()<deadline:
		await process_frame
		if not proposed and app.room.route_request=="far" and app.pilot.results[1].status=="done":
			proposed = true
			await frames(2)
			check(app.link.player_status(0)=="行動待ち" and app.link.player_status(1)=="相棒待ち", "watch HUD distinguishes who can act")
			check("ルナ" in app.journey.mission(app.room), "watch HUD names Luna after the proposal")
			await shot("MCP-wind-choice")
		if app.room.message=="ルート決定": break
	check(proposed and app.room.route=="near", "Luna can choose independently of Athena's proposal")
	await create_timer(0.3).timeout

func _consult() -> void:
	app.journey.select(3)
	app.launch(29)
	app.room.cleared = true
	app.complete()
	check(app.puzzle_follows(), "MCP pair gets the story puzzles after 03")
	# Recreate a reading and a visual problem with the normal story draw.
	for draw in range(1,5000):
		if Course.story(29,3,[true,true],draw)==["logic","space"]:
			app.watch_draw = draw
			break
	app._step_next()
	if not app.puzzle:
		check(false,"missing story puzzle")
		return
	check(app.course==["logic","space"] and app.puzzle.require_agreement, "MCP story draw")
	var deadline := Time.get_ticks_msec() + 28000
	var consent := false
	var visual := false
	while Time.get_ticks_msec()<deadline:
		await process_frame
		var b = app.puzzle
		if not b: break
		if app.course_index==1 and not visual:
			visual = true
			var panel = app.puzzle_panel
			var angle: int = panel._spatial._quadrant
			check(not panel._turns.left.visible, "no manual rotation button for spectators")
			await tap(KEY_L)
			check(angle==panel._spatial._quadrant, "spectator key ignored")
			panel._show_again(3.0)
			check(panel._shown==1 and angle!=panel._spatial._quadrant, "next AI angle shown automatically")
			await shot("MCP-visual")
		# Shorten only the reading timers. All answers must arrive through the real bridge.
		if b.ready==[true,true]:
			b.elapsed = maxf(b.elapsed,8.0)
			b._quiet = minf(b._quiet,0.1)
		if not consent and b.talk.size()==3:
			consent = true
			check(b.picks==[1,1] and b.settled==[true,true], "both players confirmed B")
			await shot("MCP-consult")
		if b.phase in ["wrong","won"]:
			if app.course_index==1 or not captures:
				await create_timer(0.5).timeout
				break
			if b.result_time>0.5: app._finish_puzzle()
	check(consent and visual==captures,"MCP consultation and optional image transfer")


func _press(ui: Node, caption: String) -> void:
	for button in ui.find_children("*", "Button", true, false):
		if button.text == caption:
			var center: Vector2 = button.get_global_rect().get_center()
			await click(center.x, center.y)
			return
	check(false, "missing button " + caption)
