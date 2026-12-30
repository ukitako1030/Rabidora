extends Node

signal status_changed(text: String)
signal key_rejected
signal cloud_authenticated

const WINDOWS := 0
const IRODORI := 1
const ELEVENLABS := 2
const SILENT := 3
const PANDORA := 4
var bridge_pid := -1
var bridge_ready_at := 0
var bridge_port := 0

func begin_bridge() -> bool:
	if bridge_pid > 0 and OS.is_process_running(bridge_pid):
		return true
	var base := ProjectSettings.globalize_path("res://") if OS.has_feature("editor") else OS.get_executable_path().get_base_dir()
	var script := base.path_join("tools/voice/irodori-pandora.mjs")
	var project := OS.get_environment("RABIDORA_PANDORA")
	if project.is_empty():
		project = OS.get_environment("USERPROFILE").path_join("Documents/GitHub/ProjectPandora")
	if not FileAccess.file_exists(project.path_join(".local/irodori-tts/repo/.venv/Scripts/python.exe")) or not FileAccess.file_exists(script):
		_set_status("ProjectPandora の音声環境が見つかりません。付属の遊び方を確認してください")
		return false
	var node := ""
	for folder in OS.get_environment("PATH").split(";"):
		var candidate := folder.path_join("node.exe")
		if candidate.is_absolute_path() and FileAccess.file_exists(candidate):
			node = candidate
			break
	if node.is_empty():
		_set_status("Node.js が見つかりません。インストール後にゲームを再起動してください")
		return false
	bridge_port = randi_range(42000,47999)
	bridge_pid = OS.create_process(node,[script,project,str(OS.get_process_id()),str(bridge_port)],false)
	bridge_ready_at = Time.get_ticks_msec()+1200
	if bridge_pid<=0:
		_set_status("Irodori を起動できませんでした")
		return false
	_set_status("二人の声を準備中です。初回は時間がかかります…")
	return true
const CLOUD_REQUESTS := 20
const CLOUD_CHARACTERS := 2400
const LOCAL_URL := "http://127.0.0.1:8088/v1/audio/speech"
const CLOUD_URL := "https://api.elevenlabs.io/v1/text-to-speech/"
const SAMPLE := [
	"ルナだよ。ほら、あの灯りが見える？　一緒に向こうまで行こう！",
	"アテナよ。ここのしくみを調べましょう。準備ができたら合図して。"
]

var profiles: Array[Dictionary] = [
	{"source": WINDOWS, "windows_voice": "", "irodori_voice": "luna", "eleven_voice": ""},
	{"source": WINDOWS, "windows_voice": "", "irodori_voice": "athena", "eleven_voice": ""}
]
var voices: Array[Dictionary] = []
var cloud_enabled := false
var cloud_key := ""
var cloud_requests := 0
var cloud_characters := 0
var status := ""
var blocked := false:
	set(value):
		blocked = value
		if value and is_inside_tree():
			stop()

var _player: AudioStreamPlayer
var _request: HTTPRequest
var _queue: Array[Dictionary] = []
var _line := {}
var _chunks := PackedStringArray()
var _request_pending := false
var _windows_available := false
var _speech_id := 0
var _windows_deadline := 0
var _windows_finished := false
var _preview := false
var _last_text := ["", ""]
var _last_time := [-3000, -3000]
var _network_retry_after := [0, 0, 0]

func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_request = HTTPRequest.new()
	var args := OS.get_cmdline_user_args()
	blocked = blocked or "--verify" in args or "--self-test" in args or "--broadcast" in args
	add_child(_player)
	add_child(_request)
	_request.max_redirects = 0
	_request.body_size_limit = 7340032
	_request.request_completed.connect(_receive_audio)
	_windows_available = OS.get_name() == "Windows" and DisplayServer.get_name() != "headless"
	if _windows_available:
		for voice in DisplayServer.tts_get_voices():
			if str(voice.get("language", "")).to_lower().begins_with("ja"):
				voices.append(voice)
		DisplayServer.tts_set_utterance_callback(DisplayServer.TTS_UTTERANCE_ENDED, _windows_done)
		DisplayServer.tts_set_utterance_callback(DisplayServer.TTS_UTTERANCE_CANCELED, _windows_done)

func load_settings(config: ConfigFile) -> void:
	for actor in profiles.size():
		var saved = config.get_value("character_voice", str(actor), {})
		if saved is Dictionary:
			var source = saved.get("source", WINDOWS)
			if source is int and source >= WINDOWS and source <= PANDORA:
				profiles[actor].source = source
			for key in ["windows_voice", "irodori_voice", "eleven_voice"]:
				var id = saved.get(key, profiles[actor][key])
				if id is String:
					profiles[actor][key] = id.strip_edges().left(128)

func store_settings(config: ConfigFile) -> void:
	for actor in profiles.size():
		var profile := profiles[actor]
		config.set_value("character_voice", str(actor), {
			"source": profile.source, "windows_voice": profile.windows_voice,
			"irodori_voice": profile.irodori_voice, "eleven_voice": profile.eleven_voice
		})

func set_cloud(enabled: bool, key: String) -> void:
	var entered := key.strip_edges()
	cloud_enabled = enabled and valid_key(entered)
	cloud_key = entered if cloud_enabled else ""
	_network_retry_after[ELEVENLABS] = 0
	if not cloud_enabled:
		stop()

func audition(actor: int) -> void:
	if actor < 0 or actor >= profiles.size():
		return
	stop()
	status = ""
	var source: int = profiles[actor].source
	if source == PANDORA: source = IRODORI
	if source in [IRODORI, ELEVENLABS]:
		_network_retry_after[source] = 0
	if enqueue(actor, SAMPLE[actor], true):
		_preview = true

func enqueue(actor: int, text: String, preview := false) -> bool:
	if actor < 0 or actor >= profiles.size() or blocked or profiles[actor].source == SILENT:
		return false
	var line := text.strip_edges()
	if line.is_empty() or _queue.size() >= 8:
		return false
	var now := Time.get_ticks_msec()
	if not preview and line == _last_text[actor] and now - int(_last_time[actor]) < 2500:
		return false
	if not preview:
		_last_text[actor] = line
		_last_time[actor] = now
	_queue.append({"actor": actor, "text": line})
	return true

func playing() -> bool:
	return (_player != null and _player.playing) or (_windows_available and _windows_deadline != 0 and DisplayServer.tts_is_speaking())

func busy() -> bool:
	return not _queue.is_empty() or not _line.is_empty() or _request_pending or playing()

func stop() -> void:
	_queue.clear()
	_line.clear()
	_chunks.clear()
	_preview = false
	if _request_pending:
		_request_pending = false
		_request.cancel_request()
	if _player != null:
		if _player.playing:
			_player.stop()
		_player.stream = null
	if _windows_deadline != 0:
		_windows_deadline = 0
		DisplayServer.tts_stop()
	_windows_finished = false

func _process(_delta: float) -> void:
	if blocked or _request_pending or _player.playing:
		return
	if _windows_deadline != 0:
		if not _windows_finished and Time.get_ticks_msec() < _windows_deadline:
			return
		if not _windows_finished:
			DisplayServer.tts_stop()
		_windows_deadline = 0
		_windows_finished = false
	if not _chunks.is_empty():
		if _line.source == PANDORA:
			if not begin_bridge():
				_chunks.clear()
				return
			if Time.get_ticks_msec() < bridge_ready_at: return
			_line.managed = true
			_line.source = IRODORI
		var text := _chunks[0]
		_chunks.remove_at(0)
		_deliver(text)
		return
	_line.clear()
	if not _queue.is_empty():
		_line = _queue.pop_front()
		_line.source = profiles[_line.actor].source
		_chunks = split_text(_line.text)
	elif _preview:
		_preview = false
		if status in ["試聴中…", "音声を生成しています…"]:
			_set_status("試聴が終わりました")

static func split_text(text: String) -> PackedStringArray:
	const MAX_CHARS := 120
	const STOPS := "。！？!?…\n"
	const BREAKS := "、，,・ 　"
	var normalized := text.replace("\r\n", "\n").replace("\r", "\n")
	var parts := PackedStringArray()
	var start := 0
	while start < normalized.length():
		var hard_end := mini(start + MAX_CHARS, normalized.length())
		var end := hard_end
		if hard_end < normalized.length():
			var punctuation := 0
			var spacing := 0
			for index in range(start + 35, hard_end):
				if normalized[index] in STOPS:
					punctuation = index + 1
				elif normalized[index] in BREAKS:
					spacing = index + 1
			end = punctuation if punctuation > 0 else (spacing if spacing > 0 else hard_end)
		var part := normalized.substr(start, end - start).strip_edges()
		if not part.is_empty():
			parts.append(part)
		start = end
	return parts

func _deliver(text: String) -> void:
	var actor: int = _line.actor
	var source: int = _line.source
	var profile := profiles[actor].duplicate()
	if _line.get("managed",false): profile.irodori_voice = ["luna","athena"][actor]
	if source == WINDOWS:
		_windows_speak(actor, profile.windows_voice, text)
		return
	if source == SILENT:
		return
	if Time.get_ticks_msec() < _network_retry_after[source]:
		_to_windows("接続を確認してから、もう一度試聴してください", text)
		return
	if source == ELEVENLABS:
		if not cloud_enabled or cloud_key.is_empty():
			_to_windows("この起動中のElevenLabs利用を有効にしてください", text)
			return
		if not valid_voice_id(profile.eleven_voice):
			_to_windows("ElevenLabsのVoice IDを確認してください", text)
			return
		if cloud_requests >= CLOUD_REQUESTS or cloud_characters + text.length() > CLOUD_CHARACTERS:
			_to_windows("ElevenLabsの利用上限に達しました", text)
			return
	var request := request_spec(source, profile, text)
	if _line.get("managed",false):
		request.url = "http://127.0.0.1:%d/v1/audio/speech" % bridge_port
	_request.timeout = 120.0 if source == IRODORI else 30.0
	if source == ELEVENLABS:
		request.headers.append("xi-api-key: " + cloud_key)
	var error := _request.request(request.url, request.headers, HTTPClient.METHOD_POST, request.body)
	if error != OK:
		_network_failure("音声エンジンに接続できません", text)
		return
	_request_pending = true
	_line.request_text = text
	if source == ELEVENLABS:
		cloud_requests += 1
		cloud_characters += text.length()
	_set_status("音声を生成しています…")

static func request_spec(source: int, profile: Dictionary, text: String) -> Dictionary:
	var headers := PackedStringArray(["Content-Type: application/json"])
	if source == ELEVENLABS:
		headers.append("Accept: audio/mpeg")
		return {"url": CLOUD_URL + str(profile.eleven_voice).uri_encode() + "?output_format=mp3_44100_128",
			"headers": headers, "body": JSON.stringify({"text": text,
				"model_id": "eleven_flash_v2_5", "language_code": "ja"})}
	return {"url": LOCAL_URL, "headers": headers, "body": JSON.stringify({"model": "irodori-tts",
		"input": text, "voice": profile.irodori_voice, "response_format": "wav"})}

static func valid_voice_id(id: String) -> bool:
	if id.is_empty() or id.length() > 80:
		return false
	for character in id:
		if character not in "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-":
			return false
	return true

static func valid_key(key: String) -> bool:
	if key.length() > 256 or key.is_empty():
		return false
	for character in key:
		if character not in "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-":
			return false
	return true

# Only display known cases, never the raw response (it may echo user data).
static func eleven_reason(body:PackedByteArray) -> String:
	if body.size()>65535 or body.is_empty(): return ""
	var parsed := JSON.new()
	if parsed.parse(body.get_string_from_utf8())!=OK or not parsed.data is Dictionary: return ""
	var detail:Variant = parsed.data.get("detail",parsed.data.get("error",parsed.data))
	if detail is Array: return "validation_error"
	if not detail is Dictionary: return ""
	for field in ["status","code","type"]:
		var value:Variant = detail.get(field)
		if value is String and value not in ["","bad_request","bad_request_error","invalid_request","invalid_request_error","unauthorized"]:
			return value
	return ""

static func key_invalid(body:PackedByteArray) -> bool:
	return eleven_reason(body) in ["api_key_id_used_as_api_key","invalid_api_key","api_key_missing","invalid_authorization_header"]

static func eleven_error(result:int, code:int, body:PackedByteArray, listing:bool) -> String:
	if result!=HTTPRequest.RESULT_SUCCESS:
		match result:
			HTTPRequest.RESULT_TIMEOUT: return "時間切れです。通信を確認し、もう一度お試しください"
			HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR: return "TLS 接続エラー。PC の日時とネットワークを確認してください"
			HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED: return "受信サイズが上限を超えました。Voice ID を直接指定できます"
		return "通信失敗（%d）。ネットワークを確認して再試行してください" % result
	if eleven_reason(body) == "api_key_id_used_as_api_key":
		return "入力されたのはキーの ID です（%d）\n作成時にコピーした API キーを貼り付けてください" % code
	if key_invalid(body): return "API キーが無効です（%d）。下の欄に新しいキーを入力してください" % code
	var reason := eleven_reason(body)
	match reason:
		"quota_exceeded","insufficient_credits": return "利用枠が不足しています。契約残高とキーの上限を確認してください"
		"voice_not_found","voice_not_available": return "この声は使えません。一覧から選び直してください"
		"detected_unusual_activity": return "ElevenLabs が利用を制限しています。アカウントを確認してください"
		"model_not_found","model_not_available": return "現在の音声モデルをこのアカウントで利用できません"
	if reason=="missing_permissions" or code==403:
		return "Voices の読み取り権限を確認。Voice ID の直接入力も可能です" if listing else "キーの Text to Speech 権限と声の利用許可を確認してください"
	match code:
		401: return "認証失敗（401）。許可をオフにしてキーを入れ直してください"
		402: return "利用枠と契約プランを確認してください（402）"
		404: return "声が見つかりません（404）。一覧から選び直してください"
		429: return "リクエストが集中しています（429）。少し待って再試行してください"
		422,400:
			var operation := "一覧" if listing else "試聴・読み上げ"
			var kind := "詳細なし"
			if body.is_empty(): kind = "空の応答"
			elif body.slice(0,128).get_string_from_ascii().strip_edges().begins_with("<"): kind = "HTML応答・通信経路を確認"
			elif reason in ["validation_error","invalid_parameters","invalid_headers","invalid_voice_id","invalid_model_id","invalid_language_code","invalid_output_format","invalid_request_body","authentication_error","permission_error","ip_not_allowed"]:
				kind = reason
			elif not reason.is_empty(): kind = "未分類の応答"
			return "%sでエラー（HTTP %d）\n%s" % [operation,code,kind]
	return "ElevenLabs の応答エラー（HTTP %d）。時間をおいて再試行してください" % code

func _receive_audio(result: int, code: int, _headers: PackedStringArray, data: PackedByteArray) -> void:
	if not _request_pending or blocked:
		return
	_request_pending = false
	var text: String = _line.request_text
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		var detail := "Irodori-TTSが応答しません。サーバーと声の名前を確認してください"
		if _line.source == ELEVENLABS:
			detail = eleven_error(result,code,data,false)
			if key_invalid(data):
				set_cloud(false,"")
				key_rejected.emit()
				_set_status(detail)
				return
		_network_failure(detail, text)
		return
	if _line.source == ELEVENLABS:
		cloud_authenticated.emit()
	var stream := decode_audio(_line.source, data)
	if stream == null:
		_network_failure("音声データを再生できません", text)
		return
	_player.stream = stream
	_player.play()
	_set_status("試聴中…" if _preview else "")

static func decode_audio(source: int, data: PackedByteArray) -> AudioStream:
	if source == IRODORI and data.size() >= 44 and data.slice(0, 4).get_string_from_ascii() == "RIFF" and data.slice(8, 12).get_string_from_ascii() == "WAVE":
		return AudioStreamWAV.load_from_buffer(data)
	if source == ELEVENLABS and data.size() >= 4:
		var stream := AudioStreamMP3.load_from_buffer(data)
		if stream != null and stream.get_length() > 0.0:
			return stream
	return null

func _network_failure(detail: String, text: String) -> void:
	_network_retry_after[_line.source] = Time.get_ticks_msec() + 30000
	_to_windows(detail, text)

func _to_windows(detail: String, text: String) -> void:
	if _preview:
		_chunks.clear()
		_set_status(detail)
		return
	_line.source = WINDOWS
	_set_status(detail + ("。Windowsの声で再生します" if not voices.is_empty() else ""))
	_windows_speak(_line.actor, profiles[_line.actor].windows_voice, text, true)

func _windows_speak(actor: int, preferred: String, text: String, fallback := false) -> void:
	if voices.is_empty():
		if not fallback:
			_set_status("Windowsの日本語音声が見つかりません。Windowsの設定で追加できます")
		_chunks.clear()
		return
	var id: String = voices[mini(actor, voices.size() - 1)].id
	for item in voices:
		if item.id == preferred:
			id = preferred
			break
	_speech_id += 1
	_windows_finished = false
	_windows_deadline = Time.get_ticks_msec() + 60000
	var safe_text := text.replace("<", "＜").replace(">", "＞")
	DisplayServer.tts_speak(safe_text, id, 78, 1.08 if actor == 0 else 0.96, 1.13, _speech_id)
	if not fallback:
		_set_status("試聴中…" if _preview else "")

func _windows_done(id: int) -> void:
	if id == _speech_id and _windows_deadline != 0:
		_windows_finished = true

func _set_status(value: String) -> void:
	if value != status:
		status = value
		status_changed.emit(status)
