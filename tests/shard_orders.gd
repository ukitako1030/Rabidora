extends "res://tests/flow.gd"
## Real campaign, controls, chat and collision pickup. No microphone or network.
const Intent := preload("res://scripts/shards/intent.gd")
const Fixtures := preload("res://tests/link_integration.gd")

class DelayedModel extends Fixtures.MockCloud:
	var pending := false
	func busy(_slot: int) -> bool:
		return pending

class Dictation extends "res://scripts/voice_input.gd":
	var packet := ""
	func tick_hands_free(allowed: bool, _busy: bool) -> String:
		if not allowed or packet.is_empty(): return ""
		var result := packet
		packet=""
		return _decode_result(result)

var cloud := DelayedModel.new()
var rendered := false

func snap(label: String) -> void:
	if not rendered: return
	await RenderingServer.frame_post_draw
	var path := "res://build/qa-v161/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
	check(root.get_texture().get_image().save_png(path+label+".png")==OK,label)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not "--verify" in args:
		quit(2)
		return
	rendered = "--capture" in args and DisplayServer.get_name()!="headless"
	app=Campaign.instantiate()
	app.voice=Dictation.new()
	app.link._cloud.free()
	app.link._cloud=cloud
	app.muted=true
	root.add_child(app)
	app.freeze_after_clear=true
	if "--routes" in args:
		for n in range(1,39):
			if "--corridors" in args and n not in [27,28,29,30,31,36,37,38]: continue
			for i in [1,0]: await _route(n,i)
	else:
		await _direct()
		await _hands_free()
		await _cloud_orders()
	print("Shard order failures: ",errors)
	app.close_game(int(errors>0))

func _direct() -> void:
	for phrase in ["記憶のかけら取って","アテナ、記憶の欠片を取ってきて！","かけらをとってください","カケラ、拾って","かけらを回収して","記憶の欠けらをお願い","記憶のカケラを回収！","きおくのかけらをとって"]:
		check(Intent.parse(phrase)=="collect","parse "+phrase)
	check(Intent.parse("記憶の欠片どこ？")=="locate","location")
	check(Intent.parse("かけらを取らないで")=="cancel","negation")
	check(Intent.parse("かけらを取ってこないで")=="cancel","negation before pickup")
	check(Intent.parse("取ってきて")=="" and Intent.parse("一緒に来て")=="","preserve other commands")
	for i in [1,0]:
		app.mode=1 if i==1 else 2
		app.launch(app.journey.select(1))
		await frames(36)
		var g=app.room
		var start_x: float=g.players[1-i].position.x
		await tap(KEY_T)
		check(app.chat.visible and app.chat_id==i and g.ui_paused,"chat target")
		if rendered:
			await frames(3)
			var phrase: Rect2=app.menu.regions.phrase_4
			await click(phrase.get_center().x,phrase.get_center().y)
		else:
			app._chat_action("phrase_4")
		check(app.chat.text==Intent.PHRASE,"quick phrase")
		await snap("request-"+str(i))
		if i==0: app.chat.text=app.voice._decode_result("HEARD|0.91|記憶の欠片を取ってきて。")
		await tap(KEY_ENTER)
		check(not g.ui_paused and app.pilot.results[i].cmd=="collect_memory" and "かけら" in g.message,"accepted")
		await frames(12)
		await snap("reply-"+str(i))
		g._say(1-i,"先に行こう！")
		await frames(2)
		check(g.hud.reply_left>0 and "かけら" in g.hud.reply_text,"reply survives an interrupted bubble")
		await snap("interrupt-"+str(i))
		for f in 290:
			await physics_frame
			if g.signal_found: break
		await frames(5)
		check(g.signal_found and g.event_log.any(func(e):return e.event=="memory" and e.actor==i),"actual pickup by recipient")
		check(absf(start_x-g.players[1-i].position.x)<0.5,"no human takeover")
		check(app.pilot.results[i].status=="done" and not app.pilot.held[i],"guide resumes")
		await snap("found-"+str(i))
		app._send_words(i,"かけら取って")
		check("もう取った" in g.message,"already found")
		g.reset_level(false)
		app._send_words(i,"かけらどこ？")
		check(app.pilot.jobs[i].is_empty() and "ひし形" in g.message,"locate without taking")
		app._send_words(i,"かけら取って")
		await frames(12)
		app._send_words(i,"待って")
		await frames(32)
		check(not g.signal_found and app.pilot.held[i],"stop preempts pickup")
		app._send_words(i,"かけら取って")
		g.reset_level(false)
		check(app.pilot.jobs[i].is_empty() and g.hud.reply_text.is_empty(),"restart clears request")

func _hands_free() -> void:
	await tap(KEY_F6)
	check(app.mic_confirmation and not app.voice.hands_free,"confirm microphone first")
	await tap(KEY_ENTER)
	check(app.voice.hands_free and not app.voice.active,"synthetic dictation only")
	app.voice.unrecognized.emit()
	check("聞き取れ" in app.room.hud.toast,"missed voice feedback")
	app.voice.packet="HEARD|0.92|記憶のかけら取って"
	await frames(12)
	check(not app.chat.visible and "送信" in app.room.hud.toast and app.pilot.results[0].cmd=="collect_memory","hands-free dispatch")
	await frames(161)
	check(app.room.signal_found,"hands-free pickup")
	app.voice.packet="HEARD|0.52|かけら取って"
	await frames(6)
	check(app.chat.visible and app.chat.text=="かけら取って" and not app.voice.hands_free,"uncertain speech awaits review")
	await tap(KEY_ESCAPE)

func _cloud_orders() -> void:
	app.mode=1
	app.launch(app.journey.select(1))
	var profiles := [{"provider":"local"},{"provider":"ollama","model":"mock","autonomous":false,"budget":4}]
	check(app.link.apply_settings(profiles,false,47643)=="","mock ready")
	await frames(5)
	app._send_words(1,"こんにちは")
	cloud.pending=true
	app._send_words(1,"次は？")
	check(cloud.requests.size()==1,"manual message queued")
	await tap(KEY_T)
	cloud.pending=false
	cloud.reply(0,{"say":"やあ！"})
	await frames(3)
	check(app.chat.visible and app.room.message!="やあ！" and cloud.requests.size()==1,"reply waits for chat to close")
	await tap(KEY_ESCAPE)
	await frames(4)
	check(app.room.message=="やあ！" and cloud.requests.size()==2,"paused reply and queued message delivered")
	cloud.pending=true
	app._send_words(1,"記憶のかけら取って")
	check(not app.link.reply_pending(1),"superseded response does not block speech")
	cloud.pending=false
	cloud.reply(1,{"action":{"cmd":"stop"},"usage":{"total":37}})
	check(app.pilot.results[1].cmd=="collect_memory","late cloud reply cannot erase pickup")
	await frames(195)
	check(app.room.signal_found and cloud.requests.size()==2,"free pickup while busy")
	var status: Dictionary=app.link.settings_state().slots[1]
	check(status.used==2 and status.usage.tokens==37,"count actual calls and stale reply usage")
	app.room.reset_level(false)
	await frames(4)
	profiles[1].budget=2
	app.link.apply_settings(profiles,false,47643)
	app._send_words(1,"記憶のかけら拾って")
	await frames(195)
	check(app.room.signal_found and cloud.requests.size()==2,"direct request works with exhausted budget")
	app.link.stop_connections()

func _route(n: int,i: int) -> void:
	app.mode=3
	app.journey.select(app.Route.level_of(n))
	app.launch(n)
	var g=app.room
	await frames(3)
	app._send_words(i,Intent.PHRASE)
	for tick in (5500 if n>=27 else 2850):
		await physics_frame
		if g.cleared: break
	var result: Dictionary=app.pilot.results[i]
	var msg := "%d / %d found=%s clear=%s falls=%d %s %s"%[n,i,g.signal_found,g.cleared,g.attempts,result.status,result.get("detail","")]
	print(msg)
	# Luna has to leave these high routes to Athena. In rooms 19 and 21
	# the other guide passes through the shard while opening the route.
	var needs_athena := i==0 and n in [3,9,11,16,18,19,21,24,25]
	var expected: bool = result.status=="done" and g.signal_found
	if needs_athena:
		expected = result.status=="failed" and not str(result.get("detail","")).is_empty()
	check(g.cleared and g.attempts==0 and expected,msg)
