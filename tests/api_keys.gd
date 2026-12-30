extends SceneTree

const Keys := preload("res://scripts/api_keys.gd")
const Fixtures := preload("res://tests/link_integration.gd")
const Link := preload("res://scripts/link/link.gd")
const Narrator := preload("res://scripts/voice/narrator.gd")
const VoiceSettings := preload("res://scripts/voice/settings.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3 or args[0] != "--verify" or args[1] not in ["write", "read"] or args[2].length() != 16:
		quit(2)
		return
	OS.set_environment("OPENROUTER_API_KEY","mock-environment")
	var keys := Keys.new(args[2])
	var writing := args[1] == "write"
	_check(keys.available() and not Keys.new().available(), "test credentials must be isolated")
	var host := Fixtures.FakeHost.new()
	root.add_child(host)
	var link := Link.new()
	link.api_keys = keys
	link._cloud.free()
	link._cloud = Fixtures.MockCloud.new()
	host.add_child(link)
	link.configure(host)
	link.open_settings()
	var ui := link._settings
	var luna: Dictionary = ui._forms[0]
	var athena: Dictionary = ui._forms[1]
	_check(not link.settings_state().slots[0].has_key, "no automatic connection")
	for slot in 2:
		var provider: OptionButton = ui._forms[slot].provider
		provider.select(3 - slot)
		provider.item_selected.emit(provider.selected)
		_check(ui._forms[slot].autonomous.button_pressed, "new AI defaults to autonomous play")
	_check(link._resolve_key(0,"openrouter","")=="mock-environment","environment fallback")
	_check(link._resolve_key(0,"openrouter","typed")=="typed","manual key wins")
	_check(link._resolve_key(1,"gemini","").is_empty(),"environment never used for Gemini")
	if writing:
		_check(athena.key.text.is_empty() and "環境変数" in athena.key.placeholder_text,"hidden environment key")
		luna.model.text = "test-model"
		luna.key.text = "mock-gemini"
		athena.model.text = "org/test"
		athena.key.text = "mock-router"
	else:
		_check(luna.model.text == "test-model" and athena.model.text == "org/test", "models survive restart")
		_check(luna.key.text.is_empty() and luna.forget.visible, "key is never displayed")
		_check(link.catalog_request(0, "gemini", "").get("headers") == PackedStringArray(["x-goog-api-key: mock-gemini"]), "Gemini catalog")
		_check(link.catalog_request(1, "gemini", "").has("error") and not link.key_info(0, "openrouter").saved, "slot and provider isolation")
	ui._apply()
	_check(link._profiles[0].key == "mock-gemini" and link._profiles[1].key == "mock-router", "apply saved credentials")
	_check("mock-" not in JSON.stringify(link.settings_state()), "secret-free settings")
	_check(link.settings_state().slots.all(func(p): return p.autonomous), "both AI slots enabled on apply")
	if writing:
		link.close_settings()
		await process_frame
		await process_frame
		_check(link._cloud.requests.size() == 2, "both actors start without chat input")
		for index in link._cloud.requests.size():
			link._cloud.reply(index, {"action": {"cmd": "go_to", "target": "partner"}})
		_check(host.actions.size() == 2, "both actors submit actions")
	if not writing:
		if "--capture" in args: await _capture("keys-model")
		luna.key.text = "mock-changed"
		ui._apply()
		_check(keys.read("gemini/0").key == "mock-changed", "replace key")
		ui._remember.button_pressed = false
		luna.key.text = "mock-temporary"
		ui._apply()
		_check(keys.read("gemini/0").key == "mock-changed", "session-only override")
		luna.forget.pressed.emit()
		for button in ui._detail.find_children("*", "Button", true, false):
			if button.text == "保存したキーを削除":
				button.pressed.emit()
		_check(not link.settings_state().slots[0].has_key and not link.key_info(0, "gemini").saved, "forget and disconnect")
		_check(link._profiles[1].key == "mock-router", "other slot stays connected")
	link.stop_connections()
	link.close_settings()
	_check(keys.read("openrouter/1").key == "mock-router", "stop keeps saved credentials")
	var narrator := Narrator.new()
	root.add_child(narrator)
	narrator.profiles[0].source = Narrator.ELEVENLABS
	var panel := VoiceSettings.new()
	panel.api_keys = keys
	root.add_child(panel)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Meiryo", "Yu Gothic UI"])
	panel.setup(narrator, font)
	panel.open(true, false)
	_check(not narrator.cloud_enabled and panel.key.text.is_empty(), "TTS needs consent")
	if writing:
		panel.key.text = "mock_tts"
	else:
		_check(panel.forget.visible, "saved TTS indicated")
		if "--capture" in args: await _capture("keys-voice")
	panel.cloud.button_pressed = true
	_check(narrator.cloud_key == "mock_tts", "TTS key in use")
	panel._voice_list(0, 200, [], '{"voices":[]}'.to_utf8_buffer())
	panel.cloud.button_pressed = false
	_check(keys.read("elevenlabs").key == "mock_tts" and narrator.cloud_key.is_empty(), "TTS disconnect")
	if not writing:
		panel.key.text = "invalid_replacement"
		panel.cloud.button_pressed = true
		panel._voice_list(0, 401, [], '{"detail":{"status":"invalid_api_key"}}'.to_utf8_buffer())
		_check(keys.read("elevenlabs").key == "mock_tts", "rejected replacement keeps working key")
		panel._forget_key()
		_check(keys.read("elevenlabs").key.is_empty() and not panel.forget.visible, "forget TTS")
		keys.forget("openrouter/1")
	print("API keys ", args[1], " failures: ", failures)
	quit(int(failures != 0))


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _capture(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png("res://build/" + name + ".png") == OK, name)
