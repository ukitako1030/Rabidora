extends RefCounted
## One decision per opportunity, coordinated by game events, never by a frame timer.
## Only the reader gets a private view. The operator works from the spoken message.
const READ := """読み取った記号列「code」を相棒に伝えてください。targets には code を先頭から末尾までそのままコピーしてください。重複も必ず含めます。出力は JSON {"targets":["circle","square","triangle"]} の形式。読み上げをゲームが行います。"""
const INPUT := """相棒が口頭で伝えた残りの記号列「heard」を端末に入力してください。targets には heard の記号を順番どおりに一つずつ書いてください。重複も含めます。返答は JSON {"targets":["circle","square","triangle"]} の形式です。"""
const MEMORY := """memory.history は最初と二回目の通信で聞いた記号を古い順に並べた履歴です。右端を0として back 個だけ左へ数え、history[history.length - 1 - back] の記号を選びます。actor 0 はルナ、1 はアテナです。choices から選んだ記号に対応する自分の target を一つ返してください。丸=circle、三角=triangle、四角=square。記号や数え方を相棒へ短い日本語で伝えます。
返答は JSON {"targets":["選んだtarget"],"say":"相棒への短い一言"} の形式です。"""
const POWER := """power.volts と power.heat の行はルナ(0)、アテナ(1)の順です。各行から一つずつ選んで電圧の合計を target に合わせます。limit が正なら発熱の合計を limit 以下にします。相棒が locked なら相棒の selected の添字を使います。両方が未確定なら有効な組のうちルナの電圧が最も大きい高いルートを優先します。自分が使う添字の power_番号 を choices から選び、予定の電圧を相棒へ短い日本語で伝えます。
返答は JSON {"targets":["選んだtarget"],"say":"相棒への短い一言"} の形式です。"""
const PROMPT := """『ラビドラ』で、今から自分がすることを相棒に一言で伝えます。まず choices から自分が担当する target を一つ選び、次にその label の動作を自分がこれから行うと日本語で宣言します。
出力は JSON {"targets":["選んだtarget"],"say":"自分がこれからすること"}。say は短い自然な口語で、15文字が目安です。場所の左右、使う装置、誰が動くかを label に合わせます。過去の発言を繰り返したり、相棒に指示したり、終わる前に完了を報告したりしません。感圧床が両方空いていればルナが左、アテナが右を優先します。"""

static func ready(state:Dictionary, slot:int) -> bool:
	if not state.has("opportunities"): return true
	var relay: Dictionary = state.get("relay",{})
	if relay.get("phase")=="input":
		if relay.reader==slot: return not relay.has("heard")
		return relay.has("heard")
	return not state.opportunities[slot].is_empty()

static func turn(state:Dictionary,slot:int) -> Dictionary:
	var actor: Dictionary = state.players[slot]
	var other: Dictionary = state.players[1-slot]
	var names := ["ルナ","アテナ"]
	var dialogue := []
	for line in state.dialogue.slice(-3):
		if line.get("actor",-1) in [0,1]:
			dialogue.append({"発言者":names[line.actor],"内容":line.text})
	var view := {"場所":state.get("title",""),"二人の目標":state.get("objective",""),
		"相棒":names[1-slot],"相棒の操作":other.get("last_action",{}),"直前の会話":dialogue,
		"自分の位置":[actor.get("x"),actor.get("y")],"前回の操作":actor.get("last_action",{}),
		"自分":names[slot],"choices":state.choices}
	if state.has("recovery"): view.recovery=state.recovery
	var relay:Dictionary=state.get("relay",{})
	var targets := []
	for option in state.choices: targets.append(option.target)
	var size := 1
	var instruction:=PROMPT
	if relay.get("phase")=="input":
		if relay.reader==slot:
			view = {"code":relay.get("code",[])}
			instruction=READ
			size=0
		else:
			view={"heard":relay.heard.slice(int(relay.progress))}
			instruction=INPUT
			size=view.heard.size()
	elif relay.get("phase")=="memory" and relay.has("memory"):
		view.memory=relay.memory
		instruction=MEMORY
	elif state.get("crossing",{}).has("power") and targets.any(func(id): return id.begins_with("power_")):
		view.power=state.crossing.power
		instruction=POWER
	var schema := {"type":"object","properties":{
		"targets":{"type":"array","items":{"type":"string"},"minItems":size,"maxItems":size},
		"say":{"type":"string","maxLength":60}},
		"required":["targets","say"],"additionalProperties":false}
	if not targets.is_empty(): schema.properties.targets.items.enum=targets
	if instruction in [READ,INPUT]:
		schema.properties.erase("say")
		schema.required=["targets"]
		schema.properties.targets.items.enum=["circle","triangle","square"]
		if size==0:
			schema.properties.targets.minItems=view.code.size()
			schema.properties.targets.maxItems=view.code.size()
	return {"view":view, "schema":schema, "allowed":targets, "size":size, "instruction":instruction}

static func convert(answer:Dictionary, turn_data:Dictionary) -> Dictionary:
	if answer.has("error"): return answer
	var ids:Variant=answer.get("targets")
	if turn_data.size==0:
		if not ids is Array or ids!=turn_data.view.code: return {"error":"読取記号の復唱が一致しません"}
		var words:=PackedStringArray()
		for id in ids: words.append({"circle":"丸","triangle":"三角","square":"四角"}[id])
		return {"say":"、".join(words)+" の順だよ！","action":null}
	if not ids is Array or ids.size()!=turn_data.size:
		return {"error":"操作の数を読み取れませんでした"}
	var steps := []
	for id in ids:
		if not id is String or id not in turn_data.allowed:
			return {"error":"候補外の操作が返されました"}
		steps.append({"cmd":"task","target":id})
	var action:Variant=null
	if steps.size()==1: action=steps[0]
	elif steps.size()>1: action={"cmd":"sequence","steps":steps}
	return {"say":answer.get("say","聞こえたよ。順番に押すね！" if turn_data.instruction==INPUT else ""), "action":action}
