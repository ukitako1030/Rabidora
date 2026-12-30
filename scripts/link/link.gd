extends Node

const Bridge := preload("res://scripts/link/local_bridge.gd")
const Cloud := preload("res://scripts/link/cloud_partner.gd")
const Catalog := preload("res://scripts/link/model_catalog.gd")
const Settings := preload("res://scripts/link/settings.gd")
const Decisions := preload("res://scripts/link/decisions.gd")
const Actions := preload("res://scripts/link/action.gd")
const Raw := preload("res://scripts/link/unassisted.gd")
const ShardIntent := preload("res://scripts/shards/intent.gd")
const Hold := preload("res://scripts/journey/maintain.gd")
const SLOT_NAMES := ["ルナ", "アテナ"]
const PROVIDERS := ["local", "atlas", "openrouter", "gemini", "ollama", "mcp"]
const COMMANDS := Actions.COMMANDS
const DEFAULT_PORT := 47643
const TEXT_LIMIT := 240
const DEFAULT_BUDGET := 16
const MAX_BUDGET := 400
const RETRY_MS := 2500
# Paid and local models may answer back to back. Free tiers keep the old pace.
const WATCH_MS := 200
const HISTORY_LIMIT := 12
const PERSONA_LIMIT := 240
const STAGE_GUIDE_NOTICE := "呼び出し上限に達したため、内蔵ガイドで続けます"

var unassisted := "--unassisted" in OS.get_cmdline_user_args()
var raw := Raw.new()
var _watch_dialogue := preload("res://scripts/link/watch_dialogue.gd").new()
var _talk_outdated := false
var _host: Node
var _bridge := Bridge.new()
var _cloud := Cloud.new()
var talk := preload("res://scripts/link/free_talk.gd").new()
var _settings: CanvasLayer
var api_keys := preload("res://scripts/api_keys.gd").new()
var _profiles: Array[Dictionary] = [
	{"provider": "local", "model": "", "key": "", "autonomous": false, "budget": DEFAULT_BUDGET},
	{"provider": "local", "model": "", "key": "", "autonomous": false, "budget": DEFAULT_BUDGET},
]
var _owners: Array[int] = [0, 0]
var _guide: Array[bool] = [false, false]
var _stage_fallback: Array[bool] = [false, false]
var _budget_stage := ""
var _stage_used: Array[int] = [0, 0]
var _failures: Array[int] = [0, 0]
var _next_request: Array[int] = [0, 0]
var _exhausted: Array[bool] = [false, false]
var _requested_hold := [false,false]
var _auto_waiting: Array[bool] = [false, false]
var _recovery := [{}, {}]
var _recovery_stamp: Array[String] = ["", ""]
var _auto_actions := [{}, {}]
var _auto_baseline: Array[String] = ["", ""]
var _usage := [
	{"calls": 0, "tokens": 0, "token_calls": 0, "usd": 0.0, "cost_calls": 0, "cost_unknown": 0, "recent": []},
	{"calls": 0, "tokens": 0, "token_calls": 0, "usd": 0.0, "cost_calls": 0, "cost_unknown": 0, "recent": []},
]
var _pending_usage := [{}, {}, {}, {}] # Two for movement, two for watched speech.
var _queued_chat: Array[String] = ["",""]
var _paused_reply := [{},{}]
var _puzzle_requested: Array[bool] = [false, false]
var _state: Dictionary = {}
var _previous_events: Array = []
var _previous_actions := [{}, {}]
var _partner_inbox := [{}, {}]
var _partner_next := [0, 0]
var _last_game_seq := -1
var _epoch := 0
var _sequence := 0
var _port := DEFAULT_PORT
var _mcp := false


func configure(host: Node) -> void:
	_host = host
	_bridge.request_handler = _request
	_bridge.disconnect_handler = _disconnect
	_cloud.completed.connect(_cloud_reply)
	add_child(_cloud)
	add_child(talk)
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


func _exit_tree() -> void:
	_unpublish_mcp()
	_bridge.stop()


func open_settings() -> void:
	if is_open():
		return
	_observe()
	_settings = Settings.new()
	for slot in 2:
		if controlled(slot):
			_stop_actor(slot)
		if not _state.has("puzzle"):
			_cancel_cloud(slot)
		_auto_waiting[slot] = false
		_partner_inbox[slot] = {}
	add_child(_settings)
	_settings.open(self)


func close_settings() -> void:
	if not is_open():
		return
	_settings.hide()
	_settings.queue_free()
	_settings = null


func is_open() -> bool:
	return is_instance_valid(_settings)


func observing_only() -> bool:
	return unassisted and "room" in _host and is_instance_valid(_host.room) and _host.room.unassisted_watch()


func controlled(slot: int) -> bool:
	if slot < 0 or slot > 1 or not _eligible(slot) or _guide[slot]:
		return false
	if observing_only(): return true
	var provider: String = _profiles[slot].provider
	# A selected MCP partner waits for its client, even before the first join.
	return provider == "mcp" or (provider == "atlas" and _owners[slot] != 0) or Cloud.DEFAULT_MODELS.has(provider)


func puzzle_external(slot: int) -> bool:
	if slot not in [0, 1]:
		return false
	return _profiles[slot].provider in ["atlas", "mcp"] or visual_external(slot)


func visual_external(slot: int) -> bool:
	if slot not in [0, 1]:
		return false
	var profile := _profiles[slot]
	return Cloud.DEFAULT_MODELS.has(profile.provider) and profile.autonomous


func quiz_pair() -> bool:
	for i in 2:
		if _profiles[i].provider!="mcp" and not visual_external(i): return false
	return true


func mcp_quiz_pair() -> bool:
	return _mcp and quiz_pair()


func awaiting_mcp(slot: int) -> bool:
	return _profiles[slot].provider=="mcp" and not _owners[slot]


func player_status(slot:int) -> String:
	if slot in [0,1] and _profiles[slot].provider == "mcp" and _eligible(slot):
		if not _owners[slot]: return "MCP待ち"
		if observing_only() and raw.results[slot].get("status") == "running": return "操作中"
		if _eligible(1-slot) and _state.has("opportunities") and _playable(slot):
			if _state.players[slot].get("last_action", {}).get("status") == "running": return "操作中"
			if not _state.opportunities[slot].is_empty(): return "行動待ち"
			if not _state.opportunities[1-slot].is_empty() or _state.players[1-slot].get("last_action", {}).get("status") == "running":
				return "相棒待ち"
		return "MCP接続中"
	if observing_only() and slot in [0,1]:
		if _profiles[slot].provider=="local": return "未接続"
		if raw.results[slot].get("status")=="running": return "操作中"
		if _profiles[slot].provider=="atlas": return "接続中" if _owners[slot] else "接続待ち"
		if not _profiles[slot].autonomous: return "自律オフ"
	if slot in [0,1] and not talk.waiting[slot].is_empty(): return "返事を考え中"
	if slot in [0,1] and talk.active(slot) and _profiles[slot].provider=="local": return "自由会話"
	if slot not in [0,1] or not _eligible(slot) or not Cloud.DEFAULT_MODELS.has(_profiles[slot].provider): return ""
	if _cloud.busy(slot): return "考え中…"
	if _requested_hold[slot]: return "指示待ち"
	if _stage_fallback[slot]: return "内蔵ガイド"
	if _failures[slot]>=3: return "自律停止"
	if not _limit_reason(slot).is_empty(): return "上限到達"
	if not _profiles[slot].autonomous: return "会話待ち"
	if _state.get("players",[]).size()>slot and _state.players[slot].get("last_action",{}).get("status")=="running":
		return "操作中"
	return "自律"

func reply_pending(slot: int) -> bool:
	# Autonomous movement decisions must not repeatedly cancel dictation.
	if slot not in [0,1]: return false
	var pending: Dictionary = _pending_usage[slot]
	return not _queued_chat[slot].is_empty() or (pending.get("source") in ["会話","自由会話"] and not pending.get("superseded",false))

func talk_provider(i: int) -> String:
	return _profiles[i].provider

func talk_limit(i: int) -> String:
	if _profiles[i].provider=="local": return "このPCの Ollama"
	return "%s　残り %d 回" % [_profiles[i].provider,maxi(0,_profiles[i].budget-_stage_used[i])]

func toggle_talk(i: int) -> void:
	if talk.picking>=0:
		talk.close_picker()
	elif talk.active(i):
		if not talk.waiting[i].is_empty(): _cancel_cloud(i)
		talk.reset(i)
	elif _profiles[i].provider not in ["atlas", "mcp"]:
		talk.choose(i,_profiles[i])

func cancel_talk() -> void:
	talk.close_picker()
	for i in 2:
		if not talk.waiting[i].is_empty(): _cancel_cloud(i)
		talk.clear_request(i)

func take_offer(i: int) -> String:
	_observe()
	var key: String=talk.offer[i]
	if key.is_empty() or not talk.active(i) or not _eligible(i) or talk.offset[i]!=0 or not talk.notice[i].is_empty(): return ""
	talk.clear_request(i)
	if not talk.choices(_cloud_state(i)).has(key):
		talk.notice[i]="状況が変わりました。もう一度相談してください。"
		return ""
	return key

func interrupt_talk(i: int) -> void:
	if not talk.waiting[i].is_empty(): _cancel_cloud(i)
	talk.clear_request(i)

func accept_proposal(i: int, key: String) -> Dictionary:
	if observing_only(): return {}
	_observe()
	if _state.has("puzzle"): return {}
	if not _playable(i) or not talk.choices(_cloud_state(i)).has(key): return {}
	var action: Dictionary={"stay":{"cmd":"stop"},"resume":{"cmd":"guide"},"follow":{"cmd":"go_to","target":"partner"}}.get(key,{})
	if key.begins_with("task/"): action={"cmd":"task","target":key.trim_prefix("task/")}
	if action.is_empty(): return {}
	if _profiles[i].provider=="local": return _host.pilot.accept(_host.room,i,action)
	_cancel_cloud(i)
	_requested_hold[i]=key=="stay"
	_auto_waiting[i]=false
	return _submit(i,action)

func ask(i: int, line: String) -> bool:
	if observing_only() or is_open() or not talk.active(i): return false
	_observe()
	if _state.has("puzzle"): return false
	if not _eligible(i) or _state.get("cleared",false) or _state.get("broadcast",false): return false
	if _state.get("paused",false) and not ("chat" in _host and _host.chat.visible): return false
	if not _queued_chat[i].is_empty() or not _paused_reply[i].is_empty():
		talk.notice[i]="前の指示の返事があります。Esc でプレイに戻ると受け取れます。"
		return false
	if _cloud.busy(i) or not _pending_usage[i].is_empty():
		talk.notice[i]="先の返事を待っています。少し待ってから送信してください。"
		return false
	if _profiles[i].provider!="local" and not _limit_reason(i).is_empty():
		talk.notice[i]=_limit_reason(i)
		return false
	var text:=_redact(_clean_text(line))
	if text.is_empty(): return false
	talk.clear_request(i)
	talk.waiting[i]=text
	talk.offset[i]=0
	if _send_cloud(i,text,false,false,true): return true
	talk.waiting[i]=""
	talk.notice[i]="接続できませんでした。もう一度送信してください。"
	return false

func chat(slot: int, message: String) -> bool:
	if observing_only(): return false
	if slot < 0 or slot > 1 or is_open():
		return false
	_observe()
	if _state.has("puzzle"): return false
	if not _playable(slot):
		return false
	var say := _clean_text(message)
	if say.is_empty():
		return false
	var provider: String = _profiles[slot].provider
	if provider == "mcp" and _owners[slot] == 0:
		_host.report("Codex・Claude Code で%sの参加を依頼してください" % SLOT_NAMES[slot])
		return true
	if provider in ["atlas", "mcp"] and _owners[slot] != 0:
		if _publish("chat", {"player": slot, "text": _redact(say), "run": _epoch}, _owners[slot]):
			if provider == "mcp": _host.report("次に相棒が盤面を確認するときに届きます")
			return true
		_host.report("%sの外部接続で会話を購読してください" % SLOT_NAMES[slot])
		return true
	if not Cloud.DEFAULT_MODELS.has(provider):
		return false
	# Explicit pickup requests run on the game side. Still account for a
	# pending model response, but don't let stale movement replace the order.
	var shard := ShardIntent.parse(say)
	if not shard.is_empty():
		if shard=="collect" and not _state.get("memory",{}).get("found",false):
			if not _pending_usage[slot].is_empty(): _pending_usage[slot].superseded=true
			_requested_hold[slot]=false
			_auto_waiting[slot]=false
			_partner_inbox[slot]={}
			_queued_chat[slot]=""
			_paused_reply[slot]={}
		return false
	# An explicit stop pre-empts even a pending inference. It must not incur a second call.
	var order:=say.strip_edges().trim_suffix("。").trim_suffix("！")
	if order in ["記録を読んで","ヒント"] and _state.get("relay",{}).get("phase")=="memory":
		return false
	if "room" in _host and is_instance_valid(_host.room) and _host.room.has_method("role_choices") and (
			(order in ["レバーお願い","先に渡って"] and _host.room.role_choices()) or
			_host.room.support_order(slot,order) or
			(order in ["上の道で計算して","下の道で計算して","ヒント"] and _host.room.power_gate)):
		if order=="ヒント": return false
		_cancel_cloud(slot)
		_requested_hold[slot]=false
		_auto_waiting[slot]=false
		_partner_inbox[slot]={}
		_guide[slot]=_stage_fallback[slot]
		return false
	if Hold.stay_request(order) or order in ["待って","ちょっと待って","そこで待って","止まって","ストップ","そのまま動かんといて"]:
		_cancel_cloud(slot)
		_requested_hold[slot]=true
		_auto_waiting[slot]=false
		_partner_inbox[slot]={}
		_submit(slot,{"cmd":"stop"})
		_speak(slot,"ここで待ってるね。「進んで」で再開するよ。","control")
		return true
	if order in ["進んで","再開","再開して","任せる"]:
		_paused_reply[slot]={}
		if _state.players[slot].get("last_action",{}).get("cmd")=="collect_memory":
			_stop_actor(slot)
		_requested_hold[slot]=false
		_failures[slot]=0
		_exhausted[slot]=false
		_recovery[slot]={}
		_guide[slot]=_stage_fallback[slot]
		if _profiles[slot].autonomous:
			if _limit_reason(slot).is_empty(): _speak(slot,"了解、また動くね！","control")
			elif not _can_use_stage_guide(slot): _host.report(_limit_reason(slot))
			return true
	if not _limit_reason(slot).is_empty():
		_host.report("%s：%s" % [SLOT_NAMES[slot], _limit_reason(slot)])
	elif _cloud.busy(slot) or not _queued_chat[slot].is_empty() or not _paused_reply[slot].is_empty():
		if _queued_chat[slot].is_empty():
			_queued_chat[slot]=say
			_host.report("%sの返事のあとに送ります" % SLOT_NAMES[slot])
		else:
			_host.report("送信待ちの言葉があります。次の返事を待ってください")
	elif _send_cloud(slot, say, false):
		_host.report("%sは考え中…" % SLOT_NAMES[slot])
	else:
		_host.report("%sの接続を開始できませんでした" % SLOT_NAMES[slot])
	return true


func settings_state() -> Dictionary:
	var slots := []
	for slot in 2:
		var profile: Dictionary = _profiles[slot]
		var limit := _limit_reason(slot)
		var reason := limit
		if _stage_fallback[slot]:
			reason = STAGE_GUIDE_NOTICE
		elif limit.is_empty() and _failures[slot] >= 3:
			reason = "自律運転を停止中（連続失敗）"
		slots.append({"provider": profile.provider, "model": profile.model, "has_key": not profile.key.is_empty(),
			"personality": profile.get("persona", ""), "used": _stage_used[slot], "usage": _usage[slot].duplicate(true),
			"autonomous": profile.autonomous, "budget": profile.budget, "usd_limit": profile.get("usd_limit", 0.0),
			"suspended": _failures[slot] >= 3 or not limit.is_empty(),
			"reason": reason})
	return {"unassisted":unassisted, "slots": slots, "port": _port, "token": "" if _mcp else _bridge.token,
		"listening": not _mcp and _bridge.listener.is_listening(), "owners": _owners.duplicate()}


func key_info(slot: int, provider: String) -> Dictionary:
	var saved := api_keys.read("%s/%d" % [provider, slot])
	var active: bool = _profiles[slot].provider == provider
	return {"saved": _safe_key(saved.key), "error": saved.error,
		"model": saved.model if Catalog.valid_id(saved.model, provider) else "",
		"matches": active and _profiles[slot].key == saved.key}


func remember_key(slot: int) -> bool:
	var profile := _profiles[slot]
	return api_keys.save("%s/%d" % [profile.provider, slot], profile.key, profile.model)


func forget_key(slot: int, provider: String) -> bool:
	if not api_keys.forget("%s/%d" % [provider, slot]):
		return false
	if _profiles[slot].provider == provider:
		var remaining := _profiles.duplicate()
		remaining[slot] = {"provider": "local"}
		apply_settings(remaining, _bridge.listener.is_listening(), _port)
	return true


static func router_env_key() -> String:
	var key := OS.get_environment("OPENROUTER_API_KEY").strip_edges()
	return key if _safe_key(key) else ""

func _resolve_key(slot: int, provider: String, typed_key: String) -> String:
	var key := typed_key.strip_edges()
	if not key.is_empty():
		return key
	if _profiles[slot].provider == provider:
		return _profiles[slot].key
	var saved: String = api_keys.read("%s/%d" % [provider, slot]).key
	if provider=="openrouter" and saved.is_empty(): return router_env_key()
	return saved


func catalog_request(slot: int, provider: String, typed_key: String) -> Dictionary:
	var key := ""
	if provider == "gemini":
		key = _resolve_key(slot, provider, typed_key)
		if not _safe_key(key):
			return {"error": "%sのAPIキーを入力してください。" % SLOT_NAMES[slot]}
	return Catalog.request(provider, key)


func _unpublish_mcp() -> void:
	# Another running copy may have published its own session since we started.
	if _mcp and api_keys.read("mcp").key == _bridge.token:
		api_keys.forget("mcp")


func _configure_bridge(mcp: bool, enable_atlas: bool, port: int) -> String:
	if not mcp and not enable_atlas:
		_unpublish_mcp()
		_bridge.stop()
		_mcp = false
		return ""
	var replace := not _bridge.listener.is_listening() or mcp != _mcp or (not mcp and _bridge.port != port)
	var next := _bridge
	if replace:
		next = Bridge.new()
		if next.start(0 if mcp else port) != OK:
			return "MCP の接続を開始できません。もう一度お試しください。" if mcp else "ポート%dで待ち受けを開始できません。別のポートを指定してください。" % port
		next.request_handler = _request
		next.disconnect_handler = _disconnect
	# Only the game's random loopback secret is shared with the stdio server.
	if mcp and not api_keys.save("mcp", next.token, str(next.port)):
		if replace: next.stop()
		return "MCP の準備に失敗しました。Windows 資格情報マネージャーと RabidoraKeys.exe を確認してください。"
	if replace:
		_unpublish_mcp()
		_bridge.stop()
		_bridge = next
	_mcp = mcp
	return ""


func apply_settings(slots: Array, enable_atlas: bool, port: int, without_help := unassisted) -> String:
	if slots.size() != 2 or port < 1024 or port > 65535:
		return "ポートは1024〜65535で指定してください。"
	var resulting: Array[Dictionary] = []
	for slot in 2:
		var entry: Dictionary = slots[slot]
		var provider: String = entry.provider
		if provider not in PROVIDERS:
			return "接続先を選択してください。"
		var profile := {"provider": provider, "model": "", "key": "",
			"autonomous": false, "budget": DEFAULT_BUDGET, "persona": "", "usd_limit": 0.0}
		if Cloud.DEFAULT_MODELS.has(provider):
			var model: String = String(entry.get("model", "")).strip_edges()
			if model.is_empty():
				model = Cloud.DEFAULT_MODELS[provider]
			if model.is_empty():
				return "%sのOllamaモデルを選択するか、名前を入力してください。" % SLOT_NAMES[slot]
			if not Catalog.valid_id(model, provider):
				return "%sのモデルIDに使用できない文字があります。" % SLOT_NAMES[slot]
			if provider != "ollama":
				var key := _resolve_key(slot, provider, entry.get("key", ""))
				if not _safe_key(key):
					return "%sのAPIキーを確認してください。" % SLOT_NAMES[slot]
				profile.key = key
			profile.model = model
			profile.persona = _clean_text(entry.get("persona", "")).left(PERSONA_LIMIT)
			profile.autonomous = entry.get("autonomous", false)
			profile.budget = clampi(int(entry.get("budget", DEFAULT_BUDGET)), 1, MAX_BUDGET)
			if provider == "openrouter":
				profile.usd_limit = clampf(Catalog.parse_price(entry.get("usd_limit", 0.0)), 0.0, 100.0)
		resulting.append(profile)
	var mcp := resulting.any(func(p): return p.provider == "mcp")
	if mcp and resulting.any(func(p): return p.provider == "atlas"):
		return "MCP と ATLAS は同時に使えません。もう一人の接続先を変更してください。"
	var bridge_error := _configure_bridge(mcp, enable_atlas, port)
	if not bridge_error.is_empty(): return bridge_error
	_port = port
	var switching: bool = unassisted != without_help and "room" in _host and is_instance_valid(_host.room) and _host.room.mode==3
	if unassisted != without_help or _profiles != resulting:
		_watch_dialogue.reset()
		raw.forget()
	unassisted = without_help
	if switching:
		_host.room.message_left = 0
		_host.room.hud.reply_left = 0
		_host.room.hud.toast_time = 0
		raw.reset()
		if "pilot" in _host: _host.pilot.clear()
		if "local_order" in _host: _host.local_order.fill(-1)
	for slot in 2:
		_requested_hold[slot]=false
		if not switching and _profiles[slot] == resulting[slot]:
			_failures[slot] = 0
			_recovery[slot] = {}
			_auto_actions[slot] = {}
			continue
		if controlled(slot):
			_stop_actor(slot)
		_owners[slot] = 0
		_guide[slot] = false
		_stage_fallback[slot] = false
		_cancel_cloud(slot, true)
		talk.reset(slot)
		if _profiles[slot].provider != resulting[slot].provider or _profiles[slot].key != resulting[slot].key:
			_stage_used[slot] = 0
		_failures[slot] = 0
		_exhausted[slot] = false
		_auto_waiting[slot] = false
		_auto_actions[slot] = {}
		_recovery[slot] = {}
		_partner_inbox[slot] = {}
	_profiles = resulting
	var active := _bridge.listener.is_listening()
	for profile in _profiles:
		active = active or Cloud.DEFAULT_MODELS.has(profile.provider)
	set_process(active)
	if active:
		_observe()
	else:
		_state.clear()
		_previous_events.clear()
	return ""


func prepare_broadcast(port: int, token: String) -> String:
	if token.length()!=48 or not token.is_valid_hex_number(false):
		return "ATLAS連携ランチャーから起動してください"
	var problem := apply_settings([{"provider":"atlas"},{"provider":"atlas"}],true,port)
	if problem.is_empty():
		_bridge.token = token
	return problem

func stop_connections() -> void:
	cancel_talk()
	for i in 2: talk.reset(i)
	apply_settings([{"provider": "local"}, {"provider": "local"}], false, _port)


func _process(delta: float) -> void:
	_observe()
	_bridge.tick()
	if not is_open():
		if observing_only() and not _state.has("puzzle") and _playable(0) and not _state.get("on_hold",false):
			raw.watch(_host.room,delta)
			_watch_dialogue.clock = raw.clock
			_talk_turn()
		for slot in 2:
			if not _paused_reply[slot].is_empty():
				if _playable(slot):
					var reply: Dictionary = _paused_reply[slot]
					_paused_reply[slot]={}
					_apply_reply(slot,reply.answer,reply.context)
				continue
			if _state.has("puzzle"):
				_puzzle_turn(slot)
				continue
			if not _queued_chat[slot].is_empty():
				if _playable(slot) and not _cloud.busy(slot):
					var prompt := _queued_chat[slot]
					_queued_chat[slot]=""
					chat(slot,prompt)
				continue
			if observing_only() or not _partner_turn(slot):
				_autonomous_turn(slot)


func _observe() -> void:
	var current: Dictionary = _host.snapshot()
	var new_run: bool = current.get("run_id") != _state.get("run_id") or current.has("puzzle") != _state.has("puzzle")
	var changed: bool = current.get("stage") != _state.get("stage") or new_run
	if new_run:
		_puzzle_requested.fill(false)
	changed = changed or current.get("unassisted",false) != _state.get("unassisted",false)
	if not current.has("run_id"):
		changed = changed or float(current.get("elapsed", 0)) + 0.05 < float(_state.get("elapsed", 0))
	if current.has("stage"):
		var journey: Dictionary = current.get("journey", {})
		# Practice numbering starts at 1 again in EX, relay and foundry.
		var stage_key := "practice:%s:%d" % [current.get("chapter","story"),current.stage]
		if journey.has("level"): stage_key = "story:%d" % journey.level
		# A full set is one stage. Keep retries, explanations and refreshes inside its cap.
		if current.has("puzzle"):
			stage_key = "puzzle:%s:%d" % [stage_key,int(current.get("puzzle_session",0))]
		if stage_key != _budget_stage:
			_budget_stage = stage_key
			_stage_used.fill(0)
			_exhausted.fill(false)
			changed = true
	if changed:
		var continuing: bool = current.get("unassisted",false) and _state.get("unassisted",false) \
			and current.has("journey") and _state.has("journey")
		_watch_dialogue.reset(continuing)
		raw.reset()
		if not continuing: raw.forget()
		elif _state.get("cleared",false): raw.crossed()
		_epoch += 1
		_previous_events.clear()
		_last_game_seq = -1
		for slot in 2:
			_guide[slot] = false
			_stage_fallback[slot] = false
			_requested_hold[slot]=false
			_failures[slot]=0
			_auto_waiting[slot] = false
			_auto_actions[slot] = {}
			_recovery[slot] = {}
			_previous_actions[slot] = {}
			_partner_inbox[slot] = {}
			_cancel_cloud(slot, true)
		if _bridge.listener.is_listening():
			_publish("stage_changed", {"stage": current.get("stage"), "run": _epoch})
	_state = current
	if current.has("puzzle") or observing_only() or not _bridge.listener.is_listening():
		return
	var players: Array = current.get("players", [])
	for slot in mini(2, players.size()):
		var result: Dictionary = players[slot].get("last_action", {})
		if result != _previous_actions[slot]:
			_previous_actions[slot] = result.duplicate(true)
			if result.get("status", "idle") != "idle":
				_publish("action", {"player":slot, "run":_epoch, "result":result})
	var events: Array = current.get("events", [])
	if not events.is_empty() and events[-1] is Dictionary and events[-1].has("seq"):
		if int(events[-1].seq) <= _last_game_seq:
			return
		for event in events:
			if event is Dictionary and int(event.get("seq", -1)) > _last_game_seq:
				_last_game_seq = int(event.seq)
				_publish("game", {"run": _epoch, "data": event})
		return
	# Retain the shared suffix/prefix when the host drops old items from its event log.
	var overlap := mini(events.size(), _previous_events.size())
	while overlap > 0 and _previous_events.slice(-overlap) != events.slice(0, overlap):
		overlap -= 1
	for i in range(overlap, events.size()):
		if events[i] is Dictionary:
			_publish("game", {"run": _epoch, "data": events[i]})
	_previous_events = events.duplicate(true)


func _request(peer: int, message: Dictionary) -> Dictionary:
	match message.get("op"):
		"session":
			if not _host.has_method("session_command") or _owners[0]!=peer or _owners[1]!=peer:
				return {"ok":false,"error":"not_owner"}
			if message.get("run")!=_epoch:
				return {"ok":false,"error":"stale_run"}
			if not message.get("action") is String or is_open():
				return {"ok":false,"error":"not_playable"}
			return _host.session_command(message.action)
		"ping":
			return {"ok": true}
		"state":
			var slots := []
			for slot in 2:
				slots.append({"player": slot, "provider": _profiles[slot].provider,
					"eligible": _eligible(slot), "claimed": _owners[slot] != 0,
					"owned": _owners[slot] == peer, "guided": _guide[slot]})
			var visible := _for_player(-1) if _state.has("puzzle") or observing_only() else _state
			if message.has("player"):
				var requested: Variant = message.player
				if not (requested is int or requested is float) or (requested != 0 and requested != 1):
					return {"ok":false,"error":"invalid_player"}
				if _owners[int(requested)] != peer:
					return {"ok":false,"error":"not_owner"}
				visible = _for_player(int(requested))
			if _mcp and visible.has("dialogue"):
				visible = visible.duplicate()
				visible.dialogue = visible.dialogue.duplicate(true)
				for line in visible.dialogue:
					line.text = _redact(line.text)
			return {"ok": true, "run": _epoch, "state": visible, "slots": slots, "modal": is_open()}
		"claim", "release", "act", "speak", "puzzle_frame":
			return _player_request(peer, message)
	return {"ok": false, "error": "unknown_operation"}


func _player_request(peer: int, message: Dictionary) -> Dictionary:
	var number: Variant = message.get("player")
	if not (number is int or number is float) or (number != 0 and number != 1):
		return {"ok": false, "error": "invalid_player"}
	var slot := int(number)
	var operation: String = message.op
	if operation == "release":
		if _owners[slot] != peer:
			return {"ok": false, "error": "not_owner"}
		_release(slot)
		return {"ok": true}
	if is_open():
		return {"ok": false, "error": "settings_open"}
	if operation == "claim":
		if _profiles[slot].provider not in ["atlas", "mcp"] or not _eligible(slot):
			return {"ok": false, "error": "slot_unavailable"}
		if _mcp and _owners[1-slot] == peer:
			return {"ok": false, "error": "already_joined"}
		if _owners[slot] != 0 and _owners[slot] != peer:
			return {"ok": false, "error": "slot_claimed"}
		if _owners[slot] != peer:
			_owners[slot] = peer
			_guide[slot] = false
			_stop_actor(slot)
		return {"ok": true}
	if _owners[slot] != peer:
		return {"ok": false, "error": "not_owner"}
	if operation=="puzzle_frame":
		if message.get("run")!=_epoch: return {"ok":false,"error":"stale_run"}
		return _puzzle_frame(slot,message)
	if operation=="act" and _mcp_consulting(slot) and _state.puzzle.phase!="play":
		return {"ok":false,"error":"puzzle_result"}
	if not _playable(slot):
		return {"ok": false, "error": "not_playable"}
	if (observing_only() or _state.has("puzzle") or message.has("run")) and message.get("run") != _epoch:
		return {"ok": false, "error": "stale_run"}
	if operation == "act":
		if _mcp_consulting(slot):
			var action: Variant = message.get("action")
			if not action is Dictionary: return {"ok":false,"error":"invalid_action"}
			if Cloud.is_visual_puzzle(_state.puzzle) and _state.puzzle.frames.is_empty():
				return {"ok":false,"error":"frames_pending"}
			if action.get("cmd")=="consult":
				var words := _redact(_clean_text(action.get("say")))
				return _host.puzzle.mcp_consult(slot,action,words)
			if action.get("cmd")!="reserve" or action.has("say"):
				return {"ok":false,"error":"invalid_action"}
			if action.get("choice") not in _host.puzzle.choices():
				return {"ok":false,"error":"invalid_choice"}
		elif Cloud.is_visual_puzzle(_state.get("puzzle", {})):
			return {"ok": false, "error": "visual_puzzle_unsupported"}
		return _submit(slot, message.get("action"))
	if _state.has("puzzle"):
		return {"ok": false, "error": "not_playable"}
	var say := _clean_text(message.get("text"))
	if say.is_empty():
		return {"ok": false, "error": "invalid_text"}
	_speak(slot, say, _profiles[slot].provider)
	if not _mcp and not observing_only() and message.get("to_partner", false) == true:
		_relay(slot, say)
	return {"ok": true}


func _disconnect(peer: int) -> void:
	for slot in 2:
		if _owners[slot] == peer:
			_release(slot)


func _release(slot: int) -> void:
	if _host.has_method("broadcast_lost"):
		_host.broadcast_lost()
	if not _guide[slot]:
		_stop_actor(slot)
	_owners[slot] = 0
	_guide[slot] = false


func _stop_actor(slot: int) -> void:
	raw.stop(slot)
	if _state.has("puzzle") or observing_only(): return
	if is_instance_valid(_host) and _host.is_inside_tree() and _eligible(slot):
		_host.submit(slot, {"cmd": "stop"})


func _eligible(slot: int) -> bool:
	var players: Array = _state.get("players", [])
	return slot < players.size() and players[slot] is Dictionary and players[slot].get("auto", false)


func _playable(slot: int) -> bool:
	if _state.has("puzzle") and (_state.get("on_hold", false) or _state.puzzle.phase != "play"):
		return false
	return _eligible(slot) and not _state.get("paused", false) and not _state.get("cleared", false)


func _submit(slot: int, input: Variant) -> Dictionary:
	if _state.has("puzzle"):
		var visual := Cloud.is_visual_puzzle(_state.puzzle)
		var choices := Cloud.VISUAL_CHOICES if visual else Cloud.PUZZLE_CHOICES
		if not input is Dictionary or input.get("cmd") != "reserve" or input.get("choice") not in choices:
			return {"ok": false, "error": "invalid_action"}
		var reservation := {"cmd": "reserve", "choice": input.choice}
		if not visual:
			reservation.candidates = input.get("candidates", "")
		var accepted: bool = _host.submit(slot, reservation).get("ok", false)
		return {"ok": true} if accepted else {"ok": false, "error": "not_playable"}
	if observing_only(): return raw.submit(slot,input)
	var action := clean_action(input)
	if action.is_empty():
		if "pilot" in _host and _host.pilot.has_method("reject"):
			return _host.pilot.reject(slot, "invalid_action")
		return {"ok": false, "error": "invalid_action"}
	var result: Dictionary = _host.submit(slot, action)
	if result.get("ok", false):
		_guide[slot] = action.cmd == "guide"
		_stage_fallback[slot] = false
	return result


func _speak(slot: int, say: String, source: String) -> void:
	if _state.has("puzzle"): return
	if observing_only():
		raw.hear(slot,say)
		_watch_dialogue.hear(slot,say)
	_host.speak(slot, say)
	_publish("speech", {"player": slot, "text": say, "source": source})


func _relay(from: int, say: String) -> bool:
	var slot := 1 - from
	var now := Time.get_ticks_msec()
	if not _playable(slot) or is_open() or now < _partner_next[slot]:
		return false
	if _profiles[slot].provider in ["atlas", "mcp"] and _owners[slot] != 0:
		if not _publish("chat", {"player":slot, "speaker":from, "text":say, "source":"partner"}, _owners[slot]):
			return false
	elif Cloud.DEFAULT_MODELS.has(_profiles[slot].provider) and _limit_reason(slot).is_empty():
		_partner_inbox[slot] = {"speaker":from, "text":say, "expires":now + 30000}
	else:
		return false
	_partner_next[slot] = now + RETRY_MS
	return true


func _partner_turn(slot: int) -> bool:
	var inbox: Dictionary = _partner_inbox[slot]
	if inbox.is_empty() or _requested_hold[slot]:
		return false
	var now := Time.get_ticks_msec()
	if now > inbox.expires or not _limit_reason(slot).is_empty():
		_partner_inbox[slot] = {}
		return false
	if (_playable(slot) and not _cloud.busy(slot) and now >= _next_request[slot]
			and _state.players[slot].get("last_action", {}).get("status") != "running"):
		_partner_inbox[slot] = {}
		_send_cloud(slot, "%sからの相談。必要なら短く答え、話された操作だけを行ってください。\n%s" % [SLOT_NAMES[inbox.speaker], inbox.text], false, true)
	return true


func _mcp_consulting(slot: int) -> bool:
	return slot in [0,1] and _profiles[slot].provider=="mcp" and _state.has("puzzle") and _consulting() and _host.puzzle.require_agreement


# Keep images out of state polling. One base64 chunk fits in the local bridge's output buffer.
func _puzzle_frame(slot: int, message: Dictionary) -> Dictionary:
	const CHUNK := 160000
	var unavailable := {"ok":false,"error":"frame_unavailable"}
	if not _mcp_consulting(slot) or not Cloud.is_visual_puzzle(_state.puzzle): return unavailable
	var frames: Array = _state.puzzle.frames
	var index: Variant = message.get("index")
	var offset: Variant = message.get("offset")
	if not (index is int or index is float) or not (offset is int or offset is float): return unavailable
	if index<0 or index>=frames.size() or index!=int(index): return unavailable
	var frame: String = frames[int(index)]
	if offset<0 or offset>=frame.length() or offset!=int(offset) or int(offset)%CHUNK!=0: return unavailable
	return {"ok":true,"data":frame.substr(int(offset),CHUNK),"total":frame.length()}


# Solution data never enters the shared snapshot, event stream or partner view.
func _for_player(slot: int) -> Dictionary:
	if _state.has("puzzle"):
		var board: Dictionary = _state.puzzle
		if _mcp_consulting(slot):
			var personal := _state.duplicate()
			var view := board.duplicate()
			view.erase("frames")
			view.ready = _host.puzzle.ready.duplicate()
			view.number = _host.course_index+1
			view.total = _host.course.size()
			view.topic = _host.Course.TITLES[_host.course[_host.course_index]]
			view.consult = _host.puzzle.mcp_consult_view(slot)
			if Cloud.is_visual_puzzle(board):
				view.frame_count = board.frames.size()
				if not view.frame_count and view.phase=="play":
					view.consult.next = "wait"
					if _host.puzzle.errors[slot]: view.frame_error = "画像を取得できません。観戦者がS長押しでスキップできます。"
			personal.puzzle = view
			return personal
		if not Cloud.is_visual_puzzle(board) and board.get("kind")!="quiz":
			return _state
		# Unclaimed sockets and ATLAS never receive the image payload.
		var visible := _state.duplicate()
		visible.puzzle = {"kind": board.kind, "phase": board.phase, "ready": board.ready,
			"visual_supported": false}
		return visible
	if observing_only():
		var visible := raw.view(_host.room,_state,slot)
		# Transport metadata stays outside the model observation.
		for key in ["broadcast","on_hold","paused","room","journey"]:
			if _state.has(key): visible[key] = _state[key]
		return visible
	if not _state.has("relay") or not "room" in _host or not is_instance_valid(_host.room) or not _host.room.has_method("private_signal"):
		return _state
	var packet: Array = _host.room.private_signal(slot)
	if packet.is_empty():
		return _state
	var personal := _state.duplicate()
	personal.relay = _state.relay.duplicate()
	personal.relay.code = packet
	return personal

func _cloud_state(slot: int) -> Dictionary:
	if _state.has("puzzle"):
		return {"puzzle":_state.puzzle,"consult":_host.puzzle.consult_view(slot)} if _consulting() else {"puzzle":_state.puzzle}
	if observing_only():
		return raw.sight(raw.view(_host.room,_state,slot),slot)
	var context := {}
	var view := _for_player(slot)
	for key in ["stage","section","room","chapter","label","title","players","elapsed","objective","goal_condition","machinery","platforms","devices","hazards","memory","flags","feed","bridge","luna_across","door","goal","relay","journey","wind","crossing"]:
		if view.has(key):
			context[key] = view[key]
	var opportunities: Array = view.get("opportunities", [])
	if slot < opportunities.size() and opportunities[slot] is Array:
		context.choices = opportunities[slot]
	if not _recovery[slot].is_empty():
		context.recovery = _recovery[slot]
	var recent: Array = _state.get("dialogue", [])
	var dialogue := []
	for index in range(maxi(0, recent.size() - 8), recent.size()):
		var line: Variant = recent[index]
		if line is Dictionary and line.has("actor"):
			var say := _redact(_clean_text(line.get("text")))
			if not say.is_empty():
				dialogue.append({"actor": line.actor, "text": say})
	context.dialogue = dialogue
	return context


func explain_puzzle(slot: int, choice: String) -> String:
	_observe()
	if not visual_external(slot) or not _state.has("puzzle") or not _eligible(slot) or _state.get("on_hold",false) or _cloud.busy(slot):
		return "相棒と通信できません。接続を確認してください"
	var limit := _limit_reason(slot)
	if limit: return limit
	if not _send_cloud(slot,"",true,false,false,choice): return "通信を開始できませんでした"
	return ""

func _send_cloud(slot: int, prompt: String, autonomous: bool, relay := false, conversation := false, explain_choice := "") -> bool:
	_next_request[slot] = Time.get_ticks_msec() + (WATCH_MS if observing_only() and _rapid(slot) else RETRY_MS)
	# Charge the stage budget before scheduling so even immediate network failures are bounded.
	var local_talk: bool = conversation and _profiles[slot].provider=="local"
	if not local_talk: _stage_used[slot] += 1
	_usage[slot].calls += 1
	var request_id: int = _usage[slot].calls
	var configuration: Dictionary = _profiles[slot].duplicate()
	if local_talk:
		configuration.provider="ollama"
		configuration.model=talk.models[slot]
	configuration.persona = _redact(configuration.get("persona", ""))
	var source := "自由会話" if conversation else "自律" if autonomous else "伝言" if relay else "会話"
	var puzzle := _state.has("puzzle")
	var consult: bool = puzzle and _consulting() and _host.puzzle.speaker()==slot
	if puzzle: source = "解説" if explain_choice else "相談" if consult else "謎解き"
	_pending_usage[slot] = {"id": request_id, "provider": configuration.provider, "model": configuration.model,
		"source": source, "time": Time.get_time_string_from_system()}
	var may_relay: bool = autonomous or (not relay and ("伝えて" in prompt or "頼んで" in prompt
		or "声をかけて" in prompt or "相談して" in prompt or "話しかけて" in prompt))
	var board := _cloud_state(slot)
	if explain_choice: board.explain_choice = explain_choice
	var decision := {}
	if observing_only():
		configuration.persona = ""
		prompt = ""
	elif conversation:
		board={"conversation":talk.context(slot,board)}
	elif autonomous and board.has("choices") and _state.has("room"):
		decision=Decisions.turn(board,slot)
		board.decision=decision
	if _cloud.send(slot, configuration, _redact(prompt), board, {"epoch": _epoch, "decision":decision, "turn":raw.turn[slot], "round_key":_round_key(board),
			"id": request_id, "autonomous": autonomous, "may_relay": may_relay,"conversation":conversation,"puzzle":puzzle,"consult":consult,
			"explain":not explain_choice.is_empty(),"visual_puzzle": Cloud.is_visual_puzzle(board.get("puzzle", {}))}):
		return true
	_finish_usage(slot, request_id, {}, "開始失敗", false)
	return false


func _consulting() -> bool:
	return "puzzle" in _host and _host.puzzle!=null and _host.puzzle.consult

func _puzzle_turn(slot: int) -> void:
	if not visual_external(slot) or not _playable(slot):
		return
	if _consulting() and _host.puzzle.speaker()==slot:
		if _cloud.busy(slot) or not _pending_usage[slot].is_empty(): return
		if not _limit_reason(slot).is_empty() or not _send_cloud(slot,"",true): _host.puzzle.miss(slot)
		return
	if _puzzle_requested[slot] or _state.puzzle.ready[slot] or _cloud.busy(slot) or Time.get_ticks_msec() < _next_request[slot]:
		return
	if Cloud.is_visual_puzzle(_state.puzzle) and _state.puzzle.get("frames", []).is_empty():
		return
	_puzzle_requested[slot] = true
	var limit := _limit_reason(slot)
	if not limit.is_empty():
		_host.puzzle_error(slot, limit)
	elif not _send_cloud(slot, "", true):
		_host.puzzle_error(slot, "接続を開始できませんでした")


func _autonomous_turn(slot: int) -> void:
	if not _profiles[slot].autonomous or _requested_hold[slot] or _guide[slot] or not _playable(slot):
		return
	if _exhausted[slot] or _cloud.busy(slot) or not _pending_usage[slot].is_empty():
		return
	var last: Dictionary = _state.players[slot].get("last_action", {})
	var status: String = last.get("status", "idle")
	if observing_only():
		# Think during the tail of the current input, never while falling.
		if not raw.can_think(slot,_host.room.players[slot]): return
	elif status == "running":
		return
	var limit := _limit_reason(slot)
	if not limit.is_empty():
		if _can_use_stage_guide(slot) and _submit(slot, {"cmd": "guide"}).get("ok", false):
			_stage_fallback[slot] = true
			_host.report("%s：%s" % [SLOT_NAMES[slot], STAGE_GUIDE_NOTICE])
		else:
			_exhausted[slot] = true
			_host.report("%s：%s" % [SLOT_NAMES[slot], limit])
		return
	if _failures[slot] >= 3 or Time.get_ticks_msec() < _next_request[slot]:
		return
	if observing_only():
		if raw.frames_left(slot) > 0 and _cloud_state(slot).is_empty(): return
		if not _send_cloud(slot,"",true): _auto_failed(slot)
		return
	if _auto_waiting[slot]:
		_auto_waiting[slot] = false
		if status == "failed":
			_auto_failed(slot, "前の操作が失敗しました。足場、変身条件、相棒の位置を確認し、別の操作を選んでください。", _auto_actions[slot])
			if _failures[slot] >= 3:
				return
		elif status == "done" and _auto_baseline[slot] == _progress_stamp(slot) and _auto_actions[slot].get("cmd") in ["task", "go_to", "move_to", "jump_to", "fly_to", "use_device"]:
			_auto_failed(slot, "操作は終了しましたが、位置や仕掛けの状態に変化がありません。別の目標を選んでください。", _auto_actions[slot])
			if _failures[slot] >= 3:
				return
		else:
			_failures[slot] = 0
			_recovery[slot] = {}
	if not Decisions.ready(_state,slot): return
	if not _send_cloud(slot, "自律運転中です。直前の動作結果と盤面を見て、クリアに近づく次の一手を選んでください。", true):
		_auto_failed(slot)


func _auto_failed(slot: int, reason := "", previous := {}) -> void:
	if not reason.is_empty():
		_recovery[slot] = {"reason": reason, "previous_action": previous}
		_recovery_stamp[slot] = _progress_stamp(slot)
	_failures[slot] += 1
	if _failures[slot] == 3:
		_host.report("%sの自律運転を停止しました。接続設定を確認してください" % SLOT_NAMES[slot])


func _round_key(board: Dictionary) -> Array:
	if not board.has("relay"): return []
	var channel: Dictionary = board.relay
	return [channel.get("phase"),channel.get("round"),channel.get("reader"),channel.get("progress")]

func _rapid(slot: int) -> bool:
	var profile := _profiles[slot]
	return profile.provider == "ollama" or (profile.provider == "openrouter"
		and profile.model != "openrouter/free" and not profile.model.ends_with(":free"))

func _can_talk(slot: int) -> bool:
	return (Cloud.DEFAULT_MODELS.has(_profiles[slot].provider) and _profiles[slot].autonomous and _playable(slot)
		and not _requested_hold[slot] and _failures[slot] < 3 and _limit_reason(slot).is_empty())

# One line at a time. The players keep moving while the words are chosen.
func _talk_turn() -> void:
	if not _pending_usage[2].is_empty() or not _pending_usage[3].is_empty(): return
	var display := [[],[]]
	if _state.has("relay") and _host.room.has_method("private_signal"):
		for i in 2: display[i] = _host.room.private_signal(i)
	var slot: int = _watch_dialogue.due([_can_talk(0),_can_talk(1)],raw,display)
	if slot < 0: return
	var talk: Dictionary = _watch_dialogue.context(slot,_host.room,raw,Raw.Rules.for_room(_host.room),display[slot])
	if not _rapid(slot): _next_request[slot] = maxi(_next_request[slot],Time.get_ticks_msec()+RETRY_MS)
	_stage_used[slot] += 1
	_usage[slot].calls += 1
	var id: int = _usage[slot].calls
	_pending_usage[slot+2] = {"id":id, "provider":_profiles[slot].provider, "model":_profiles[slot].model,
		"source":"掛け合い", "time":Time.get_time_string_from_system()}
	var configuration := _profiles[slot].duplicate()
	configuration.persona = ""
	if not _cloud.send(slot+2,configuration,"",{"unassisted":true,"watch_talk":talk},
			{"epoch":_epoch, "id":id, "conversation":true, "watch_talk":true, "display":display[slot], "facts":raw.changed_at()}):
		_finish_usage(slot+2,id,{},"開始失敗",false)
		_watch_dialogue.pass_turn(slot)

func _talk_reply(slot: int, answer: Dictionary, context: Dictionary) -> void:
	if context.id != _pending_usage[slot+2].get("id",-1): return
	_finish_usage(slot+2,context.id,answer.get("usage",{}),"通信・応答エラー" if answer.has("error") else "応答あり")
	_observe()
	if context.epoch != _epoch or not observing_only() or _state.has("puzzle") or is_open() or not _playable(slot): return
	var say := _redact(_clean_text(answer.get("say")))
	if answer.has("error") or say.is_empty():
		_watch_dialogue.pass_turn(slot)
		return
	# A door may have opened while the words were chosen. Look again, once.
	if raw.changed_at() > context.get("facts",-1.0) and context.display.is_empty() and not _talk_outdated:
		_talk_outdated = true
		return
	_talk_outdated = false
	if not context.display.is_empty(): _watch_dialogue.told(slot,context.display)
	_speak(slot,say,_profiles[slot].provider)

func _cloud_reply(slot: int, answer: Dictionary, context: Dictionary) -> void:
	if slot >= 2:
		_talk_reply(slot-2,answer,context)
		return
	var request_id: int = context.get("id", -1)
	if request_id != _pending_usage[slot].get("id", -2):
		return
	var superseded: bool = _pending_usage[slot].get("superseded",false)
	var manual: bool = _pending_usage[slot].get("source")=="会話"
	_finish_usage(slot, request_id, answer.get("usage", {}), "通信・応答エラー" if answer.has("error") else "応答あり")
	_observe()
	if superseded or context.epoch != _epoch:
		return
	if context.get("puzzle", false):
		if context.get("explain",false):
			_apply_reply(slot,answer,context)
			return
		if _state.puzzle.phase != "play":
			return
		if is_open() or _state.get("paused", false) or _state.get("on_hold", false):
			_paused_reply[slot] = {"answer": answer, "context": context}
		else:
			_apply_reply(slot, answer, context)
		return
	if context.get("conversation",false):
		if talk.active(slot) and _eligible(slot) and not _state.get("cleared",false) and not talk.waiting[slot].is_empty():
			talk.complete(slot,answer,_redact(_clean_text(answer.get("say"))),talk.choices(_cloud_state(slot)))
		else: talk.clear_request(slot)
		return
	# Opening the input field pauses the room. Keep a manual reply until the
	# field closes, without holding the usage ledger or repeating the request.
	if manual and "chat" in _host and _host.chat.visible and _eligible(slot):
		_paused_reply[slot]={"answer":answer,"context":context}
		return
	_apply_reply(slot,answer,context)


func _apply_reply(slot: int, answer: Dictionary, context: Dictionary) -> void:
	if context.get("puzzle", false):
		if context.epoch == _epoch and context.get("explain",false):
			_host.puzzle_explained(slot,_redact(_clean_text(answer.get("say"))),answer.get("error",""))
			return
		if context.get("consult",false):
			if context.epoch != _epoch: return
			if answer.has("error"): _host.puzzle.miss(slot)
			else: _host.puzzle.hear(slot,_redact(_clean_text(answer.get("say"))),answer)
			return
		if context.epoch == _epoch and not _state.puzzle.ready[slot]:
			if answer.has("error"):
				_host.puzzle_error(slot, answer.error)
			elif not _submit(slot, {"cmd": "reserve", "choice": answer.get("choice"), "candidates":answer.get("candidates","")}).ok:
				_host.puzzle_error(slot, "回答を予約できませんでした")
			elif answer.get("think") is String: _host.puzzle.thoughts[slot] = answer.think
		return
	if is_open() or not _playable(slot):
		_host.report("%sへの指示はプレイを再開してから送り直してください" % SLOT_NAMES[slot])
		return
	if observing_only():
		if answer.has("error"):
			_auto_failed(slot)
			_next_request[slot] = Time.get_ticks_msec() + RETRY_MS
			_host.report("%s：%s" % [SLOT_NAMES[slot], answer.error])
			return
		# A fall moved the player since this plan was made. Think again instead.
		if context.get("turn",raw.turn[slot]) != raw.turn[slot]: return
		if not raw.follow(slot,answer.get("action")).ok:
			_auto_failed(slot)
			_next_request[slot] = Time.get_ticks_msec() + RETRY_MS
			_host.report("%sの入力形式を確認してください" % SLOT_NAMES[slot])
			return
		raw.remember(slot,answer.get("memo"))
		_failures[slot] = 0
		return
	if context.get("round_key",[]) != _round_key(_state):
		if not context.autonomous: _host.report("信号が切り替わったよ。もう一度話しかけてね")
		return
	var decision:Dictionary=context.get("decision",{})
	if not decision.is_empty():
		# A partner may have opened the door or taken the target during inference.
		if not Decisions.ready(_state,slot): return
		if decision.size>0 and answer.get("targets") is Array and answer.targets.any(func(id): return not _state.opportunities[slot].any(func(choice): return choice.target==id)):
			return
		answer=Decisions.convert(answer,decision)
	if answer.has("error"):
		if context.autonomous:
			_auto_failed(slot)
		_host.report("%s：%s" % [SLOT_NAMES[slot], answer.error])
		return
	var say := _redact(_clean_text(answer.get("say")))
	var relayed := false
	if not say.is_empty():
		_speak(slot, say, _profiles[slot].provider)
		if answer.get("to_partner", false) == true and context.get("may_relay", false):
			relayed = _relay(slot, say)
	if answer.get("action") != null:
		var action := clean_action(answer.action)
		if (context.autonomous and not action.is_empty() and _recovery[slot].get("previous_action") == action
				and _recovery_stamp[slot] == _progress_stamp(slot)):
			_auto_failed(slot, "直前と同じ失敗操作を返しました。別の目標を選んでください。", action)
			return
		var baseline := _progress_stamp(slot) if context.autonomous else ""
		var result := _submit(slot, answer.action)
		if not result.get("ok", false):
			if context.autonomous:
				_auto_failed(slot, "受付エラー %s。現在使える候補から別の操作を選んでください。" % result.get("error", "invalid_action"), action)
			_host.report("%sはその場で指示を受け付けられませんでした (%s)" % [SLOT_NAMES[slot], result.get("error", "invalid_action")])
		elif context.autonomous:
			_auto_actions[slot] = action
			_auto_baseline[slot] = baseline
			_auto_waiting[slot] = true
		elif say.is_empty():
			_speak(slot,"ここで待ってるね。" if action.cmd=="stop" else "了解、やってみるね。","control")
	else:
		if not decision.is_empty() and decision.size==0:
			_observe()
			if not _state.get("relay",{}).has("heard"):
				_auto_failed(slot,"相棒が記号を読み取れません。記号だけを順に伝えてください。")
			else:
				_failures[slot]=0
				_recovery[slot]={}
			return
		if context.autonomous and not relayed:
			_auto_failed(slot, "操作を実行していません。現在使える候補を確認してください。")
		if say.is_empty():
			_host.report("%sから実行できる返答がありませんでした" % SLOT_NAMES[slot])


func _progress_stamp(slot: int) -> String:
	var player: Dictionary = _state.players[slot]
	var partner: Dictionary = _state.players[1 - slot] if _state.players.size() > 1 else {}
	var parts := [roundi(float(player.get("x", 0)) / 16.0), roundi(float(player.get("y", 0)) / 16.0),
		player.get("form"), roundi(float(partner.get("x", 0)) / 32.0), roundi(float(partner.get("y", 0)) / 32.0),
		partner.get("form"), _state.get("objective"), _state.get("flags"), _state.get("relay")]
	for key in ["feed", "bridge", "luna_across", "door", "memory"]:
		parts.append(_state.get(key))
	if _state.has("crossing"):
		parts.append(_state.crossing.get("power"))
	var devices: Variant = _state.get("devices", {})
	if devices is Dictionary:
		for key in devices:
			if devices[key] is Dictionary:
				var device: Dictionary = devices[key]
				parts.append([key, device.get("on"), device.get("enabled"), device.get("locked")])
	return JSON.stringify(parts)


func _limit_reason(slot: int) -> String:
	if _cost_limit_reached(slot):
		return "OpenRouterの報告額が設定した上限に達しました"
	if _stage_used[slot] >= _profiles[slot].budget:
		return "このステージの呼び出し上限に達しました"
	return ""


func _cost_limit_reached(slot: int) -> bool:
	var limit: float = _profiles[slot].get("usd_limit", 0.0)
	return limit > 0.0 and float(_usage[slot].usd) >= limit


func _can_use_stage_guide(slot: int) -> bool:
	return (not observing_only() and Cloud.DEFAULT_MODELS.has(_profiles[slot].provider) and not _state.get("broadcast", false)
		and _stage_used[slot] >= _profiles[slot].budget and not _cost_limit_reached(slot))


func _cancel_cloud(slot: int, clear_history := false) -> void:
	talk.clear_request(slot)
	_queued_chat[slot]=""
	_paused_reply[slot]={}
	_cloud.cancel(slot, clear_history)
	_cloud.cancel(slot+2)
	for lane in [slot,slot+2]:
		if not _pending_usage[lane].is_empty():
			_finish_usage(lane, _pending_usage[lane].id, {}, "中断・利用量未確認")


func _finish_usage(slot: int, request_id: int, metrics: Dictionary, status: String, dispatched := true) -> void:
	var entry: Dictionary = _pending_usage[slot]
	if entry.get("id") != request_id:
		return
	_pending_usage[slot] = {}
	var ledger: Dictionary = _usage[slot % 2]
	if metrics.has("total"):
		ledger.tokens += metrics.total
		ledger.token_calls += 1
	if metrics.has("usd"):
		ledger.usd += metrics.usd
		ledger.cost_calls += 1
	elif dispatched and entry.provider == "openrouter":
		ledger.cost_unknown += 1
	entry.usage = metrics.duplicate()
	entry.status = status
	ledger.recent.push_front(entry)
	if ledger.recent.size() > HISTORY_LIMIT:
		ledger.recent.pop_back()


func _redact(value: String) -> String:
	var result := value
	if not _bridge.token.is_empty():
		result = result.replace(_bridge.token, "［非表示］")
	for profile in _profiles:
		if not profile.key.is_empty():
			result = result.replace(profile.key, "［非表示］")
	return result


func _publish(event: String, fields: Dictionary, peer := 0) -> bool:
	_sequence += 1
	return _bridge.broadcast({"event": event, "seq": _sequence}.merged(fields), peer)


static func clean_action(input: Variant) -> Dictionary:
	return Actions.clean(input)


static func _clean_text(value: Variant) -> String:
	if not value is String:
		return ""
	var cleaned := ""
	for i in mini(value.length(), TEXT_LIMIT * 2):
		var code: int = value.unicode_at(i)
		if code >= 32 and (code < 127 or code >= 160):
			cleaned += char(code)
		elif code in [9, 10, 13]:
			cleaned += " "
	return cleaned.strip_edges().left(TEXT_LIMIT)


static func _safe_key(key: String) -> bool:
	if key.is_empty() or key.length() > 512:
		return false
	for i in key.length():
		if key.unicode_at(i) < 33 or key.unicode_at(i) > 126:
			return false
	return true
