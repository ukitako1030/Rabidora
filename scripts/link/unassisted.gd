extends RefCounted
## Only timed controller inputs cross this boundary. No pilot or navigation calls.
const Rules := preload("res://scripts/basic_rules.gd")
const Controls := preload("res://scripts/partner_input.gd")
const PROMPT := """二人で協力してステージ内の様々な仕掛けを解き、二人で出口に到達すると先へ進める横視点のアクションゲームです。自分のキャラ（me）だけを操作します。partnerは相棒。rulesは二人共通の目的と役割。読取機の表示は読んだ本人のdisplayにだけ届きます。
位置は足元のx,y。右と下が正。platformsは画面に見えている足場で、名前はこの区間の間は変わりません。leftからrightまでがその上面、yが高さ。kindは足場の見た目。devicesは装置で、onは作動状態。黄色の装置はルナ、水色の装置はアテナだけが動かせます。色のない装置はどちらでも動かせます。from_meは自分から見た位置、gapはいま立っている足場の端からその足場までの隙間、motionは足場の動きです。happenedは最近この画面で起きたこと、quietは最後に何か起きてからの秒数。dialogueは二人の会話で、意図や推測も含むため、最新の状態で確認してください。操作の選択とタイミングは自分で判断してください。
操作はボタンの文字と押す長さで表します。"R24"は右へ24フレーム、"RJ35"は右を押しながら最初に1回ジャンプして35フレーム、"W60"は何も押さず60フレーム。毎秒60フレーム。文字は組み合わせられます。
・L=左、R=右。通常約278px/秒。空中でも左右に移動できます。
・J=ジャンプ。その区間の最初に1回押します。足場の上からだけ跳べます。高さは約105px、同じ高さに着地するまで約43フレームで、その間に横へ約200px進めます。50px高い足場なら約170px、80px高いなら約150px、100px高いなら約120pxまで。足場は下から通り抜けて乗れます。can_jumpは今ジャンプできるか。
・E=近くの装置を操作。長押し対応時は区間中押し続けます。
・F=変身と解除の切り替え。使えるのはme.transformにそう書いてある場所だけです。formは変身中か。ルナは小さな月の姿になれます。アテナはフクロウの姿で最大3秒飛べます。U=上、D=下は飛行時の上下移動で、ジャンプとは別です。
・W=待つ。何も押さない。
logは自分の最近の入力と、その結果です。古い順に並びます。inputの@の後は、その区間を始めた位置x,y。resultのokは無事、fellは落下して足場に戻されたことを表します。endは終わった位置、edgeは落ちる前に最後に足が着いていた位置です。同じ場所で同じ入力をすれば同じ結果になります。fell_in_a_rowは同じあたりで続けて落ちた回数、blockedは押しても進めなかった場所です。相棒を置き去りにしないよう、担当の仕掛けが済むまで先へ進めない区切りがあります。
返答はJSON。thinkとlearnedは自分だけが読むメモで、次の判断の時にmemoとして届きます。相棒には見えません。
・think: 今の見立てと、次に何を試すか。相棒と決めたことや頼まれたことも忘れないように書く。40字以内の話し言葉。座標は書かない。
・learned: やってみて初めて分かったことの一覧。何をしたら何が起きたか、うまくいかなかったやり方など。次の部屋には違う仕掛けがあるので、どこでも役立つことを優先する。この説明にあることは書かない。新しく分かったことがある時だけ、前の内容も含めて100字以内で書き直す。なければ空文字("")で、前の内容がそのまま残ります。次の区間にも持ち越されます。
・keys: 操作の配列。1〜8個、合計600フレームまで。終わったら何も押しません。見通しが立つところまでは、続きの動きも一度に入力できます。落ちた時は残りが取り消されます。待っている間に画面で何か起きるか相棒が話すとWは途中で終わるので、待つ時は長めで構いません。"""
# Constrain syntax, never the destination or preferred button.
const SCHEMA := {"type":"object","additionalProperties":false,"required":["think","learned","keys"],
	"properties":{"think":{"type":"string"},"learned":{"type":"string"},
		"keys":{"type":"array","minItems":1,"maxItems":8,"items":{"type":"string","pattern":"^[LRUDJEFW]{1,4}[0-9]{1,3}$"}}}}
const NAMES := ["ルナ","アテナ"]
const DEVICES := {"pad":"踏み板","power":"電源","hack":"端末","lever":"レバー","mini":"弁"}
const DONE := {"pad":"を踏んで光らせた","power":"を入れた","hack":"を操作した","lever":"を倒した","mini":"を開けた"}
const LOOKS := {"pan":"天秤の皿","lift":"昇降床","car":"台車","box":"箱","pipe":"配管","wall":"壁","span":"橋"}
const LOG_SIZE := 6
const THINK_LIMIT := 100
const LEARNED_LIMIT := 200
# Start the next inference this long before the current input runs out.
const AHEAD_FRAMES := 75

var _steps := [[], []]
var _left := [0, 0]
var _next := [{}, {}]
var _serial := 0
var results := [{}, {}]
var dialogue := []
# Written by the players themselves. The game neither fills in nor corrects them.
var notes := [{"think":"","learned":""}, {"think":"","learned":""}]
var happened := []
var falls := [0, 0]
var streak := [0, 0]
var still := [0.0, 0.0]
var clock := 0.0
# Changes whenever a plan made from an older position must not run any more.
var turn := [0, 0]
var _log := [[], []]
var _recent := [[], []]
var _edge := [Vector2.ZERO, Vector2.ZERO]
var _last_fall := [Vector2.INF, Vector2.INF]
var _was := [Vector2.INF, Vector2.INF]
var _down := [false, false]
var _seen := 0
var _entered := 0.0
# Frames spent pushing against something that does not give way.
var _stuck := [0, 0]
var _pushed := [0, 0]
var _prior := [0.0, 0.0]
var _names := {}
# Where each visible platform rested, to tell a moving one from a fixed one.
var _decks := {}

func reset() -> void:
	dialogue.clear()
	happened.clear()
	falls = [0, 0]
	streak = [0, 0]
	still = [0.0, 0.0]
	_last_fall = [Vector2.INF, Vector2.INF]
	_was = [Vector2.INF, Vector2.INF]
	_down = [false, false]
	_seen = 0
	_decks.clear()
	_names.clear()
	_entered = clock
	for i in 2:
		stop(i)
		notes[i].think = ""

# What a player learned about their own body outlives a room, not a new pair.
func forget() -> void:
	for i in 2: notes[i] = {"think":"","learned":""}

func remember(i: int, memo: Variant) -> void:
	if not memo is Dictionary: return
	if memo.get("think") is String: notes[i].think = memo.think.strip_edges().left(THINK_LIMIT)
	# An empty answer keeps what was already known.
	if memo.get("learned") is String and not memo.learned.strip_edges().is_empty():
		notes[i].learned = memo.learned.strip_edges().left(LEARNED_LIMIT)

# "RJ35" -> the same step dictionary external clients send.
# A plan may run past the 600-frame limit ("walk 24, then wait 600"). The part that
# fits is still what the player meant, so the excess is cut instead of losing it all.
static func expand(keys: Variant) -> Variant:
	if not keys is Array or keys.is_empty(): return null
	var steps := []
	var left := 600
	for item in keys:
		if not item is String: return null
		var text: String = item.strip_edges().to_upper()
		var letters := text.rstrip("0123456789").strip_edges()
		var frames := text.trim_prefix(letters).strip_edges()
		if not frames.is_valid_int() or letters.is_empty(): return null
		var step := {"frames":clampi(frames.to_int(),1,600),"axis":0,"vertical":0,"jump":false,"use":false,"form":false}
		for letter in letters:
			match letter:
				"R": step.axis = 1
				"L": step.axis = -1
				"U": step.vertical = -1
				"D": step.vertical = 1
				"J": step.jump = true
				"E": step.use = true
				"F": step.form = true
				"W": pass
				_: return null
		step.frames = mini(step.frames,left)
		if step.frames>0 and steps.size()<8: steps.append(step)
		left -= step.frames
	return {"cmd":"input","steps":steps}

static func compact(step: Dictionary) -> String:
	var text: String = {1:"R",-1:"L"}.get(int(step.get("axis",0)),"")+{1:"D",-1:"U"}.get(int(step.get("vertical",0)),"")
	for key in [["jump","J"],["use","E"],["form","F"]]:
		if step.get(key[0],false): text += key[1]
	return (text if text else "W")+str(int(step.frames))

# Whole pixels are what a player can judge. Decimals only cost reading time.
static func tidy(value: Variant) -> Variant:
	if value is float: return roundi(value) if absf(value)>=10.0 or value==roundf(value) else snappedf(value,0.1)
	if value is Array: return value.map(tidy)
	if value is Dictionary:
		var out := {}
		for key in value: out[key] = tidy(value[key])
		return out
	return value

func stop(i: int) -> void:
	_steps[i] = []
	_left[i] = 0
	_next[i] = {}
	results[i] = {}
	_log[i].clear()
	_recent[i].clear()
	turn[i] += 1

func hear(i: int, text: String) -> void:
	dialogue.append({"actor":i,"text":text})
	if dialogue.size() > 10: dialogue.pop_front()
	wake(1-i)

static func valid(action: Variant) -> bool:
	if not action is Dictionary or action.size()!=2 or action.get("cmd")!="input": return false
	var steps: Variant = action.get("steps")
	if not steps is Array or steps.is_empty() or steps.size()>8: return false
	var total := 0
	for step in steps:
		if not step is Dictionary or not step.has("frames"): return false
		for key in step:
			var v: Variant = step[key]
			match key:
				"axis","vertical","frames":
					if not (v is float or v is int) or not is_finite(v) or v!=floorf(v): return false
					if key=="frames":
						if v<1 or v>600: return false
						total += int(v)
					elif absf(v)>1: return false
				"jump","use","form":
					if not v is bool: return false
				_: return false
	return total<=600

func submit(i: int, action: Variant) -> Dictionary:
	if not valid(action): return {"ok":false,"error":"invalid_input"}
	if not _steps[i].is_empty(): return {"ok":false,"error":"busy"}
	if not results[i].is_empty():
		_recent[i].append(results[i])
		if _recent[i].size()>2: _recent[i].pop_front()
	_serial += 1
	_steps[i] = action.steps.duplicate(true)
	results[i] = {"id":_serial,"cmd":"input","steps":action.steps.duplicate(true),"status":"running"}
	_log[i].append({"input":"","result":"ok"})
	if _log[i].size()>LOG_SIZE: _log[i].pop_front()
	return {"ok":true,"action_id":_serial,"status":"running"}

# Accept the follow-up to an input that is still running.
func follow(i: int, action: Variant) -> Dictionary:
	if _steps[i].is_empty(): return submit(i,action)
	if not valid(action): return {"ok":false,"error":"invalid_input"}
	_next[i] = action
	return {"ok":true,"status":"queued"}

func frames_left(i: int) -> int:
	var total := 0
	for k in _steps[i].size():
		total += _left[i] if k==0 and _left[i]>0 else int(_steps[i][k].frames)
	return total

# A decision made in mid-air is out of date by the time it arrives, so think
# with both feet on the ground, or while the rest is a plain walk or a wait.
func can_think(i: int, actor) -> bool:
	if not _next[i].is_empty() or actor.respawn>0: return false
	if not (actor.grounded or actor.form): return false
	if _steps[i].is_empty(): return true
	if frames_left(i)>AHEAD_FRAMES or actor.form: return false
	for k in _steps[i].size():
		var step: Dictionary = _steps[i][k]
		if step.get("form",false) or step.get("vertical",0) or (step.get("jump",false) and (k>0 or _left[i]==0)): return false
	return true

# How far the rest of a walk carries the player. Zero for a wait.
func stride_left(i: int) -> float:
	var total := 0.0
	for k in _steps[i].size():
		var frames: int = _left[i] if k==0 and _left[i]>0 else int(_steps[i][k].frames)
		total += float(_steps[i][k].get("axis",0))*frames*278.0/60.0
	return total

static func _idle(step: Dictionary) -> bool:
	return not (step.get("axis",0) or step.get("vertical",0) or step.get("jump",false) or step.get("use",false) or step.get("form",false))

# Waiting for a partner should end when something actually changes.
func wake(i: int) -> void:
	if _steps[i].is_empty() or not _steps[i].all(_idle): return
	_steps[i] = []
	_left[i] = 0
	results[i].status = "done"

static func _spot(at: Vector2) -> String:
	return "%d,%d"%[roundi(at.x),roundi(at.y)]

func _lose(i: int) -> void:
	turn[i] += 1
	_next[i] = {}
	_left[i] = 0
	if not _steps[i].is_empty():
		_steps[i] = []
		results[i].status = "failed"
		results[i].reason = "fell"
	falls[i] += 1
	streak[i] = streak[i]+1 if _last_fall[i].distance_to(_edge[i])<90 else 1
	_last_fall[i] = _edge[i]
	if not _log[i].is_empty():
		var entry: Dictionary = _log[i].back()
		entry.result = "fell"
		entry.edge = _spot(_edge[i])
		entry.erase("end")
		if streak[i]>1: entry.fell_in_a_row = streak[i]

func input_for(i: int, hold_use: bool, actor = null) -> Dictionary:
	if actor!=null:
		if actor.respawn>0:
			if not _down[i]:
				_down[i] = true
				_lose(i)
			return Controls.NOTHING.duplicate()
		_down[i] = false
		_feel(i,actor)
		if actor.grounded: _edge[i] = actor.position
		if not _log[i].is_empty() and _log[i].back().result=="ok":
			_log[i].back().end = _spot(actor.position)+("" if actor.grounded else " (空中)")
	if _steps[i].is_empty() and not _next[i].is_empty():
		var action: Dictionary = _next[i]
		_next[i] = {}
		submit(i,action)
	_pushed[i] = 0 if _steps[i].is_empty() else int(_steps[i][0].get("axis",0))
	if _steps[i].is_empty(): return Controls.NOTHING.duplicate()
	var step: Dictionary = _steps[i][0]
	var first: bool = _left[i]==0
	if first:
		_left[i] = int(step.frames)
		if actor!=null:
			if not results[i].has("starts"): results[i].starts = []
			results[i].starts.append({"x":actor.position.x,"y":actor.position.y,"grounded":actor.grounded,"form":actor.form})
			var entry: Dictionary = _log[i].back()
			entry.input = (entry.input+" "+compact(step)+"@"+_spot(actor.position)).strip_edges()
	_left[i] -= 1
	if _left[i]==0:
		_steps[i].pop_front()
		if _steps[i].is_empty(): results[i].status = "done"
	return {"axis":float(step.get("axis",0)), "vertical":float(step.get("vertical",0)),
		"jump":first and step.get("jump",false), "form":first and step.get("form",false),
		"use":(first or hold_use) and step.get("use",false)}

# A player with a pad in hand notices when pushing gets them nowhere.
func _feel(i: int, actor) -> void:
	var at: Vector2 = actor.position
	_stuck[i] = _stuck[i]+1 if _pushed[i]!=0 and absf(at.x-_prior[i])<0.4 else 0
	_prior[i] = at.x
	if _stuck[i]!=8 or _log[i].is_empty(): return
	var way: String = "右" if _pushed[i]>0 else "左"
	_log[i].back().blocked = "x%dで押し返され、%sへ進めなかった%s"%[roundi(at.x),way,"" if actor.grounded else "（跳んでも同じ）"]

# Turn public room events into facts both players could have seen. Anything
# unknown is skipped, so private signals and puzzle state can never slip in.
func watch(room, dt: float) -> void:
	clock += dt
	for i in 2:
		var at: Vector2 = room.players[i].position
		still[i] = still[i]+dt if at.distance_to(_was[i])<1.0 else 0.0
		_was[i] = at
	_track(room)
	for event in room.event_log:
		if event.seq<=_seen: continue
		_seen = event.seq
		var kind: String = event.event
		var who: int = event.actor
		if kind=="fall" and who in [0,1]:
			# The controller counts the fall on the next physics frame.
			var repeated: bool = streak[who]>1 if _down[who] else _last_fall[who].distance_to(_edge[who])<90
			_note(NAMES[who]+("がまた同じあたりで落ちた" if repeated else "が落ちた"),"fall",who)
		elif kind=="unlock": _note("出口の扉が開いた","open",who)
		elif kind=="pads": _note("二つの踏み板が同時に光った","device",who)
		elif kind.begins_with("joined_"): _note("二人とも次の足場に着いて、仕掛けをひとつ突破した","open",who)
		elif "devices" in room and room.devices.has(kind):
			var name_ := device_name(room,room.devices[kind])
			var doer: int = who if who in [0,1] else room.devices[kind].get("who",-1)
			if not name_.is_empty():
				var done: String = DONE[room.devices[kind].kind]
				_note((NAMES[doer]+"が"+name_+done) if doer in [0,1] else name_+"が動いた","device",doer)

func _track(room) -> void:
	if not "decks" in room: return
	for id in room.decks:
		var d: Dictionary = room.decks[id]
		var at := Vector2(d.x,d.y)
		var shown: bool = d.enabled
		if not _decks.has(id):
			_decks[id] = {"at":at,"rest":at,"moved":-99.0,"shown":shown,"since":-99.0,"shift":Vector2.ZERO}
			continue
		var was: Dictionary = _decks[id]
		if shown and not was.shown: was.since = clock
		was.shown = shown
		if at.distance_to(was.at)>0.05:
			if clock-was.moved>0.5: was.rest = was.at
			was.moved = clock
			was.shift = at-was.rest
		was.at = at

# Only what the eye catches: it is moving, it has just moved, it has just appeared.
func motion(id: String) -> String:
	if not _decks.has(id): return ""
	var was: Dictionary = _decks[id]
	if clock-was.since<8.0: return "さっき現れた"
	if clock-was.moved>12.0 or was.shift.length()<12: return ""
	var way: String = ("上" if was.shift.y<0 else "下") if absf(was.shift.y)>=absf(was.shift.x) else ("右" if was.shift.x>0 else "左")
	if clock-was.moved<0.2: return way+"へ動いている"
	return "%d秒前に%sへ%d動いて止まった"%[roundi(clock-was.moved),way,roundi(was.shift.length())]

static func device_name(room, d: Dictionary) -> String:
	if not DEVICES.has(d.kind) or room.stage in range(17,23): return ""
	var label: String = DEVICES[d.kind]
	if d.kind=="pad" and room.has_method("here") and room.here().kind=="scale": label = "天秤の皿"
	return {0:"黄色の",1:"水色の"}.get(int(d.get("who",-1)),"")+label

func crossed() -> void:
	_note("二人で出口をくぐって、次の区間に入った","open",-1)

func _note(text: String, kind: String, who: int) -> void:
	happened.append({"at":clock,"text":text,"kind":kind,"who":who})
	if happened.size()>12: happened.pop_front()
	if kind!="fall":
		for i in 2: wake(i)

# When the machines last changed. A fall alone does not make a line outdated.
func changed_at() -> float:
	for k in range(happened.size()-1,-1,-1):
		if happened[k].kind!="fall": return happened[k].at
	return -1.0

func history(i: int) -> Array:
	var log: Array = _log[i].duplicate(true)
	if frames_left(i)>0 and not log.is_empty():
		var entry: Dictionary = log.back()
		entry.result = "ok"
		entry.erase("end")
		for k in range(1 if _left[i]>0 else 0,_steps[i].size()): entry.input += " "+compact(_steps[i][k])
	return log

static func _side(gap: float) -> String:
	return "%sに%d"%["右" if gap>0 else "左",absi(roundi(gap))]

static func _walk(distance: float) -> String:
	var length := maxf(0,distance)
	return "%d（歩いて%dフレーム）"%[roundi(length),floori(length*60.0/278.0)]

static func _height(gap: float) -> String:
	return "同じ高さ" if absf(gap)<6 else "%d%s"%[absi(roundi(gap)),"低い" if gap>0 else "高い"]

# What a person takes in at a glance: which ledge someone stands on, how wide
# a gap is, what is above. Same visible fields as view(), said from the
# player's own position. {} means the walk still leads off this ledge.
func sight(board: Dictionary, slot: int) -> Dictionary:
	var out := board.duplicate()
	for key in ["players","falls","cleared"]: out.erase(key)
	var here := Vector2(board.players[slot].x+stride_left(slot),board.players[slot].y)
	var ledges := []
	for p in board.platforms:
		ledges.append({"name":p.name,"left":p.x,"right":p.x+p.w,"y":p.y,"raw":p})
	ledges.sort_custom(func(a,b): return a.left<b.left)
	var find := func(at: Vector2) -> int:
		for k in ledges.size():
			var p: Dictionary = ledges[k]
			var top: float = p.y
			if p.raw.has("slope"):
				var e: Array = p.raw.slope
				if at.x>=e[0] and at.x<=e[2]: top = lerpf(e[1],e[3],(at.x-e[0])/maxf(1,e[2]-e[0]))
			if at.x>=p.left-18 and at.x<=p.right+18 and absf(at.y-top)<8: return k
		return -1
	var mine: int = find.call(here)
	if frames_left(slot)>0 and mine<0: return {}
	for i in 2:
		var a: Dictionary = board.players[i]
		var at := here if i==slot else Vector2(a.x,a.y)
		var ledge: int = find.call(at)
		var who := {"name":NAMES[i],"x":at.x,"y":at.y,"falls":a.falls,"form":a.form}
		if a.recovering: who.standing = "落ちて足場に戻るところ"
		elif a.grounded: who.standing = ledges[ledge].name+"の上" if ledge>=0 else "地面の上"
		else: who.standing = "空中"
		if i==slot:
			for key in ["can_jump","flight_left"]:
				if a.has(key): who[key] = a[key]
			who.transform = "ここでは使える" if a.can_transform else "ここでは使えない。待っても変わらない"
			if still[i]>=3.0: who.still = "%d秒同じ場所にいる"%int(still[i])
			out.me = who
		else:
			who.from_me = _side(at.x-here.x)+"、"+_height(at.y-here.y)
			if still[i]>=3.0: who.still = "%d秒同じ場所にいる"%int(still[i])
			out.partner = who
	out.platforms = []
	for k in ledges.size():
		var p: Dictionary = ledges[k]
		var item := {"name":p.name,"left":p.left,"right":p.right,"y":p.y}
		if k==mine: item.from_me = "いま立っている。左端まで%s、右端まで%s"%[_walk(here.x-p.left),_walk(p.right-here.x)]
		elif here.x<p.left:
			item.from_me = "右に%d離れて、%s"%[p.left-here.x,_height(p.y-here.y)]
			if mine>=0 and p.left>ledges[mine].right: item.gap = roundi(p.left-ledges[mine].right)
		elif here.x>p.right:
			item.from_me = "左に%d離れて、%s"%[here.x-p.right,_height(p.y-here.y)]
			if mine>=0 and p.right<ledges[mine].left: item.gap = roundi(ledges[mine].left-p.right)
		else: item.from_me = ("真上、" if p.y<here.y else "真下、")+_height(p.y-here.y)
		for key in ["kind","slope","cracked","motion"]:
			if p.raw.has(key): item[key] = p.raw[key]
		out.platforms.append(item)
	out.devices = []
	for d in board.devices:
		var item: Dictionary = d.duplicate()
		item.from_me = _side(d.x-here.x)+"、"+_height(d.y-here.y)
		var ledge: int = find.call(Vector2(d.x,d.y))
		if ledge>=0: item.where = ledges[ledge].name+"の上"
		out.devices.append(item)
	if out.hazards.is_empty(): out.erase("hazards")
	var last: float = happened.back().at if not happened.is_empty() else _entered
	if clock-last>=8.0: out.quiet = int(clock-last)
	out.dialogue = board.dialogue.map(func(line): return NAMES[line.actor]+"「"+line.text+"」")
	out.log = history(slot)
	out.memo = notes[slot].duplicate()
	return tidy(out)

func recent(limit: int, within := 45.0) -> Array:
	var lines := []
	for item in happened.slice(-limit):
		if clock-item.at<=within: lines.append("%d秒前　%s"%[roundi(clock-item.at),item.text])
	return lines

# Copy only visible fields. Never forward a snapshot subtree or original object IDs.
static func _fields(source: Dictionary, keys: Array) -> Dictionary:
	var out := {}
	for key in keys:
		if source.has(key): out[key] = source[key]
	return out

# Names stay with a ledge while the camera scrolls, so a memo keeps its meaning.
func _named(platforms: Array, screen: Rect2) -> Array:
	var shown := platforms.filter(func(p): return p.get("enabled",true) and p.w>0 and screen.intersects(Rect2(p.x,p.y,p.w,maxf(1,p.get("h",1)))))
	shown.sort_custom(func(a,b): return a.x<b.x)
	for p in shown:
		if not _names.has(p.id): _names[p.id] = "足場%d"%(_names.size()+1)
	return shown

func view(room, state: Dictionary, slot: int) -> Dictionary:
	var out := {"unassisted":true, "rules":Rules.for_room(room), "players":[], "platforms":[], "devices":[], "hazards":[],
		"dialogue":dialogue.duplicate(true), "cleared":state.cleared, "falls":state.falls}
	var half: Vector2 = room.MAP_CENTER / room.camera.zoom
	var screen := Rect2(room.camera.position-half,half*2)
	for i in 2:
		var actor := _fields(state.players[i],["x","y","vx","vy","grounded","can_jump","can_transform","acting","form","recovering"])
		actor.can_transform = room.has_method("can_change") and room.can_change(i)
		if i==slot:
			if i==1 and actor.form: actor.flight_left = state.players[i].flight_left
			actor.last_action = results[i].duplicate(true)
			if not _recent[i].is_empty(): actor.earlier_inputs = _recent[i].duplicate(true)
		actor.falls = falls[i]
		out.players.append(actor)
	if not happened.is_empty(): out.happened = recent(5)
	for p in _named(state.platforms,screen):
		var box := Rect2(p.x,p.y,p.w,maxf(1,p.get("h",1)))
		if not screen.intersects(box): continue
		var section := box.intersection(screen)
		var floor_view := {"name":_names[p.id],"x":section.position.x,"y":section.position.y,"w":section.size.x,"h":section.size.y}
		if p.has("slope") and screen.has_point(Vector2(p.slope[0],p.slope[1])) and screen.has_point(Vector2(p.slope[2],p.slope[3])):
			floor_view.slope = p.slope.duplicate()
		if state.get("crossing",{}).get("cracks",{}).get(p.id,0)>0: floor_view.cracked = true
		if LOOKS.has(p.get("kind","")): floor_view.kind = LOOKS[p.kind]
		var moves := motion(p.id)
		if not moves.is_empty(): floor_view.motion = moves
		out.platforms.append(floor_view)
	for id in state.devices:
		var d: Dictionary = state.devices[id]
		if not d.get("enabled",true) or not screen.has_point(Vector2(d.x,d.y)): continue
		var item := _fields(d,["x","y","on"])
		item.kind = d.kind if d.kind in ["goal","lever","pad","lift"] else "panel"
		if d.get("who",-1) in [0,1]: item.color = ["yellow","cyan"][d.who]
		if id=="reader": item.kind = "display"
		for shape in ["circle","triangle","square"]:
			if id==shape or id.ends_with("_"+shape): item.symbol = shape
		out.devices.append(item)
	for hazard in state.get("hazards",[]):
		if hazard.get("type")=="pulse":
			out.hazards.append({"y":hazard.pulse_y,"active":hazard.active})
		for x in hazard.x:
			if x<screen.position.x or x>screen.end.x: continue
			var warning := _fields(hazard,["active","half_width","top","pulse_y"])
			warning.x = x
			out.hazards.append(warning)
	var relay: Dictionary = state.get("relay",{})
	if relay.has("pressed"):
		out.pressed = relay.pressed.duplicate()
		out.mistakes = relay.mistakes
		if slot in [0,1]:
			var code: Array = room.private_signal(slot)
			if not code.is_empty(): out.display = code
		if relay.get("phase")=="memory" and relay.has("memory"):
			out.record = {"symbols":relay.memory.history.duplicate(),"lit":relay.memory.actor}
			out.record.question = Rules.MEMORY_QUESTIONS[relay.memory.actor]
			if relay.memory.actor==0:
				out.record.marked_index = relay.memory.history.size()-1-room.MEMORY_FIRST_BACK
				out.record.icons = room.MEMORY_ADVANCE.duplicate()
	var crossing: Dictionary = state.get("crossing",{})
	if crossing.get("kind")=="steam" and crossing.pressure>=1.65 and not crossing.assisted:
		var d: Dictionary = room.here()
		var vent: Dictionary = room.decks[d.order[3]]
		var point := Vector2(vent.x+vent.w*0.5,vent.y)
		if screen.has_point(point):
			out.hazards.append({"x":point.x,"y":point.y,"active":crossing.pressure>=2.45})
	if crossing.get("kind")=="pursuit" and crossing.remaining>=0:
		var front: float = room.Pair.wave_x(room.here())
		if front>=screen.position.x and front<=screen.end.x: out.hazards.append({"x":front,"active":true})
	if crossing.has("power"):
		out.panel = _fields(crossing.power,["volts","heat","target","limit","selected","locked"]).duplicate(true)
		if not out.panel.limit:
			out.panel.erase("limit")
			out.panel.erase("heat")
		out.panel.error = room.power_gate.error
	return out
