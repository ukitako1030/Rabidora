extends SceneTree

const Fixtures := preload("res://tests/link_integration.gd")
const Link := preload("res://scripts/link/link.gd")
const Cloud := preload("res://scripts/link/cloud_partner.gd")
const Catalog := preload("res://scripts/link/model_catalog.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--verify" not in args or ("--capture" in args and DisplayServer.get_name() == "headless"):
		quit(1)
		return
	_check_catalog_parsers()
	var host := Fixtures.FakeHost.new()
	root.add_child(host)
	var link := Link.new()
	var cloud := Fixtures.MockCloud.new()
	link._cloud.free()
	link._cloud = cloud
	host.add_child(link)
	link.configure(host)
	await _check_connection(host, link, cloud)
	await _check_settings(link, "--catalog" in args, "--capture" in args)
	link.stop_connections()
	await process_frame
	print("AI相棒の接続設定テスト: %d件失敗" % failures)
	quit(int(failures != 0))


func _check_catalog_parsers() -> void:
	var ollama := Catalog.parse("ollama", JSON.stringify({"models": [
		{"name": "first:e4b"}, {"model": "second:9b"}, {"model": "proxy", "remote_host": "https://ollama.com"},
		{"model": "other:cloud"}, {"model": "other:22b-cloud"}]}))
	_check(ollama.models == [{"id": "first:e4b"}, {"id": "second:9b"}], "Ollamaの一覧からローカルモデルだけ取得")
	var gemini := Catalog.parse("gemini", JSON.stringify({"models": [
		{"name": "models/chat-id", "supportedGenerationMethods": ["generateContent"]},
		{"name": "models/embed-id", "supportedGenerationMethods": ["embedContent"]}]}))
	_check(gemini.models == [{"id": "chat-id"}], "Geminiの一覧は会話可能なモデルのみ")
	var router := Catalog.parse("openrouter", JSON.stringify({"data": [
		{"id": "org/chat", "pricing": {"prompt": "0.000002", "completion": "0.000006"}}]}))
	_check(router.models[0].prompt_usd == 2.0 and router.models[0].completion_usd == 6.0, "一覧の推定単価を100万トークン単位で表示")
	_check(Catalog.request("openrouter", "hidden").headers.is_empty()
		and Catalog.request("gemini", "mock-only").headers == PackedStringArray(["x-goog-api-key: mock-only"]),
		"一覧の認証情報は必要なGoogle宛てのみ")
	var metadata := Cloud.parse_usage("gemini", {"usageMetadata": {
		"promptTokenCount": 300, "candidatesTokenCount": 20, "thoughtsTokenCount": 80, "totalTokenCount": 400}})
	_check(metadata.total == 400 and metadata.thinking == 80 and not metadata.has("usd"), "Geminiの使用量と金額未報告を区別")


func _check_connection(host: Node, link: Node, cloud: Node) -> void:
	var profiles := [{"provider": "ollama", "model": "gemma4:e4b", "persona": "明るい短文"},
		{"provider": "openrouter", "model": "org/chat", "key": "mock-only", "persona": "簡潔な状況説明", "usd_limit": 0.01}]
	_check(link.apply_settings(profiles, false, 47643).is_empty(), "OllamaとOpenRouterを別枠に適用")
	host.stage_state.opportunities = [[{"target": "only-luna", "label": "橋"}], [{"target": "only-athena", "label": "端末"}]]
	_check(link.chat(0, "教えて mock-only"), "Ollamaへの会話")
	var request: Dictionary = cloud.requests[0].specification
	var content := JSON.stringify(request.body)
	_check(request.url == "http://127.0.0.1:11434/api/chat"
		and request.headers == PackedStringArray(["Content-Type: application/json"]),
		"Ollamaは標準ループバックのチャットAPIを使用")
	_check("明るい短文" in content and "好奇心" in content and "only-luna" in content
		and not "only-athena" in content and not "mock-only" in content, "キャラ別人格と担当枠の候補のみを送信")
	var sample := {"message": {"content": JSON.stringify({"say": "先に橋を探してみる", "action": null}),
		"thinking": "見せない"}, "prompt_eval_count": 410, "eval_count": 24}
	cloud.reply(0, Cloud.parse_reply("ollama", JSON.stringify(sample)))
	_check(host.utterances == [[0, "先に橋を探してみる"]], "Ollamaの返答から発話を取得")
	_check(link.chat(1, "何が見える？"), "OpenRouterへの会話")
	_check("先に橋を探してみる" in JSON.stringify(cloud.requests[1].specification.body)
		and "簡潔な状況説明" in JSON.stringify(cloud.requests[1].specification.body),
		"アテナにルナの実際の発話と別設定の人格を送信")
	cloud.reply(1, Cloud.parse_reply("openrouter", JSON.stringify({
		"usage": {"prompt_tokens": 300, "completion_tokens": 30, "total_tokens": 330, "cost": 0.01234},
		"choices": [{"message": {"content": "端末を確認するね"}}]})))
	_check(link.chat(1, "もう一度") and cloud.requests.size() == 2, "報告額の上限後は次の送信を停止")
	var state: Dictionary = link.settings_state()
	_check(state.slots[0].usage.tokens == 434 and state.slots[0].usage.cost_calls == 0, "Ollamaの実測トークンを集計")
	_check(state.slots[1].usage.tokens == 330 and state.slots[1].usage.usd == 0.01234
		and state.slots[1].suspended and not "mock-only" in JSON.stringify(state), "OpenRouterの実績と停止理由を保持")
	profiles[0].autonomous = true
	_check(link.apply_settings(profiles, false, 47643).is_empty(), "自律運転を有効化")
	link._next_request[0] = 0
	await process_frame
	await process_frame
	cloud.reply(2, {"say": "渡れるか試すね", "action": {"cmd": "go_to", "target": "partner"}})
	host.stage_state.players[0].last_action = {"status": "failed", "reason": "blocked"}
	link._next_request[0] = 0
	await process_frame
	await process_frame
	_check(cloud.requests.size() == 4 and "recovery" in JSON.stringify(cloud.requests[-1].specification.body),
		"失敗後の次の判断にやり直しの文脈を追加")
	cloud.reply(3, {"action": {"cmd": "go_to", "target": "partner"}})
	_check(host.actions.count([0, {"cmd": "go_to", "target": "partner"}]) == 1,
		"同じ局面で直前に失敗した操作を続けて実行しない")


func _check_settings(link: Node, live_catalog: bool, capture: bool) -> void:
	link.open_settings()
	await process_frame
	await process_frame
	var settings: CanvasLayer = link._settings
	var ollama: Dictionary = settings._forms[0]
	_check(not ollama.key_row.visible and ollama.model.text == "gemma4:e4b", "Ollama設定に保存済みモデル名を表示")
	_check(settings._forms[1].key.secret and settings._forms[1].key.text.is_empty(), "APIキーを編集欄に戻さない")
	_check(not settings._forms[1].autonomous.button_pressed, "適用済みの会話専用設定を維持")
	ollama.provider.select(0)
	ollama.provider.item_selected.emit(0)
	ollama.provider.select(4)
	ollama.provider.item_selected.emit(4)
	_check(ollama.autonomous.button_pressed, "Ollamaの自律運転を維持")
	_check(not settings._unassisted.is_visible_in_tree(), "詳細設定は初期状態で閉じる")
	_click(settings._advanced)
	await process_frame
	await process_frame
	_check(settings._unassisted.is_visible_in_tree(), "詳細設定を開く")
	_click(settings._unassisted)
	_click(_find_button(settings, "設定を適用"))
	_check(link.unassisted, "観戦の攻略補助を無効にできる")
	if capture:
		await _capture("partner-settings")
	_click(settings._unassisted)
	_click(_find_button(settings, "設定を適用"))
	_check(not link.unassisted, "従来の補助に戻せる")
	ollama.provider.select(5)
	ollama.provider.item_selected.emit(5)
	await process_frame
	await process_frame
	_check(ollama.mcp_copy.is_visible_in_tree() and not ollama.cloud.visible and not settings._atlas_card.visible, "MCP選択時の案内と接続操作")
	_check("ルナ" in settings.mcp_prompt(0) and "アテナ" in settings.mcp_prompt(1), "担当キャラ別の依頼文")
	_check("consult.next" in settings.mcp_prompt(1,true) and "一手" in settings.mcp_prompt(0), "相談対応の依頼文と一手の依頼文")
	var duet: String = settings.mcp_prompt(0,true)
	_check("next_step" in duet and "rabidora_turn" in duet and "rabidora_state" in duet and "退出しない" in duet, "二人の観戦時は操作・相談・待機の手順を案内")
	_check(settings._unassisted.is_visible_in_tree(), "MCPでも攻略補助を変更できる")
	if capture:
		await _capture("partner-mcp")
	ollama.provider.select(4)
	ollama.provider.item_selected.emit(4)
	await process_frame
	if live_catalog:
		_click(_find_button(settings, "一覧から選ぶ"))
		var deadline := Time.get_ticks_msec() + 12000
		while is_instance_valid(settings._catalog_request) and Time.get_ticks_msec() < deadline:
			await process_frame
		await process_frame
		var count := 0
		if is_instance_valid(settings._model_items):
			count = settings._model_items.item_count
		_check(count > 0, "実Ollamaサーバーからモデル一覧を取得")
		if count > 0:
			var model_id: String = settings._model_items.get_item_text(0)
			if capture:
				await _capture("partner-models")
			settings._model_search.text = model_id
			settings._model_search.text_changed.emit(model_id)
			var matches: bool = settings._model_items.item_count > 0
			for index in settings._model_items.item_count:
				matches = matches and model_id.to_lower() in settings._model_items.get_item_text(index).to_lower()
			_check(matches, "モデルIDで候補を絞り込める")
			await process_frame
			var list: ItemList = settings._model_items
			_click(list, list.get_global_rect().position + Vector2(50, 25))
			await process_frame
			_click(_find_button(settings._detail, "このモデルを使う"))
			await process_frame
			_check(not is_instance_valid(settings._detail) and ollama.model.text == model_id,
				"実際のクリックで取得したモデルを設定欄に反映")
		if is_instance_valid(settings._detail):
			_click(_find_button(settings._detail, "戻る"))
	_click(_find_button(settings, "利用履歴", 1))
	await process_frame
	await process_frame
	_check(is_instance_valid(settings._detail), "利用履歴をクリックで表示")
	if capture:
		await _capture("partner-usage")
	if is_instance_valid(settings._detail):
		_click(_find_button(settings._detail, "戻る"))
	_click(_find_button(settings, "設定を適用"))
	_check(settings._status.text.begins_with("設定を適用しました"), "現在の設定をクリックで適用")
	_click(_find_button(settings, "閉じる"))
	_check(not link.is_open(), "閉じる操作でゲームに戻る")
	link.stop_connections()
	link.open_settings()
	var fresh: Dictionary = link._settings._forms[0]
	fresh.provider.select(4)
	fresh.provider.item_selected.emit(4)
	_check(fresh.autonomous.button_pressed, "新規のOllamaは自律運転が既定")
	fresh.model.text = "test-model"
	fresh.autonomous.button_pressed = false
	link._settings._apply()
	link.close_settings()
	link.open_settings()
	_check(not link._settings._forms[0].autonomous.button_pressed, "開き直しても会話専用のまま")
	link.close_settings()


func _capture(name: String) -> void:
	await RenderingServer.frame_post_draw
	var file := "res://build/%s.png" % name
	var result := root.get_texture().get_image().save_png(file)
	_check(result == OK, "画面の保存 " + ProjectSettings.globalize_path(file))


func _find_button(container: Node, caption: String, occurrence := 0) -> Button:
	for button in container.find_children("*", "Button", true, false):
		if button.text == caption:
			if occurrence == 0:
				return button
			occurrence -= 1
	return null


func _click(control: Control, point := Vector2.INF) -> void:
	_check(is_instance_valid(control), "クリック対象が表示されている")
	if not is_instance_valid(control):
		return
	var position := control.get_global_rect().get_center() if point == Vector2.INF else point
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = position
		event.global_position = position
		event.pressed = pressed
		root.push_input(event, true)


func _check(condition: Variant, title: String) -> void:
	if condition:
		print("ok  ", title)
	else:
		failures += 1
		printerr("FAIL  ", title)
