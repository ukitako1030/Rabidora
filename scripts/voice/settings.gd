extends Control

signal close_requested
signal speech_changed(enabled: bool)
signal settings_changed

const Narrator := preload("res://scripts/voice/narrator.gd")
const PARTNER := preload("res://scripts/partner.gd")
const NAVY := Color("061623")
const PANEL := Color("0b2738")
const SURFACE := Color("102e3e")
const OUTLINE := Color("527481")
const CREAM := Color("fff4dc")
const MUTED := Color("bfd3dc")
const MINT := Color("5af5ed")
const GOLD := Color("ffca3c")
const PINK := Color("ffa3c7")
const WIDTH := 1672
const HEIGHT := 940

var narrator: Narrator
var jp: Font
var actor := 0
var preview_allowed := false
var controls := Theme.new()
var speakers: Array[Button] = []
var read_toggle: CheckButton
var source: OptionButton
var voice_label: Label
var windows_voice: OptionButton
var named_voice: LineEdit
var voice_hint: Label
var preview: Button
var stop_preview: Button
var result: Label
var cloud: CheckButton
var api_keys := preload("res://scripts/api_keys.gd").new()
var remember := CheckBox.new()
var forget: Button
var confirm := ConfirmationDialog.new()
var _has_saved := false
var _using_saved := false
var _read_failed := false
var _pending_save := false
var _save_failed := false
var key: LineEdit
var cloud_hint: Label
var cloud_quota: Label
var back: Button
var intro: Label
var guide: Label
var preset: Button
var cloud_title: Label
var keys_page: Button
var fetch: Button
var catalog: OptionButton
var list_request := HTTPRequest.new()

func setup(engine: Narrator, font: Font) -> void:
	narrator = engine
	jp = font
	size = Vector2(WIDTH, HEIGHT)
	hide()
	mouse_filter = Control.MOUSE_FILTER_STOP
	_theme()
	back = _button("Esc　戻る", Rect2(1349, 83, 204, 54), _close)
	read_toggle = CheckButton.new()
	read_toggle.text = "吹き出しを読み上げる"
	_place(read_toggle, Rect2(148, 252, 358, 54))
	read_toggle.toggled.connect(_toggle_reading)
	for index in 2:
		var button := _button("ルナ" if index == 0 else "アテナ", Rect2(147, 345 + index * 144, 358, 120), _select.bind(index))
		button.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		button.toggle_mode = true
		speakers.append(button)
		var frame: Array = PARTNER.FRAMES[8 * index]
		_install_portrait(index, Rect2(frame[0], frame[1], frame[2], frame[3]))
	_label("F4 で一度だけ聞き取り", Rect2(148, 664, 350, 29), 21, MINT)
	_label("F6 でハンズフリーを開始・停止", Rect2(148, 708, 350, 29), 19, MUTED)
	_label("聞き取った言葉は会話欄で確認できます。", Rect2(148, 742, 345, 70), 18, MUTED, true)
	_label("読み上げ方法", Rect2(601, 287, 350, 25), 20, MUTED)
	source = OptionButton.new()
	for name in ["Windowsの日本語音声", "Irodori（外部サーバー）", "ElevenLabs（オンライン）", "読み上げなし", "Irodori（パンドラの声）"]:
		source.add_item(name)
	_place(source, Rect2(599, 324, 552, 57))
	source.item_selected.connect(_source_changed)
	voice_label = _label("声の名前", Rect2(601, 405, 720, 28), 20, MUTED)
	windows_voice = OptionButton.new()
	windows_voice.add_item("キャラクターの既定音声")
	windows_voice.set_item_metadata(0, "")
	for voice in narrator.voices:
		var index := windows_voice.item_count
		windows_voice.add_item(str(voice.get("name", voice.id)))
		windows_voice.set_item_metadata(index, voice.id)
	_place(windows_voice, Rect2(599, 447, 552, 55))
	windows_voice.item_selected.connect(_windows_changed)
	named_voice = _edit(Rect2(599, 447, 552, 55), 128)
	named_voice.focus_exited.connect(_save_voice_name)
	named_voice.text_submitted.connect(func(_value: String) -> void: _save_voice_name())
	voice_hint = _label("", Rect2(602, 519, 906, 58), 19, MUTED, true)
	preview = _button("声を試聴", Rect2(599, 590, 171, 54), _audition)
	stop_preview = _button("停止", Rect2(786, 590, 113, 54), _stop)
	result = _label("", Rect2(920, 586, 593, 62), 18, MINT, true)
	preset = _button("二人に Irodori を設定",Rect2(599,776,345,65),_pair)
	intro = _label("パンドラの声を使う",Rect2(599,706,860,40),26,GOLD)
	guide = _label("ルナとアテナの声をまとめて設定し、読み上げをオンにします。初回の試聴時にこのPCのGPUを使います。",Rect2(970,756,544,110),19,MUTED,true)
	fetch = _button("声の一覧を取得",Rect2(1174,324,327,57),_get_voices)
	catalog = OptionButton.new()
	_place(catalog,Rect2(1174,447,327,55))
	catalog.clip_text = true
	catalog.item_selected.connect(_choose_voice)
	add_child(list_request)
	list_request.timeout = 25
	list_request.max_redirects = 0
	list_request.body_size_limit = 4194304
	list_request.request_completed.connect(_voice_list)
	cloud_title = _label("", Rect2(600, 692, 624, 32), 23)
	cloud_hint = _label("許可すると声の一覧を取得します。試聴・読み上げ時はセリフを api.elevenlabs.io に送信し、契約に応じて料金がかかります。", Rect2(600, 731, 907, 58), 18, MUTED, true)
	keys_page = _button("API キーの管理 ↗",Rect2(1240,690,267,43),func(): OS.shell_open("https://elevenlabs.io/app/developers/api-keys"))
	narrator.key_rejected.connect(_unlock_key)
	narrator.cloud_authenticated.connect(_save_authenticated)
	key = _edit(Rect2(600, 798, 424, 47), 256)
	key.secret = true
	key.add_theme_font_size_override("font_size", 19)
	remember.text = "Windowsに保存"
	remember.tooltip_text = "認証成功時に、このPCのWindows資格情報マネージャーにキーを保存します。"
	remember.add_theme_font_size_override("font_size", 18)
	remember.disabled = not api_keys.available()
	remember.button_pressed = not remember.disabled
	_place(remember, Rect2(1036, 797, 194, 49))
	forget = _button("キーを削除", Rect2(1345, 850, 160, 39), func(): confirm.popup_centered())
	forget.add_theme_font_size_override("font_size", 17)
	confirm.title = "ElevenLabsのキーを削除"
	confirm.dialog_text = "二人のオンライン音声を停止し、Windowsからキーを削除します。\n次回はキーの再入力が必要です。"
	confirm.ok_button_text = "削除する"
	confirm.cancel_button_text = "戻る"
	confirm.confirmed.connect(_forget_key)
	add_child(confirm)
	cloud = CheckButton.new()
	cloud.text = "今回の送信を許可"
	cloud.add_theme_font_size_override("font_size", 19)
	_place(cloud, Rect2(1238, 795, 267, 53))
	cloud.toggled.connect(_toggle_cloud)
	cloud_quota = _label("", Rect2(601, 854, 731, 31), 17, MUTED)
	narrator.status_changed.connect(_status_changed)

func open(reading: bool, allowed: bool) -> void:
	preview_allowed = allowed
	read_toggle.set_pressed_no_signal(reading)
	cloud.set_pressed_no_signal(narrator.cloud_enabled)
	if narrator.profiles[actor].source == Narrator.ELEVENLABS:
		_check_saved()
	key.clear()
	result.text = ""
	_refresh()
	show()
	speakers[actor].grab_focus()

func close() -> void:
	if not visible:
		return
	_save_voice_name()
	_stop()
	key.clear()
	if not _pending_save:
		list_request.cancel_request()
	hide()

func _input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.is_pressed() and not event.is_echo() and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_close()

func _close() -> void:
	close()
	close_requested.emit()

func _toggle_reading(enabled: bool) -> void:
	if not enabled:
		_stop()
	speech_changed.emit(enabled)

func _select(index: int) -> void:
	_save_voice_name()
	if actor != index:
		_stop()
		actor = index
		if narrator.profiles[actor].source == Narrator.ELEVENLABS:
			_check_saved()
	_refresh()

func _source_changed(index: int) -> void:
	_save_voice_name()
	narrator.profiles[actor].source = index
	if index == Narrator.ELEVENLABS:
		_check_saved()
	_stop()
	_refresh()
	settings_changed.emit()

func _windows_changed(index: int) -> void:
	narrator.profiles[actor].windows_voice = windows_voice.get_item_metadata(index)
	_stop()
	settings_changed.emit()

func _save_voice_name() -> void:
	if named_voice == null or not named_voice.visible:
		return
	var current: Dictionary = narrator.profiles[actor]
	var field := "eleven_voice" if current.source == Narrator.ELEVENLABS else "irodori_voice"
	var value := named_voice.text.strip_edges()
	if current[field] != value:
		current[field] = value
		settings_changed.emit()

func _unlock_key() -> void:
	_pending_save = false
	list_request.cancel_request()
	catalog.clear()
	cloud.set_pressed_no_signal(false)
	key.clear()
	_refresh()
	if visible and key.visible: key.grab_focus()

func _check_saved() -> void:
	var saved := api_keys.read("elevenlabs")
	_has_saved = Narrator.valid_key(saved.key)
	_using_saved = _has_saved and narrator.cloud_key == saved.key
	_read_failed = saved.error and api_keys.available()

func _save_authenticated() -> void:
	if not _pending_save or not narrator.cloud_enabled:
		return
	_pending_save = false
	_save_failed = not api_keys.save("elevenlabs", narrator.cloud_key)
	if not _save_failed:
		_using_saved = true
		_has_saved = true
		_read_failed = false
	_refresh()

func _forget_key() -> void:
	if not api_keys.forget("elevenlabs"):
		result.text = "削除できません。Windowsの資格情報マネージャーを確認してください"
		return
	_has_saved = false
	cloud.set_pressed_no_signal(false)
	_toggle_cloud(false)
	result.text = "送信を停止し、保存したキーを削除しました"

func _toggle_cloud(enabled: bool) -> void:
	var entered := key.text.strip_edges()
	var use_saved := enabled and entered.is_empty() and _has_saved
	if use_saved:
		entered = api_keys.read("elevenlabs").key
	if enabled and not Narrator.valid_key(entered):
		cloud.set_pressed_no_signal(false)
		result.text = "保存したキーを読み込めません。再入力してください" if use_saved else "ElevenLabsのAPIキーを入力してください"
		key.grab_focus()
		return
	list_request.cancel_request()
	catalog.clear()
	_using_saved = use_saved
	_pending_save = enabled and not use_saved and remember.button_pressed
	_save_failed = false
	narrator.set_cloud(enabled, entered)
	key.clear()
	result.text = "ElevenLabsへの送信を停止しました" if not enabled else ""
	_refresh()
	if enabled and preview_allowed: _get_voices()

func _audition() -> void:
	_save_voice_name()
	if not preview_allowed:
		result.text = "この状態では試聴できません"
		return
	if source.selected==Narrator.ELEVENLABS:
		if not narrator.cloud_enabled:
			result.text = "下の「今回の送信を許可」をオンにしてください" if _has_saved else "下の欄にAPIキーを入力し、送信を許可してください"
			key.grab_focus()
			return
		if not Narrator.valid_voice_id(named_voice.text.strip_edges()):
			result.text = "声の一覧から選ぶか、Voice ID を入力してください"
			return
	result.text = "試聴を準備しています…"
	narrator.audition(actor)

func _stop() -> void:
	narrator.stop()
	result.text = ""

func _status_changed(status: String) -> void:
	result.text = status
	_update_quota()

func _update_quota() -> void:
	cloud_quota.text = "送信試行  %d / %d回　 %d / %d文字　・　課金実績は含みません" % [
		narrator.cloud_requests, Narrator.CLOUD_REQUESTS, narrator.cloud_characters, Narrator.CLOUD_CHARACTERS]

func _refresh() -> void:
	var profile: Dictionary = narrator.profiles[actor]
	var provider: int = profile.source
	for i in speakers.size():
		speakers[i].set_pressed_no_signal(i == actor)
	source.select(provider)
	var online := provider == Narrator.ELEVENLABS
	for item in [keys_page,cloud_title,cloud_hint,key,cloud,cloud_quota,catalog,fetch,remember]:
		item.visible = online
	forget.visible = online and _has_saved
	remember.disabled = narrator.cloud_enabled or not api_keys.available()
	cloud_title.text = "① 保存したキーで接続（変更時のみ入力）" if _has_saved else "① APIキーを入力して送信を許可"
	preset.position = Vector2(956,78) if online else Vector2(599,776)
	for item in [intro,guide]:
		item.visible = not online
	fetch.disabled = not narrator.cloud_enabled or list_request.get_http_client_status()!=HTTPClient.STATUS_DISCONNECTED
	catalog.disabled = catalog.item_count<2
	catalog.select(0 if catalog.item_count else -1)
	for i in range(1,catalog.item_count):
		if catalog.get_item_metadata(i)==profile.eleven_voice: catalog.select(i)
	voice_label.visible = provider not in [Narrator.SILENT,Narrator.PANDORA]
	windows_voice.visible = provider == Narrator.WINDOWS
	named_voice.visible = provider in [Narrator.IRODORI, Narrator.ELEVENLABS]
	preview.disabled = provider == Narrator.SILENT or (online and narrator.cloud_enabled and fetch.disabled)
	match provider:
		Narrator.WINDOWS:
			voice_label.text = "インストール済みの日本語音声"
			windows_voice.select(0)
			for i in range(1, windows_voice.item_count):
				if windows_voice.get_item_metadata(i) == profile.windows_voice:
					windows_voice.select(i)
			voice_hint.text = "このPCの日本語音声を使います。" if not narrator.voices.is_empty() else "日本語音声がありません。Windowsの設定で日本語の音声を追加してください。"
		Narrator.PANDORA:
			voice_label.visible = true
			voice_label.text = "専用ボイス　／　" + ["ルナ","アテナ"][actor]
			voice_hint.text = "「声を試聴」で自動起動します。初回は準備に1分ほどかかる場合があります。"
		Narrator.IRODORI:
			voice_label.text = "ローカルサーバーに登録した声の名前"
			named_voice.placeholder_text = "例  luna"
			named_voice.text = profile.irodori_voice
			voice_hint.text = "このPCの 127.0.0.1:8088 に接続します。Irodori-TTSサーバーを起動してから試聴してください。"
		Narrator.ELEVENLABS:
			voice_label.text = "② 一覧から声を選択　／　Voice ID の直接入力も可"
			named_voice.placeholder_text = "ElevenLabsで声を選び、Voice IDをコピー"
			named_voice.text = profile.eleven_voice
			voice_hint.text = "③ 声を試聴 → 左上の読み上げをオンにするとゲーム中にも使えます。試聴も利用枠を消費します。"
		_:
			voice_hint.text = "このキャラクターは吹き出しだけで表示します。"
	key.editable = not narrator.cloud_enabled
	key.placeholder_text = "保存済み・変更時のみ入力" if _has_saved else "作成時の API キー（Key ID は不可）"
	if _read_failed:
		key.placeholder_text = "読み込み失敗・キーを入力"
	if narrator.cloud_enabled:
		key.placeholder_text = "保存済み・送信を許可中" if _using_saved else "今回のみ有効"
		if _pending_save: key.placeholder_text = "認証成功後に保存します"
		if _save_failed: key.placeholder_text = "保存失敗・今回のみ有効"
	_update_quota()
	queue_redraw()

func _pair() -> void:
	_save_voice_name()
	_stop()
	if narrator.cloud_enabled:
		cloud.set_pressed_no_signal(false)
		_toggle_cloud(false)
	key.clear()
	for i in 2:
		narrator.profiles[i].source = Narrator.PANDORA
	read_toggle.set_pressed_no_signal(true)
	speech_changed.emit(true)
	settings_changed.emit()
	_refresh()
	result.text = "二人の設定を保存しました。「声を試聴」で確認できます"

func _get_voices() -> void:
	if not narrator.cloud_enabled or not preview_allowed: return
	var err := list_request.request("https://api.elevenlabs.io/v2/voices?page_size=100",["xi-api-key: "+narrator.cloud_key])
	fetch.disabled = err==OK
	preview.disabled = err==OK
	result.text = "声の一覧を取得中…" if err==OK else "接続できません。もう一度お試しください"

func _voice_list(outcome:int,code:int,_headers:PackedStringArray,body:PackedByteArray) -> void:
	if not narrator.cloud_enabled: return
	fetch.disabled = false
	preview.disabled = source.selected==Narrator.SILENT
	if outcome!=HTTPRequest.RESULT_SUCCESS or code!=200:
		var reason := Narrator.eleven_error(outcome,code,body,true)
		if Narrator.key_invalid(body):
			narrator.set_cloud(false,"")
			_unlock_key()
		result.text = reason
		return
	var data:Variant = JSON.parse_string(body.get_string_from_utf8())
	catalog.clear()
	catalog.add_item("声を選択")
	if data is Dictionary and data.get("voices") is Array:
		_save_authenticated()
		for row in data.voices:
			if not row is Dictionary or not row.get("voice_id") is String or not Narrator.valid_voice_id(row.voice_id): continue
			catalog.add_item(str(row.get("name",row.voice_id)).left(45))
			catalog.set_item_metadata(catalog.item_count-1,row.voice_id)
	_refresh()
	result.text = "接続成功。声がありません。Voice ID を入力できます" if catalog.disabled else "接続成功。右の一覧から声を選んで試聴できます"

func _choose_voice(index:int) -> void:
	if index<=0 or source.selected!=Narrator.ELEVENLABS: return
	named_voice.text = catalog.get_item_metadata(index)
	_save_voice_name()
	result.text = "声を保存しました。もう一人も左から選べます"

func _draw() -> void:
	var accent := GOLD if actor == 0 else PINK
	draw_rect(Rect2(0, 0, WIDTH, HEIGHT), NAVY)
	for index in 22:
		var x := 50.0 + index * 78
		draw_line(Vector2(x, 209), Vector2(x - 66, 907), Color("0c2330"), 1)
	for index in 9:
		var y := 240.0 + index * 76
		draw_line(Vector2(82, y), Vector2(1588, y), Color("0c2330"), 1)
	draw_string(jp, Vector2(117, 91), "オプション  /  音声", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, MINT)
	draw_string(jp, Vector2(111, 163), "キャラクターの声", HORIZONTAL_ALIGNMENT_LEFT, -1, 52, CREAM)
	draw_line(Vector2(114, 194), Vector2(1555, 194), OUTLINE, 2)
	for i in 3:
		draw_line(Vector2(119 + 25 * i, 200), Vector2(131 + 25 * i, 188), [GOLD, PINK, MINT][i], 5)
	_panel(Rect2(113, 225, 426, 669), OUTLINE)
	_panel(Rect2(567, 225, 987, 446), Color(accent, 0.58))
	_panel(Rect2(567, 683, 987, 211), OUTLINE)
	draw_string(jp, Vector2(599, 268), "ルナの声" if actor == 0 else "アテナの声", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, accent)
	draw_line(Vector2(147, 629), Vector2(505, 629), OUTLINE, 1)

func _install_portrait(i: int, atlas_box: Rect2) -> void:
	var atlas := AtlasTexture.new()
	atlas.atlas = PARTNER.SHEET
	atlas.region = atlas_box
	var portrait := TextureRect.new()
	portrait.texture = atlas
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speakers[i].add_child(portrait)
	var width := 89.0 * atlas_box.size.aspect()
	portrait.position = Vector2(61.0 - width * 0.5, 16)
	portrait.size = Vector2(width, 89)

func _panel(rect: Rect2, tone: Color) -> void:
	var a := rect.position
	var b := rect.end
	var points := PackedVector2Array([a + Vector2(11, 0), Vector2(b.x, a.y), b - Vector2(0, 11),
		b - Vector2(11, 0), Vector2(a.x, b.y), a + Vector2(0, 11)])
	draw_colored_polygon(points, PANEL)
	points.append(points[0])
	draw_polyline(points, tone, 2, true)

func _theme() -> void:
	theme = controls
	controls.default_font = jp
	controls.default_font_size = 22
	for kind in ["Button", "OptionButton", "CheckButton", "LineEdit", "PopupMenu"]:
		controls.set_color("font_color", kind, CREAM)
		controls.set_color("font_hover_color", kind, Color.WHITE)
		controls.set_color("font_pressed_color", kind, CREAM)
		controls.set_color("font_focus_color", kind, CREAM)
		controls.set_color("font_placeholder_color", kind, MUTED)
		controls.set_color("font_disabled_color", kind, Color("8fa7b1"))
		for state in ["normal", "hover", "pressed", "disabled", "focus", "read_only", "panel"]:
			var style := StyleBoxFlat.new()
			style.bg_color = SURFACE
			style.border_color = OUTLINE
			if state in ["hover", "pressed"]:
				style.bg_color = Color("244c5b")
				style.border_color = MINT
			if state == "disabled":
				style.bg_color = NAVY
			if state == "focus":
				style.draw_center = false
				style.border_color = MINT
			style.set_border_width_all(2)
			style.content_margin_left = 17
			style.content_margin_right = 17
			style.content_margin_top = 5
			style.content_margin_bottom = 5
			controls.set_stylebox(state, kind, style)
	controls.set_constant("v_separation", "PopupMenu", 12)
	controls.set_color("font_color", "Label", CREAM)

func _place(item: Control, rect: Rect2) -> void:
	add_child(item)
	item.position = rect.position
	item.size = rect.size
	if item is BaseButton:
		item.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

func _button(title: String, rect: Rect2, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	_place(button, rect)
	button.pressed.connect(action)
	return button

func _label(title: String, rect: Rect2, text_size: int, color := CREAM, wrap := false) -> Label:
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", text_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_place(label, rect)
	return label

func _edit(rect: Rect2, limit: int) -> LineEdit:
	var item := LineEdit.new()
	item.max_length = limit
	_place(item, rect)
	return item
