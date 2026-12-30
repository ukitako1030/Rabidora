extends "res://tests/control_pilot.gd"
const Fixtures:=preload("res://tests/link_integration.gd")
const Decisions:=preload("res://scripts/link/decisions.gd")

func run()->void:
	if "--verify" not in OS.get_cmdline_user_args():
		quit(2)
		return
	app=Campaign.instantiate()
	var mock:=Fixtures.MockCloud.new()
	app.link._cloud.free()
	app.link._cloud=mock
	root.add_child(app)
	app.freeze_after_clear=true
	await room(1)
	var profile:={"provider":"ollama","model":"mock","autonomous":true,"budget":12}
	check(app.link.apply_settings([profile,profile],false,47643)=="","two actors selected")
	await frames(5)
	check(mock.requests.size()==2,"one request each")
	var decision:Dictionary=mock.requests[1].context.decision
	var spec:=preload("res://scripts/link/cloud_partner.gd").make_request(profile,[],1,"",{"decision":decision})
	var text:String=spec.body.messages.back().content
	check("私（アテナ）" in text and "選んだ床" in text and decision.view["相棒"]=="ルナ" and decision.view["自分"]=="アテナ","autonomous speech identifies both roles")
	check(spec.body.format.required==["targets","say"],"declare a target before speaking")
	check(app.link.chat(0,"待って"),"stop pending order")
	mock.reply(0,{"targets":["a"],"say":"遅れて届いた返事"})
	mock.reply(1,{"targets":["a"],"say":"左に行くね"})
	check(result(0).cmd=="stop" and app.link.player_status(0)=="指示待ち","late reply cannot resume the actor")
	app.link._next_request[0]=0
	await frames(15)
	check(mock.requests.size()==2,"no work or cost while explicitly waiting")
	check(app.link.chat(0,"進んで"),"release hold")
	await frames(5)
	check(mock.requests.size()==3 and mock.requests[2].context.decision.allowed==["b"],"second actor sees unclaimed plate only")
	mock.reply(2,{"targets":["b"],"say":"右を任せて！"})
	await frames(245)
	check("pads" in app.room.flags,"actors with roles swapped can open the bridge")
	app.link.stop_connections()
	await room(11)
	# Simulate the old race condition after momentum carries both characters onto one pad.
	var g=app.room
	for key in ["valve","lock","cell"]: g.flags[key]=true
	for i in 2: g.players[i].position=Vector2(g.devices.a.x,g.devices.a.y)
	await frames(8)
	check(g.devices.a.on and app.snapshot().opportunities[0].is_empty() and app.snapshot().opportunities[1][0].target=="b","exactly one actor yields when sharing a plate")
	await room(21)
	var action:=submit(0,{"cmd":"task","target":"reader"})
	check(action.ok,"Luna scans")
	await frames(250)
	var state:Dictionary=app.snapshot()
	check(not state.relay.has("code") and not Decisions.ready(state,1) and Decisions.ready(state,0),"no guessing before speech")
	app.link._state=state
	var private_view:=Decisions.turn(app.link._cloud_state(0),0)
	var code:Array=private_view.view.code
	var reading:=preload("res://scripts/link/cloud_partner.gd").make_request(profile,[],0,"",{"decision":private_view})
	check(JSON.parse_string(reading.body.messages.back().content)=={"code":code} and reading.body.format.required==["targets"],"signal requests exclude role instructions and prior speech")
	check(code.size()==4 and code[1]==code[2] and not app.link._cloud_state(1).relay.has("code"),"duplicate symbols only in reader's private packet")
	check(Decisions.convert({"targets":["circle"]},private_view).has("error"),"incomplete recitation rejected")
	app.speak(0,Decisions.convert({"targets":code},private_view).say)
	state=app.snapshot()
	check(Decisions.ready(state,1) and not Decisions.ready(state,0) and state.relay.heard==code,"spoken order activates other actor")
	app.link._state=state
	var heard:=Decisions.turn(app.link._cloud_state(1),1)
	var answer:=Decisions.convert({"targets":heard.view.heard},heard)
	check(answer.action.steps.size()==4 and submit(1,answer.action).ok,"one four-command turn preserves duplicates")
	await frames(500)
	check(gone_to_sync(),"signal is accepted before synchronizing")
	await room(26)
	check(not submit(0,{"cmd":"task","target":"lunar"}).ok and not submit(1,{"cmd":"task","target":"exit"}).ok,"no premature station or exit")
	check(not submit(1,{"cmd":"task","target":"vent_west"}).ok,"ability lock")
	# The same actor can be stopped and called back after activating a station.
	for slot in 2:
		check(submit(slot,{"cmd":"task","target":app.room.VENTS[slot]}).ok,"assigned vent accepted")
	await frames(520)
	check(app.room.phase=="sync" and submit(0,{"cmd":"task","target":"solar"}).ok,"reach sync after both vents")
	await frames(136)
	check(app.room.devices.solar.on and app.room.near_device(0,"solar") and app.snapshot().opportunities[0].is_empty(),"remain on active station without retries")
	check(submit(0,{"cmd":"move_left","seconds":0.6}).ok,"leave the station")
	await frames(53)
	check(not app.room.near_device(0,"solar") and app.pilot.Tasks.accepts(app.room,0,"solar"),"active station offered again after stepping away")
	for slot in 2:
		check(submit(slot,{"cmd":"task","target":app.room.STATIONS[slot]}).ok,"return to station")
	await frames(300)
	check(app.room.flags.has("unlock") and app.room.attempts==0,"resumed sync opens the exit")
	print("Decision tests failed: ",failures)
	app.close_game(int(failures>0))

func gone_to_sync()->bool:
	return app.room.phase=="sync" and app.room.mistakes==0
