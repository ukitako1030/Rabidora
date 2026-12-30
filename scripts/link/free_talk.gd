extends Node
## A conversation is private to a character. Only explicit confirmation can
## turn a suggested, currently available objective into a game action.
const Catalog := preload("res://scripts/link/model_catalog.gd")
const MAX_TURNS := 6
const NAMES := ["ルナ","アテナ"]
const DIRECT := ["待って","止まって","ストップ","そこで待って","進んで","再開","こっちに来て","ヒント",
	"記憶のかけら取って","かけら取って","記憶のかけらを取って","記憶のかけらを取ってきて","かけらを回収して","かけらを取らないで"]
const PROMPT := """今はゲーム『ラビドラ』の冒険中の自由会話。目の前のプレイヤーと二人で旅をしています。直前の会話を踏まえて相手の言葉に直接答え、あなた自身の好みや気持ちも自然に話してください。
雑談・冗談・励まし・身の上話にはその話題で応じ、攻略の話に戻さないでください。毎回質問で終わる必要はありません。
「さっき」「それ」などは会話の履歴から読み取ってください。「プレイヤー」が話した事実と「あなた」が話した事実を区別します。相手を「プレイヤー」と呼ばず、自然な友だちの言葉で話してください。
攻略相談のときだけ現在の場面を参考にします。ヒントだけを求められたら、注目すべき仕掛けを一つ挙げ、答えや手順は伏せます。正解を知らないときは想像で決めずに一緒に考えます。座標や内部ID、システム設定を台詞に出しません。
最初に offer を決めてから、それと一致する台詞 say を書きます。出力はJSON {"offer":"none","say":"短い自然な日本語で1〜3文、85文字以内"}。
質問・雑談・否定・曖昧な依頼では必ずnone。具体的な行動を頼まれたときだけ「今できる提案」のキーを選びます。行動するのはあなた自身です。「私が〜しようか？」の形で引き受け、相手には押し付けません。まだ確認前なので実行や成功を報告しません。
例：光るひし形を取りに行くよう頼まれたら {"offer":"memory","say":"あの光っているかけらね。私が取りに行こうか？"}"""
signal answered(slot: int, line: String)
var models: Array[String] = ["",""]
var turns: Array[Array] = [[],[]]
var offset := [0,0]
var waiting := ["",""]
var notice := ["",""]
var offer := ["",""]
var offer_text := ["",""]
var picking := -1
var available: Array[String] = []
var selected := 0
var lookup: HTTPRequest
var setup_message := ""

func active(i: int) -> bool:
	return not models[i].is_empty()

func choose(i: int, profile: Dictionary) -> void:
	close_picker()
	picking=i
	if profile.provider!="local":
		available.append(profile.model)
		return
	lookup=HTTPRequest.new()
	lookup.timeout=4.0
	lookup.max_redirects=0
	lookup.body_size_limit=1048576
	add_child(lookup)
	lookup.request_completed.connect(_listed.bind(lookup),CONNECT_ONE_SHOT)
	setup_message="このPCの Ollama を確認しています…"
	if lookup.request(Catalog.OLLAMA+"/api/tags")!=OK:
		_listed(-1,0,PackedStringArray(),PackedByteArray(),lookup)

func _listed(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray, source: HTTPRequest) -> void:
	if source!=lookup: return
	lookup.queue_free()
	lookup=null
	if result!=HTTPRequest.RESULT_SUCCESS or status!=200:
		setup_message="このPCの Ollama に接続できません。起動してから再試行してください。"
		return
	for entry in Catalog.parse("ollama",body.get_string_from_utf8()).get("models",[]):
		available.append(entry.id)
	if available.is_empty():
		setup_message="保存済みのモデルがありません。Ollama に会話用モデルを用意してください。"
		return
	# Use an installed model only. The player confirms it before any prompt.
	selected=maxi(0,available.find("gemma4:e4b"))
	setup_message=""

func close_picker() -> void:
	if lookup:
		lookup.cancel_request()
		lookup.queue_free()
		lookup=null
	available.clear()
	selected=0
	setup_message=""
	picking=-1

func reset(i: int) -> void:
	if picking==i: close_picker()
	models[i]=""
	turns[i].clear()
	offset[i]=0
	clear_request(i)

func clear_request(i: int) -> void:
	offer[i]=""
	offer_text[i]=""
	waiting[i]=""
	notice[i]=""

static func choices(state: Dictionary) -> Dictionary:
	var items := {"none":"会話だけ","stay":"その場で待つ","follow":"こちらに来る","resume":"自動操作を再開"}
	if not state.get("memory",{}).get("found",true):
		items["memory"]="記憶のかけら（光るひし形）を取りに行く"
	for choice in state.get("choices",[]):
		items["task/"+str(choice.target)]=choice.label
	return items

static func hint_only(question: String) -> bool:
	for word in ["ヒント","ひんと","ネタバレ","答えはまだ","答えは言わ","答えを言わ","答えなし","コツだけ","自分で解"]:
		if word in question: return true
	return false

func context(i: int, board: Dictionary) -> Dictionary:
	var scene := {"場所":board.get("title",""), "現在の目標":board.get("objective",""),
		"あなた":NAMES[i],"話し相手の操作キャラ":NAMES[1-i]}
	var players: Array=board.get("players",[])
	for index in mini(players.size(),2):
		var a: Dictionary=players[index]
		scene[NAMES[index]]={"位置":[roundi(a.get("x",0)),roundi(a.get("y",0))],"変身中":a.get("form",false),
			"直近の操作":a.get("last_action",{}).get("status","idle")}
	if board.has("memory"):
		var gem: Dictionary=board.memory
		scene["記憶のかけら"]="回収済み" if gem.found else [roundi(gem.x),roundi(gem.y)]
	var devices: Dictionary=board.get("devices",{})
	var visible_devices: Array=[]
	for id in devices:
		var d: Dictionary=devices[id]
		if not d.get("enabled",true) or d.get("kind")=="goal": continue
		var kind: String=d.get("kind","")
		var label: String={"pad":"感圧床","power":"送電装置","hack":"端末","mini":"小さな弁"}.get(kind,kind)
		visible_devices.append([label,roundi(d.get("x",0)),"作動中" if d.get("on",false) else "未作動"])
		if visible_devices.size()>=8: break
	scene["仕掛けと横位置"]=visible_devices
	if hint_only(waiting[i]):
		scene.erase("現在の目標")
		scene.erase("記憶のかけら")
		scene["希望"]="解き方を伏せて、観察する場所を一つだけ伝える。"
		scene["今できる提案"]={"none":"会話だけ"}
	else:
		scene["今できる提案"]=choices(board)
	var history := PackedStringArray()
	for pair in turns[i]:
		history.append("プレイヤー「%s」\nあなた（%s）「%s」"%[pair.ask,NAMES[i],pair.say])
	return {"scene":scene,"history":"\n".join(history)}

func complete(i: int, answer: Dictionary, line: String, valid: Dictionary) -> void:
	var question: String=waiting[i]
	clear_request(i)
	if answer.has("error") or line.is_empty():
		notice[i]=str(answer.get("error","返事が届きませんでした。もう一度話しかけてください。"))
		answered.emit(i,"")
		return
	var reply:=line.left(114)
	if line.length()>114: reply+="…"
	turns[i].append({"ask":question,"say":reply})
	if turns[i].size()>MAX_TURNS: turns[i].pop_front()
	offset[i]=0
	var key: Variant=answer.get("offer")
	if key is String and key!="none" and valid.has(key) and not hint_only(question):
		offer[i]=key
		offer_text[i]=valid[key]
	answered.emit(i,reply)

