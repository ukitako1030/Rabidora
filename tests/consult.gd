extends "res://tests/flow.gd"
# Two API players: private answers, an open talk, a joint answer, a second try.

const Cloud := preload("res://scripts/link/cloud_partner.gd")
const Board := preload("res://scripts/puzzles/emergency.gd")
const Visual := preload("res://scripts/puzzles/visual.gd")
const Consult := preload("res://scripts/puzzles/consult.gd")

class MemoryKeys extends "res://scripts/api_keys.gd":
	var saved := ""
	func save(_target:String, key:String, _model := "") -> bool:
		saved = key
		return true
	func read(_target:String) -> Dictionary:
		return {"key":saved,"model":"","error":false}
	func forget(_target:String) -> bool:
		saved = ""
		return true

class FakeCloud extends Cloud:
	var sent := []
	var waiting := {}

	func send(slot: int, configuration: Dictionary, prompt: String, state: Dictionary, context: Dictionary) -> bool:
		sent.append({"slot":slot, "state":state, "context":context, "request":make_request(configuration, [], slot, prompt, state)})
		waiting[slot] = context
		return true

	func busy(slot: int) -> bool:
		return waiting.has(slot)

	func cancel(slot: int, _clear_history := false) -> void:
		waiting.erase(slot)

	func reply(slot: int, body: Dictionary) -> void:
		var context: Dictionary = waiting[slot]
		waiting.erase(slot)
		completed.emit(slot, body, context)


func board(layout := 5) -> Board:
	var b := Board.new()
	b.setup_quiz("circuit",layout,3,[true,true])
	b.consult = true
	return b

func said(b: Board, slot: int, text: String, choice: String, done: bool) -> void:
	check(b.speaker()==slot,"turn of %d for %s" % [slot,text])
	b.hear(slot,text,{"choice":choice,"settled":done,"think":"memo"})
	for i in 200:
		if b.advance(0.1)=="said": return
	check(false,"line never shown: "+text)

func opened(b: Board, first: String, second: String) -> void:
	b.reserve(0,{"cmd":"reserve","choice":first})
	b.advance(7.9)
	b.reserve(1,{"cmd":"reserve","choice":second})
	check(b.speaker()<0 and b.view().picks==[-1,-1] and b.consult_view(0)=={"stage":"first"},"answers stay sealed")
	b.advance(0.2)
	check(b.speaker()==0 and b.view().picks[1]>=0,"the first to answer opens the talk")

func check_board() -> void:
	var b := board()
	var right: String = Board.IDS[b.solution]
	var wrong: String = Board.IDS[(b.solution+1)%6]
	var other: String = Board.IDS[(b.solution+2)%6]
	opened(b,wrong,other)
	said(b,0,"こっちだと思う",wrong,true)
	check(b.speaker()==1,"disagreement goes on")
	said(b,1,"迷うけど合わせる",wrong,false)
	check(b.speaker()==0,"an unsure partner keeps the talk open")
	said(b,0,"大丈夫",wrong,true)
	said(b,1,"わかった",wrong,true)
	check(b.speaker()<0,"agreed")
	for i in 200: if b.phase=="play": b.advance(0.1)
	check(b.phase=="wrong" and not b.gave_up and b.view().solution==-1,"a miss keeps the answer hidden")
	var step := ""
	for i in 60: if step!="retry": step = b.advance(0.1)
	check(step=="retry","second try")
	b.retry()
	check(b.phase=="play" and b.picks==[-1,-1] and b.talk.size()==4 and wrong not in b.choices(),"the talk continues without the missed answer")
	b.advance(0.1)
	var view := b.consult_view(0)
	check(view.view["会話"].size()==4 and view.view["会話"][0].begins_with("（前の挑戦）") and view.view["提出してはずれた答え"]==[wrong],"what was tried")
	check(not JSON.stringify(view).contains("memo") or view.view["自分のさっきの考え"]=="memo","own thought only")
	said(b,0,"じゃあこれ",wrong,true)
	check(b.picks[0]==-1,"a missed answer cannot be chosen again")
	said(b,1,"こっちは？",right,true)
	said(b,0,"そうか",right,true)
	for i in 200: if b.phase=="play": b.advance(0.1)
	check(b.phase=="won" and b.view().solution==b.solution,"joint answer")

	# Never agreeing still ends, and three misses reveal the answer.
	b = board(9)
	var letters := Array("ABCDEF".split("")).filter(func(x): return x!=Board.IDS[b.solution])
	opened(b,letters[0],letters[1])
	for attempt in 3:
		var pair: Array = b.choices().filter(func(x): return x!=Board.IDS[b.solution])
		var lines := 0
		while b.speaker()>=0 and lines<20:
			var who := b.speaker()
			said(b,who,"ゆずらない",pair[who],true)
			lines += 1
			b.advance(0.01)
		check(lines==Board.MAX_LINES[attempt],"talk limit %d" % attempt)
		for i in 200: if b.phase=="play": b.advance(0.1)
		check(b.phase=="wrong","decider's answer")
		if attempt<2: b.retry()
		b.advance(0.1)
	check(b.gave_up and b.view().solution==b.solution and b.reason.contains("正解は"),"answer shown at the end")

	# A silent player is asked once more, then the partner goes on, then they decide.
	b = board(11)
	opened(b,right,right)
	b.miss(0)
	check(b.speaker()==0 and b.consult_view(0).late,"asked again")
	b.miss(0)
	check(b.speaker()==1,"partner goes on")
	said(b,1,"返事がないね",right,true)
	for i in 100: if b.speaker()<0 and b._decision<0: b.advance(0.1)
	b.miss(0)
	check(b.speaker()<0,"no endless wait")
	b.miss(1)
	check(b._missed==[3,0],"only the current speaker can miss")

	# Two choices: after one miss there is nothing left to discuss.
	var v := Visual.new()
	v.setup_visual("motion",{"title":"","question":"","options":["左","右"],"solution":1,"reason":"右へ"},3,[true,true])
	v.consult = true
	opened(v,"A","A")
	said(v,0,"左","A",true)
	said(v,1,"左だね","A",true)
	for i in 200: if v.phase=="play": v.advance(0.1)
	check(v.gave_up and v.reason=="正解はB。右へ","one choice left")

func check_mcp() -> void:
	var b := board()
	b.require_agreement = true
	opened(b,"A","B")
	var proposal := {"turn":0,"choice":"A","settled":true}
	check(not b.mcp_consult(1,proposal,"先に宣言").ok, "only the speaker")
	check(not b.mcp_consult(0,proposal,"").ok and not b.mcp_consult(0,proposal,"a".repeat(81)).ok, "short, nonempty words")
	check(not b.mcp_consult(0,{"turn":0,"choice":"A","settled":1},"確認").ok, "explicit boolean consent")
	check(b.mcp_consult(0,proposal,"Aかな").ok and not b.mcp_consult(0,proposal,"重複").ok, "one pending line")
	check(b.mcp_consult_view(1).lines.is_empty(), "unpublished line hidden")
	b.advance(2.0)
	for i in range(1,Board.MAX_LINES[0]):
		said(b,i%2,"ここが気になる","AB"[i%2],true)
	b.advance(20)
	check(b.phase=="unresolved" and b.rejected.is_empty() and b.view().solution==-1, "no submission by tie breaker")
	check(b.advance(100)=="" and not JSON.stringify(b.mcp_consult_view(0)).contains("memo"), "hold without private notes")
	b.retry()
	check(b.attempts==0 and b.settled==[false,false] and b.speaker()==0, "reopen without spending a try")
	check(not b.mcp_consult(0,proposal,"前の手番").ok, "stale turn")
	var wrong: String = Board.IDS[(b.solution+1)%6]
	said(b,0,"検討したよ",wrong,true)
	said(b,1,"同意",wrong,true)
	b.advance(20)
	b.advance(3)
	check(b.phase=="wrong" and b.advance(4)=="retry","wrong joint submission")
	b.retry()
	proposal.turn = b.talk.size()
	proposal.choice = wrong
	check(not b.mcp_consult(0,proposal,"却下済み").ok and b.mcp_consult_view(0).attempt==2, "retry excludes rejected choice")
	var right: String = Board.IDS[b.solution]
	said(b,0,"見直したよ",right,true)
	said(b,1,"それだね",right,true)
	b.advance(20)
	b.advance(3)
	check(b.phase=="won" and b.mcp_consult_view(0).next=="result","agreement on retry")

func check_requests() -> void:
	var b := board()
	var public := {"puzzle":b.observation(),"consult":b.consult_view(0)}
	var luna := {"provider":"openrouter","model":"openai/gpt-6-luna","key":"k"}
	var body: Dictionary = Cloud.make_request(luna,[],0,"",public).body
	check(body.reasoning.effort=="none" and body.response_format.json_schema.schema.properties.keys()==["think","choice"],"first answer")
	opened(b,"A","B")
	body = Cloud.make_request(luna,[],0,"",{"puzzle":b.observation(),"consult":b.consult_view(0)}).body
	check(body.reasoning.effort=="none" and body.messages[0].content.contains("あなたが最初に話します"),"opening explains the first answer")
	said(b,0,"Aだと思う","A",true)
	body = Cloud.make_request(luna,[],1,"",{"puzzle":b.observation(),"consult":b.consult_view(1)}).body
	check(body.reasoning.effort=="low" and body.response_format.json_schema.schema.required==["think","choice","say","settled"],"talk schema")
	check(body.messages[0].content.begins_with("あなたはアテナ、相棒はルナ") and "%s" not in body.messages[0].content,"speaker")
	check(not body.response_format.json_schema.schema.properties.choice.has("enum") and body.messages[1].content.contains("選べる答え"),"letters checked by the board")
	check(not body.messages[1].content.contains("solution") and not body.messages[1].content.contains(b.quiz.reason),"no answer in the request")
	var reply := {"choices":[{"message":{"content":JSON.stringify({"think":"t","choice":"C","say":"Cかな","settled":true})}}]}
	var parsed := Cloud.parse_reply("openrouter",JSON.stringify(reply))
	check(parsed.say=="Cかな" and parsed.choice=="C" and parsed.settled==true and parsed.think=="t","reply")
	for provider in ["gemini","ollama"]:
		check(not Cloud.make_request({"provider":provider,"model":"m","key":"k"},[],0,"",{"puzzle":b.observation(),"consult":b.consult_view(0)}).is_empty(),provider)

func wait_for(cloud: FakeCloud, slot: int) -> void:
	for i in 1200:
		if cloud.waiting.has(slot): return
		await process_frame
	check(false,"request for %d" % slot)

func check_mixed(cloud: FakeCloud, profile: Dictionary) -> void:
	app._finish_puzzle(true)
	app.command("title")
	var link = app.link
	link.api_keys = MemoryKeys.new()
	check(link.apply_settings([{"provider":"mcp"},profile],false,47643,true).is_empty(),"mixed connection")
	app.command("puzzles")
	app.command("circuit")
	check(app.menu.focus_key=="play3","watch option focused for MCP pair")
	app.command("play3")
	# The fixed-fps test advances faster than the previous call's wall-clock cooldown.
	link._next_request[1] = 0
	await wait_for(cloud,1)
	if not cloud.waiting.has(1): return
	var b = app.puzzle
	var right: String = Board.IDS[b.solution]
	check(b.require_agreement and link.awaiting_mcp(0) and not b.ready[0], "no substitute before join")
	check(link._request(53,{"op":"claim","player":0}).ok, "MCP seat")
	var request := {"op":"act","player":0,"run":link._epoch,"action":{"cmd":"reserve","choice":right}}
	check(link._request(53,request).ok,"MCP private reply")
	cloud.reply(1,{"choice":right,"think":"private"})
	b.elapsed = 8.0
	await frames(4)
	var public_view = link._request(53,{"op":"state","player":0}).state.puzzle
	check(public_view.consult.next=="consult" and not JSON.stringify(public_view).contains("private"),"direct partner's notes private")
	link._disconnect(53)
	await frames(4)
	check(link.awaiting_mcp(0) and b.speaker()==0 and link._request(54,{"op":"claim","player":0}).ok, "rejoin same turn")
	request.action = {"cmd":"consult","choice":right,"settled":true,"turn":0,"say":"私はこれかな"}
	check(not link._request(53,request).ok and link._request(54,request).ok,"only new owner may speak")
	b._quiet = 0
	await wait_for(cloud,1)
	if not cloud.waiting.has(1): return
	check(cloud.sent.back().context.consult and JSON.stringify(cloud.sent.back().state).contains("私はこれかな"),"MCP line reaches the direct partner")
	cloud.reply(1,{"say":"同じだね","choice":right,"settled":true})
	b._quiet = 0
	await frames(4)
	check(b._agreed() and b.talk.size()==2,"mixed agreement")
	link.stop_connections()

func run() -> void:
	if "--verify" not in OS.get_cmdline_user_args():
		quit(2)
		return
	check_board()
	check_mcp()
	check_requests()
	app = Campaign.instantiate()
	var cloud := FakeCloud.new()
	app.link._cloud.free()
	app.link._cloud = cloud
	root.add_child(app)
	app.music.set_muted(true)
	var profile := {"provider":"openrouter","key":"fixture-key","autonomous":true,"budget":30,"usd_limit":1.0}
	check(app.link.apply_settings([profile,profile],false,47643,true).is_empty(),"settings")
	app.command("puzzles")
	app.command("circuit")
	app.command("play3")
	var b = app.puzzle
	check(b and b.consult and app.talk_strip,"watching starts a consultation")
	var right: String = Board.IDS[b.solution]
	for slot in 2:
		await wait_for(cloud,slot)
		check(cloud.sent.back().context.consult==false,"private answer")
		cloud.reply(slot,{"choice":right,"think":"決め手"})
	check(b.ready==[true,true] and b.thoughts==["決め手","決め手"],"both answered")
	b.elapsed = 8.0
	for slot in 2:
		await wait_for(cloud,slot)
		check(cloud.sent.back().context.consult and not cloud.waiting.has(1-slot),"one speaker at a time")
		cloud.reply(slot,{"say":"これで合ってる","choice":right,"settled":true,"think":"ok"})
		await frames(4)
		b._quiet = 0
		await frames(4)
	check(b.talk.size()==2 and app.talk_strip._view.latest==["これで合ってる","これで合ってる"],"lines on screen")
	for i in 400:
		if b.phase=="play": await process_frame
	check(b.phase=="won" and cloud.sent.size()==4,"solved without extra calls")
	app._finish_puzzle(true)
	app.command("title")
	app.command("puzzles")
	app.command("circuit")
	app.command("play1")
	check(app.puzzle and not app.puzzle.consult and not app.talk_strip,"playing with a person is unchanged")
	await check_mixed(cloud,profile)
	print("Consult failures: ",errors)
	app.close_game(int(errors>0))
