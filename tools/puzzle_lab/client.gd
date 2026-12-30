extends Node

signal _finished(packet: Dictionary)

const Cloud := preload("res://scripts/link/cloud_partner.gd")
const Catalog := preload("res://scripts/link/model_catalog.gd")
const EXPLANATION := "condition_summary に、選んだ機器の電圧・電流と導通が満たす公開条件を、日本語の短い1文（80字以内）で記載してください。"
const TASK_PROMPT := "公開された問題文、補足、添付画像を手がかりに、options にある選択肢から1つ選んでください。画像は添付順です。回答はJSONオブジェクトのみとし、choice に選んだ選択肢の英字（A〜Fのうち該当する1文字）を記載してください。"
const TASK_EXPLANATION := "condition_summary に、選択の根拠となった公開情報を日本語の短い1文（80字以内）で記載してください。"

var _active: HTTPRequest


func solve(profile: Dictionary, board: Dictionary, explain: bool) -> Dictionary:
	var provider: String = profile.get("provider", "")
	var model: String = profile.get("model", "")
	var key: String = profile.get("key", "")
	key = key.strip_edges()
	var validation := _validate_profile(provider, model, key)
	if not validation.is_empty():
		return _solve_error(validation)
	if provider == "ollama":
		var local_error := await _check_local_model(model)
		if not local_error.is_empty():
			return _solve_error(local_error)

	var specification := Cloud.make_request({"provider": provider, "model": model, "key": key},
		[], 0, "", {"puzzle": board})
	if explain:
		_add_explanation(provider, specification.body)
	var packet := await _fetch(specification, HTTPClient.METHOD_POST,
		90.0 if provider == "ollama" else 20.0, 262144)
	var raw: String = packet.get("body", "")
	var response: Variant = _parse_object(raw)
	if packet.has("error"):
		var error_usage := Cloud.parse_usage(provider, response) if response is Dictionary else {}
		return _solve_error(packet.error, error_usage)
	if not response is Dictionary:
		return _solve_error("応答の形式を確認できませんでした")
	var answer := Cloud.parse_reply(provider, raw, true)
	var usage: Dictionary = answer.get("usage", {})
	_record_finish(provider,response,usage)
	if answer.has("error"):
		return _solve_error(_missing_answer(provider,response,usage), usage)
	return {
		"choice": answer.choice,
		"candidates": answer.get("candidates", ""),
		"summary": _summary(provider, response, key) if explain else "",
		"usage": usage,
	}


func solve_task(profile: Dictionary, task: Dictionary, frames: Array, explain: bool) -> Dictionary:
	var provider: String = profile.get("provider", "")
	var model: String = profile.get("model", "")
	var key: String = String(profile.get("key", "")).strip_edges()
	var validation := _validate_profile(provider, model, key)
	if not validation.is_empty():
		return _solve_error(validation)
	var title: Variant = task.get("title")
	var question: Variant = task.get("question")
	var options: Variant = task.get("options")
	var lines: Variant = task.get("lines", [])
	if not title is String or not question is String or not options is Array or not lines is Array:
		return _solve_error("公開問題の形式を確認してください")
	if options.size() < 2 or options.size() > Cloud.PUZZLE_CHOICES.size():
		return _solve_error("選択肢は2〜6件必要です")
	var public_options := {}
	for i in options.size():
		if not options[i] is String:
			return _solve_error("選択肢の形式を確認してください")
		public_options[Cloud.PUZZLE_CHOICES[i]] = options[i]
	for line in lines:
		if not line is String:
			return _solve_error("公開問題の補足は文字列で指定してください")
	for frame in frames:
		if not frame is String or not frame.begins_with("iVBORw0KGgo"):
			return _solve_error("画像はBase64形式のPNGで指定してください")

	var public_task := {"title": title, "question": question, "options": public_options}
	if not lines.is_empty():
		public_task.lines = lines
	var specification := _task_request({"provider": provider, "model": model, "key": key},
		public_task, frames, explain)
	var has_images := not frames.is_empty()
	if provider == "ollama":
		var local_error := await _check_local_model(model, has_images)
		if not local_error.is_empty():
			return _solve_error(local_error)
	var packet := await _fetch(specification, HTTPClient.METHOD_POST,
		90.0 if provider == "ollama" else 20.0, 262144)
	var raw: String = packet.get("body", "")
	var response: Variant = _parse_object(raw)
	if packet.has("error"):
		var error_usage := Cloud.parse_usage(provider, response) if response is Dictionary else {}
		if has_images and packet.get("status") in [400, 404, 415, 422]:
			return _solve_error("画像入力に対応するモデルを選び、モデルIDと画像形式を確認してください", error_usage)
		return _solve_error(packet.error, error_usage)
	if not response is Dictionary:
		return _solve_error("応答の形式を確認できませんでした")
	var answer := Cloud.parse_reply(provider, raw, true)
	var usage: Dictionary = answer.get("usage", {})
	_record_finish(provider,response,usage)
	if not public_options.has(answer.get("choice")):
		return _solve_error(_missing_answer(provider,response,usage), usage)
	return {"choice": answer.choice, "candidates": "", "usage": usage,
		"summary": _summary(provider, response, key) if explain else ""}


static func _record_finish(provider:String, response:Dictionary, usage:Dictionary) -> void:
	var reason:Variant = response.get("done_reason")
	if provider!="ollama":
		var items:Variant = response.get("choices" if provider=="openrouter" else "candidates")
		if items is Array and not items.is_empty() and items[0] is Dictionary:
			reason = items[0].get("finish_reason" if provider=="openrouter" else "finishReason")
	if reason in ["length","MAX_TOKENS","stop","STOP","content_filter","SAFETY","error","tool_calls","RECITATION","OTHER"]:
		usage.finish = reason

static func _missing_answer(provider:String, response:Dictionary, usage:Dictionary) -> String:
	match usage.get("finish",""):
		"length","MAX_TOKENS": return "出力上限に達し、選択肢を取得できませんでした"
		"content_filter","SAFETY","RECITATION": return "接続先のフィルターにより回答が制限されました"
		"error": return "接続先が回答の生成を中断しました"
	var content := _public_content(provider,response).strip_edges()
	if content.is_empty(): return "回答本文が空でした"
	if content.begins_with("```") and content.ends_with("```"):
		content = content.substr(content.find("\n")+1).trim_suffix("```").strip_edges()
	var data:Variant = _parse_object(content)
	if not data is Dictionary: return "回答を指定の JSON 形式で読み取れませんでした"
	if not data.has("choice"): return "回答に選択欄（choice）がありませんでした"
	return "選択欄に有効な選択肢がありませんでした"

static func _task_request(profile: Dictionary, public_task: Dictionary, frames: Array,
		explain: bool) -> Dictionary:
	var specification := Cloud.make_request(profile, [], 0, "", {})
	var body: Dictionary = specification.body
	var instruction := TASK_PROMPT + (TASK_EXPLANATION if explain else "")
	var message := JSON.stringify(public_task, "", false)
	var schema := {"type": "object", "required": ["choice"], "properties": {
		"choice": {"type": "string", "enum": public_task.options.keys()},
	}}
	if explain:
		schema.properties.condition_summary = {"type": "string"}
		schema.required.append("condition_summary")
	match profile.provider:
		"openrouter":
			body.messages[0].content = instruction
			body.messages[1].content = message
			if not frames.is_empty():
				var parts := [{"type": "text", "text": message}]
				for frame in frames:
					parts.append({"type": "image_url", "image_url": {"url": "data:image/png;base64," + frame}})
				body.messages[1].content = parts
		"gemini":
			body.systemInstruction.parts[0].text = instruction
			var parts := [{"text": message}]
			for frame in frames:
				parts.append({"inlineData": {"mimeType": "image/png", "data": frame}})
			body.contents[0].parts = parts
			body.generationConfig.responseSchema = schema
		"ollama":
			body.messages[0].content = instruction
			body.messages[1].content = message
			if not frames.is_empty():
				body.messages[1].images = frames.duplicate()
			body.format = schema
	return specification


func _check_local_model(model: String, require_vision := false) -> String:
	var local := await models("ollama", "")
	if local.has("error"):
		return local.error
	var full_name := model + ":latest" if ":" not in model.get_file() else model
	var saved := false
	for entry: Dictionary in local.models:
		if entry.id == model or entry.id == full_name:
			saved = true
			break
	if not saved:
		return "Ollama に保存済みのローカルモデルを指定してください"
	if not require_vision:
		return ""
	var request := {"url": Catalog.OLLAMA + "/api/show",
		"headers": PackedStringArray(["Content-Type: application/json"]), "body": {"model": model}}
	var packet := await _fetch(request, HTTPClient.METHOD_POST, 5.0, 1048576)
	if packet.has("error"):
		return packet.error
	var info: Variant = _parse_object(packet.body)
	if not info is Dictionary or not info.get("capabilities") is Array:
		return "Ollamaで画像入力への対応状況を確認できませんでした"
	if "vision" not in info.capabilities:
		return "Ollamaで画像入力に対応するローカルモデルを指定してください"
	return ""


static func _validate_profile(provider: String, model: String, key: String) -> String:
	if not Cloud.DEFAULT_MODELS.has(provider):
		return "対応している接続先を選んでください"
	if not Catalog.valid_id(model, provider):
		return "モデルIDを確認してください"
	if provider != "ollama" and not _valid_key(key):
		return "APIキーを確認してください"
	return ""


func models(provider: String, key: String) -> Dictionary:
	if not Cloud.DEFAULT_MODELS.has(provider):
		return {"error": "対応している接続先を選んでください"}
	key = key.strip_edges()
	if provider == "gemini" and not _valid_key(key):
		return {"error": "APIキーを確認してください"}
	var specification := Catalog.request(provider, key)
	var packet := await _fetch(specification, HTTPClient.METHOD_GET,
		5.0 if provider == "ollama" else 10.0, 1048576 if provider == "ollama" else 8388608)
	if packet.has("error"):
		return {"error": packet.error}
	if not _parse_object(packet.body) is Dictionary:
		return {"error": "モデル一覧を読み取れませんでした。"}
	return Catalog.parse(provider, packet.body)


func cancel() -> void:
	if _active == null:
		return
	var request := _active
	_active = null
	request.cancel_request()
	request.queue_free()
	_finished.emit({"error": "通信を中止しました"})


func _exit_tree() -> void:
	cancel()


func _fetch(specification: Dictionary, method: HTTPClient.Method, timeout: float,
		body_limit: int) -> Dictionary:
	if _active != null:
		return {"error": "この接続先で通信中です"}
	if not is_inside_tree() or is_queued_for_deletion():
		return {"error": "通信を開始できませんでした"}
	var request := HTTPRequest.new()
	request.max_redirects = 0
	request.timeout = timeout
	request.body_size_limit = body_limit
	add_child(request)
	_active = request
	request.request_completed.connect(_receive.bind(request), CONNECT_ONE_SHOT)
	var body := JSON.stringify(specification.body, "", false) if method == HTTPClient.METHOD_POST else ""
	if request.request(specification.url, specification.headers, method, body) != OK:
		_active = null
		request.queue_free()
		return {"error": "通信を開始できませんでした"}
	return await _finished


func _receive(result: int, status: int, _headers: PackedStringArray, bytes: PackedByteArray,
		request: HTTPRequest) -> void:
	if _active != request:
		return
	_active = null
	request.queue_free()
	if result != HTTPRequest.RESULT_SUCCESS:
		_finished.emit({"error": "応答がタイムアウトしました" if result == HTTPRequest.RESULT_TIMEOUT
			else "通信できませんでした"})
		return
	var packet := {"body": bytes.get_string_from_utf8(), "status": status}
	match status:
		401, 403:
			packet.error = "APIキーとモデルへのアクセス権を確認してください"
		402, 429:
			packet.error = "利用枠・残高・リクエスト上限を確認してください"
		400, 404:
			packet.error = "モデルID、利用設定、対応形式を確認してください"
		_:
			if status < 200 or status >= 300:
				packet.error = "接続先でエラーが発生しました（HTTP %d）" % status
	_finished.emit(packet)


static func _add_explanation(provider: String, body: Dictionary) -> void:
	var instruction := Cloud.PUZZLE_PROMPT.trim_suffix("発言や理由は不要です。") + EXPLANATION
	match provider:
		"openrouter":
			body.messages[0].content = instruction
		"gemini":
			body.systemInstruction.parts[0].text = instruction
			body.generationConfig.responseSchema = _explanation_schema()
		"ollama":
			body.messages[0].content = instruction
			body.format = _explanation_schema()


static func _explanation_schema() -> Dictionary:
	var schema := Cloud.PUZZLE_SCHEMA.duplicate(true)
	schema.properties.condition_summary = {"type": "string"}
	schema.required.append("condition_summary")
	return schema


static func _summary(provider: String, response: Dictionary, key: String) -> String:
	var reply := _public_content(provider, response).strip_edges()
	if reply.begins_with("```") and reply.ends_with("```"):
		var first_break := reply.find("\n")
		if first_break >= 0:
			reply = reply.substr(first_break + 1, reply.length() - first_break - 4).strip_edges()
	var payload: Variant = _parse_object(reply)
	if not payload is Dictionary or not payload.get("condition_summary") is String:
		return ""
	var summary: String = payload.condition_summary
	if not key.is_empty():
		summary = summary.replace(key, "[非表示]")
	var cleaned := ""
	for i in mini(summary.length(), 320):
		var code := summary.unicode_at(i)
		if code in [9, 10, 13]:
			cleaned += " "
		elif code >= 32 and (code < 127 or code >= 160):
			cleaned += char(code)
	return cleaned.strip_edges().left(160)


static func _public_content(provider: String, response: Dictionary) -> String:
	match provider:
		"openrouter":
			var choices: Variant = response.get("choices")
			if choices is Array and not choices.is_empty() and choices[0] is Dictionary:
				var message: Variant = choices[0].get("message")
				if message is Dictionary and message.get("content") is String:
					return message.content
		"gemini":
			var candidates: Variant = response.get("candidates")
			if candidates is Array and not candidates.is_empty() and candidates[0] is Dictionary:
				var content: Variant = candidates[0].get("content")
				if content is Dictionary and content.get("parts") is Array:
					var reply := ""
					for part in content.parts:
						if part is Dictionary and not part.get("thought", false) and part.get("text") is String:
							reply += part.text
					return reply
		"ollama":
			var message: Variant = response.get("message")
			if message is Dictionary and message.get("content") is String:
				return message.content
	return ""


static func _parse_object(body: String) -> Variant:
	var parser := JSON.new()
	return parser.data if parser.parse(body) == OK and parser.data is Dictionary else null


static func _solve_error(message: String, usage := {}) -> Dictionary:
	return {"error": message, "usage": usage}


static func _valid_key(key: String) -> bool:
	if key.is_empty() or key.length() > 512:
		return false
	for i in key.length():
		if key.unicode_at(i) < 33 or key.unicode_at(i) > 126:
			return false
	return true
