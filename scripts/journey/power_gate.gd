extends RefCounted
## Two contributions, one route. Gameplay consumes only horizontal and use
## inputs. A hint, a bot or a network task cannot submit the other player's pick.
const Pairs := preload("res://scripts/journey/power_pairs.gd")
const STILL := preload("res://scripts/partner_plan.gd").STILL
const NAMES := ["ルナ","アテナ"]
var board: Dictionary
var selected := [0,0]
var locked := [false,false]
var previous_axis := [0,0]
var last_pick := [-1.0,-1.0]
var last_move := [-1.0,-1.0]
var requested := [-1,-1]
var age := 0.0
var finish := 0.0
var attempts := 0
var feedback := ""
var error := false
var high := false

func _init(seed_value: int, advanced: bool) -> void:
	board = Pairs.make(seed_value,advanced)

func snapshot() -> Dictionary:
	var state := board.duplicate(true)
	state.merge({"selected":selected.duplicate(),"locked":locked.duplicate(),"feedback":feedback})
	return state

func volts(i: int) -> int:
	return board.volts[i][selected[i]]

func heat(i: int) -> int:
	return board.heat[i][selected[i]]

func _pick(upper: bool) -> Vector2i:
	for pair in Pairs.solutions(board):
		if (board.volts[0][pair.x]>board.volts[1][pair.y])==upper: return pair
	return Vector2i(-1,-1)

func _partner_match(i: int) -> int:
	for pair in Pairs.solutions(board):
		if pair[i]==selected[i]: return pair[1-i]
	return -1

func advice(upper: bool) -> String:
	var pair := _pick(upper)
	var total := "、熱は%d"%[board.heat[0][pair.x]+board.heat[1][pair.y]] if board.limit else ""
	return "%sならルナ%dVとアテナ%dVで%dV%sだよ。"%["上" if upper else "下",board.volts[0][pair.x],board.volts[1][pair.y],board.target,total]

func hint() -> String:
	for i in 2:
		if locked[i]:
			if _partner_match(i)<0: return _why_not(i)
			return "%sが%dVなら、%sは%d－%d＝%dV。"%[NAMES[i],volts(i),NAMES[1-i],board.target,volts(i),board.target-volts(i)]
	if attempts>=2: return advice(true)
	var heat_rule := "　熱の合計は%d以下。"%board.limit if board.limit else ""
	return "目標の%dVから片方の数を引き、残りを相棒の列で探そう。"%board.target+heat_rule

func _why_not(i: int) -> String:
	var left: int = board.target-volts(i)
	if left in board.volts[1-i]:
		return "あと%dVだと熱が上限を超えるよ。別の組み合わせを探そう。"%left
	return "%sの列に%dVはないよ。%sの電源を変えよう。"%[NAMES[1-i],left,NAMES[i]]

func options(i: int) -> Array[Dictionary]:
	var choices: Array[Dictionary] = []
	if finish>0 or locked[i]: return choices
	for j in board.volts[i].size():
		var suffix := "・熱%d"%board.heat[i][j] if board.limit else ""
		choices.append({"target":"power_%d"%j,"label":"%dV%sを選ぶ"%[board.volts[i][j],suffix]})
	return choices

func task(i: int, index: int) -> Dictionary:
	if locked[i] or finish>0: return {"finished":true}
	if index<0 or index>=board.volts[i].size(): return {"error":"target_unavailable"}
	if age<0.3 or age-last_move[i]<0.13 or previous_axis[i]!=0: return STILL
	var step := signi(index-int(selected[i]))
	return {"axis":float(step),"use":step==0,"jump":false,"form":false,"vertical":0.0}

func guide(g,i: int) -> Dictionary:
	if finish>0 or age<0.7: return STILL
	if locked[i]:
		if requested[i]>=0 and requested[i]!=selected[i]:
			return {"axis":float(signi(requested[i]-selected[i])),"use":false,"jump":false,"form":false}
		return STILL
	var other := 1-i
	var index: int = requested[i]
	if index<0:
		if locked[other]:
			if age-last_pick[other]<0.65: return STILL
			index = _partner_match(other)
			if index<0: return STILL
		elif g.is_auto(i) and not g.is_auto(other):
			# A solo player chooses the route. Offer calculations on request.
			return STILL
		else:
			if i==1 and age<1.9: return STILL
			index = _pick(true)[i]
	return task(i,index)

func order(g,i: int,query: String) -> String:
	if finish>0: return feedback
	var upper := query in ["上の道で計算して","上の道にしよう","上でお願い","上の道","計算して"]
	if not upper and query not in ["下の道で計算して","下の道にしよう","下でお願い","下の道"]: return ""
	var pair := _pick(upper)
	var action := {"cmd":"guide"}
	if g.host.link.controlled(i):
		if locked[i]: return advice(upper)
		action = {"cmd":"task","target":"power_%d"%pair[i]}
	if g.host.pilot.accept(g,i,action).ok:
		requested[i] = pair[i]
	return advice(upper)

func _commit(g) -> void:
	var total := volts(0)+volts(1)
	var load_sum := heat(0)+heat(1)
	error = true
	if total!=board.target:
		var diff: int = board.target-total
		feedback = "%d ＋ %d ＝ %dV　%s"%[volts(0),volts(1),total,("あと%dV"%diff if diff>0 else "%dV 多い"%(-diff))]
	elif load_sum>board.limit:
		feedback = "電圧はぴったり！　熱が %d ＋ %d ＝ %d。上限の%dを超えたよ。"%[heat(0),heat(1),load_sum,board.limit]
	else:
		error = false
		high = volts(0)>volts(1)
		feedback = "%d ＋ %d ＝ %dV　%sに送電！"%[volts(0),volts(1),total,"上の固定足場" if high else "下の揺れる足場"]
		g.audio.cue("link")
		g._event("power_high" if high else "power_low")
		finish = age+1.25
		return
	attempts+=1
	locked = [false,false]
	requested = [-1,-1]
	g.audio.cue("denied")
	g._event("power_retry")

func tick(g,dt: float) -> bool:
	age+=dt
	if finish>0: return age>=finish
	for i in 2:
		var input: Dictionary = g.last_inputs[i]
		var axis := signi(roundi(input.axis))
		var moved: bool = axis!=0 and axis!=previous_axis[i]
		previous_axis[i] = axis
		if age<0.22: continue
		if moved:
			locked[i] = false
			selected[i] = posmod(selected[i]+axis,board.volts[i].size())
			last_move[i] = age
			feedback = ""
			error = false
			g.audio.cue("switch")
		if input.use:
			locked[i] = not locked[i]
			last_pick[i] = age
			if not locked[i]: requested[i] = -1
			error = false
			feedback = ""
			if locked[i]:
				g.audio.cue("plate")
				feedback = "%s  %dV　　残り %dV"%[NAMES[i],volts(i),board.target-volts(i)]
				if g.is_auto(i) and not locked[1-i]:
					g._say(i,"%dVを出すね。あと%dV、届く？"%[volts(i),board.target-volts(i)],1.75)
	if locked[0] and locked[1]:
		_commit(g)
		if not error and g.is_auto(0) and g.is_auto(1):
			var second := 1 if last_pick[0]<=last_pick[1] else 0
			g._say(second,"私の%dVでぴったり。%sへ行こう！"%[volts(second),"上" if high else "下"],1.9)
	else:
		for i in 2:
			if not g.unassisted_watch() and locked[i] and age-last_pick[i]>=0.95 and _partner_match(i)<0:
				error = true
				feedback = _why_not(i)
				locked[i] = false
				requested[i] = -1
				attempts+=1
				g.audio.cue("denied")
				g._event("power_retry",i)
	return false

func energize(g,d: Dictionary) -> void:
	d.route = "high" if high else "low"
	var heights := [531,460,392] if high else [651,613,553]
	for j in heights.size():
		var deck: Dictionary = g.decks[d.order[j+2]]
		g._move(deck.id,deck.x,heights[j],false)
	g.devices[d.switches[1]].y = heights[2]
	if not high: d.window+=1.0
	g.art.burst(Vector2(d.x+489,568),Color("ffdf71") if high else Color("60e4ff"),20)
