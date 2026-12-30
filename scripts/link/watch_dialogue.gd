extends RefCounted
## Who may speak next while two API players are being watched, and what they
## know at that moment. Lines are requested separately from movement, one at a
## time. The game supplies visible facts only, never a line or a suggestion.

const NAMES := ["ルナ", "アテナ"]
const SYMBOLS := {"circle":"丸","triangle":"三角","square":"四角"}
const PROMPT := """あなたは%s。%sと二人で、仕掛けを解きながら出口を目指すアクションゲームを遊んでいる最中です。二人は対等な友達で、一人称は「私」、くだけた話し言葉で話します。
キャラの操作は別に進んでいます。ここで決めるのは、いま口に出すひと言だけです。返答はJSONのsay。
「起きたこと」「見えているもの」「自分の様子」「相棒の様子」は、画面で実際に見えていることです。「頭の中」は自分だけの考えで、相棒には伝わっていません。
・いま本当に口に出したくなったことを言う。疑問、発見、迷い、文句、頼みごと、何でもいい。特になければ空文字("")。
・画面で見えていることと食い違うことは言わない。もう済んだことを、これからやるように言わない。
・相棒に話しかけられたら、聞かれた中身に自分の考えで答える。見方が違うと思えばそう言う。賛成したり励ましたりする義務はない。
・相棒の言葉をなぞるだけ、同意するだけの返事はしない。会話にまだ出ていない中身がひとつもなければ、空文字にする。
・相棒も同じ画面を見ている。何が光った、何がまだ消えている、といった状態の報告はいらない。それを見て思ったことを言う。
・漠然とした感想より、目の前の具体的な物や出来事について話す。
・会話に一度出た話題や言い回し、文の始め方は繰り返さない。「〜かな」「〜かも」の推測ばかり続けない。思ったことは言い切っていい。
・自分の操作の実況、次の行動の宣言、座標や数値の読み上げ、挨拶はしない。「足場3」のような番号は画面に出ていないので、見た目や位置で言う。
・1文か2文、全部で40字くらいまで。"""
const RELAY := "\n・「伝える記号」は自分にしか見えていない。相棒が入力できるように、記号の順番を省略せず正確に伝える。まだ伝えていなければ最優先で言う。"
const SCHEMA := {"type":"object","additionalProperties":false,"required":["say"],
	"properties":{"say":{"type":"string"}}}

const REST := 5.0
const NOTHING_TO_SAY := 3.5
const SILENCE := 8.0
const REACT := 1.2
const MAX_CHAIN := 4

var clock := 0.0 # Shared with the board watcher, so events and lines compare.
var lines := []
var _busy_until := 0.0
var _quiet_until := 0.0
var _owed := -1
var _chain := 0
var _opener := -1
var _told := [[], []]
var _reacted := 0.0
var _last := -6.5
var _room := 0

func reset(continuing := false) -> void:
	# The conversation goes on through a door. A signal or a pending request
	# from the previous room does not.
	_owed = -1
	_chain = 0
	_told = [[], []]
	_reacted = clock
	_room += 1
	if not continuing:
		lines.clear()
		_last = clock-SILENCE+1.5
		_busy_until = clock
		_quiet_until = clock
		_opener = -1

static func duration(text: String) -> float:
	return clampf(0.7+text.length()*0.16,1.6,8.0)

func hear(slot: int, text: String) -> void:
	lines.append({"room":_room,"who":slot,"text":text})
	if lines.size()>10: lines.pop_front()
	_last = clock
	_busy_until = clock+duration(text)
	_chain = _chain+1 if _owed==slot else 1
	if _chain==1: _opener = slot
	var asking := text.contains("？") or text.contains("?")
	# A remark may be answered once. Only a question keeps the exchange going.
	if _chain==1 or (asking and _chain<MAX_CHAIN):
		_owed = 1-slot
	else:
		_owed = -1
		_quiet_until = _busy_until+REST

func pass_turn(slot: int) -> void:
	if _owed==slot: _owed = -1
	_chain = 0
	_opener = slot
	_quiet_until = maxf(_quiet_until,clock+NOTHING_TO_SAY)

# -1 when nobody has a reason to speak yet.
func due(able: Array, raw, display := [[],[]]) -> int:
	if clock<_busy_until: return -1
	for i in 2:
		if able[i] and not display[i].is_empty() and display[i]!=_told[i]: return i
	if _owed>=0:
		if able[_owed]: return _owed
		_owed = -1
	var turn := 1-_opener if _opener>=0 else 0
	for item in raw.happened:
		if item.at<=_reacted or clock-item.at>6.0: continue
		if clock-item.at<REACT*0.5: return -1
		var weight: bool = item.kind!="fall" or raw.streak[item.who]!=1
		if clock<_quiet_until and not (weight and clock>_busy_until+REACT): continue
		_reacted = raw.happened.back().at
		return _pick(turn,able)
	if clock>=_quiet_until and clock-_last>=SILENCE:
		return _pick(turn,able)
	return -1

static func _pick(turn: int, able: Array) -> int:
	return turn if able[turn] else 1-turn if able[1-turn] else -1

func told(slot: int, display: Array) -> void:
	_told[slot] = display.duplicate()

static func doing(raw, i: int, actor) -> String:
	if raw._down[i]: return "落ちて足場に戻るところ"
	if actor.form: return "月の姿" if i==0 else "フクロウの姿で飛んでいる" if not actor.grounded else "フクロウの姿"
	if raw.streak[i]>=2 and raw.clock-_since(raw,i)<8.0: return "同じあたりで%d回続けて落ちた"%raw.streak[i]
	if raw.still[i]>=2.0: return "%d秒くらい同じ場所にいる"%int(raw.still[i])
	return "動いている"

static func _since(raw, i: int) -> float:
	for k in range(raw.happened.size()-1,-1,-1):
		if raw.happened[k].kind=="fall" and raw.happened[k].who==i: return raw.happened[k].at
	return -99.0

# The machines on screen in plain words. Private displays are not among them.
static func scene(room, raw) -> Array:
	var out := []
	if "devices" in room:
		var half: Vector2 = room.MAP_CENTER/room.camera.zoom
		var screen := Rect2(room.camera.position-half,half*2)
		for d in room.devices.values():
			if not d.get("enabled",true) or not screen.has_point(Vector2(d.x,d.y)): continue
			var label: String = "出口" if d.kind=="goal" else raw.device_name(room,d)
			if label.is_empty(): continue
			out.append(label+("" if d.kind=="goal" else "（光っている）" if d.on else "（消えている）"))
	if "decks" in room:
		for i in 2:
			for id in room.decks:
				var d: Dictionary = room.decks[id]
				var a = room.players[i]
				if not d.enabled or not a.grounded or absf(a.position.y-d.y)>8 or a.position.x<d.x-18 or a.position.x>d.x+d.w+18: continue
				var moves: String = raw.motion(id)
				if not moves.is_empty(): out.append(NAMES[i]+"が乗っている足場は"+moves)
				break
	return out

func context(slot: int, room, raw, rules: Dictionary, display: Array) -> Dictionary:
	var a = room.players[slot]
	var b = room.players[1-slot]
	var gap: Vector2 = b.position-a.position
	var place := "すぐ隣" if gap.length()<130 else "少し離れた" if gap.length()<420 else "かなり離れた"
	if gap.length()>=130: place += ("右" if gap.x>0 else "左") if absf(gap.x)>absf(gap.y) else ("下" if gap.y>0 else "上")
	# Machines from the last room are gone, so its lines are kept apart.
	var talk := []
	var before := []
	for line in lines: (talk if line.room==_room else before).append(NAMES[line.who]+"「"+line.text+"」")
	var out := {"今の目的":rules.goal, "自分の役目":[rules.luna,rules.athena][slot], "相棒の役目":[rules.luna,rules.athena][1-slot],
		"起きたこと":raw.recent(6), "見えているもの":scene(room,raw),
		"自分の様子":doing(raw,slot,a)+"。落ちた回数%d"%raw.falls[slot],
		"相棒の様子":doing(raw,1-slot,b)+"。落ちた回数%d。自分から見て%sにいる"%[raw.falls[1-slot],place],
		"頭の中":raw.notes[slot].think, "会話":talk}
	if not before.is_empty(): out["前の部屋での会話（そこの仕掛けはもうない）"] = before.slice(-3)
	if _owed==slot: out["相棒から今かけられた言葉"] = lines.back().text
	if not display.is_empty(): out["伝える記号"] = display.map(func(s): return SYMBOLS.get(s,s))
	return {"slot":slot,"view":out,"relay":not display.is_empty()}

static func instruction(talk: Dictionary) -> String:
	return PROMPT%[NAMES[talk.slot],NAMES[1-talk.slot]]+(RELAY if talk.relay else "")
