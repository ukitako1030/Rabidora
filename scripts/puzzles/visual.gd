extends "res://scripts/puzzles/emergency.gd"

var kind: String
var task: Dictionary
var frames := []

func setup_visual(category: String, data: Dictionary, player_mode: int, connections: Array) -> void:
	kind = category
	task = data
	human = 1 if player_mode==2 else 0
	external = connections.duplicate()
	if player_mode==0: mode = "pair"
	elif player_mode==3: mode = "watch"
	elif external[1-human]: mode = "hybrid"
	else: mode = "solo"
	solution = task.solution
	_reset()

func observation() -> Dictionary:
	var rules := "画像から1つ選ぶ。"
	match kind:
		"space": rules = "同じ4つの立体を順に左へ90度ずつ回した4枚。"
		"cube": rules = "同じ立方体の初期状態、左に180度、さらに上に90度回した3枚。"
		"motion","dots": rules = "時間順に並んだ4枚の画像。"
	return {"kind":kind,"question":task.question,"options":task.options,"frames":frames if mode=="watch" or asked else [],
		"rules":rules,"ready":ready.duplicate(),"rejected":rejected.duplicate()}

func reserve(i: int, action: Dictionary) -> Dictionary:
	if action.get("choice") not in ["A","B","C","D"].slice(0,task.options.size()) or (mode=="hybrid" and not asked):
		return {"ok":false,"error":"invalid_reservation"}
	return super.reserve(i,action)

func select(i: int, index: int) -> void:
	super.select(i,posmod(index,task.options.size()))

func confirm(i: int) -> void:
	super.confirm(i)
	if message: message = "選んだ答えが違います。相談して選び直そう"

func choices() -> Array:
	return Array(IDS.left(task.options.size()).split("")).filter(func(id): return id not in rejected)

func correct_reason() -> String:
	return task.reason

func _judge(index: int) -> void:
	phase = "won" if index==solution else "wrong"
	message = ""
	reason = task.reason if phase=="won" else "もう一度よく見てみよう"
	if phase=="wrong" and not rejected.has(IDS[index]): rejected.append(IDS[index])

func view() -> Dictionary:
	var result := super.view()
	for key in ["title","question","options"]: result[key] = task[key]
	result.kind = kind
	if mode=="hybrid":
		var partner := 1-human
		if errors[partner]: result.message = "相棒から回答なし。自分で選んで続けられます"
		elif not asked: result.message = "自分で選ぶか、「相棒に聞く」で画像を送れます"
		elif not ready[partner]: result.message = "相棒が確認中です。先に決定できます"
		elif not reveal: result.message = "相棒の答えが届きました。T で表示"
		else: result.message = "相棒の提案は %s。あなたの答えを選んで決定しましょう" % IDS[picks[partner]]
	elif mode=="watch" and (errors[0] or errors[1]) and not _open:
		result.message = "画像の回答が届きませんでした。S 長押しでスキップできます"
	if phase!="play": result.message = ""
	return result
