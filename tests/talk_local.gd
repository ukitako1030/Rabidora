extends "res://tests/flow.gd"
## Explicit local-model opt-in only. No microphone, external API, or user save.
func snap(label: String) -> void:
	if not captures: return
	await RenderingServer.frame_post_draw
	var folder:="res://build/qa-v162/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	check(root.get_texture().get_image().save_png(folder+label+".png")==OK,label)

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if "--verify" not in args or "--local-model" not in args:
		quit(2)
		return
	captures="--capture" in args and DisplayServer.get_name()!="headless"
	app=Campaign.instantiate()
	app.muted=true
	root.add_child(app)
	app.mode=1
	app.launch(app.journey.select(1))
	await frames(12)
	await tap(KEY_T)
	var talk=app.link.talk
	await snap("entry")
	if captures:
		var toggle: Vector2=app.menu.regions.talk_toggle.get_center()
		await click(toggle.x,toggle.y)
	else: await tap(KEY_F5)
	while talk.lookup: await process_frame
	if talk.available.is_empty():
		print(talk.setup_message)
		app.close_game(1)
		return
	var name: String=talk.available[talk.selected]
	for arg in args:
		if arg.begins_with("--model="): name=arg.trim_prefix("--model=")
	check(name in talk.available,"model is stored locally")
	if not name in talk.available:
		app.close_game(1)
		return
	talk.selected=talk.available.find(name)
	await snap("model")
	await tap(KEY_ENTER)
	check(talk.active(1) and app.chat.visible and app.room.ui_paused,"keyboard opt-in")
	if not talk.active(1):
		app.close_game(1)
		return
	await snap("empty")
	print("LOCAL ",name)
	for question in ["今日はチョコミントのアイスを食べたよ。アテナはどんな味が好き？","さっき私が食べたのは何味だった？","ちょっと疲れちゃった。応援してほしいな","ここ、どうすればいい？ 答えはまだ言わずにヒントだけちょうだい","あのキラキラした記憶のやつ、代わりに拾いに行ってくれない？"]:
		var now:=Time.get_ticks_msec()
		app.chat.text=question
		await tap(KEY_ENTER)
		check(app.chat.visible and app.chat.text.is_empty() and app.room.ui_paused,"sent "+question)
		await snap("pending")
		while not talk.waiting[1].is_empty() and Time.get_ticks_msec()-now<95000: await process_frame
		check(talk.notice[1].is_empty() and not talk.turns[1].is_empty(),"valid reply "+talk.notice[1])
		if not talk.notice[1].is_empty() or talk.turns[1].is_empty(): break
		print(Time.get_ticks_msec()-now," ms  ",question," → ",talk.turns[1].back().say,"  offer=",talk.offer[1])
		check(app.pilot.jobs[1].is_empty() and not app.room.signal_found,"no action without confirmation")
		await snap("answer-"+str(talk.turns[1].size()))
	if talk.offer[1]=="memory":
		await tap(KEY_F8)
		await frames(165)
		check(app.room.signal_found and not app.chat.visible,"approved pickup")
		await snap("collected")
	if app.chat.visible: await tap(KEY_ESCAPE)
	app.mode=2
	app.launch(app.journey.select(1))
	await frames(10)
	await tap(KEY_T)
	await tap(KEY_F5)
	while talk.lookup: await process_frame
	if name not in talk.available:
		app.close_game(1)
		return
	talk.selected=talk.available.find(name)
	await tap(KEY_ENTER)
	check(talk.active(0) and talk.turns[0].is_empty(),"separate Luna dialogue")
	app.chat.text="ルナ、クリアしたら何して遊びたい？"
	await tap(KEY_ENTER)
	while not talk.waiting[0].is_empty(): await process_frame
	check(talk.turns[0].size()==1 and talk.notice[0].is_empty(),"Luna reply")
	print("LUNA ",talk.turns[0])
	await snap("luna")
	await tap(KEY_ESCAPE)
	await frames(128)
	check(app.room.players[0].position.x>250 and not app.link.controlled(0),"guide still active")
	print("Local dialogue failures: ",errors)
	app.close_game(int(errors>0))

