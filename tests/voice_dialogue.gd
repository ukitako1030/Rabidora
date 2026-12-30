extends SceneTree

const Narrator := preload("res://scripts/voice/narrator.gd")
const Settings := preload("res://scripts/voice/settings.gd")
const VoiceInput := preload("res://scripts/voice_input.gd")

class MockNarrator extends Narrator:
	var spoken: Array[Dictionary] = []

	func _ready() -> void:
		super._ready()
		blocked = false

	func _deliver(text: String) -> void:
		spoken.append({"actor": _line.actor, "text": text})

var failures := 0
var closes := 0
var engine := MockNarrator.new()

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error("FAIL " + description)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--verify" not in args:
		quit(2)
		return
	root.add_child(engine)
	settings_roundtrip()
	protocols()
	await queue_and_microphone()
	if DisplayServer.get_name() != "headless":
		await ui("--capture" in args)
	print("Voice dialogue failures: ", failures)
	quit(int(failures > 0))

func settings_roundtrip() -> void:
	var saved := ConfigFile.new()
	saved.set_value("settings", "speech", true)
	# A legacy save contains only the original overall reading toggle.
	engine.load_settings(saved)
	check(engine.profiles[0].source == Narrator.WINDOWS and engine.profiles[1].source == Narrator.WINDOWS, "legacy save uses Windows")
	engine.profiles[1].source = Narrator.ELEVENLABS
	engine.profiles[1].eleven_voice = "custom_voice"
	engine.set_cloud(true, "local_mock_key")
	engine.store_settings(saved)
	check(not saved.encode_to_text().contains("local_mock_key"), "API key never serialized")
	var loaded := Narrator.new()
	loaded.load_settings(saved)
	check(loaded.profiles[1].eleven_voice == "custom_voice", "character ID survives reload")
	check(not loaded.cloud_enabled and loaded.cloud_key.is_empty(), "cloud consent resets on launch")
	loaded.free()
	engine.set_cloud(false, "")
	engine.profiles[1].source = Narrator.WINDOWS

func protocols() -> void:
	var irodori := Narrator.request_spec(Narrator.IRODORI, engine.profiles[0], "近くの扉を見て。")
	var cloud := Narrator.request_spec(Narrator.ELEVENLABS, engine.profiles[1], "準備ができたわ。")
	var local_body: Dictionary = JSON.parse_string(irodori.body)
	var cloud_body: Dictionary = JSON.parse_string(cloud.body)
	check(irodori.url == "http://127.0.0.1:8088/v1/audio/speech" and local_body.voice == "luna" and local_body.input == "近くの扉を見て。" and local_body.response_format == "wav", "Irodori loopback WAV protocol")
	check(cloud.url.begins_with("https://api.elevenlabs.io/v1/text-to-speech/") and cloud_body.language_code == "ja" and cloud_body.model_id == "eleven_flash_v2_5", "ElevenLabs Japanese speech protocol")
	check(not Narrator.valid_key("key\r\nInjected: value") and not Narrator.valid_voice_id("voice/.."), "malformed cloud parameters rejected")
	var tiny_wav := Marshalls.base64_to_raw("UklGRiYAAABXQVZFZm10IBAAAAABAAEAQB8AAIA+AAACABAAZGF0YQIAAAAAAA==")
	check(Narrator.decode_audio(Narrator.IRODORI, tiny_wav) != null, "local WAV decoding")
	check(Narrator.decode_audio(Narrator.IRODORI, "not audio".to_utf8_buffer()) == null, "invalid audio rejected")

func queue_and_microphone() -> void:
	var long_line := "こちらに来て、その先の扉を開けてね。".repeat(36)
	var pieces := Narrator.split_text(long_line)
	check(pieces.size() > 2 and "".join(pieces) == long_line, "complete long line retained in order")
	check(engine.enqueue(0, long_line) and engine.enqueue(1, "わかったわ。"), "both speakers queued")
	check(not engine.enqueue(1, "わかったわ。"), "repeat suppressed")
	for i in pieces.size() + 5:
		await process_frame
	check(engine.spoken.size() == pieces.size() + 1 and engine.spoken.back().actor == 1, "long line completes before next speaker")
	engine.enqueue(0, "キャンセルするセリフ")
	engine.stop()
	check(not engine.busy(), "stop clears queued narration immediately")
	engine.blocked = true
	check(not engine.enqueue(0, "検証中の読み上げ"), "blocked context cannot queue speech")
	var mic := VoiceInput.new()
	mic.start_hands_free(false)
	check(mic.hands_free and mic.tick_hands_free(true, false).is_empty() and not mic.listening and not mic.active, "--verify suppresses microphone even when requested")
	mic.tick_hands_free(false, false)
	check(not mic.hands_free and not mic.active, "ineligible context stops hands-free")
	check(mic._decode_result("HEARD|0.59|右へ") == "右へ" and not mic.high_confidence, "uncertain speech becomes an editable draft")
	check(mic._decode_result("HEARD|0.91|左へ") == "左へ" and mic.high_confidence, "confident speech is marked for opted-in sending")
	check(mic._decode_result("OK|待って") == "待って" and not mic.high_confidence, "legacy recognition still produces a draft")

func ui(capture: bool) -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Meiryo", "Yu Gothic UI", "Noto Sans CJK JP"])
	var panel := Settings.new()
	root.add_child(panel)
	panel.setup(engine, font)
	panel.close_requested.connect(func() -> void: closes += 1)
	panel.open(true, false)
	await process_frame
	check(panel.visible and panel.read_toggle.button_pressed, "voice settings open")
	if capture:
		await shot("Voice-Settings")
	# Native buttons receive viewport input, including the alternate character and keyboard Back.
	click(panel.speakers[1].get_global_rect().get_center())
	await process_frame
	check(panel.actor == 1 and panel.speakers[1].button_pressed, "select Athena by clicking the portrait card")
	panel.source.select(Narrator.IRODORI)
	panel.source.item_selected.emit(Narrator.IRODORI)
	panel.named_voice.text = "athena_mock"
	panel.named_voice.text_submitted.emit("athena_mock")
	check(engine.profiles[1].source == Narrator.IRODORI and engine.profiles[1].irodori_voice == "athena_mock", "set Athena's Irodori voice")
	if capture:
		await shot("Voice-Irodori")
	click(panel.preset.get_global_rect().get_center())
	await process_frame
	check(engine.profiles.all(func(p):return p.source==Narrator.PANDORA) and panel.read_toggle.button_pressed,"one click configures both speakers")
	if capture: await shot("Voice-Pandora")
	panel._source_changed(Narrator.ELEVENLABS)
	panel.key.text = "rejected"
	panel.cloud.button_pressed = true
	panel._voice_list(0,401,[],'{"detail":{"status":"invalid_api_key","message":"redacted_secret"}}'.to_utf8_buffer())
	check(not panel.cloud.button_pressed and panel.key.editable and engine.cloud_key.is_empty() and "無効" in panel.result.text and "redacted_secret" not in panel.result.text,"invalid key can be replaced without leaking contents")
	if capture: await shot("Voice-Invalid")
	check("Voices" in Narrator.eleven_error(0,401,'{"detail":{"status":"missing_permissions"}}'.to_utf8_buffer(),true),"voices permission")
	check("利用枠" in Narrator.eleven_error(0,401,'{"detail":{"status":"quota_exceeded"}}'.to_utf8_buffer(),false),"quota")
	check("時間切れ" in Narrator.eleven_error(HTTPRequest.RESULT_TIMEOUT,0,[],false),"timeout")
	var key_id := '{"detail":{"code":"bad_request","status":"api_key_id_used_as_api_key"}}'.to_utf8_buffer()
	panel.key.text = "test_id_only"
	panel.cloud.button_pressed = true
	panel._voice_list(0,400,[],key_id)
	check(not panel.cloud.button_pressed and panel.key.editable and engine.cloud_key.is_empty() and "キーの ID" in panel.result.text,"ID instead of API key unlocks entry")
	check("キーの ID" in Narrator.eleven_error(0,400,key_id,false),"audition reports key ID")
	if capture: await shot("Voice-Key-ID")
	var denied := '{"detail":{"status":"bad_request","code":"invalid_headers","message":"redacted_secret"}}'.to_utf8_buffer()
	for listing in [true,false]:
		var explanation := Narrator.eleven_error(0,400,denied,listing)
		check("400" in explanation and "invalid_headers" in explanation and "redacted_secret" not in explanation,"safe HTTP 400 detail")
		check("HTML" in Narrator.eleven_error(0,400,"<html>400</html>".to_utf8_buffer(),listing),"HTML proxy response")
	check("redacted_secret" not in Narrator.eleven_error(0,400,'{"error":{"code":"redacted_secret"}}'.to_utf8_buffer(),true),"unknown code hidden")
	panel.key.text = "test_only"
	panel.cloud.button_pressed = true
	panel._voice_list(0,200,[],JSON.stringify({"voices":[{"name":"相棒","voice_id":"voice_test"}]}).to_utf8_buffer())
	panel.catalog.select(1)
	panel.catalog.item_selected.emit(1)
	check(engine.profiles[1].eleven_voice=="voice_test" and panel.key.text.is_empty(),"pick a voice by name")
	if capture: await shot("Voice-Cloud")
	panel.cloud.button_pressed = false
	check(panel.catalog.item_count==0 and engine.cloud_key.is_empty(),"permission revocation clears list and key")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	Input.parse_input_event(escape)
	await process_frame
	check(not panel.visible and closes == 1, "Escape returns from voice settings")

func click(logical_position: Vector2) -> void:
	var position := root.get_stretch_transform() * logical_position
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = position
		event.global_position = position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		Input.parse_input_event(event)

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png("res://build/" + name + ".png") == OK, "capture " + name)
