extends "res://tests/flow.gd"

func run() -> void:
	if "--verify" not in OS.get_cmdline_user_args():
		quit(2)
		return
	captures = "--capture" in OS.get_cmdline_user_args()
	app=Campaign.instantiate()
	root.add_child(app)
	app.mode=1
	app.launch(1)
	await frames(30)
	await tap(KEY_T)
	check(app.chat.visible and app.room.ui_paused, "input pauses movement")
	await frames(17)
	await shot("Chat")
	await click(921,610)
	check(app.chat.text=="右のスイッチに乗って","choose companion phrase")
	await click(1200,702)
	check(not app.chat.visible and app.pilot.results[1].target=="b","send phrase")
	await tap(KEY_F4)
	var start := Time.get_ticks_msec()
	for i in 1600:
		if not app.voice.active: break
		if Time.get_ticks_msec()-start>6000: break
		await create_timer(0.03).timeout
	check(app.chat.visible and app.chat.text=="ja-JP" and not app.voice.active,"safe recognizer probe reaches editable input")
	print("recognizer: ",app.chat.text," ",app.voice.message)
	await tap(KEY_ESCAPE)
	check(not app.chat.visible and not app.voice.active,"cancel without sending")
	await tap(KEY_T)
	await click(435,804)
	await tap(KEY_ESCAPE)
	check(not app.voice.active and not app.chat.visible,"cancel closes helper")
	await tap(KEY_T)
	await click(400,623)
	await tap(KEY_ENTER)
	check(not app.chat.visible and app.pilot.held[1],"keyboard send")
	await tap(KEY_F2)
	await tap(KEY_T)
	await tap(KEY_TAB)
	check(app.chat_id==0 and app.quick_lines[2]=="左のスイッチに乗って","audience target toggle")
	await tap(KEY_ESCAPE)
	await frames(8)
	app.launch(1)
	app.mode=3
	app.room.mode=3
	for tick in 900:
		await physics_frame
		if app.room.door>=1: break
	check(app.room.door>=1 and not app.room.cleared,"on the way to the open exit")
	await tap(KEY_F4)
	check(app.room.ui_paused and app.chat.visible,"F4 at open exit")
	app.voice.cancel()
	app.voice._start_worker("--slow-probe")
	await frames(10)
	check(app.voice.active,"frames advance during delayed recognition")
	await tap(KEY_ESCAPE)
	check(not app.voice.active and not app.room.ui_paused,"cancel delayed recognition at exit")
	for tick in 600:
		await physics_frame
		if app.room.cleared: break
	check(app.room.cleared,"finish after cancelling F4")
	print("Conversation UI failures: ", errors)
	app.close_game(int(errors>0))
