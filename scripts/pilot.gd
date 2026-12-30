extends RefCounted

# The pilot emits the same controls as the keyboard. The room owns every effect.
const Controls := preload("res://scripts/partner_input.gd")
const Commands := preload("res://scripts/link/action.gd")
const Tasks := preload("res://scripts/link/tasks.gd")
const Nav := preload("res://scripts/link/navigation.gd")
const ShardIntent := preload("res://scripts/shards/intent.gd")
const Early := preload("res://scripts/shards/early.gd")
const Late := preload("res://scripts/shards/late.gd")
const Corridor := preload("res://scripts/shards/corridor.gd")
const Hold := preload("res://scripts/journey/maintain.gd")
var jobs := [{}, {}]
var results := [{"cmd":"", "status":"idle"}, {"cmd":"", "status":"idle"}]
var held := [false, false]
var _serial := 0

func clear() -> void:
	for i in 2:
		jobs[i] = {}
		results[i] = {"cmd":"", "status":"idle"}
		held[i] = false

func reject(i: int, reason: String, cmd := "") -> Dictionary:
	_serial += 1
	var failure := {"cmd":cmd, "status":"failed", "reason":reason, "id":_serial}
	if i in [0, 1]:
		if jobs[i].is_empty():
			results[i] = failure
		else:
			results[i].last_rejection = failure
	return {"ok":false, "error":reason, "action_id":_serial}

func accept(room, i: int, input: Dictionary) -> Dictionary:
	if room == null or i not in [0, 1] or not room.is_auto(i):
		return {"ok":false, "error":"human_or_absent"}
	var action := Commands.clean(input)
	var cmd: String = action.get("cmd", "")
	if cmd.is_empty():
		return reject(i, "invalid_action")
	if cmd in ["stop", "guide"]:
		_serial += 1
		jobs[i] = {}
		results[i] = {"cmd":cmd, "status":"done", "id":_serial}
		held[i] = cmd == "stop"
		return {"ok":true, "status":"done", "action_id":_serial}
	if room.ui_paused or room.cleared:
		return reject(i, "not_playing", cmd)
	var steps: Array = action.get("steps", [action])
	var board: Dictionary = room.read_state() if cmd in Commands.TARGETED or cmd in ["sequence", "wait_until"] else {}
	for step in steps:
		var reason := _validate(room, i, step, board)
		if not reason.is_empty():
			return reject(i, reason, cmd)
	if cmd == "jump" and not room.players[i].observe().can_jump:
		return reject(i, "cannot_jump", cmd)
	_serial += 1
	var job := {"steps":steps, "index":0, "age":0.0, "limit":action.get("seconds", 30.0) if cmd == "sequence" else 30.0}
	jobs[i] = job
	results[i] = {"cmd":cmd, "status":"running", "id":_serial}
	_start_step(i, job)
	held[i] = false
	return {"ok":true, "status":"running", "action_id":_serial}

func _validate(room, i: int, step: Dictionary, board: Dictionary) -> String:
	var cmd: String = step.cmd
	if (cmd in ["fly_to", "fly_up", "hack"] and i != 1) or (cmd == "discharge" and i != 0):
		return "wrong_player"
	if cmd in ["transform", "fly_to", "fly_up"] and (room.stage == 8 or not room.can_change(i)):
		return "form_unavailable"
	if cmd in ["move_to", "jump_to", "fly_to"] and (step.x < 24 or step.x > room.players[i].right_boundary):
		return "invalid_target"
	if cmd == "fly_to" and (step.y < 110 or step.y > 940):
		return "invalid_height"
	if cmd == "task" and not Tasks.accepts(room,i,step.target):
		return "target_unavailable"
	if cmd in Commands.TARGETED:
		var target := _target(board, step.target, step.get("target_type", "device" if cmd == "use_device" else ""))
		if target.is_empty():
			return "unknown_target"
		if cmd == "use_device":
			if target.kind not in ["power", "lever", "hack", "mini"]:
				return "not_operable"
			if target.get("who", -1) not in [-1, i]:
				return "wrong_player"
			if step.get("mode", "activate") == "toggle" and not (room.stage == 8 or (room.stage == 3 and step.target == "cell")):
				return "not_toggleable"
	if cmd == "wait_until":
		var condition: Dictionary = step.condition
		if condition.kind in ["device_on", "partner_at"] and _target(board, condition.target, "device" if condition.kind == "device_on" else "").is_empty():
			return "unknown_target"
		if condition.kind == "partner_crossed" and not condition.has("x") and not board.has("luna_across"):
			return "crossing_required"
	return ""

func _start_step(i: int, job: Dictionary) -> void:
	var step: Dictionary = job.steps[job.index].duplicate(true)
	step.age = 0.0
	job.active = step
	results[i].step = job.index + 1
	results[i].step_cmd = step.cmd
	results[i].erase("target")
	results[i].erase("phase")
	if step.has("target"):
		results[i].target = step.target

func _end(i: int, ok: bool, why := "") -> Dictionary:
	var job: Dictionary = jobs[i]
	if ok and job.has("steps") and job.index + 1 < job.steps.size():
		job.index += 1
		_start_step(i, job)
		return Controls.NOTHING
	results[i].status = "done" if ok else "failed"
	results[i].erase("phase")
	if not why.is_empty():
		results[i].reason = why
	jobs[i] = {}
	# A pickup is a detour. Regular orders still hold their final position.
	held[i] = results[i].cmd != "collect_memory"
	return Controls.NOTHING

func input_for(room, i: int, dt: float) -> Dictionary:
	var job: Dictionary = jobs[i]
	if job.is_empty():
		return Controls.NOTHING if held[i] or room.host.link.controlled(i) else {}
	var a = room.players[i]
	if results[i].cmd=="collect_memory":
		return _collect_input(room,i,job,dt)
	if a.respawn > 0:
		return _end(i, false, "fall")
	var step: Dictionary = job.active
	var first: bool = step.age == 0.0
	job.age += dt
	step.age += dt
	var cmd: String = step.cmd
	var limit: float = step.get("seconds", 24.0 if cmd == "task" else 1.0 if cmd == "wait" else 0.6 if cmd in ["move_left", "move_right"] else 8.0)
	if cmd=="task" and step.target.begins_with("cross_") and room.has_method("keeping_post") and room.keeping_post(i):
		# Waiting on a human who is planning a jump is productive work.
		step.age -= dt
		job.age -= dt
	if job.age > maxf(job.limit, 0.04):
		return _end(i, false, "timeout")
	if step.age > maxf(limit, 0.04):
		return _end(i, cmd in ["wait", "move_left", "move_right"],
			step.get("block_reason", "timeout") if cmd not in ["wait", "move_left", "move_right"] else "")
	if cmd == "task":
		results[i].phase = "approaching"
		var intent := Tasks.step(room,i,step)
		if intent.has("finished"): return _end(i,true)
		if intent.has("error"): return _end(i,false,intent.error)
		return intent
	if cmd in Commands.TARGETED:
		return _targeted(room, i, step, room.read_state(), dt)
	if cmd == "wait_until":
		results[i].phase = "waiting"
		return _end(i, true) if _condition_met(room, i, step, room.read_state()) else Controls.NOTHING
	return _raw(room, i, step, first)

func _memory_order(room, i: int, intent: String) -> String:
	if room.signal_found:
		return "ここのかけらはもう取ったよ！"
	var collecting: bool = results[i].cmd=="collect_memory" and results[i].status=="running"
	if intent=="cancel":
		if collecting: accept(room,i,{"cmd":"guide"})
		return "わかった。かけらへの寄り道はしないね。"
	var delta: Vector2 = room.signal_point-room.players[i].position
	if intent=="locate":
		var side := "すぐ近く" if absf(delta.x)<65 else "右" if delta.x>0 else "左"
		if delta.y < -85: side = "上" if absf(delta.x)<65 else side+"上"
		elif delta.y > 20: side = "下" if absf(delta.x)<65 else side+"下"
		return "私の"+side+"に光るひし形があるよ。"
	if collecting:
		return jobs[i].get("help","うん、今かけらを取りに向かってるよ。")
	if room.ui_paused or room.cleared or not room.is_auto(i):
		return "プレイ中に自動操作の相棒に頼んでね。"
	_serial += 1
	jobs[i] = {"age":0.0, "state":{}, "idle":0.0, "last":room.players[i].position, "retries":0}
	results[i] = {"cmd":"collect_memory", "status":"running", "id":_serial, "phase":"approaching"}
	held[i] = false
	return "かけらを取りに行くね！" if absf(delta.x)<1600 else "この先にあるよ。近くまで来たら私が取るね！"

func _collect_input(room, i: int, job: Dictionary, dt: float) -> Dictionary:
	var a = room.players[i]
	if a.respawn>0:
		if not job.get("recovering",false):
			job.recovering=true
			job.retries+=1
			job.state={}
		if job.retries>1: return _end(i,room.signal_found,"fall" if not room.signal_found else "")
		return Controls.NOTHING
	job.recovering=false
	job.age+=dt
	# Long corridors and switches can require waiting for the human partner.
	if a.position.distance_to(job.last)>30:
		job.last=a.position
		job.idle=0.0
	job.idle+=dt
	var route := Early if room.stage<=16 else (Late if room.stage<=26 or room.stage in [32,33,34,35] else Corridor)
	job.state.erase("help")
	var controls: Dictionary = route.step(room,i,job.state)
	if room.signal_found:
		if not job.has("collected_at"): job.collected_at=job.age
		results[i].phase="returning"
		if controls.is_empty() or controls.has("error") or job.age-job.collected_at>5.0:
			_end(i,true)
			return {}
		return controls
	if controls.has("error"):
		results[i].detail=controls.error
		return _end(i,false,"no_safe_route")
	if job.state.has("help"):
		job.help=job.state.help
	else:
		job.erase("help")
	if job.idle>2.0:
		results[i].phase="waiting_route"
		if job.has("help") and job.get("advised","")!=job.help:
			job.advised=job.help
			results[i].advice=job.help
	else:
		results[i].phase="approaching"
	if job.age>120 or job.idle>28 or (room.at_exit(a) and job.idle>0.55):
		results[i].detail=job.get("help","ここからは届かなかったよ。足場に戻ってからもう一度頼んで。")
		return _end(i,false,"no_safe_route")
	# Empty input asks the caller to run the normal cooperative guide.
	return controls

func _raw(room, i: int, job: Dictionary, first: bool) -> Dictionary:
	var a = room.players[i]
	var action := Controls.NOTHING.duplicate()
	var cmd: String = job.cmd
	match cmd:
		"wait": pass
		"move_left", "move_right": action.axis = -1.0 if cmd == "move_left" else 1.0
		"move_to", "jump_to":
			var dx: float = job.x - a.position.x
			action.axis = Nav.axis(dx)
			if cmd == "jump_to" and not job.get("launched", false) and a.grounded:
				action.jump = true
				job.launched = true
			elif absf(dx) < 8 and a.grounded:
				return _end(i, true)
		"fly_to", "fly_up":
			if first and cmd == "fly_up":
				job.x = a.position.x
				job.y = maxf(110.0, a.position.y - job.get("height", 136.0))
				if absf(a.position.y - job.y) < 9.0:
					return _end(i, false, "ceiling")
			var delta := Vector2(job.x, job.y) - Vector2(a.position)
			if absf(delta.y) < 9 and absf(delta.x) < 9:
				return _end(i, true)
			if a.flight_left <= 0.001 or (job.get("was_flying", false) and not a.form):
				return _end(i, false, "exhausted")
			job.was_flying = a.form
			action.form = not a.form
			action.axis = Nav.axis(delta.x)
			action.vertical = clampf(delta.y / 14.0, -1, 1)
		"jump":
			if first:
				action.jump = true
			elif not job.get("launched", false):
				if not a.jump_started:
					return _end(i, false, "cannot_jump")
				job.launched = true
			elif a.grounded:
				return _end(i, true)
		"interact", "hack", "discharge":
			if not first:
				var used: bool = _used_raw(room, i, job.seq)
				return _end(i, used, "" if used else "interaction_failed")
			job.seq = room.serial
			action.use = true
		"transform", "revert":
			if not first or a.form == (cmd == "transform"):
				var changed: bool = a.form == (cmd == "transform")
				return _end(i, changed, "" if changed else "form_blocked")
			action.form = true
	return action

func _used_raw(room, i: int, since: int) -> bool:
	for event in room.event_log:
		if event.seq <= since:
			continue
		if room.stage == 8 and event.event in (["off", "channel"] if i == 0 else ["latched", "lift"]):
			return true
		if event.actor == i and (event.event in ["power_off", "power", "lock", "hack", "cell", "switch", "valve", "motor"]):
			return true
	return false

func _target(board: Dictionary, id: String, kind := "") -> Dictionary:
	if id == "partner" and kind.is_empty():
		return {"kind":"partner"}
	if kind != "platform" and board.get("devices", {}).has(id):
		return board.devices[id]
	if kind != "device":
		for platform in board.get("platforms", []):
			if platform.id == id:
				return {"kind":"platform", "x":platform.x + platform.w * 0.5, "y":platform.y, "enabled":platform.get("enabled", true)}
	return {}

func _condition_met(room, i: int, step: Dictionary, board: Dictionary) -> bool:
	var condition: Dictionary = step.condition
	var partner = room.players[1-i]
	match condition.kind:
		"partner_crossed":
			if not condition.has("x"):
				return board.get("luna_across", false)
			return partner.grounded and (partner.position.x <= condition.x if condition.direction == "left" else partner.position.x >= condition.x)
		"partner_at":
			var target := _target(board, condition.target)
			return target.has("x") and partner.grounded and absf(partner.position.x - target.x) < 20 and absf(partner.position.y - target.y) < 13
		"partner_done":
			if not step.has("partner_id"):
				step.partner_id = results[1-i].get("id", -1)
			return results[1-i].status == "done" and results[1-i].cmd not in ["stop", "guide"] and results[1-i].get("id", -1) >= step.partner_id
		"device_on":
			return _target(board, condition.target, "device").get("on", false) == condition.get("on", true)
	return false

func _targeted(room, i: int, step: Dictionary, board: Dictionary, dt: float) -> Dictionary:
	var actor = room.players[i]
	var using: bool = step.cmd == "use_device"
	if using and step.has("relay_before"):
		var accepted: bool = board.relay.uses.get(step.target,0) > step.relay_before
		return _end(i,accepted,"" if accepted else "signal_rejected")
	var target := _target(board, step.target, step.get("target_type", "device" if using else ""))
	if target.is_empty():
		return _end(i, false, "unknown_target")
	if not target.get("enabled", true):
		results[i].phase = "waiting_route"
		step.block_reason = "target_unavailable"
		return Controls.NOTHING
	var destination := Vector2(target.get("x", 0), target.get("y", 0))
	if target.kind == "partner":
		destination = room.players[1-i].position
	if using and step.has("before_use"):
		var success: bool = (board.get("feed") != step.before_use) if room.stage == 8 else (target.on != step.before_use)
		return _end(i, success, "" if success else "interaction_failed")
	if using:
		var reason := _device_blocked(room, i, step, target, board)
		if reason == "already_on":
			return _end(i, true)
		if not reason.is_empty():
			return _end(i, false, reason)
	var position := Vector2(actor.position)
	var close: bool = actor.grounded and absf(position.y - destination.y) < 13.0 and absf(position.x - destination.x) < (32.0 if target.kind == "partner" else 12.0)
	if close and absf(actor.velocity.x) < 25.0:
		if step.get("restore_form", false) and actor.form:
			return _controls(0, false, false, true)
		if not using:
			return _end(i, true)
		if room.stage != 8:
			for id in board.devices:
				if id == step.target:
					break
				if board.devices[id].kind not in ["goal", "pad"] and room.near_device(i, id):
					return _end(i, false, "ambiguous_device")
			if room.cooldown[i] > 0:
				return Controls.NOTHING
		elif i == 1 and room.hack_cooldown > 0:
			return Controls.NOTHING
		results[i].phase = "interacting"
		if board.has("relay"):
			step.relay_before = board.relay.uses.get(step.target,0)
		else:
			step.before_use = board.feed if room.stage == 8 else target.on
		return _controls(0, false, true)
	if target.kind == "partner" and not room.players[1-i].grounded:
		results[i].phase = "waiting"
		return Controls.NOTHING
	return _navigate(room, i, step, board, destination, dt)

func _device_blocked(room, i: int, step: Dictionary, target: Dictionary, board: Dictionary) -> String:
	var toggling: bool = step.get("mode", "activate") == "toggle"
	if target.on and not toggling:
		return "already_on"
	if step.target == "socket" and board.get("latched", false):
		return "interaction_blocked"
	if step.target == "terminal" and board.get("feed") == "OFF":
		return "interaction_blocked"
	if target.kind == "mini" and not room.players[i].form:
		return "form_required"
	if target.kind == "power" and room.players[i].form:
		return "normal_form_required"
	var flags: Array = board.get("flags", [])
	if step.target == "cell" and room.stage in [4, 7, 9, 11] and "lock" not in flags:
		return "interaction_blocked"
	if step.target == "lock" and room.stage in [9, 11] and "valve" not in flags:
		return "interaction_blocked"
	return ""

func _navigate(room, i: int, step: Dictionary, board: Dictionary, destination: Vector2, dt: float) -> Dictionary:
	var actor = room.players[i]
	var position := Vector2(actor.position)
	var height: float = 30.0 if i == 0 and actor.form else 64.0
	if step.has("flight"):
		return _flight_leg(i, step, actor)
	if step.get("flight_landed", false):
		if step.get("restore_form", false) and actor.form:
			return _controls(0, false, false, true)
		step.erase("flight_landed")
		step.erase("flight_started")
	var leg: Dictionary = step.get("leg", {})
	if not leg.is_empty():
		var point: Vector2 = leg.at
		if actor.grounded and absf(position.x - point.x) < 7.0 and absf(position.y - point.y) < 10.0 and absf(actor.velocity.x) < 28.0:
			step.erase("leg")
			return Controls.NOTHING
		var floor_ahead := true
		if actor.grounded and not leg.jump:
			floor_ahead = Nav.walk_ahead(Nav.terrain(board), position, point, height)
		if floor_ahead and step.age < leg.until and (not leg.jump or not actor.grounded or not leg.get("launched", false)):
			var jump: bool = leg.jump and not leg.get("launched", false)
			if jump and not actor.observe().can_jump:
				return Controls.NOTHING
			if jump and absf(actor.velocity.x) > 42.0:
				return Controls.NOTHING
			leg.launched = leg.get("launched", false) or jump
			return _controls(Nav.axis(point.x - position.x), jump)
		step.erase("leg")
	if not actor.grounded and not (i == 1 and actor.form):
		return Controls.NOTHING
	if step.age < step.get("next_route", 0.0):
		return Controls.NOTHING
	var world := Nav.terrain(board)
	var path := Nav.route(world, position, destination, height) if actor.grounded and not (i == 1 and actor.form) else {}
	if path.is_empty() and i == 1 and room.stage != 8 and room.can_change(i) and not actor.cast:
		var points := Nav.flight(world, position, destination, actor.flight_left)
		var can_walk: bool = actor.grounded and not actor.form
		if points.is_empty() and can_walk:
			path = Nav.prepare_flight(world, position, destination, actor.flight_left)
		if points.is_empty() and path.is_empty():
			var stopover := Nav.flight_stopover(world, position, destination, actor.flight_left, can_walk)
			if not stopover.is_empty():
				points = stopover.flight
				path = stopover.approach
		if not points.is_empty():
			step.flight = points
			step.restore_form = not actor.form
			results[i].phase = "flying"
			step.erase("block_reason")
			return _flight_leg(i, step, actor)
	if not path.is_empty():
		step.leg = path
		path.until = step.age + maxf(0.9, absf(position.x - Vector2(path.at).x) / 210.0 + 0.7)
		results[i].phase = "jumping" if path.jump else "walking"
		step.erase("block_reason")
		return Controls.NOTHING
	step.next_route = step.age + maxf(dt, 0.24)
	step.block_reason = "no_safe_route"
	results[i].phase = "waiting_route"
	return Controls.NOTHING

func _flight_leg(i: int, step: Dictionary, actor) -> Dictionary:
	if actor.flight_left <= 0.001 or (step.get("flight_started", false) and not actor.form):
		return _end(i, false, "exhausted")
	step.flight_started = actor.form
	var delta: Vector2 = step.flight[0] - actor.position
	var last: bool = step.flight.size() == 1
	if absf(delta.x) < 8.0 and absf(delta.y) < 7.0:
		if not last:
			step.flight.pop_front()
			return _flight_leg(i, step, actor)
		if actor.grounded:
			step.erase("flight")
			step.flight_landed = true
			return Controls.NOTHING
	return _controls(Nav.axis(delta.x), false, false, not actor.form,
		maxf(0.14, clampf(delta.y / 14.0, -1, 1)) if last else clampf(delta.y / 14.0, -1, 1))

func _controls(axis: float, jump := false, use := false, form := false, vertical := 0.0) -> Dictionary:
	return {"axis":axis, "jump":jump, "use":use, "form":form, "vertical":vertical}

func _local_device(room, i: int, kinds: Array, query: String) -> String:
	var board: Dictionary = room.read_state()
	var chosen := ""
	var best := INF
	for id in board.devices:
		var device: Dictionary = board.devices[id]
		if device.kind not in kinds or device.get("who", -1) not in [-1, i]:
			continue
		var distance: float = room.players[i].position.distance_to(Vector2(device.x, device.y))
		var score: float = -device.x if "右" in query else device.x if "左" in query else distance
		if "私の" in query or "わたしの" in query or ("ルナの" if i==1 else "アテナの") in query:
			var dx: float = device.x - room.players[1-i].position.x
			if ("右" in query and dx<=0) or ("左" in query and dx>=0):
				continue
			score = absf(dx)
		if score < best:
			chosen = id
			best = score
	return chosen

func local_chat(room, i: int, query: String) -> String:
	var intent := ShardIntent.parse(query)
	if not intent.is_empty():
		return _memory_order(room,i,intent)
	for mark in [" ","　","、","。","！","!","？","?"]:
		query = query.replace(mark,"")
	if room.has_method("journey_readout") and "ヒント" not in query:
		var readout: String = room.journey_readout(query)
		if readout: return readout
	if "ヒント" in query or "どう" in query or "何" in query or "どこ" in query or "教えて" in query:
		if room.has_method("journey_hint"): return room.journey_hint()
		return room.objective()
	if room.has_method("journey_local_order"):
		var response: String = room.journey_local_order(i,query)
		if response: return response
	for option in Tasks.options(room,i):
		var target:String=option.target
		if query!=Tasks.ORDERS.get(target,"") or query.is_empty(): continue
		var accepted:=accept(room,i,{"cmd":"task","target":target})
		return ("任せて！" if i==0 else "了解、やってみるね。") if accepted.ok else "まだ動かせないみたい。"
	if "しないで" in query or "押さないで" in query or "切らないで" in query or "まだ" in query and "待" not in query:
		accept(room, i, {"cmd":"stop"})
		return "了解。ここで待つね。"
	var action := {}
	var answer := "わかった。"
	if ("渡ったら" in query or "渡ってから" in query) and ("切り替" in query or "切替" in query or "リフト" in query) and room.stage == 8 and i == 1:
		action = {"cmd":"sequence", "steps":[{"cmd":"wait_until", "condition":{"kind":"partner_crossed"}, "seconds":18},
			{"cmd":"use_device", "target":"terminal", "mode":"toggle"}]}
		answer = "ルナが対岸に着いたら、端末を切り替えるね。"
	elif "たら" in query or "まで" in query and "待" in query:
		return "何を待つか、もう少し詳しく教えて。"
	elif ("スイッチ" in query or "板" in query or "床" in query) and ("乗" in query or "のって" in query or "踏" in query or "待" in query):
		var id := _local_device(room, i, ["pad"], query)
		if id.is_empty():
			return "ここには乗れるスイッチが見当たらないよ。"
		action = {"cmd":"hold_at", "target":id}
		answer = "そのスイッチに乗って待つね。"
	elif "出口" in query or "ゴール" in query:
		action = {"cmd":"task" if Tasks.accepts(room,i,"exit") else "go_to","target":"exit"}
		answer = "出口で合流しよう。"
	elif ("上" in query or "飛" in query) and ("開け" in query or "解除" in query) and i==1:
		var target := _local_device(room,i,["hack","lever"],query)
		if target.is_empty(): return "上に操作できる仕掛けが見つからないよ。"
		action = {"cmd":"use_device","target":target}
		answer = "上の仕掛けを見に行くね。"
	elif "ハックして" in query or "ハッキングして" in query or "送電して" in query or ("端末" in query or "スイッチ" in query) and ("押して" in query or "操作して" in query or "切り替えて" in query or "起動して" in query):
		if "待" in query and not ("ハック" in query or "送電" in query):
			action = {"cmd":"stop"}
			answer = "ここで待ってるね。"
		else:
			var kinds := ["power"] if "送電" in query else ["lever", "mini"] if "スイッチ" in query else ["hack"]
			var id := _local_device(room, i, kinds, query)
			if id.is_empty():
				return "私が操作できる仕掛けが見当たらないよ。"
			action = {"cmd":"use_device", "target":id, "mode":"toggle" if "切り替" in query else "activate"}
			answer = "仕掛けまで行って操作するね。"
	elif Hold.stay_request(query) or "待" in query or "止" in query or "動かん" in query or "動かない" in query or "動かず" in query:
		action.cmd = "stop"
		answer = "ここで待ってるね。"
	elif "こっち" in query or "来て" in query or "きて" in query or "合流" in query:
		action = {"cmd":"go_to", "target":"partner"}
		answer = "そっちに行くよ。"
	elif "戻って" in query or "解除して" in query:
		action.cmd = "revert"
		answer = "元の姿に戻るね。"
	elif "上に飛" in query or "上へ飛" in query or "上昇" in query:
		action.cmd = "fly_up" if i == 1 else "jump"
		answer = "上に飛ぶね。"
	elif "変身" in query:
		action.cmd = "transform"
		answer = "変身するね。"
	elif "ジャンプ" in query or "飛んで" in query:
		action.cmd = "jump"
		answer = "ジャンプするね。"
	elif "右" in query or "左" in query:
		if "行" in query or "進" in query or "移動" in query:
			action.cmd = "move_right" if "右" in query else "move_left"
			answer = "少し移動するね。"
	elif query in ["進んで", "先に進んで", "任せる", "自動で進んで", "再開", "再開して"]:
		action.cmd = "guide"
		answer = "自分で次の手を考えて進むね。"
	if action.is_empty():
		if "ありがとう" in query or "ありがと" in query: return "うん！　一緒に進もう。"
		if query in ["こんにちは","もしもし","やっほー","おーい","ルナ","アテナ","聞こえる","聞こえてる"]:
			return "聞こえてるよ！　何を手伝おうか？"
		return "ここでは「かけら取って」みたいに頼んでね。雑談や相談は T → F5 でできるよ。"
	var result := accept(room, i, action)
	return answer if result.ok else "今はその操作ができないよ。"
