extends RefCounted

const RELATIVE := "tools/RabidoraKeys.exe"
var _helper := ""
var _prefix := ""


func _init(test_id := "") -> void:
	var args := OS.get_cmdline_user_args()
	if OS.get_name() != "Windows" or "--self-test" in args or "--broadcast" in args:
		return
	if "--verify" in args:
		if test_id.is_empty():
			return
		_prefix = "test-" + test_id + "/"
	_helper = ProjectSettings.globalize_path("res://build/" + RELATIVE) if OS.has_feature("editor") else OS.get_executable_path().get_base_dir().path_join(RELATIVE)


func available() -> bool:
	return not _helper.is_empty() and FileAccess.file_exists(_helper)


func read(target: String) -> Dictionary:
	var response := _request("read", target)
	var parts := response.split(" ", true, 2)
	if parts.size() == 3 and parts[0] == "ok":
		return {"key": parts[1], "model": parts[2], "error": false}
	return {"key": "", "model": "", "error": response != "empty"}


func save(target: String, key: String, model := "") -> bool:
	if "\n" in key or "\r" in key or "\n" in model or "\r" in model:
		return false
	return _request("write", target, key + "\n" + model + "\n") == "ok"


func forget(target: String) -> bool:
	return _request("delete", target) == "ok"


func _request(action: String, target: String, data := "") -> String:
	if not available():
		return "error"
	var process := OS.execute_with_pipe(_helper, [action, _prefix + target])
	if process.is_empty():
		return "error"
	var pipe: FileAccess = process.stdio
	if action == "write":
		pipe.store_string(data)
	# Each reply fits in the pipe buffer. Bound the wait if Windows cannot respond.
	var deadline := Time.get_ticks_msec() + 2500
	while OS.is_process_running(process.pid):
		if Time.get_ticks_msec() >= deadline:
			OS.kill(process.pid)
			return "error"
		OS.delay_msec(2)
	return pipe.get_line()
