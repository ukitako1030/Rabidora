extends CanvasLayer

const Cloud := preload("res://scripts/link/cloud_partner.gd")
const Catalog := preload("res://scripts/link/model_catalog.gd")
const PROVIDERS := ["local", "atlas", "openrouter", "gemini", "ollama", "mcp"]
const PROVIDER_NAMES := ["ローカル相棒", "ATLAS ローカル接続", "OpenRouter", "Google Gemini", "Ollama（このPC）", "MCP（Codex・Claude Code）"]
const BACK := Color("#061623")
const PANEL := Color("#102634")
const BORDER := Color("#355568")
const LIGHT := Color("#eef8ff")
const MUTED := Color("#abbdcd")
const MINT := Color("#5af5ed")
const PINK := Color("#ffa3c7")
const YELLOW := Color("#ffca3c")

var _link: Node
var _forms: Array[Dictionary] = []
var _unassisted := CheckBox.new()
var _advanced := CheckButton.new()
var _remember := CheckBox.new()
var _mcp_note: Label
var _enabled: CheckBox
var _port: SpinBox
var _token: LineEdit
var _copy: Button
var _listening: Label
var _status: Label
var _overlay: ColorRect
var _screen: CenterContainer
var _atlas_card: Control
var _detail: ColorRect
var _detail_close: Control
var _catalog_request: HTTPRequest
var _model_status: Label
var _model_search: LineEdit
var _model_items: ItemList
var _model_confirm: Button
var _model_results: Array = []


func open(link: Node) -> void:
	_link = link
	layer = 90
	_overlay = ColorRect.new()
	_overlay.color = Color("#030b14e8")
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_overlay)
	_screen = CenterContainer.new()
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.theme = _theme()
	_overlay.add_child(_screen)
	var shell := PanelContainer.new()
	shell.custom_minimum_size.x = 1230
	shell.add_theme_stylebox_override("panel", _panel(BACK, BORDER, 25, 19))
	_screen.add_child(shell)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	shell.add_child(column)
	var heading := HBoxContainer.new()
	column.add_child(heading)
	var title := _label("AI設定", 34, LIGHT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	var close := _button("閉じる")
	close.pressed.connect(_link.close_settings)
	heading.add_child(close)
	_unassisted.text = "観戦時は攻略補助なし　｜　AIが移動・操作を決定。未接続・回数上限では停止"
	_unassisted.tooltip_text = "オフで従来の経路補助・内蔵ガイドに戻ります。人間が操作するモードには影響しません。\n応答の速いモデルでは1人あたり毎分20〜30回呼び出します。上限は枠ごとの詳細設定で変えられます。"
	var quick := HBoxContainer.new()
	column.add_child(quick)
	var preset := _button("ふたりに Muse Ember 1.1 を設定")
	quick.add_child(preset)
	preset.pressed.connect(_preset)
	var hint := _label("OpenRouter  ・  " + ("環境変数のキーあり" if _link.router_env_key() else "APIキーが必要"),18,MUTED)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quick.add_child(hint)
	_advanced.text = "詳細設定"
	quick.add_child(_advanced)
	var players := HBoxContainer.new()
	players.add_theme_constant_override("separation", 14)
	column.add_child(players)
	var state: Dictionary = _link.settings_state()
	for slot in 2:
		_make_slot(players, slot, state.slots[slot])
	var extra := VBoxContainer.new()
	column.add_child(extra)
	extra.add_child(_unassisted)
	_make_atlas(extra, state)
	extra.visible = false
	_advanced.toggled.connect(func(on: bool): extra.visible = on)
	_status = _label("", 18, MUTED)
	_status.custom_minimum_size.y = 27
	column.add_child(_status)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	column.add_child(footer)
	_remember.disabled = not _link.api_keys.available()
	_remember.button_pressed = not _remember.disabled
	_remember.text = "入力したAPIキーをWindowsに保存" if not _remember.disabled else "保存機能なし・キーは今回のみ有効"
	_remember.tooltip_text = "このPCのWindows資格情報マネージャーに相棒・接続先ごとに保存します。オフでも以前のキーは残ります。"
	_remember.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(_remember)
	_mcp_note = _label("MCP には API キー不要　｜　別のウィンドウでも進行します。Esc で一時停止", 17, MUTED)
	_mcp_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(_mcp_note)
	var stop := _button("すべて停止")
	stop.pressed.connect(_stop)
	footer.add_child(stop)
	var apply := _button("設定を適用", true)
	apply.pressed.connect(_apply)
	footer.add_child(apply)
	_refresh(state)
	(_forms[0].provider as OptionButton).grab_focus()


func _make_slot(parent: HBoxContainer, slot: int, state: Dictionary) -> void:
	var card := _card(parent)
	var header := HBoxContainer.new()
	var caption := _label(["ルナ", "アテナ"][slot], 27, [MINT, PINK][slot])
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(caption)
	var history := _button("利用履歴")
	history.pressed.connect(_show_history.bind(slot))
	header.add_child(history)
	card.add_child(header)
	var provider := OptionButton.new()
	provider.custom_minimum_size.y = 44
	for item in PROVIDER_NAMES:
		provider.add_item(item)
	provider.select(PROVIDERS.find(state.provider))
	card.add_child(provider)
	var blurb := _label("", 17, MUTED)
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	blurb.custom_minimum_size.x = 540
	card.add_child(blurb)
	var cloud := VBoxContainer.new()
	cloud.add_theme_constant_override("separation", 8)
	card.add_child(cloud)
	var model := LineEdit.new()
	model.custom_minimum_size.y = 42
	model.max_length = 120
	model.text = state.model
	model.tooltip_text = "接続先で利用できるモデルIDを入力するか、一覧から選べます。"
	var model_row := _field("モデルID", model)
	var lookup := _button("一覧から選ぶ")
	lookup.pressed.connect(_show_models.bind(slot))
	model_row.add_child(lookup)
	cloud.add_child(model_row)
	var key := LineEdit.new()
	key.secret = true
	key.max_length = 512
	key.custom_minimum_size.y = 42
	var key_row := _field("APIキー", key)
	var forget := _button("削除")
	forget.tooltip_text = "この相棒と接続先の保存済みキーを削除"
	forget.pressed.connect(_confirm_forget.bind(slot))
	key_row.add_child(forget)
	cloud.add_child(key_row)
	var persona := LineEdit.new()
	persona.max_length = 240
	persona.placeholder_text = ["例：明るく短い言葉で相談する", "例：落ち着いて手順をひとつずつ伝える"][slot]
	persona.tooltip_text = "空欄ならキャラクター本来の話し方を使います。"
	var persona_row := _field("話し方", persona)
	var details := VBoxContainer.new()
	details.add_child(persona_row)
	details.visible = false
	_advanced.toggled.connect(func(on: bool): details.visible = on)
	var autonomous := CheckBox.new()
	autonomous.text = "AIが自分で操作を決める"
	autonomous.tooltip_text = "自律運転も呼び出し上限を消費します。会話だけに使う場合はチェックを外してください。"
	cloud.add_child(autonomous)
	cloud.add_child(details)
	var budget := SpinBox.new()
	budget.min_value = 1
	budget.max_value = preload("res://scripts/link/link.gd").MAX_BUDGET
	budget.allow_greater = false
	budget.allow_lesser = false
	budget.value = state.budget
	budget.suffix = "回 / ステージ"
	budget.tooltip_text = "会話・伝言・自律運転を合算します。同じ面の区間やリトライでは回数を引き継ぎます。"
	budget.get_line_edit().tooltip_text = budget.tooltip_text
	budget.custom_minimum_size = Vector2(104, 38)
	details.add_child(_field("呼び出し上限", budget))
	var usd_limit := SpinBox.new()
	usd_limit.max_value = 100.0
	usd_limit.step = 0.01
	usd_limit.suffix = "USD"
	usd_limit.tooltip_text = "この起動中の報告額の合計が設定値に達すると停止します。0 USDで解除できます。"
	usd_limit.get_line_edit().tooltip_text = usd_limit.tooltip_text
	var cost_row := _field("累計額で停止", usd_limit)
	details.add_child(cost_row)
	var mcp_copy := _button("依頼文をコピー")
	mcp_copy.pressed.connect(func():
		var duet := _forms.all(func(form):
			var selected: String = PROVIDERS[form.provider.selected]
			return selected=="mcp" or (Cloud.DEFAULT_MODELS.has(selected) and form.autonomous.button_pressed))
		DisplayServer.clipboard_set(mcp_prompt(slot,duet))
		_set_status("%sの依頼文をコピーしました。" % ["ルナ", "アテナ"][slot], MINT))
	card.add_child(mcp_copy)
	var usage := _label("", 17, MUTED)
	usage.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var summary_gap := Control.new()
	summary_gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_child(summary_gap)
	card.add_child(usage)
	_forms.append({"provider": provider, "cloud": cloud, "model": model, "key": key, "key_row": key_row,
		"autonomous": autonomous, "budget": budget, "usage": usage, "blurb": blurb, "persona": persona,
		"mcp_copy": mcp_copy, "history": history, "cost_row": cost_row, "usd_limit": usd_limit, "forget": forget, "retry_save": false})
	provider.item_selected.connect(_provider_changed.bind(slot))


func _make_atlas(parent: VBoxContainer, state: Dictionary) -> void:
	var card := _card(parent)
	_atlas_card = card.get_parent()
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	card.add_child(header)
	var title := _label("ATLAS", 24, MINT)
	header.add_child(title)
	_listening = _label("", 17, MUTED)
	header.add_child(_listening)
	_enabled = CheckBox.new()
	_enabled.text = "このPCからの接続を許可"
	_enabled.button_pressed = state.listening
	header.add_child(_enabled)
	_port = SpinBox.new()
	_port.min_value = 1024
	_port.max_value = 65535
	_port.value = state.port
	_port.custom_minimum_size = Vector2(132, 38)
	header.add_child(_label("127.0.0.1", 17, MUTED))
	header.add_child(_port)
	var secret := HBoxContainer.new()
	secret.add_theme_constant_override("separation", 10)
	secret.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(secret)
	_token = LineEdit.new()
	_token.editable = false
	_token.secret = true
	_token.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_token.custom_minimum_size.y = 42
	secret.add_child(_token)
	_copy = _button("トークンをコピー")
	_copy.pressed.connect(_copy_token)
	secret.add_child(_copy)


func _preset() -> void:
	for slot in 2:
		var form: Dictionary = _forms[slot]
		var index := PROVIDERS.find("openrouter")
		if form.provider.selected != index:
			form.provider.select(index)
			_provider_changed(index, slot)
		form.model.text = "meta/muse-ember-1.1"
		form.autonomous.button_pressed = true
	_set_status("「設定を適用」で確定します。AIの利用には料金がかかります。", YELLOW)


func _apply() -> void:
	var profiles := []
	for form in _forms:
		profiles.append({"provider": PROVIDERS[form.provider.selected], "model": form.model.text,
			"key": form.key.text, "persona": form.persona.text, "autonomous": form.autonomous.button_pressed,
			"budget": int(form.budget.value), "usd_limit": form.usd_limit.value})
	var error: String = _link.apply_settings(profiles, _enabled.button_pressed and not _has_mcp(), int(_port.value), _unassisted.button_pressed)
	if not error.is_empty():
		_set_status(error, YELLOW)
		return
	var state: Dictionary = _link.settings_state()
	var failed := PackedStringArray()
	if _remember.button_pressed:
		for slot in 2:
			var form := _forms[slot]
			var profile: Dictionary = state.slots[slot]
			if not profile.has_key:
				continue
			var changed: bool = not form.key.text.strip_edges().is_empty()
			if changed or form.retry_save or (form.using_saved and profile.model != form.saved_model):
				form.retry_save = not _link.remember_key(slot)
				if form.retry_save:
					failed.append(["ルナ", "アテナ"][slot])
	else:
		for form in _forms:
			form.retry_save = false
	_refresh(state)
	if not failed.is_empty():
		_set_status("%sのキーを保存できませんでした。もう一度「設定を適用」で保存を再試行できます。" % "・".join(failed), YELLOW)
		return
	_set_status("設定を適用しました。閉じてプレイを始めたら、担当するアプリに依頼文を送ってください。" if _has_mcp() else "設定を適用しました。閉じるとプレイに戻れます。", MINT)


func _stop() -> void:
	_link.stop_connections()
	for form in _forms:
		form.retry_save = false
	_refresh(_link.settings_state())
	_set_status("接続を停止しました。Windowsに保存したキーは次回も使えます。", MINT)


func _confirm_forget(slot: int) -> void:
	var form := _forms[slot]
	var provider: String = PROVIDERS[form.provider.selected]
	var dialog := _open_detail("%sの%sキーを削除しますか？" % [["ルナ", "アテナ"][slot], PROVIDER_NAMES[form.provider.selected]])
	dialog.add_child(_label("この接続を停止し、Windowsから削除します。次回はキーの再入力が必要です。", 18, MUTED))
	var confirm := _button("保存したキーを削除")
	dialog.add_child(confirm)
	confirm.pressed.connect(func():
		_close_detail()
		if not _link.forget_key(slot, provider):
			_set_status("キーを削除できませんでした。Windowsの資格情報マネージャーを確認してください。", YELLOW)
			return
		form.key.clear()
		form.retry_save = false
		_sync_slot(slot, _link.settings_state().slots[slot])
		_set_status("保存したキーを削除しました。", MINT))


func _copy_token() -> void:
	var state: Dictionary = _link.settings_state()
	if state.listening:
		DisplayServer.clipboard_set(state.token)
		_set_status("接続トークンをコピーしました。", MINT)


func _provider_changed(_index: int, slot: int) -> void:
	var form: Dictionary = _forms[slot]
	form.model.clear()
	form.key.clear()
	form.retry_save = false
	_set_status("", MUTED)
	_sync_slot(slot, _link.settings_state().slots[slot])


func _refresh(state: Dictionary) -> void:
	_unassisted.button_pressed = state.unassisted
	for slot in 2:
		var form: Dictionary = _forms[slot]
		var profile: Dictionary = state.slots[slot]
		form.provider.select(PROVIDERS.find(profile.provider))
		form.model.text = profile.model
		form.key.clear()
		form.persona.text = profile.personality
		form.budget.value = profile.budget
		form.usd_limit.value = profile.usd_limit
		_sync_slot(slot, profile)
	_enabled.button_pressed = state.listening
	_port.value = state.port
	_token.text = state.token
	_token.placeholder_text = "未発行"
	_copy.disabled = not state.listening
	_listening.text = "待ち受け中" if state.listening else "停止中"
	_listening.add_theme_color_override("font_color", MINT if state.listening else MUTED)


static func mcp_prompt(slot: int, duet := false) -> String:
	if duet:
		return ("ラビドラの%sを担当して。rabidora_join（player=%d）で参加し、ゲームのMCPツールだけで相棒と協力して。指定した範囲まで、指定がなければ次の謎解き1問の終了まで続けて。" % [["ルナ", "アテナ"][slot], slot]
			+ "最新の run と next_step を確認し、自分が動けるときは相棒の返事を待たずに行動して。提案や質問には短い日本語で答えて。"
			+ "謎解きも rabidora_turn を使うよ。board.puzzle.consult.next に従い、reserve で仮回答、consult で決め手を一つ伝えて。発言と choice を合わせ、納得したら settled=true。"
			+ "相棒待ち・場面切替・誤答後の再相談では rabidora_state(wait_ms=5000) で変化を待って。待ち時間が過ぎても再確認し、完了か中止の指示まで退出しないで。")
	return "ラビドラの%sを担当して。rabidora_join（player=%d）で参加し、ゲームのMCPツールだけを使って一手協力して。結果を確認したら次の指示を待って。" % [["ルナ", "アテナ"][slot], slot]


func _has_mcp() -> bool:
	for form in _forms:
		if PROVIDERS[form.provider.selected] == "mcp":
			return true
	return false


func _sync_slot(slot: int, profile: Dictionary) -> void:
	var form: Dictionary = _forms[slot]
	var provider: String = PROVIDERS[form.provider.selected]
	form.cloud.visible = Cloud.DEFAULT_MODELS.has(provider)
	form.mcp_copy.visible = provider == "mcp"
	form.history.visible = provider != "mcp"
	if is_instance_valid(_atlas_card):
		_atlas_card.visible = not _has_mcp()
		_mcp_note.visible = _has_mcp() and not _forms.any(func(f): return PROVIDERS[f.provider.selected] in ["openrouter", "gemini"])
		_remember.visible = not _mcp_note.visible
	form.key_row.visible = provider != "ollama"
	form.cost_row.visible = provider == "openrouter"
	form.model.placeholder_text = "保存済みのモデル名" if provider == "ollama" else Cloud.DEFAULT_MODELS.get(provider, "")
	var same: bool = provider == profile.provider
	if same:
		form.model.text = profile.model
	# Only a newly selected AI defaults to autonomous play. Preserve an applied opt-out.
	form.autonomous.button_pressed = profile.autonomous if same else Cloud.DEFAULT_MODELS.has(provider)
	form.using_saved = false
	form.saved_model = ""
	form.forget.visible = false
	if provider in ["openrouter", "gemini"]:
		var info: Dictionary = _link.key_info(slot, provider)
		form.saved_model = info.model
		form.forget.visible = info.saved
		form.using_saved = info.saved and (not same or info.matches)
		if not same:
			form.model.text = info.model
		form.key.placeholder_text = "APIキーを入力"
		if form.using_saved:
			form.key.placeholder_text = "保存済み・変更時のみ入力"
		elif same and profile.has_key:
			form.key.placeholder_text = "今回のみ有効・変更時に入力"
		elif provider=="openrouter" and not _link.router_env_key().is_empty():
			form.key.placeholder_text = "環境変数のキーを使用・入力不要"
		elif info.error and _link.api_keys.available():
			form.key.placeholder_text = "読み込み失敗・キーを入力"
	form.blurb.text = [
		"内蔵ガイドで協力します。T → F5 でこのPCの Ollama と自由会話できます。",
		"このPC上のATLASや外部プログラムから、相棒を操作できます。",
		"盤面と会話を OpenRouter に送信。自律運転も有料の場合あり。",
		"盤面と会話を Google に送信。自律運転も有料の場合あり。",
		"このPCで起動している Ollama の保存済みモデルを使います。",
		"開始後に依頼文を Codex か Claude Code に送ると参加します。\n盤面・問題の画像・会話を共有します。契約枠と料金をご確認ください。",
	][form.provider.selected]
	var usage := "起動中の集計　%s" % _totals(profile.usage) if profile.usage.calls > 0 else "利用履歴なし"
	if provider == "mcp":
		usage = "未適用" if not same else ("接続中" if _link.settings_state().owners[slot] != 0 else "接続待ち")
	if form.cloud.visible:
		var used: int = profile.used if same else 0
		usage = "ステージ内の呼び出し %d / %d回\n%s" % [used, int(form.budget.value), usage]
	if same and not profile.reason.is_empty():
		usage += "\n" + profile.reason
	form.usage.text = usage


func _set_status(message: String, color: Color) -> void:
	_status.text = message
	_status.add_theme_color_override("font_color", color)


func _show_models(slot: int) -> void:
	var form: Dictionary = _forms[slot]
	var provider: String = PROVIDERS[form.provider.selected]
	var dialog := _open_detail("%sのモデルを選ぶ" % ["ルナ", "アテナ"][slot])
	_model_status = _label("モデル一覧を取得中…", 18, MUTED)
	dialog.add_child(_model_status)
	_model_search = LineEdit.new()
	_model_search.placeholder_text = "モデルIDで検索"
	_model_search.text_changed.connect(_filter_models)
	_model_search.custom_minimum_size.y = 42
	_model_search.editable = false
	dialog.add_child(_model_search)
	_model_items = ItemList.new()
	_model_items.custom_minimum_size = Vector2(760, 356)
	_model_items.add_theme_stylebox_override("panel", _panel(BACK, BORDER, 12, 12))
	_model_items.add_theme_stylebox_override("selected", _panel(Color("#1b3b4b"), MINT, 6, 4))
	_model_items.add_theme_stylebox_override("selected_focus", _panel(Color("#1b3b4b"), MINT, 6, 4))
	_model_items.add_theme_constant_override("v_separation", 8)
	_model_items.item_selected.connect(_model_selected.bind(provider))
	_model_items.item_activated.connect(_choose_model.bind(slot))
	dialog.add_child(_model_items)
	_model_confirm = _button("このモデルを使う", true)
	_model_confirm.disabled = true
	_model_confirm.pressed.connect(func():
		var selected := _model_items.get_selected_items()
		if not selected.is_empty():
			_choose_model(selected[0], slot))
	dialog.add_child(_model_confirm)
	_model_results = []
	var specification: Dictionary = _link.catalog_request(slot, provider, form.key.text)
	if specification.has("error"):
		_model_status.text = specification.error
		return
	_catalog_request = HTTPRequest.new()
	_catalog_request.timeout = 10.0
	_catalog_request.max_redirects = 0
	_catalog_request.body_size_limit = 8388608
	_detail.add_child(_catalog_request)
	_catalog_request.request_completed.connect(_receive_models.bind(provider), CONNECT_ONE_SHOT)
	if _catalog_request.request(specification.url, specification.headers) != OK:
		_model_status.text = "一覧を取得できません。モデルIDを直接入力できます。"


func _receive_models(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray, provider: String) -> void:
	if not is_instance_valid(_detail):
		return
	_catalog_request.queue_free()
	_catalog_request = null
	if result != HTTPRequest.RESULT_SUCCESS or status != 200:
		if provider == "ollama":
			_model_status.text = "Ollama に接続できません。起動を確認してもう一度お試しください。"
		elif status in [401, 403]:
			_model_status.text = "APIキーとアクセス権を確認してください。モデルIDも直接入力できます。"
		else:
			_model_status.text = "一覧を取得できません。モデルIDを直接入力できます。"
		return
	var payload := Catalog.parse(provider, body.get_string_from_utf8())
	if payload.has("error"):
		_model_status.text = payload.error
		return
	_model_results = payload.models
	if _model_results.is_empty():
		_model_status.text = "このPCに保存済みのOllamaモデルはありません。" if provider == "ollama" else "利用できるモデルが一覧にありません。"
		return
	_model_search.editable = true
	_filter_models("")
	_model_search.grab_focus()


func _filter_models(query: String) -> void:
	_model_items.clear()
	_model_confirm.disabled = true
	var needle := query.strip_edges().to_lower()
	for model in _model_results:
		if needle.is_empty() or needle in model.id.to_lower():
			var index := _model_items.add_item(model.id)
			_model_items.set_item_metadata(index, model)
	_model_status.text = "%d件のモデル" % _model_items.item_count if _model_items.item_count > 0 else "検索条件に合うモデルがありません。"


func _model_selected(index: int, provider: String) -> void:
	_model_confirm.disabled = false
	var model: Dictionary = _model_items.get_item_metadata(index)
	if provider == "openrouter" and model.has("prompt_usd") and model.has("completion_usd"):
		_model_status.text = "参考単価（100万トークンあたり）　入力 %s USD ／ 出力 %s USD" % [
			String.num(model.prompt_usd, 6), String.num(model.completion_usd, 6)]
	else:
		_model_status.text = "%d件のモデル" % _model_items.item_count


func _choose_model(index: int, slot: int) -> void:
	var model: Dictionary = _model_items.get_item_metadata(index)
	_forms[slot].model.text = model.id
	_close_detail()
	(_forms[slot].model as LineEdit).grab_focus()


func _show_history(slot: int) -> void:
	var profile: Dictionary = _link.settings_state().slots[slot]
	var dialog := _open_detail("%sの利用履歴" % ["ルナ", "アテナ"][slot])
	dialog.add_child(_label("起動中の合計　%d回　%s" % [profile.usage.calls, _totals(profile.usage)], 18, LIGHT))
	var note := _label("接続先が返したトークン数とOpenRouterの報告額を表示します。", 16, MUTED)
	dialog.add_child(note)
	var list := ItemList.new()
	list.custom_minimum_size = Vector2(760, 334)
	list.add_theme_stylebox_override("panel", _panel(BACK, BORDER, 12, 12))
	list.add_theme_constant_override("v_separation", 12)
	dialog.add_child(list)
	for entry: Dictionary in profile.usage.recent:
		var info: String = entry.status
		if entry.usage.has("total"):
			info += "　%d トークン" % entry.usage.total
		if entry.usage.has("usd"):
			info += "　%s USD" % String.num(entry.usage.usd, 8)
		elif entry.provider == "openrouter":
			info += "　金額未報告"
		var provider: String = PROVIDER_NAMES[PROVIDERS.find(entry.provider)]
		var index := list.add_item("%s　%s　%s　%s" % [entry.time, entry.source, entry.model, info])
		list.set_item_tooltip(index, "%s  %s\n%s" % [provider, entry.model, info])
	if profile.usage.recent.is_empty():
		list.add_item("使い始めると、ここに各呼び出しの結果が表示されます。", null, false)


func _totals(summary: Dictionary) -> String:
	var tokens := "%d トークン（%d/%d回）" % [summary.tokens, summary.token_calls, summary.calls] if summary.token_calls > 0 else "トークン未報告"
	var cost := "%s USD" % String.num(summary.usd, 8) if summary.cost_calls > 0 else "報告額なし"
	if summary.cost_unknown > 0:
		cost += "（未確認 %d回）" % summary.cost_unknown
	if summary.calls == 0:
		return "利用履歴なし"
	return "%s　／　%s" % [tokens, cost]


func _open_detail(title: String) -> VBoxContainer:
	_detail_close = get_viewport().gui_get_focus_owner()
	_screen.process_mode = Node.PROCESS_MODE_DISABLED
	_detail = ColorRect.new()
	_detail.color = Color("#030b14d9")
	_detail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(_detail)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.theme = _screen.theme
	_detail.add_child(center)
	var content := _card(center)
	content.add_theme_constant_override("separation", 12)
	var header := HBoxContainer.new()
	content.add_child(header)
	var heading := _label(title, 27, LIGHT)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	var close := _button("戻る")
	close.pressed.connect(_close_detail)
	header.add_child(close)
	close.grab_focus()
	return content


func _close_detail() -> void:
	if is_instance_valid(_catalog_request):
		_catalog_request.cancel_request()
		_catalog_request = null
	_detail.hide()
	_detail.queue_free()
	_detail = null
	_screen.process_mode = Node.PROCESS_MODE_INHERIT
	if is_instance_valid(_detail_close):
		_detail_close.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if is_instance_valid(_detail):
			_close_detail()
		else:
			_link.close_settings()


func _card(parent: Container) -> VBoxContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _panel(PANEL, BORDER, 17, 16))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(card)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	card.add_child(content)
	return content


func _field(caption: String, control: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var label := _label(caption, 18, LIGHT)
	label.custom_minimum_size.x = 134
	row.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	return row


func _label(value: String, size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	return label


func _button(caption: String, primary := false) -> Button:
	var button := Button.new()
	button.text = caption
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.custom_minimum_size.y = 44
	if primary:
		button.add_theme_stylebox_override("normal", _panel(MINT, MINT, 14, 9))
		button.add_theme_stylebox_override("hover", _panel(Color("#98fffa"), MINT, 14, 9))
		button.add_theme_stylebox_override("pressed", _panel(Color("#2bc6c1"), MINT, 14, 9))
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			button.add_theme_color_override(state, BACK)
	return button


func _theme() -> Theme:
	var value := Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Meiryo", "Yu Gothic", "Noto Sans CJK JP"])
	value.default_font = font
	value.default_font_size = 19
	for control in ["Button", "OptionButton", "LineEdit"]:
		value.set_stylebox("normal", control, _panel(BACK, BORDER, 11, 7))
		value.set_stylebox("focus", control, _panel(Color.TRANSPARENT, MINT, 11, 7))
		value.set_color("font_color", control, LIGHT)
	for control in ["Button", "OptionButton"]:
		value.set_stylebox("hover", control, _panel(Color("#1b3b4b"), MINT, 11, 7))
		value.set_stylebox("pressed", control, _panel(Color("#17303f"), MINT, 11, 7))
		value.set_color("font_hover_color", control, LIGHT)
	value.set_color("font_placeholder_color", "LineEdit", MUTED)
	value.set_color("font_color", "CheckBox", LIGHT)
	value.set_stylebox("panel", "PopupMenu", _panel(PANEL, BORDER, 13, 8))
	return value


func _panel(background: Color, border: Color, horizontal: int, vertical: int) -> StyleBoxFlat:
	var value := StyleBoxFlat.new()
	value.bg_color = background
	value.border_color = border
	value.set_border_width_all(1)
	value.set_corner_radius_all(9)
	value.content_margin_left = horizontal
	value.content_margin_right = horizontal
	value.content_margin_top = vertical
	value.content_margin_bottom = vertical
	return value
