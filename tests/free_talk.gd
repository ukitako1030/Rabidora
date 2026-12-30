extends "res://tests/flow.gd"
## Deterministic coverage without any network, model process or microphone.
const Fixtures := preload("res://tests/link_integration.gd")
const Cloud := preload("res://scripts/link/cloud_partner.gd")
var model := Fixtures.MockCloud.new()

func send_line(line: String) -> void:
	app.chat.text=line
	await tap(KEY_ENTER)

func run() -> void:
	if not "--verify" in OS.get_cmdline_user_args():
		quit(2)
		return
	app=Campaign.instantiate()
	app.link._cloud.free()
	app.link._cloud=model
	app.muted=true
	root.add_child(app)
	app.mode=1
	app.launch(app.journey.select(1))
	await frames(18)
	var talk=app.link.talk
	var g=app.room
	await tap(KEY_T)
	# Stand in for the local-only model picker so ordinary verification never connects.
	talk.picking=1
	talk.available.assign(["test:one","test:two"])
	await tap(KEY_PAGEDOWN)
	await tap(KEY_ENTER)
	check(talk.models[1]=="test:two" and app.chat.visible and g.ui_paused,"choose local model")
	await send_line("今日の合言葉はラムネだよ")
	check(model.requests.size()==1 and app.chat.text.is_empty() and app.link.reply_pending(1),"free send keeps focus")
	if model.requests.is_empty():
		app.close_game(1)
		return
	var request:Dictionary=model.requests[0].specification
	check(request.url=="http://127.0.0.1:11434/api/chat" and request.body.model=="test:two","loopback")
	check(not app.link.controlled(1) and app.link.settings_state().slots[1].used==0,"local talk preserves movement and control budget")
	await send_line("返事待ちの下書き")
	check(model.requests.size()==1 and not app.chat.text.is_empty(),"cannot overwrite a pending request")
	model.reply(0,{"say":"ラムネ、覚えたよ。","action":{"cmd":"jump"},"offer":"task/missing","to_partner":true})
	check(app.pilot.jobs[1].is_empty() and talk.offer[1].is_empty() and app.chat.visible and not app.link.reply_pending(1),"speech cannot operate or relay")
	await send_line("さっきの合言葉は？")
	var message:String=model.requests[1].specification.body.messages.back().content
	check("ラムネ" in message and "プレイヤー" in message and "あなた（アテナ）" in message,"labelled context")
	model.reply(1,{"say":"ラムネだよ。"})
	await send_line("答えは言わずヒントだけ教えて")
	check(not "現在の目標" in model.requests[2].specification.body.messages.back().content,"no answer in hint")
	model.reply(2,{"say":"足元を見て。","offer":"task/a"})
	check(talk.offer[1].is_empty(),"no action for hints")
	await send_line("あの光るのお願いできる？")
	model.reply(3,{"say":"私が行こうか？","offer":"memory"})
	await tap(KEY_PAGEUP)
	await tap(KEY_F8)
	check(g.ui_paused and talk.offset[1]==1,"past turns cannot execute hidden actions")
	await tap(KEY_PAGEDOWN)
	await send_line("それお願い")
	await frames(181)
	check(not app.chat.visible and g.signal_found and model.requests.size()==4,"accepting the current proposal uses game physics")
	check(not "ラムネ" in JSON.stringify(app.snapshot().dialogue),"not in shared dialogue")
	g.reset_level(false)
	await frames(3)
	await tap(KEY_T)
	check(talk.active(1) and talk.offer[1].is_empty(),"same conversation, no stale offer after retry")
	await send_line("聞こえる？")
	await tap(KEY_F5)
	model.reply(4,{"say":"遅れた答え","offer":"memory"})
	check(not talk.active(1) and talk.turns[1].is_empty() and talk.offer[1].is_empty(),"disconnect clears context and rejects late speech")
	await tap(KEY_ESCAPE)
	await _metered()
	await _during_play()
	print("Free dialogue failures: ",errors)
	app.close_game(int(errors>0))

func _metered() -> void:
	var talk=app.link.talk
	var profiles:=[{"provider":"local"},{"provider":"openrouter","model":"mock","key":"mock-dialogue","budget":2}]
	check(app.link.apply_settings(profiles,false,47643)=="","mock cloud")
	await tap(KEY_T)
	await tap(KEY_F5)
	check(talk.picking==1 and not talk.active(1),"requires explicit activation")
	await tap(KEY_ENTER)
	await send_line("また一緒に行こう mock-dialogue")
	check(not "mock-dialogue" in JSON.stringify(model.requests[5].specification.body),"key redacted")
	model.reply(5,{"say":"もちろん！","usage":{"total":28,"usd":0.002}})
	check(talk.turns[1].back().say=="もちろん！" and app.chat.visible,"reply visible during pause")
	await send_line("この場所に何かある？")
	model.reply(6,{"error":"通信できませんでした"})
	check("通信できません" in talk.notice[1],"network error")
	await send_line("まだ話せる？")
	var profile:Dictionary=app.link.settings_state().slots[1]
	check(model.requests.size()==7 and profile.used==2 and profile.usage.tokens==28 and "上限" in talk.notice[1],"existing budgets apply")
	await send_line("記憶のかけら取って")
	await frames(172)
	check(app.room.signal_found and model.requests.size()==7,"direct orders survive exhausted chat budget")
	var parsed:=Cloud.parse_reply("gemini",JSON.stringify({"candidates":[{"content":{"parts":[{"text":JSON.stringify({"say":"おまかせ。","offer":"task/a"})}]}}]}))
	check(parsed.get("offer")=="task/a","offer parsed")
	app.link.stop_connections()

func _during_play() -> void:
	app.mode=1
	app.launch(app.journey.select(1))
	await frames(8)
	var talk=app.link.talk
	talk.models[1]="test:one"
	await tap(KEY_F6)
	await tap(KEY_ENTER)
	check(app.voice.hands_free and not app.voice.active,"no live microphone in verification")
	var first:int=model.requests.size()
	for i in 7:
		app._send_words(1,"私の質問その%d"%i)
		model.reply(first+i,{"say":"返事その%d"%i})
		check(app.room.message=="返事その%d"%i,"reply appears during play")
	check(talk.turns[1].size()==6 and talk.turns[1][0].ask=="私の質問その1","rolling six-turn memory")
	var content:String=model.requests.back().specification.body.messages.back().content
	check(not "ラムネ" in content and not "mock-dialogue" in content,"new provider has isolated memory")
	app._send_words(1,"一緒に帰ろう")
	var last:int=model.requests.size()-1
	app.room.reset_level(false)
	await frames(6)
	model.reply(last,{"say":"古い場所の話","offer":"task/b"})
	check(app.room.message!="古い場所の話" and talk.waiting[1].is_empty() and talk.offer[1].is_empty(),"late reply dropped on retry")
	await tap(KEY_T)
	await send_line("光っているものを取ってくれる？")
	model.reply(model.requests.size()-1,{"say":"取りに行こうか？","offer":"memory"})
	app.room.signal_found=true
	await tap(KEY_F8)
	check(app.chat.visible and app.pilot.jobs[1].is_empty() and "状況" in talk.notice[1],"recheck circumstances before acting")
	await tap(KEY_ESCAPE)

