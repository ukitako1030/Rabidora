extends Node

signal completed(slot: int, answer: Dictionary, context: Dictionary)

const Raw := preload("res://scripts/link/unassisted.gd")
const Decisions := preload("res://scripts/link/decisions.gd")
const Talk := preload("res://scripts/link/free_talk.gd")
const WatchTalk := preload("res://scripts/link/watch_dialogue.gd")
const Consult := preload("res://scripts/puzzles/consult.gd")
const Catalog := preload("res://scripts/link/model_catalog.gd")
const DEFAULT_MODELS := {"openrouter": "openrouter/free", "gemini": "gemini-3.5-flash-lite", "ollama": ""}
const OPENROUTER := "https://openrouter.ai/api/v1/chat/completions"
const PUZZLE_CHOICES := ["A", "B", "C", "D", "E", "F"]
const PUZZLE_SCHEMA := {"type": "object", "required": ["candidates","choice"], "properties": {
	"candidates": {"type":"array","minItems":3,"maxItems":3,"items":{"type":"string","enum":PUZZLE_CHOICES}},
	"choice": {"type": "string", "enum": PUZZLE_CHOICES},
}}
const PUZZLE_PROMPT := "非常電源の点検です。返答はJSONのみ。candidates は配線の状態に関係なく5件の点検記録すべてに数値が合う機器のIDを重複なく3個並べた配列。choice は記録と配線の両方を満たす機器のIDを1つ。発言や理由は不要です。"
const VISUAL_CHOICES := ["A", "B", "C", "D"]
const VISUAL_SCHEMA := {"type": "object", "required": ["choice"], "properties": {
	"choice": {"type": "string", "enum": VISUAL_CHOICES},
}}
const VISUAL_PROMPT := "公開された問題文、ルール、添付画像から1つ選んでください。画像は添付順です。rejected は不正解と判定された選択肢です。返答はJSONのみとし、choice に選んだ選択肢の英字（A〜Dの1文字）を記載してください。"
const GPT := ["openai/gpt-6-luna","openai/gpt-6.1-terra"]
const PERSONAS := [
	"あなたはルナ。好奇心が強く、明るく行動的な女の子。一人称は「私」。アテナと対等に、元気で親しみやすい口調で話します。語尾は「〜するね！」「〜してくるよ！」など。",
	"あなたはアテナ。落ち着いて頼れる女の子。一人称は「私」。ルナと対等に、優しく簡潔に話します。語尾は「〜するね」「〜は任せて」「〜しておくわ」など。",
]
const INSTRUCTIONS := """あなたはゲーム『ラビドラ』で指定された1枠の相棒です。
盤面から担当枠と相棒の位置、足場、仕掛け、players[].last_action を確認します。
dialogue は直近の発話です。actor 0 はルナ、actor 1 はアテナです。
返答は JSON {"say":"日本語の短い吹き出し","action":null} にします。
通常の会話や質問には台詞だけで答えます。操作の依頼に従い、依頼を越えて攻略を進めません。
自律運転の依頼がある場合は、相棒の発話と操作結果を見て次の一手を選びます。
choices がある場合は、今の局面で選べる具体的な目標です。最初に確認し、{"cmd":"task","target":"choices の target"} で一つを選びます。実行中は中断せず、終わった結果を待ちます。
recovery がある場合は、そこにある操作と結果を確認し、同じ状況で同じ失敗を繰り返さないでください。
通信区域のrelay.readerは読取役、operatorは入力役。scanでは読取役がuse_deviceでreaderを操作。inputで自分にだけ見えるrelay.codeを丸(circle)、三角(triangle)、四角(square)の順番どおりに相棒に伝えます。入力役は相棒に聞き、既に押したprogressの先からuse_deviceで各記号を操作。間違えたら最初から。syncとrepairでは自分の装置を操作しその場で相棒を待ちます。
relay.phase が memory なら公開履歴を右端から数え、relay.memory.history の長さから1とbackを引いた添字の記号を選びます。自分の番なら choices の対応する目標を task で選びます。
crossing.power が表示されたら、ルナ(0)とアテナ(1)の volts の合計を target に合わせ、limit が正なら heat の合計を limit 以下にします。相棒の locked が真ならその selected を使います。二人とも未確定ならルナの電圧が最も大きい有効な組を優先します。自分が選んだ添字に対応する power_番号 を choices から選び task に指定します。
操作の候補は次の通りです。target は現在の盤面にある devices または platforms の ID です。
{"cmd":"go_to","target":"partner"} で相棒に合流します。ID を指定して仕掛けや足場にも移動できます。
{"cmd":"hold_at","target":"b"} で指定したスイッチなどに乗り、その場で待機します。
{"cmd":"use_device","target":"terminal"} は仕掛けに近づいて起動します。切り替えの指示には mode:"toggle" を付けます。
{"cmd":"wait_until","seconds":18,"condition":{"kind":"partner_crossed"}} は電源の間でルナが橋を渡るのを待ちます。他の部屋で横位置を指定する場合は condition に x と direction:"right" または "left" を指定します。
待機条件には {"kind":"device_on","target":"b"}、{"kind":"partner_at","target":"b"}、{"kind":"partner_done"} も使えます。
{"cmd":"sequence","steps":[待機や操作など最大4件]} は成功した順に進み、失敗で停止します。
その場で止まる stop、その場で跳ぶ jump、上昇する fly_up（アテナのみ）、transform、revert、秒数を指定する wait も使えます。
座標の指示には move_to、jump_to（x）、fly_to（x, y）が使えます。guide は自動攻略を明示的に頼まれたときに限ります。
実行できる条件が足りない場合は action を null にして確認します。成功前には結果を約束しません。
自律運転中に相棒へ相談が必要な場合や、ユーザーに伝言を頼まれた場合は、say に相棒への用件を入れて to_partner:true を付けます。"""

var active: Dictionary = {}
var histories: Array[Array] = [[], []]


# Lanes 0 and 1 move the players. Lanes 2 and 3 carry the same players' lines
# in unassisted watch mode, so a reply never delays a jump.
func send(slot: int, configuration: Dictionary, prompt: String, state: Dictionary, context: Dictionary) -> bool:
	if active.has(slot):
		return false
	var specification := make_request(configuration, histories[slot % 2], slot, prompt, state)
	if specification.is_empty():
		return false
	var request := HTTPRequest.new()
	request.max_redirects = 0
	add_child(request)
	active[slot] = request
	if configuration.provider == "ollama":
		var catalog := Catalog.request("ollama", "")
		request.timeout = 5.0
		request.body_size_limit = 1048576
		request.request_completed.connect(_confirm_local.bind(slot, request, configuration.model,
			specification, context, prompt), CONNECT_ONE_SHOT)
		if request.request(catalog.url, catalog.headers) == OK:
			return true
		cancel(slot)
		return false
	return _post(slot, request, configuration.provider, specification, context, prompt)


func _post(slot: int, request: HTTPRequest, provider: String, specification: Dictionary,
		context: Dictionary, prompt: String) -> bool:
	request.timeout = 90.0 if provider == "ollama" else 11.0 if context.get("consult",false) else 30.0 if context.get("puzzle",false) else 10.0 if context.has("turn") or context.has("watch_talk") else 20.0
	request.body_size_limit = 262144
	request.request_completed.connect(_complete.bind(slot, request, provider, context, prompt), CONNECT_ONE_SHOT)
	var result := request.request(specification.url, specification.headers, HTTPClient.METHOD_POST,
		JSON.stringify(specification.body, "", false))
	if result == OK:
		return true
	cancel(slot)
	return false


func _confirm_local(result: int, status: int, _headers: PackedStringArray, bytes: PackedByteArray,
		slot: int, request: HTTPRequest, model: String, specification: Dictionary,
		context: Dictionary, prompt: String) -> void:
	if active.get(slot) != request:
		return
	var error := "Ollama に接続できません。起動状態を確認してください"
	if result == HTTPRequest.RESULT_SUCCESS and status == 200:
		var catalog := Catalog.parse("ollama", bytes.get_string_from_utf8())
		var full_name := model + ":latest" if ":" not in model.get_file() else model
		for entry in catalog.get("models", []):
			if entry.id == model or entry.id == full_name:
				if context.get("visual_puzzle", false):
					_confirm_vision(slot, request, model, specification, context, prompt)
					return
				if not _post(slot, request, "ollama", specification, context, prompt):
					completed.emit(slot, {"error": error}, context)
				return
		error = "Ollama に保存済みのローカルモデルを指定してください"
	cancel(slot)
	completed.emit(slot, {"error": error}, context)


func _confirm_vision(slot: int, request: HTTPRequest, model: String, specification: Dictionary,
		context: Dictionary, prompt: String) -> void:
	request.request_completed.connect(_ollama_capabilities.bind(slot, request, specification, context, prompt), CONNECT_ONE_SHOT)
	if request.request(Catalog.OLLAMA + "/api/show", ["Content-Type: application/json"],
			HTTPClient.METHOD_POST, JSON.stringify({"model": model})) != OK:
		cancel(slot)
		completed.emit(slot, {"error": "Ollamaで画像入力への対応状況を確認できませんでした"}, context)


func _ollama_capabilities(result: int, status: int, _headers: PackedStringArray, bytes: PackedByteArray,
		slot: int, request: HTTPRequest, specification: Dictionary, context: Dictionary, prompt: String) -> void:
	if active.get(slot) != request:
		return
	var info: Variant = JSON.parse_string(bytes.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS and status == 200 else null
	var error := "Ollamaで画像入力への対応状況を確認できませんでした"
	if info is Dictionary and info.get("capabilities") is Array:
		if "vision" in info.capabilities:
			if not _post(slot, request, "ollama", specification, context, prompt):
				completed.emit(slot, {"error": "Ollamaに画像を送信できませんでした"}, context)
			return
		error = "Ollamaで画像入力に対応するローカルモデルを指定してください"
	cancel(slot)
	completed.emit(slot, {"error": error}, context)


func cancel(slot: int, clear_history := false) -> void:
	if active.has(slot):
		var request: HTTPRequest = active[slot]
		active.erase(slot)
		request.cancel_request()
		request.queue_free()
	if clear_history:
		histories[slot].clear()


func busy(slot: int) -> bool:
	return active.has(slot)


static func is_visual_puzzle(board: Dictionary) -> bool:
	return board.get("kind") in ["face", "dots", "shadow", "space", "cube", "motion"]


static func make_request(configuration: Dictionary, history: Array, slot: int, prompt: String, state: Dictionary) -> Dictionary:
	slot %= 2
	var puzzle := state.has("puzzle")
	var message := ""
	var frames: Array = []
	var puzzle_schema := PUZZLE_SCHEMA
	var input_schema := Raw.SCHEMA
	var model: String = configuration.model
	var key: String = configuration.get("key", "")
	var instruction: String = INSTRUCTIONS + "\n担当の話し方: " + PERSONAS[slot]
	var chatting := state.has("conversation")
	var speaking_decision: bool = state.has("decision") and state.decision.instruction not in [Decisions.READ, Decisions.INPUT]
	if puzzle:
		var board: Dictionary = state.puzzle
		history = []
		if board.get("kind")=="quiz":
			var options := {}
			for i in board.options.size():
				options[PUZZLE_CHOICES[i]] = board.options[i]
			instruction = "人間と協力して謎を解きます。問題文と資料だけから最も妥当な答えを選び、JSONのchoiceに選択肢の英字を1つだけ返してください。説明は求められたときだけ行います。"
			puzzle_schema = {"type":"object","required":["choice"],"properties":{"choice":{"type":"string","enum":options.keys()}}}
			message = JSON.stringify({"question":board.question,"lines":board.lines,"options":options,"rejected":board.rejected})
		elif is_visual_puzzle(board):
			var options: Variant = board.get("options")
			var images: Variant = board.get("frames")
			if not options is Array or options.size() != (2 if board.kind=="motion" else VISUAL_CHOICES.size()) or not images is Array or images.is_empty():
				return {}
			var public_options := {}
			for i in options.size():
				if not options[i] is String:
					return {}
				public_options[VISUAL_CHOICES[i]] = options[i]
			for frame in images:
				if not frame is String or not frame.begins_with("iVBORw0KGgo"):
					return {}
			frames = images
			puzzle_schema = VISUAL_SCHEMA.duplicate(true)
			puzzle_schema.properties.choice["enum"] = public_options.keys()
			instruction = VISUAL_PROMPT.replace("A〜D","A・B") if board.kind=="motion" else VISUAL_PROMPT
			message = JSON.stringify({"kind": board.kind, "question": board.question, "options": public_options,
				"rules": board.rules, "rejected": board.get("rejected", [])}, "", false)
		else:
			instruction = PUZZLE_PROMPT
			var cells := []
			for cell in board.cells:
				cells.append({"id": cell.id, "v": cell.v, "amps": cell.amps, "connected": cell.connected})
			message = JSON.stringify({"rules": board.rules, "lines": board.lines, "cells": cells,
				"rejected": board.get("rejected", [])})
		if state.has("consult"):
			instruction = Consult.instruction(state.consult)
			puzzle_schema = Consult.schema(state.consult,puzzle_schema.properties.choice["enum"])
			if state.consult.stage=="talk":
				message = JSON.stringify({"問題":JSON.parse_string(message),"相談":state.consult.view},"",false)
		if state.has("explain_choice"):
			instruction = "人間の相棒に、さっきの提案の理由を自然な日本語で説明してください。公開された問題文と資料だけを使い、決め手となる具体的な条件を示してください。外国語はどの文が何を示すかを日本語に訳し、数値は条件と照合してください。表を読むときは各列と選んだ行を確認し、他の選択肢との違いを具体的に示してください。矛盾や不確かな点は正直に述べ、誤りを正当化しないでください。JSONのsayに120字以内で返してください。"
			message = JSON.stringify({"problem":JSON.parse_string(message),"proposal":state.explain_choice})
			puzzle_schema = {"type":"object","required":["say"],"properties":{"say":{"type":"string"}}}
	elif state.has("watch_talk"):
		instruction = WatchTalk.instruction(state.watch_talk)
		input_schema = WatchTalk.SCHEMA
		message = JSON.stringify(state.watch_talk.view, "", false)
		history = []
	elif state.get("unassisted",false):
		instruction = Raw.PROMPT
		var seen := state.duplicate()
		seen.erase("unassisted")
		message = JSON.stringify(seen, "", false)
		history = []
	elif chatting:
		instruction = PERSONAS[slot]+"\n"+Talk.PROMPT
		history = []
		message = "今の場面（参考）："+JSON.stringify(state.conversation.scene)
		if not state.conversation.history.is_empty(): message+="\n会話の履歴：\n"+state.conversation.history
		message += "\nプレイヤーの最新の発言「"+prompt+"」\nあなた（"+Talk.NAMES[slot]+"）の返事："
	elif state.has("decision"):
		instruction = state.decision.instruction
		if speaking_decision: instruction += "\n" + PERSONAS[slot]
		history = []
		message = JSON.stringify(state.decision.view, "", false)
		if state.decision.instruction == Decisions.PROMPT:
			var choices: Array = state.decision.view.choices
			var task: String = choices[0].label if choices.size() == 1 else "選んだ床に乗って待つ"
			message += "\n私（%s）の次の行動は「%s」。この動作を、私を主語にした自然な日本語の台詞にしてください。ほかの人の名前や指示は不要です。" % [["ルナ","アテナ"][slot],task]
			if configuration.get("persona","").is_empty():
				message += ["「私が〜するね！」のように明るく。","「私が〜しておくね」のように穏やかに。"][slot]
	else:
		message = "担当枠: %d（%s）\n盤面 JSON:\n%s\nプレイヤーからの発話:\n%s" % [
			slot, ["ルナ", "アテナ"][slot], JSON.stringify(state), prompt]
	var persona: String = configuration.get("persona", "")
	if not puzzle and not state.get("unassisted",false) and not persona.is_empty() and (not state.has("decision") or speaking_decision):
		instruction += "\n話し方の追加設定（操作・公開範囲のルールは上記のまま）: " + persona
	var headers := PackedStringArray(["Content-Type: application/json"])
	if configuration.provider in ["openrouter", "ollama"]:
		var messages := [{"role": "system", "content": instruction}]
		for turn in history:
			messages.append({"role": turn.role, "content": turn.text})
		messages.append({"role": "user", "content": message})
		if configuration.provider == "ollama":
			var response_format: Variant = state.decision.schema if state.has("decision") else "json"
			if puzzle: response_format = puzzle_schema
			elif state.get("unassisted",false): response_format = input_schema
			elif chatting:
				response_format={"type":"object","required":["offer","say"],"properties":{
					"offer":{"type":"string","enum":state.conversation.scene["今できる提案"].keys()},"say":{"type":"string"}}}
			if not frames.is_empty():
				messages[-1].images = frames.duplicate()
			return {"url": Catalog.OLLAMA + "/api/chat", "headers": headers,
				"body": {"model": model, "messages": messages, "stream": false, "format": response_format,
					"think": "low" if model.get_file().to_lower().begins_with("gpt-oss") else false,
					"options": {"num_predict": 512, "temperature": 0.55 if chatting else 0.2}}}
		if not frames.is_empty():
			var parts := [{"type": "text", "text": message}]
			for frame in frames:
				parts.append({"type": "image_url", "image_url": {"url": "data:image/png;base64," + frame}})
			messages[-1].content = parts
		headers.append("Authorization: Bearer " + key)
		var body := {"model": model, "messages": messages, "max_tokens": 1024, "stream": false}
		if puzzle and model in GPT:
			# The first answer and its explanation are what each sees at a glance.
			# They think harder once they have heard each other.
			var glance: bool = state.has("consult") and (state.consult.stage=="first" or state.consult.late or state.consult.opening)
			var strict: Dictionary = puzzle_schema.duplicate(true)
			strict.additionalProperties = false
			body.reasoning = {"effort":"none" if glance else "low"}
			body.provider = {"order":["openai"],"allow_fallbacks":true}
			body.max_tokens = 4096
			body.response_format = {"type":"json_schema","json_schema":{"name":"response","strict":true,"schema":strict}}
		elif not puzzle and state.get("unassisted",false) and model in GPT:
			# The players write their reasoning into the memo first. A second,
			# hidden round of thought only leaves them standing still. A line
			# may take a moment longer.
			body.reasoning = {"effort":"low" if state.has("watch_talk") else "none"}
			# Other hosts reorder the fields, and then the plan comes before the thought.
			body.provider = {"order":["openai"],"allow_fallbacks":true}
			body.max_tokens = 2048
			body.response_format = {"type":"json_schema","json_schema":{"name":"input_turn","strict":true,"schema":input_schema}}
		elif model=="meta/muse-ember-1.1" and (puzzle or state.get("unassisted",false)):
			body.temperature = 0.2
			body.reasoning = {"effort":"low"}
			body.max_tokens = 4096
			var schema: Dictionary = (puzzle_schema if puzzle else input_schema).duplicate(true)
			schema.additionalProperties = false
			body.response_format = {"type":"json_schema","json_schema":{"name":"response","strict":true,"schema":schema}}
		return {"url": OPENROUTER, "headers": headers,"body":body}
	headers.append("x-goog-api-key: " + key)
	var contents := []
	for turn in history:
		contents.append({"role": "model" if turn.role == "assistant" else "user", "parts": [{"text": turn.text}]})
	var parts := [{"text": message}]
	for frame in frames:
		parts.append({"inlineData": {"mimeType": "image/png", "data": frame}})
	contents.append({"role": "user", "parts": parts})
	var generation := {"maxOutputTokens": 1024, "responseMimeType": "application/json"}
	if puzzle:
		generation.responseSchema = puzzle_schema
	return {"url": Catalog.GEMINI + "/" + model.uri_encode() + ":generateContent", "headers": headers,
		"body": {"systemInstruction": {"parts": [{"text": instruction}]}, "contents": contents,
			"generationConfig": generation}}


static func parse_reply(provider: String, body: String, puzzle := false, visual := false) -> Dictionary:
	var response: Variant = JSON.parse_string(body)
	if not response is Dictionary:
		return {"error": "応答の形式を確認できませんでした"}
	var answer := _parse_content(provider, response, puzzle, visual)
	answer.usage = parse_usage(provider, response)
	return answer


static func _parse_content(provider: String, response: Dictionary, puzzle: bool, visual: bool) -> Dictionary:
	var reply := ""
	if provider == "openrouter":
		var choices: Variant = response.get("choices")
		if choices is Array and not choices.is_empty() and choices[0] is Dictionary:
			var message: Variant = choices[0].get("message")
			if message is Dictionary and message.get("content") is String:
				reply = message.content
	elif provider == "ollama":
		var message: Variant = response.get("message")
		if message is Dictionary and message.get("content") is String:
			reply = message.content
	else:
		var candidates: Variant = response.get("candidates")
		if candidates is Array and not candidates.is_empty() and candidates[0] is Dictionary:
			var content: Variant = candidates[0].get("content")
			if content is Dictionary and content.get("parts") is Array:
				for part in content.parts:
					if part is Dictionary and not part.get("thought", false) and part.get("text") is String:
						reply += part.text
	reply = reply.strip_edges()
	if reply.is_empty():
		return {"error": "返答がありませんでした"}
	if reply.begins_with("```") and reply.ends_with("```"):
		var first_break := reply.find("\n")
		if first_break >= 0:
			reply = reply.substr(first_break + 1, reply.length() - first_break - 4).strip_edges()
	var json := JSON.new()
	var parsed := json.parse(reply) == OK and json.data is Dictionary
	if visual:
		var choice: Variant = json.data.get("choice") if parsed else null
		if choice not in VISUAL_CHOICES:
			return {"error": "A〜Dから1つ選んだ回答を受け取れませんでした"}
		return {"choice": choice, "think": json.data.think} if json.data.get("think") is String else {"choice": choice}
	if puzzle:
		var choice: Variant = json.data.get("choice") if parsed else null
		if choice not in PUZZLE_CHOICES:
			return {"error": "A〜Fから1つ選んだ回答を受け取れませんでした"}
		var reservation := {"choice": choice}
		if json.data.get("think") is String: reservation.think = json.data.think
		var hints: Variant = json.data.get("candidates")
		if hints is String and hints.length()<=16:
			hints = hints.replace(",","").replace(" ","").split("")
		if (hints is Array or hints is PackedStringArray) and hints.size()==3:
			var letters := ""
			for item in hints:
				if item in PUZZLE_CHOICES and not letters.contains(item): letters += item
			if letters.length()==3: reservation.candidates = letters
		return reservation
	if parsed:
		var say: Variant = json.data.get("say", "")
		var answer := {"say": say if say is String else "", "action": json.data.get("action")}
		if json.data.has("targets"):
			answer.targets=json.data.targets
		if json.data.has("keys"):
			answer.action=Raw.expand(json.data.get("keys"))
			answer.memo={"think":json.data.get("think"),"learned":json.data.get("learned")}
		for key in ["choice","settled"]:
			if json.data.has(key): answer[key] = json.data[key]
		if json.data.has("choice") and json.data.get("think") is String: answer.think = json.data.think
		if json.data.get("offer") is String:
			answer.offer=json.data.offer
		if json.data.get("to_partner", false) == true:
			answer.to_partner = true
		return answer
	if reply.begins_with("{") or reply.begins_with("["):
		return {"error": "返答を読み取れませんでした"}
	return {"say": reply}


static func parse_usage(provider: String, response: Dictionary) -> Dictionary:
	var usage := {}
	match provider:
		"ollama":
			_copy_counts(response, usage, {"input": "prompt_eval_count", "output": "eval_count"})
		"openrouter":
			var data: Variant = response.get("usage")
			if data is Dictionary:
				_copy_counts(data, usage, {"input": "prompt_tokens", "output": "completion_tokens", "total": "total_tokens"})
				var cost := Catalog.parse_price(data.get("cost"))
				if cost >= 0.0:
					usage.usd = cost
		"gemini":
			var data: Variant = response.get("usageMetadata")
			if data is Dictionary:
				_copy_counts(data, usage, {"input": "promptTokenCount", "output": "candidatesTokenCount",
					"thinking": "thoughtsTokenCount", "total": "totalTokenCount"})
	if not usage.has("total") and usage.has("input") and usage.has("output"):
		usage.total = usage.input + usage.output + usage.get("thinking", 0)
	return usage


static func _copy_counts(raw: Dictionary, usage: Dictionary, fields: Dictionary) -> void:
	for key in fields:
		var count: Variant = raw.get(fields[key])
		if (count is int or count is float) and is_finite(count) and count >= 0 and count <= 1000000000:
			usage[key] = int(count)


func _complete(result: int, status: int, _headers: PackedStringArray, bytes: PackedByteArray,
		slot: int, request: HTTPRequest, provider: String, context: Dictionary, prompt: String) -> void:
	if active.get(slot) != request:
		return
	active.erase(slot)
	request.queue_free()
	var answer := {}
	if result != HTTPRequest.RESULT_SUCCESS:
		answer.error = "応答がタイムアウトしました" if result == HTTPRequest.RESULT_TIMEOUT else "通信できませんでした"
	elif status == 401 or status == 403:
		answer.error = "APIキーとモデルへのアクセス権を確認してください"
	elif status == 402 or status == 429:
		answer.error = "利用枠・残高・リクエスト上限を確認してください"
	elif context.get("visual_puzzle", false) and status in [400, 404, 415, 422]:
		answer.error = "画像入力に対応するモデルを選び、モデルIDと画像形式を確認してください"
	elif status == 400 or status == 404:
		answer.error = "モデルID、利用設定、対応形式を確認してください"
	elif status < 200 or status >= 300:
		answer.error = "接続先でエラーが発生しました（HTTP %d）" % status
	else:
		answer = parse_reply(provider, bytes.get_string_from_utf8(), context.get("puzzle", false) and not context.get("explain",false) and not context.get("consult",false),
			context.get("visual_puzzle", false) and not context.get("explain",false) and not context.get("consult",false))
	if result == HTTPRequest.RESULT_SUCCESS and not answer.has("usage"):
		var response: Variant = JSON.parse_string(bytes.get_string_from_utf8())
		if response is Dictionary:
			answer.usage = parse_usage(provider, response)
	if not answer.has("error") and not context.get("conversation",false) and not context.get("puzzle",false):
		histories[slot].append({"role": "user", "text": prompt})
		histories[slot].append({"role": "assistant", "text": String(answer.get("say", "")).left(240)})
		if histories[slot].size() > 8:
			histories[slot] = histories[slot].slice(2)
	completed.emit(slot, answer, context)
