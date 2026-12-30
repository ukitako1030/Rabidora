extends RefCounted
## The same board is used for local play, external partners and broadcasts.
## Send only public observations and the appropriate seat's conversation state.
const IDS := "ABCDEF"
const VERSION := 1
const REVEAL_SECONDS := 8.0
var cells := []
var lines := []
var solution := -1
var mode := "solo"
var human := 0
var external := [false,false]
var guide := false
var phase := "play"
var picks := [0,0]
var locked := [false,false]
var ready := [false,false]
var errors := ["",""]
var rejected := []
var asked := false
var reveal := false
var candidates := ""
var attempts := 0
var japanese := []
var translated := false
var elapsed := 0.0
var result_time := 0.0
var reason := ""
var message := ""
var _bounds := []
var _decision := -1
const TextTasks := preload("res://scripts/puzzles/text_tasks.gd")
const TOPICS := ["language","circuit","logs","restore","logic"]
const LABELS := ["多言語","電気回路","通信ログ","文章復元","論理"]
var topic := ""
var quiz := {}
var coach := false
var explaining := false
var explanation := ""
var explanation_error := ""
var reading := false
var thinking := false
## Two AI players compare their answers aloud before they submit one.
## Every line, choice and change of mind is the model's own.
const NAMES := ["ルナ","アテナ"]
const MAX_LINES := [10,8,6]
const MAX_ATTEMPTS := 3
var consult := false
var require_agreement := false
var talk := []
var thoughts := ["",""]
var settled := [false,false]
var opening_picks := [-1,-1]
var gave_up := false
var _open := false
var _turn := -1
var _spoken := 0
var _missed := [0,0]
var _next := {}
var _quiet := 0.0

func setup_quiz(category: String, layout: int, player_mode: int, connections: Array) -> void:
	_assign(player_mode,connections,false)
	topic = category
	quiz = TextTasks.make(topic,layout)
	solution = quiz.solution
	lines = quiz.lines
	japanese = quiz.get("translations",lines)
	_reset()

func _assign(player_mode: int, connections: Array, allow_guide: bool) -> void:
	human = 1 if player_mode==2 else 0
	external = connections.duplicate()
	guide = allow_guide
	if player_mode==0: mode = "pair"
	elif player_mode==3: mode = "watch"
	elif external[1-human]: mode = "hybrid"
	else: mode = "solo"


func setup(layout: int, player_mode: int, connections: Array, allow_guide: bool) -> void:
	_assign(player_mode,connections,allow_guide)
	var rng := RandomNumberGenerator.new()
	rng.seed = layout
	var v := rng.randi_range(10,18)
	var a := rng.randi_range(2,6)
	_bounds = [v,v+6,a,a+4,v+3]
	lines = [
		"電圧は %d V 以上" % v,
		"電圧は %d V 以下" % (v+6),
		"電流は %d A 以上" % a,
		"電流は %d A 以下" % (a+4),
		"電圧 %d V の機器は使用禁止" % (v+3)
	]
	japanese = lines
	if mode in ["hybrid","watch"] and external.has(true):
		lines = [
			"Voltage must be at least %d V." % v,
			"Tension maximale : %d V." % (v+6),
			"电流不得低于 %d A。" % a,
			"전류는 %d A 이하여야 합니다." % (a+4),
			"%d V का उपयोग न करें।" % (v+3)
		]
	# Three pass inspection, three are connected. Only one passes both.
	var parts := [[v+rng.randi_range(0,1),a+rng.randi_range(0,4)],
		[v+rng.randi_range(5,6),a+rng.randi_range(0,4)],
		[v+2*rng.randi_range(1,2),a+rng.randi_range(0,4)]]
	var valid := rng.randi_range(0,2)
	for i in 3:
		cells.append({"v":parts[i][0],"amps":parts[i][1],"ok":i==valid})
	var invalid := [[v-1,a+2],[v+7,a+1],[v+2,a-1],[v+4,a+5],[v+3,a+3]]
	for i in 3:
		var item: Array = invalid.pop_at(rng.randi_range(0,invalid.size()-1))
		cells.append({"v":item[0],"amps":item[1],"ok":i!=2})
	for i in range(5,0,-1):
		var j := rng.randi_range(0,i)
		var temp = cells[j]
		cells[j] = cells[i]
		cells[i] = temp
	for i in 6:
		if cells[i].ok and _valid_meter(cells[i]): solution = i
	_reset()

func _valid_meter(c: Dictionary) -> bool:
	return c.v>=_bounds[0] and c.v<=_bounds[1] and c.amps>=_bounds[2] and c.amps<=_bounds[3] and c.v!=_bounds[4]

func _reset() -> void:
	explaining = false
	explanation = ""
	explanation_error = ""
	reading = false
	thinking = false
	phase = "play"
	ready.fill(false)
	locked.fill(false)
	errors.fill("")
	asked = false
	reveal = false
	candidates = ""
	elapsed = 0.0
	result_time = 0.0
	reason = ""
	message = ""
	_decision = -1
	for i in 2:
		picks[i] = -1 if is_ai(i) else 0

func is_ai(i: int) -> bool:
	return mode=="watch" or (mode=="hybrid" and i!=human)

func reserve(i: int, action: Dictionary) -> Dictionary:
	var choice = action.get("choice")
	if phase!="play" or i not in [0,1] or not is_ai(i) or not external[i] or ready[i] or _open or action.get("cmd")!="reserve" or not choice is String or choice.length()!=1 or not IDS.contains(choice):
		return {"ok":false,"error":"invalid_reservation"}
	if topic and IDS.find(choice)>=quiz.options.size(): return {"ok":false,"error":"invalid_choice"}
	picks[i] = IDS.find(choice)
	if mode=="hybrid" and action.get("candidates") is String:
		var hints: String = action.candidates
		for letter in IDS:
			if letter in hints: candidates += letter
		if candidates.length()!=3: candidates = ""
	ready[i] = true
	errors[i] = ""
	if _turn<0: _turn = i
	return {"ok":true}

func observation() -> Dictionary:
	if topic:
		return {"kind":"quiz","question":quiz.question,"options":quiz.options,"lines":lines,
			"rejected":rejected.duplicate(),"ready":ready.duplicate()}
	var devices := []
	for i in 6:
		var c: Dictionary = cells[i]
		devices.append({"id":IDS[i],"v":c.v,"amps":c.amps,"connected":c.ok})
	return {"lines":lines.duplicate(),"cells":devices,"ready":ready.duplicate(),
		"rejected":rejected.duplicate(),"rules":"点検記録の全条件を満たし、配線がつながった電源を1台選ぶ。vは電圧、ampsは電流、connectedは導通。"}

func select(i: int, index: int) -> void:
	if phase!="play" or is_ai(i): return
	picks[i] = posmod(index,quiz.options.size() if topic else 6)
	locked[i] = false
	message = ""

func confirm(i: int) -> void:
	if phase!="play" or is_ai(i): return
	locked[i] = not locked[i]
	if mode=="pair":
		if not locked[0] or not locked[1]: return
		if picks[0]!=picks[1]:
			message = "選んだ答えが違います。相談して選び直そう"
			locked.fill(false)
			return
	_judge(picks[i])

func _judge(index: int) -> void:
	if topic:
		phase = "won" if index==solution else "wrong"
		reason = quiz.reason if phase=="won" else "条件を見直して、もう一度挑戦しよう"
		if phase=="wrong" and not rejected.has(IDS[index]): rejected.append(IDS[index])
		message = ""
		return
	var c: Dictionary = cells[index]
	phase = "won" if index==solution else "wrong"
	message = ""
	if phase=="won":
		reason = "%s は %d V・%d A。全条件を満たし、導通あり" % [IDS[index],c.v,c.amps]
	elif not _valid_meter(c):
		reason = "%s の数値は点検記録の条件に合いません" % IDS[index]
	else:
		reason = "%s は数値が正常ですが、配線が切れています" % IDS[index]
	if phase=="wrong" and not rejected.has(IDS[index]): rejected.append(IDS[index])

func choices() -> Array:
	var count: int = quiz.options.size() if topic else 6
	return Array(IDS.left(count).split("")).filter(func(id): return id not in rejected)

func correct_reason() -> String:
	if topic: return quiz.reason
	var c: Dictionary = cells[solution]
	return "%s は %d V・%d A。全条件を満たし、導通あり" % [IDS[solution],c.v,c.amps]

func _agreed() -> bool:
	return _spoken>=2 and picks[0]>=0 and picks[0]==picks[1] and settled[0] and settled[1]

func _finished() -> bool:
	return _agreed() or _missed.max()>=3 or _spoken>=MAX_LINES[mini(attempts,2)]

## The player whose line is needed now. The next line is written while the last is read.
func speaker() -> int:
	if not consult or phase!="play" or not _open or _decision>=0 or not _next.is_empty() or _finished(): return -1
	return _turn

func hear(i: int, say: String, answer: Dictionary) -> void:
	if i!=speaker(): return
	if say.is_empty():
		miss(i)
		return
	_next = {"who":i,"text":say,"choice":answer.get("choice"),"settled":answer.get("settled")==true,
		"think":answer.think if answer.get("think") is String else ""}

func miss(i: int) -> void:
	if i!=speaker(): return
	# Asked once more for a quicker answer, then the partner goes on.
	_missed[i] += 1
	if _missed[i]>=2: _turn = 1-i

func _say() -> void:
	var i: int = _next.who
	var before: int = picks[i]
	if _next.choice in choices(): picks[i] = IDS.find(_next.choice)
	settled[i] = _next.settled and _next.choice in choices()
	thoughts[i] = _next.think
	talk.append({"who":i,"text":_next.text,"pick":picks[i],"before":before,"attempt":attempts})
	_quiet = 1.0+_next.text.length()*0.17
	_spoken += 1
	_turn = 1-i
	_next = {}

func _discuss(dt: float) -> String:
	if phase=="unresolved": return ""
	if phase!="play":
		result_time += dt
		if phase=="won" or gave_up: return "next" if result_time>=5.0 else ""
		return "retry" if result_time>=3.0 else ""
	elapsed += dt
	if not _open:
		var answered: bool = ready[0] or ready[1]
		for i in 2: answered = answered and (ready[i] or not errors[i].is_empty())
		if elapsed>=REVEAL_SECONDS and answered:
			_open = true
			opening_picks = picks.duplicate()
			_quiet = 1.5
		return ""
	if _decision>=0:
		result_time += dt
		if result_time>=2.0:
			result_time = 0
			_judge(picks[_decision])
			if phase=="wrong" and (attempts+1>=MAX_ATTEMPTS or choices().size()<2):
				gave_up = true
				reason = "正解は%s。%s" % [IDS[solution],correct_reason()]
		return ""
	_quiet = maxf(0,_quiet-dt)
	if _quiet>0: return ""
	if not _next.is_empty():
		_say()
		return "said"
	if _finished():
		if require_agreement and not _agreed():
			phase = "unresolved"
			reason = "二人の同意がそろいませんでした。Enter で再相談、S 長押しでスキップ"
			return ""
		_decision = attempts%2
		if picks[_decision]<0: _decision = 1-_decision
		result_time = 0
		if picks[_decision]<0:
			phase = "wrong"
			gave_up = true
			reason = "答えがまとまりませんでした。正解は%s。%s" % [IDS[solution],correct_reason()]
	return ""

func _resume_talk() -> void:
	phase = "play"
	reason = ""
	_decision = -1
	result_time = 0
	_quiet = 0
	_spoken = 0
	_missed.fill(0)
	settled.fill(false)
	gave_up = false
	for i in 2:
		if picks[i]>=0 and IDS[picks[i]] in rejected: picks[i] = -1

## What one player knows about the talk. Never a solution, never the partner's thoughts.
func consult_view(i: int) -> Dictionary:
	if not _open: return {"stage":"first"}
	var said := []
	for line in talk.slice(-14):
		var mark := "" if line.attempt==attempts else "（前の挑戦）"
		said.append("%s%s「%s」" % [mark,NAMES[line.who],line.text])
	var letter := func(slot): return IDS[picks[slot]] if picks[slot]>=0 else "未定"
	return {"stage":"talk","slot":i,"late":_missed[i]>0,"opening":talk.is_empty(),"choices":choices(),"view":{"選べる答え":"・".join(choices()),"自分の今の答え":letter.call(i),"相棒の今の答え":letter.call(1-i),
		"自分のさっきの考え":thoughts[i],"会話":said,"提出してはずれた答え":rejected.duplicate()}}

## Public MCP view for a claimed seat. The queued line and private notes stay local.
func mcp_consult_view(slot: int) -> Dictionary:
	var next := "wait"
	if phase!="play": next = "result"
	elif not _open and not ready[slot]: next = "reserve"
	elif speaker()==slot: next = "consult"
	var state := {"next":next,"turn":talk.size(),"choices":choices(),"open":_open,
		"attempt":attempts+1,"gave_up":gave_up,"retrying":phase=="wrong" and not gave_up,
		"lines_left":maxi(0,MAX_LINES[mini(attempts,2)]-_spoken)}
	if _open:
		state.speaker = speaker()
		state.opening_picks = opening_picks.map(func(p): return IDS[p] if p>=0 else "")
		state.picks = picks.map(func(p): return IDS[p] if p>=0 else "")
		state.settled = settled.duplicate()
		state.lines = []
		for line in talk.slice(-14):
			state.lines.append({"player":line.who,"say":line.text,"attempt":line.attempt+1,
				"choice":IDS[line.pick] if line.pick>=0 else ""})
	return state

func mcp_consult(slot: int, action: Dictionary, say: String) -> Dictionary:
	if not consult or not require_agreement or speaker()!=slot or action.get("turn")!=talk.size():
		return {"ok":false,"error":"wrong_turn"}
	if not action.get("settled") is bool or say.is_empty() or say.length()>80:
		return {"ok":false,"error":"invalid_consult"}
	if action.get("choice") not in choices():
		return {"ok":false,"error":"invalid_choice"}
	hear(slot,say,{"choice":action.choice,"settled":action.settled})
	return {"ok":true}

func advance(dt: float) -> String:
	if consult: return _discuss(dt)
	if phase!="play":
		result_time += dt
		if mode=="watch" and result_time>=3.5:
			if phase=="won": return "next"
			if attempts>=2: return "stop"
			return "retry"
		return ""
	elapsed += dt
	if coach and ready[1-human] and elapsed>=3.0: reveal = true
	if mode!="watch": return ""
	for i in 2:
		if guide and not external[i] and not ready[i]:
			# Explicit local guide, never substituted for an external participant.
			picks[i] = solution
			ready[i] = true
	if elapsed<REVEAL_SECONDS or not (ready[0] and ready[1]): return ""
	if _decision<0:
		_decision = attempts%2
		result_time = 0
	result_time += dt
	if result_time>=2.5:
		result_time = 0
		_judge(picks[_decision])
	return ""

func retry() -> void:
	if phase!="unresolved": attempts += 1
	if consult: _resume_talk()
	else: _reset()

func view() -> Dictionary:
	var shown := picks.duplicate()
	var wait := 0
	var note := message
	if mode=="watch":
		wait = maxi(0,ceili(REVEAL_SECONDS-elapsed))
		if _decision<0: shown.fill(-1)
		if phase=="play":
			if _decision>=0:
				note = "二人の答えが一致しました" if picks[0]==picks[1] else "意見が分かれました。P%d の案を試します" % (_decision+1)
			elif consult: note = ""
			elif not guide and external.has(false):
				note = "補助なし観戦には二人のAI接続が必要です"
			elif guide and external.has(false):
				note = "未接続の枠は内蔵ガイドが担当しています"
			else: note = "公開まで各自で考えます" if wait else "AIの回答を待っています"
	elif mode=="hybrid":
		var other := 1-human
		if not reveal: shown[other] = -1
		if not asked: note = "T で相棒に点検記録の読み取りを頼めます"
		elif shown[other]>=0: note = "相棒の提案は %s。最後はあなたが選べます" % IDS[picks[other]]
		elif ready[other] and candidates.is_empty():
			note = "候補の一覧は届きませんでした。T で最終案だけ確認できます"
		elif ready[other]:
			note = "相棒が数値から選んだ候補は %s・%s・%s。配線を確かめよう" % [candidates[0],candidates[1],candidates[2]]
		else: note = "相棒に確認中です。先に送電することもできます"
	for i in 2:
		if not errors[i].is_empty() and phase=="play":
			note = "P%d から回答なし。%s" % [i+1,"S長押しで先へ" if mode=="watch" else "日本語の記録で続けられます"]
	if coach and phase=="play":
		var partner := 1-human
		var name := "アテナ" if human==0 else "ルナ"
		if errors[partner]: note = name+"から回答なし。自分で選んで続けられます"
		elif not reveal: note = name+"が考えています。先に自分で答えてもOK"
		elif thinking: note = "自分で考え中　／　T で相棒の提案に戻る"
		else: note = "%s「%s だと思う。説明も聞く？」" % [name,IDS[picks[partner]]]
		if thinking: shown[partner] = -1
	var local_record: bool = translated or phase=="won" or (mode=="hybrid" and not errors[1-human].is_empty())
	if consult and _open: shown = picks.duplicate()
	var latest := ["",""]
	for line in talk:
		if line.attempt==attempts: latest[line.who] = line.text
	return {"consult":consult,"open":_open,"deciding":_decision>=0,"latest":latest,"lines_said":talk.size(),
		"speaker":speaker(),"settled":settled.duplicate(),"opening_picks":opening_picks.duplicate(),
		"speaking":talk.back().who if talk and _open and talk.back().attempt==attempts else -1,
		"attempt":attempts+1,
		"rejected":rejected.duplicate(),"gave_up":gave_up,"errors":errors.duplicate(),"coach":coach,"proposed":coach and reveal and not thinking,"thinking":thinking,
		"reading":reading,"explaining":explaining,"explanation":explanation,"explanation_error":explanation_error,
		"topic":topic,"quiz_title":quiz.get("title",""),"question":quiz.get("question",""),"options":quiz.get("options",[]),
		"mode":mode,"cells":cells,"lines":japanese if local_record else lines,"human":human,"asked":asked,
		"translate":lines!=japanese and phase!="won","translated":local_record,
		"can_reveal":asked and not reveal and ready[1-human],
		"phase":phase,"reason":reason,"wait":wait,"message":note,"picks":shown,
		"locked":locked.duplicate(),"ready":ready.duplicate(),"solution":solution if phase=="won" or gave_up else -1}
