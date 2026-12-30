extends "res://tests/flow.gd"
const Fake := preload("res://tests/puzzle_ai.gd").FakeCloud

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--verify" not in args:
		quit(2)
		return
	captures = "--capture" in args
	var real := "--local-model" in args
	app = Campaign.instantiate()
	var cloud := Fake.new()
	if not real:
		app.link._cloud.free()
		app.link._cloud = cloud
	else:
		cloud.free()
	root.add_child(app)
	app.music.set_muted(true)
	var profile := {"provider":"ollama","model":"qwen3.5:4b","budget":30,"autonomous":true}
	check(app.link.apply_settings([profile,profile],false,47643,true).is_empty(),"profiles")
	await frames(12)
	await click(340,665)
	check(app.puzzle_entry=="quiz" and app.menu.regions.has("play1"),"quiz from title")
	await click(830,858)
	check(app.menu.regions.has("play3"),"all quiz modes")
	await tap(KEY_ESCAPE)
	check(not app.menu.quiz_choices and app.page=="modes","back to partner")
	await tap(KEY_ESCAPE)
	check(app.page=="title","back to title")
	app.command("journey_map")
	await frames(12)
	await shot("Coach-Map")
	await click(866,860)
	await frames(5)
	await shot("Coach-Puzzles")
	await click(458,315)
	check(app.puzzle_entry=="quiz","quiz map button")
	await frames(12)
	await shot("Coach-Modes")
	await click(836,663)
	for topic in (["language"] if real else ["language","circuit","logs","restore","logic","emergency"]):
		if topic=="emergency":
			app._finish_puzzle(true)
			app.command(topic)
			app.command("play2")
		elif topic!="language":
			await click(420+152*app.Emergency.TOPICS.find(topic),43)
		if not real: app.link._next_request.fill(0)
		await frames(14)
		var b=app.puzzle
		var slot: int=1-b.human
		check(b.coach and (topic=="emergency" or b.topic==topic),"setup "+topic)
		if real:
			var deadline:=Time.get_ticks_msec()+75000
			while not b.ready[slot] and not b.errors[slot] and Time.get_ticks_msec()<deadline: await create_timer(.1).timeout
			print("Actual proposal ",b.picks," errors ",b.errors)
			if not b.ready[slot]:
				app.close_game(2)
				return
		else:
			if not cloud.responses.has(slot):
				push_error("no request "+topic)
				app.close_game(1)
				return
			check(not JSON.stringify(cloud.sent[-1].request.body).contains("solution"),"no key")
			cloud.reply(slot,{"choice":b.IDS[b.solution]})
		await frames(5)
		b.advance(3.1)
		await frames(5)
		check(b.view().proposed,"proposal "+topic)
		await shot("Coach-"+topic)
		await tap(KEY_C)
		check(b.view().picks[slot]==-1,"hide")
		await tap(KEY_T)
		var before: int = app.link.settings_state().slots[slot].usage.calls
		await click(687,852)
		check(b.reading and b.explaining,"request "+topic)
		if real:
			var deadline:=Time.get_ticks_msec()+75000
			while b.explaining and Time.get_ticks_msec()<deadline: await create_timer(.1).timeout
			print("Actual explanation ",b.explanation,b.explanation_error)
		else:
			check(cloud.sent[-1].context.explain,"explain type")
			var msg: Dictionary=JSON.parse_string(cloud.sent[-1].request.body.messages[1].content)
			check(msg.proposal==b.IDS[b.solution] and not msg.problem.has("solution"),"proposal only")
			cloud.reply(slot,{"say":"公開された条件を照合すると、この選択肢がすべての条件を満たします。"})
		await frames(6)
		check(not b.explanation.is_empty(),"explanation")
		await shot("Coach-Explain")
		await tap(KEY_ENTER)
		await tap(KEY_H)
		check(b.reading and app.link.settings_state().slots[slot].usage.calls==before+1,"cached")
		await tap(KEY_ESCAPE)
		await click(954,852)
		check(b.phase==("won" if b.solution==b.picks[slot] else "wrong"),"delegate")
		await shot("Coach-Result")
		await tap(KEY_H)
		check(b.reading and not b.explaining,"review after judgement")
		await tap(KEY_ESCAPE)
	if not real:
		app._finish_puzzle(true)
		app.command("quiz")
		app.command("play1")
		app.link._next_request.fill(0)
		await frames(12)
		var b = app.puzzle
		cloud.reply(1,{"choice":b.IDS[b.solution]})
		b.advance(3.1)
		await tap(KEY_R)
		await tap(KEY_H)
		check(b.reading and b.explaining,"first request after judgement")
		cloud.reply(1,{"error":"通信エラー"})
		await frames(4)
		check(not b.explaining and b.explanation_error=="通信エラー","error visible")
		await click(842,660)
		check(b.explaining,"retry")
		cloud.reply(1,{"say":"再送に成功しました"})
		await frames(5)
		check(b.explanation=="再送に成功しました","reply after retry")
	print("Coach failures ",errors)
	app.close_game(int(errors>0))
