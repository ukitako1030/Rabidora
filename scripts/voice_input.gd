extends RefCounted

signal unrecognized

# Both entry points require an explicit user action. Test sessions never open a microphone.
const RELATIVE := "tools/voice/RabidoraVoice.exe"
const ERRORS := {
	"no_recognizer":"日本語音声認識が見つかりません。文字で入力できます",
	"no_microphone":"マイクを使用できません。Windowsの入力設定をご確認ください",
	"no_match":"うまく聞き取れませんでした。もう一度どうぞ",
	"timeout":"音声入力を終了しました。もう一度どうぞ",
	"failed":"音声入力を開始できません。文字で入力できます"
}
var receiver := PacketPeerUDP.new()
var worker := -1
var challenge := ""
var started := 0
var message := ""
var hands_free := false
var high_confidence := false
var listening: bool:
	get: return hands_free and active and not _test_only
var active: bool:
	get: return worker > 0

var _test_only := false
var _confirming := false
var _next_listen := 0
var _session_end := 0
var _last_error := ""

func start(test_only: bool) -> void:
	stop_hands_free()
	cancel()
	_start_worker("--probe" if test_only or _no_microphone_mode() else "--once")

func start_hands_free(test_only: bool) -> void:
	cancel()
	hands_free = true
	_test_only = test_only or _no_microphone_mode()
	_confirming = false
	high_confidence = false
	_next_listen = Time.get_ticks_msec()
	_session_end = _next_listen + 120000
	message = "音声会話を開始しました"
	if _test_only:
		message = "検証中・マイク停止"

func stop_hands_free() -> void:
	if hands_free:
		cancel()
	hands_free = false
	_confirming = false
	high_confidence = false

func resume_hands_free() -> void:
	_confirming = false
	_next_listen = Time.get_ticks_msec() + 650

func tick_hands_free(allowed: bool, narration_busy: bool) -> String:
	if not hands_free:
		return ""
	var now := Time.get_ticks_msec()
	if not allowed or now >= _session_end:
		stop_hands_free()
		message = "音声会話を停止しました"
		return ""
	if _test_only or _confirming:
		return ""
	if narration_busy:
		cancel()
		_next_listen = now + 650
		message = "相棒の返事を待っています"
		return ""
	if active:
		var recognized := poll()
		if not recognized.is_empty():
			_confirming = true
			return recognized
		if not active:
			if _last_error == "no_match": unrecognized.emit()
			if _last_error not in ["timeout", "no_match"]:
				var detail := message
				stop_hands_free()
				message = detail
				return ""
			_next_listen = now + 450
		return ""
	if now >= _next_listen:
		_start_worker("--listen")
		if not active:
			var detail := message
			stop_hands_free()
			message = detail
	return ""

func _no_microphone_mode() -> bool:
	var args := OS.get_cmdline_user_args()
	return "--verify" in args or "--self-test" in args or "--broadcast" in args

func _start_worker(mode: String) -> void:
	var path := OS.get_executable_path().get_base_dir().path_join(RELATIVE)
	if OS.has_feature("editor"):
		var version: String = ProjectSettings.get_setting("application/config/version","")
		path = ProjectSettings.globalize_path("res://build/Windows-v"+version+"/"+RELATIVE)
		if not FileAccess.file_exists(path):
			path = ProjectSettings.globalize_path("res://build/Windows/"+RELATIVE)
	if OS.get_name()!="Windows" or not FileAccess.file_exists(path):
		message = "音声入力にはWindows版付属の音声認識ツールが必要です"
		return
	started = Time.get_ticks_msec()
	if receiver.bind(0,"127.0.0.1") != OK:
		message = ERRORS.failed
		return
	challenge = Crypto.new().generate_random_bytes(16).hex_encode()
	high_confidence = false
	_last_error = ""
	worker = OS.create_process(path,[mode,str(receiver.get_local_port()),challenge],false)
	if not active: receiver.close()
	message = "聞き取り中です。ひとこと話してください" if active else ERRORS.failed

func poll() -> String:
	if not active:
		return ""
	# No blocking pipe reads on the main thread, even if Windows Speech stalls.
	for n in mini(receiver.get_available_packet_count(),8):
		var reply := receiver.get_packet().get_string_from_utf8()
		if reply.begins_with(challenge+"|"):
			var line := reply.substr(33)
			cancel()
			return _decode_result(line.strip_edges())
	if Time.get_ticks_msec()-started > 8500:
		cancel()
		_last_error = "timeout"
		message = ERRORS.timeout
	elif not OS.is_process_running(worker) and receiver.get_available_packet_count()==0:
		cancel()
		_last_error = "failed"
		message = ERRORS.failed
	return ""

func _decode_result(result: String) -> String:
	high_confidence = false
	if result.begins_with("OK|") and result.length()>3:
		message = "内容を確認して Enter で送信してください"
		return result.substr(3).left(160)
	if result.begins_with("HEARD|"):
		var fields := result.split("|", true, 2)
		if fields.size() == 3 and not fields[2].strip_edges().is_empty():
			high_confidence = fields[1].is_valid_float() and fields[1].to_float() >= 0.75
			message = "内容を確認して Enter で送信してください" if high_confidence else "聞き取りがあいまいです。直して Enter で送信"
			return fields[2].left(160)
	_last_error = result.trim_prefix("ERR|")
	message = ERRORS.get(_last_error,ERRORS.failed)
	return ""

func cancel() -> void:
	if active:
		receiver.close()
		if OS.is_process_running(worker):
			OS.kill(worker)
		worker = -1
		challenge = ""
	message = ""
