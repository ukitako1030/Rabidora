extends SceneTree

const Fixtures := preload("res://tests/link_integration.gd")
const Campaign := preload("res://scenes/campaign.tscn")
const Route := preload("res://scripts/journey/route.gd")
const Cloud := preload("res://scripts/link/cloud_partner.gd")
const Idle := preload("res://scripts/partner_input.gd").NOTHING
const Raw := preload("res://scripts/link/unassisted.gd")
const Dialogue := preload("res://scripts/link/watch_dialogue.gd")
var errors := 0

class Body:
	var position := Vector2(100,600)
	var grounded := true
	var respawn := 0.0
	var form := false

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if not ok:
		errors += 1
		push_error(label)

func check_rules(g, link) -> void:
	var rules: Dictionary = g.hud.Rules.for_room(g)
	for key in ["goal","luna","athena","finish"]:
		var line: String = rules[key]
		var width: float = g.hud.jp.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,31).x
		check(width>0 and width<=({"goal":446,"finish":252}.get(key,808)), "rule width %s %s"%[width,line])
		for secret in ["circle","triangle","square","丸","三角","四角","○","△","□","SECRET"]:
			check(secret not in line,"solution in rules")
	for i in [-1,0,1]:
		check(link._for_player(i).rules==rules,"same public rules %d"%g.stage)

func check_signal(g, link) -> void:
	var first: Dictionary = g.hud.Rules.for_room(g)
	if g.stage == 20:
		g.phase = "input"
		for symbol in g.packet.duplicate(): g._press(1,g.devices[symbol])
		check(first.luna.contains("読取機") and g.hud.Rules.for_room(g).athena.contains("読取機"),"relay reversal")
	var before: Dictionary = g.hud.Rules.for_room(g)
	g.phase = "input"
	g.received.assign(g.packet)
	link._observe()
	check(link._for_player(g.reader).display==g.packet and not link._for_player(1-g.reader).has("display"),"signal privacy")
	for j in g.packet.size(): check(g.art._packet_symbol(j)=="","hide unentered symbols")
	g.presses.append(g.packet[0])
	check(g.art._packet_symbol(0)==g.presses[0] and g.art._packet_symbol(1)=="","accepted symbols only")
	g.packet.reverse()
	check(g.hud.Rules.for_room(g)==before,"rules independent of packet")
	g.reset_level(false)
	link._observe()

func fact(raw, text: String, kind: String, who: int) -> void:
	raw.happened.append({"at":raw.clock,"text":text,"kind":kind,"who":who})

func advance(talk, raw, seconds: float) -> void:
	raw.clock += seconds
	talk.clock = raw.clock

# Who may speak next. Words themselves always come from the models.
func check_dialogue() -> void:
	var raw := Raw.new()
	var talk := Dialogue.new()
	var both := [true,true]
	check(talk.due(both,raw)==-1,"no line on the first frame")
	advance(talk,raw,1.6)
	check(talk.due(both,raw)==0,"someone opens")
	talk.hear(0,"あれは何？")
	check(talk.due(both,raw)==-1,"let the line finish")
	advance(talk,raw,Dialogue.duration("あれは何？")+0.1)
	check(talk.due(both,raw)==1,"the partner answers a question")
	talk.hear(1,"分からない。")
	advance(talk,raw,3.0)
	check(talk.due(both,raw)==-1,"an answer without a question ends the exchange")
	advance(talk,raw,Dialogue.SILENCE)
	check(talk.due(both,raw)==1,"openings alternate")
	talk.pass_turn(1)
	check(talk.due(both,raw)==-1,"nothing to say stays quiet")
	advance(talk,raw,Dialogue.NOTHING_TO_SAY+0.1)
	check(talk.due(both,raw)==0,"then the other may speak")
	var turn := 0
	for n in Dialogue.MAX_CHAIN:
		talk.hear(turn,"どう思う？")
		advance(talk,raw,2.5)
		turn = 1-turn
	check(talk.due(both,raw)==-1,"questions cannot loop forever")
	talk.reset(true)
	advance(talk,raw,Dialogue.REST+1.0)
	talk.hear(0,"ふう。")
	talk.hear(1,"うん。")
	advance(talk,raw,2.5)
	raw.streak = [1,0]
	fact(raw,"ルナが落ちた","fall",0)
	advance(talk,raw,1.0)
	check(talk.due(both,raw)==-1,"one fall does not interrupt a pause")
	raw.streak = [2,0]
	advance(talk,raw,1.0)
	check(talk.due(both,raw)>=0,"falling at the same place again does")
	talk.hear(0,"もう一度。")
	check(talk.lines.size()<=10,"bounded memory")
	advance(talk,raw,3.0)
	var code := ["circle","circle","square"]
	check(talk.due(both,raw,[[],code])==1,"a private signal is said first")
	talk.told(1,code)
	talk.hear(1,"丸、丸、四角")
	advance(talk,raw,3.0)
	check(talk.due([false,true],raw,[[],code])==-1,"a signal is said once")
	check(talk.due(both,raw,[[],["square"]])==1,"a new signal is said again")
	var kept: int = talk.lines.size()
	talk.reset(true)
	check(talk.lines.size()==kept and talk.due(both,raw)==-1,"a door keeps the talk and drops the pending answer")
	talk.reset()
	check(talk.lines.is_empty(),"a new pair starts afresh")
	for i in 2:
		var text: String = Dialogue.instruction({"slot":i,"relay":false})
		check(text.begins_with("あなたは"+Dialogue.NAMES[i]) and "%s" not in text and "伝える記号" not in text,"speaker")
		check("伝える記号" in Dialogue.instruction({"slot":i,"relay":true}),"relay rule")

func check_memory() -> void:
	var raw := Raw.new()
	check(Raw.expand(["RJ35","W60","le12"])=={"cmd":"input","steps":[
		{"frames":35,"axis":1,"vertical":0,"jump":true,"use":false,"form":false},
		{"frames":60,"axis":0,"vertical":0,"jump":false,"use":false,"form":false},
		{"frames":12,"axis":-1,"vertical":0,"jump":false,"use":true,"form":false}]},"key notation")
	var long: Variant = Raw.expand(["L24","W600","R9"])
	check(Raw.valid(long) and long.steps.size()==2 and long.steps[1].frames==576,"a plan past the limit keeps the part that fits")
	check(Raw.valid(Raw.expand(["R9","W9","R9","W9","R9","W9","R9","W9","R9"])),"a ninth step is dropped")
	for bad in [null,[],["W"],["X20"],["20"],[20],"R20",["R-5"],["R2.5"]]: check(Raw.expand(bad)==null,"reject keys "+str(bad))
	for key in ["R24","LJ35","UF10","DE7","W60"]:
		check(Raw.compact(Raw.expand([key]).steps[0]) in [key,key[1]+key[0]+key.substr(2)],"round trip "+key)
	var body := Body.new()
	raw.remember(0,{"think":"右へ","learned":"隙間は狭い"})
	raw.remember(0,{"think":"待つ","learned":""})
	check(raw.notes[0]=={"think":"待つ","learned":"隙間は狭い"},"an empty note keeps what was learned")
	raw.remember(0,{"think":4,"learned":null})
	raw.remember(0,null)
	check(raw.notes[0].think=="待つ" and raw.notes[1].think.is_empty(),"notes are private and typed")
	raw.submit(0,Raw.expand(["R90","RJ40"]))
	raw.input_for(0,false,body)
	check(not raw.can_think(0,body),"too early to look ahead")
	raw.follow(0,Raw.expand(["L30"]))
	var version: int = raw.turn[0]
	body.position = Vector2(400,1000)
	body.respawn = 0.3
	check(raw.input_for(0,false,body)==Idle and raw.frames_left(0)==0 and raw._next[0].is_empty(),"a fall drops the rest of the plan")
	check(raw.turn[0]==version+1 and raw.falls==[1,0],"a fall retires pending answers")
	var fell: Dictionary = raw.history(0).back()
	check(fell.result=="fell" and fell.edge=="100,600" and not fell.has("fell_in_a_row"),"the fall is in the log")
	for n in 2:
		body.respawn = 0
		body.position = Vector2(100,600)
		raw.submit(0,Raw.expand(["R90"]))
		raw.input_for(0,false,body)
		body.respawn = 0.3
		raw.input_for(0,false,body)
	check(raw.history(0).back().fell_in_a_row==3 and raw.falls[0]==3 and raw.streak[1]==0,"repeated falls are counted")
	body.respawn = 0
	raw.submit(0,Raw.expand(["R60"]))
	for n in 20: raw.input_for(0,false,body)
	check("右へ進めなかった" in raw.history(0).back().blocked and raw.happened.is_empty(),"being held back is felt by that player only")
	check(raw.can_think(0,body) and raw.history(0).back().result=="ok","look ahead during a walk")
	raw.follow(0,Raw.expand(["J43"]))
	check(not raw.can_think(0,body),"one plan ahead at most")
	for n in 41: raw.input_for(0,false,body)
	body.grounded = false
	check(raw.frames_left(0)>0 and not raw.can_think(0,body),"no decision in mid-air")
	raw.submit(1,Raw.expand(["W600"]))
	raw.hear(0,"来て")
	check(raw.frames_left(1)==0,"a line ends the partner's wait")
	raw.submit(1,Raw.expand(["W20","R60"]))
	raw.hear(0,"来て")
	check(raw.frames_left(1)==80,"a line does not cancel a move")
	raw.reset()
	check(raw.notes[0]=={"think":"","learned":"隙間は狭い"} and raw.falls==[0,0] and raw.history(0).is_empty(),"lessons outlive a room")
	raw.forget()
	check(raw.notes[0].learned.is_empty(),"but not a new pair")
	check(JSON.stringify(Raw.tidy({"list":[0.26,3.0,-0.04],"on":true,"x":123.456}))=='{"list":[0.3,3,0.0],"on":true,"x":123}',"readable numbers "+JSON.stringify(Raw.tidy({"list":[0.26,3.0,-0.04],"on":true,"x":123.456})))

func check_watch_roundtrip() -> void:
	var app := Campaign.instantiate()
	var cloud := Fixtures.MockCloud.new()
	app.link._cloud.free()
	app.link._cloud = cloud
	root.add_child(app)
	var link = app.link
	app.mode = 3
	app.muted = true
	app.launch(app.journey.select(1))
	var profiles := [{"provider":"openrouter","model":"openai/gpt-6-luna","key":"mock-key"},{"provider":"gemini","key":"mock-key"}]
	check(link.apply_settings(profiles,false,47643,true)=="","watch round trip")
	for p in link._profiles: p.autonomous = true
	for n in 20: await physics_frame
	cloud.requests.clear()
	var charged: int = link._usage[1].calls
	for lane in link._pending_usage.size(): link._pending_usage[lane] = {}
	var move: Variant = Raw.expand(["R1"])
	var note := {"think":"SECRETの足場へ","learned":"跳べる"}
	check(link._send_cloud(0,"",true),"first turn")
	var body: Dictionary = cloud.requests[0].specification.body
	var schema: Dictionary = body.response_format.json_schema.schema
	check(schema==Raw.SCHEMA and schema.properties.keys()==["think","learned","keys"],"think before the keys")
	check(body.reasoning.effort=="none" and body.provider.order==["openai"],"quick turns")
	cloud.reply(0,{"action":move,"memo":note})
	check(link.raw.input_for(0,false).axis==1 and link.raw.notes[0]==note,"input and private note")
	check(link._send_cloud(1,"",true),"second turn")
	var gemini: String = cloud.requests[1].specification.body.contents[-1].parts[0].text
	check(JSON.parse_string(gemini).me.name=="アテナ" and "SECRET" not in gemini,"notes never reach the partner")
	# The speech lanes run next to a pending movement request.
	link._speak(0,"そこで待っててくれる？","test")
	link._watch_dialogue.clock += 9.0
	link.raw.clock += 9.0
	link._talk_turn()
	check(cloud.requests.size()==3 and cloud.requests[2].slot==3,"answer in the speech lane")
	var words: String = cloud.requests[2].specification.body.contents[-1].parts[0].text
	check(JSON.parse_string(words)["相棒から今かけられた言葉"]=="そこで待っててくれる？" and "SECRET" not in words,"new words reach the right player")
	link._talk_turn()
	check(cloud.requests.size()==3,"one speaker at a time")
	cloud.reply(2,{"say":"ここで待ってるよ"})
	check(link.raw.dialogue.back()=={"actor":1,"text":"ここで待ってるよ"} and link.raw.frames_left(1)==0,"a line never moves anyone")
	# A door that opened in the meantime makes a line outdated, but only once.
	var spoken: int = link.raw.dialogue.size()
	link._speak(1,"扉はまだ？","test")
	for n in 2:
		link._watch_dialogue.clock += 9.0
		link.raw.clock += 9.0
		link._talk_turn()
		check(cloud.requests.size()==4+n and cloud.requests[-1].slot==2,"ask again after a change")
		link.raw.clock += 1.0
		fact(link.raw,"出口の扉が開いた","open",-1)
		cloud.reply(3+n,{"say":"まだ閉まってる"})
		check(link.raw.dialogue.size()==spoken+1+n,"outdated once")
	cloud.reply(1,{"action":move,"memo":{"think":"","learned":""}})
	check(link.raw.input_for(1,false).axis==1,"movement answer still applies")
	check(link._usage[1].calls==charged+2,"both lanes are charged")
	# An answer made before a fall must not run after it.
	link._next_request[0] = 0
	check(link._send_cloud(0,"",true),"stale turn")
	link.raw.turn[0] += 1
	cloud.reply(5,{"action":move,"memo":note})
	check(link.raw.frames_left(0)==0 and link._failures[0]==0,"retired without a penalty")
	check(link._send_cloud(0,"",true),"unreadable turn")
	cloud.reply(6,{"action":null})
	check(link._failures[0]==1,"unreadable keys are counted")
	app.launch(2)
	link._observe()
	var later: Dictionary = link._watch_dialogue.context(0,app.room,link.raw,Raw.Rules.for_room(app.room),[]).view
	check(later["会話"].is_empty() and later["前の部屋での会話（そこの仕掛けはもうない）"].size()==3,"lines from the last room are marked")
	check(link._watch_dialogue.lines.size()==4 and link._watch_dialogue._owed==-1 and link.raw.notes[0].think.is_empty(),"no fresh greeting or stale request on transition")
	app.queue_free()

func _run() -> void:
	if not "--verify" in OS.get_cmdline_user_args():
		quit(2)
		return
	check_dialogue()
	check_memory()
	await check_watch_roundtrip()
	var app := Campaign.instantiate()
	var cloud := Fixtures.MockCloud.new()
	app.link._cloud.free()
	app.link._cloud = cloud
	root.add_child(app)
	var link = app.link
	app.mode = 3
	app.freeze_after_clear = true
	app.muted = true
	app.launch(app.journey.select(1))
	var profiles := [{"provider":"ollama","model":"mock","autonomous":true,"budget":1,"persona":"SECRET"},
		{"provider":"gemini","key":"mock-key","autonomous":true,"budget":1}]
	check(link.apply_settings(profiles,false,47643,true)=="","apply")
	for n in 30: await physics_frame # They think once they stand.
	check(cloud.requests.size()==2,"both models requested")
	for request in cloud.requests:
		var text := JSON.stringify(request.specification.body)
		for token in ["R24","RJ35","W60","L=左","E=","F=","can_jump","transform","二人で協力","think","learned","happened"]:
			check(token in text,"missing basic controls "+token)
		check("rules" in text and "keys" in text and "platforms" in text and "SECRET" not in text and "choices" not in text and "task" not in text,"cloud request isolation")
	var walk := {"cmd":"input","steps":[{"axis":1,"frames":15,"jump":true}]}
	var x: float = app.room.players[0].position.x
	var other: float = app.room.players[1].position.x
	cloud.reply(0,{"say":"右に動いてみる","action":walk})
	cloud.reply(1,{"error":"offline"})
	var launches := 0
	for n in 220:
		await physics_frame
		if app.room.players[0].jump_started: launches += 1
	check(launches==1,"one jump per step while moving")
	check(app.room.players[0].position.x>x+20 and app.room.players[0].position.x<x+110,"model movement and release")
	check(is_equal_approx(other,app.room.players[1].position.x),"no movement on failure")
	check(link._for_player(0).players[0].last_action.starts.size()==1,"own observed input start")
	var log: Array = link._cloud_state(0).log
	check(log.size()==1 and log[0].input.begins_with("RJ15@") and log[0].result=="ok" and log[0].has("end"),"own input with its outcome")
	check(link.raw.results[0].status=="done" and link.raw.dialogue.is_empty(),"input finished")
	check(not link._guide[0] and not link._guide[1] and link._exhausted[0] and link._exhausted[1],"no budget fallback")
	check(cloud.requests.size()==2 and not app.room.cleared,"stopped")
	for action in [{"cmd":"guide"},{"cmd":"task","target":"exit"},{"cmd":"go_to","target":"partner"},
			{"cmd":"sequence","steps":[{"cmd":"guide"}]},{"cmd":"input","steps":[{"frames":1,"target":"exit"}]},
			{"cmd":"input","steps":[{"frames":601}]},{"cmd":"input","steps":[{"frames":1.1}]},
			{"cmd":"input","steps":[{"frames":1,"axis":2}]}]:
		check(not link._submit(0,action).ok and not app.submit(0,action).ok,"reject "+str(action))
	link.stop_connections()
	# Switching during a request must retire both its response and any guided history.
	app.launch(app.journey.select(2))
	check(link.apply_settings(profiles,false,47643,false)=="","enable legacy during watch")
	for i in 2: link._next_request[i] = 0
	for n in 3: await process_frame
	check(cloud.requests.size()==4,"legacy pending")
	check(link.apply_settings(profiles,false,47643,true)=="","switch mid-request")
	cloud.reply(2,{"say":"SECRET","action":{"cmd":"guide"}})
	cloud.reply(3,{"say":"SECRET","action":walk})
	check(link.raw.dialogue.is_empty() and link.raw.results==[{},{}],"retire prior replies")
	check(link._stage_used==[1,1],"switch preserves budget")
	link.stop_connections()
	var count := 0
	for level in range(1,Route.ROOMS.size()):
		app.journey.select(level)
		for id in Route.ROOMS[level]:
			app.launch(id)
			await process_frame
			link._observe()
			var g = app.room
			check_rules(g,link)
			if id in range(17,22): check_signal(g,link)
			if id in [18,19,20,21,22,25,26]:
				var original: String = g.phase
				var phases := {18:["runway"],19:["mast","roof"],20:["meet","crossing"],21:["sync","exit"],22:["repair","sync"],25:["echo"],26:["purge","relay","sync","cooling","boarding","lifting"]}
				for phase in phases[id]:
					g.phase = phase
					check_rules(g,link)
				g.phase = original
			if g.has_method("here"):
				for k in g.course.size():
					g.stretch = k
					check_rules(g,link)
				g.stretch = 0
			g.elapsed = 5
			for i in 2:
				check(g._player_input(i,{},1.0/60.0)==Idle,"idle room %s"%id)
				var view: Dictionary = link._for_player(i)
				var sight: Dictionary = link._cloud_state(i)
				check(sight.me.name==Raw.NAMES[i] and sight.partner.name==Raw.NAMES[1-i] and sight.me.can_jump==view.players[i].can_jump,"own point of view %s"%id)
				check(sight.platforms.size()==view.platforms.size() and sight.devices.size()==view.devices.size(),"same visible things %s"%id)
				check(not sight.partner.has("can_jump") and not sight.partner.has("transform"),"partner's body is not mine")
				check(view.players[i].can_jump==g.players[i].observe().can_jump,"jump availability %s"%id)
				check(view.players[i].can_transform==(g.has_method("can_change") and g.can_change(i)),"form availability %s"%id)
				check(view.has("platforms") and not view.platforms.is_empty(),"platforms %s"%id)
				check(not view.players[1-i].has("last_action") and not view.players[1-i].has("earlier_inputs"),"other input private")
				var text := JSON.stringify(view)+JSON.stringify(sight)
				for hidden in ["choices","opportunities","goal_condition","objective","machinery","checkpoint","decision","recovery","guide","hint","flags","destination","next_room","answers","feedback","events"]:
					check(hidden not in text,"leak %s room %s"%[hidden,id])
			count+=1
			if id in [31,38]:
				g.power_gate = g.PowerGate.new(123,id==38)
				g.power_gate.feedback = "SECRET"
				link._observe()
				check_rules(g,link)
				var panel: Dictionary = link._cloud_state(0).panel
				check(panel.has("volts") and panel.has("heat")==(id==38) and not panel.has("feedback"),"visible meters only")
				g.power_gate.age=1.0
				g.power_gate.locked[0]=true
				g.power_gate.board.volts[0][0]=99
				g.power_gate.tick(g,1.0/60)
				check(g.power_gate.locked[0],"no automatic correction prior to partner input")
			if id==20:
				g.phase="memory"
				g.input_history.assign(["circle","square","circle","triangle","circle","square"])
				link._observe()
				check_rules(g,link)
				var record: Dictionary = link._cloud_state(0).record
				check(record.has("symbols") and not record.has("icons") and not record.has("answers"),"memory first display")
				g.memory_answers.append("square")
				link._observe()
				record=link._cloud_state(1).record
				check(record.has("icons") and not record.has("back") and not record.has("answers"),"memory second display")
			if id==22:
				g.sentinel.attack="pulse"
				link._observe()
				check(link._cloud_state(0).hazards[0].y==661,"pulse visible")
				check(g._player_input(0,{},1.0/60.0)==Idle,"no automatic retreat")
			if id==17:
				g.show_keys = false
				g.hud.toast_time = 0
				app.intercept("hint")
				g.hud.notify("SECRET")
				check(g.hud.toast_time == 0, "no F1 or room hint")
				check(not link._cloud_state(0).has("display"),"no unread packet")
				g.phase="input"
				link._observe()
				g._say(0,"SECRET")
				link._state.dialogue=[{"actor":0,"text":"SECRET"}]
				link._state.objective="SECRET"
				link._state.devices.reader["secret"]="SECRET"
				var reader: Dictionary = link._for_player(0)
				var other_view: Dictionary = link._for_player(1)
				check(reader.display==g.packet and not other_view.has("display"),"reader only")
				check("SECRET" not in JSON.stringify(reader) and "SECRET" not in JSON.stringify(other_view),"no scripted hints")
				check(not link._request(1,{"op":"state"}).state.has("display"),"public state")
				link._speak(0,"見えたよ","test")
				check(link._for_player(1).dialogue.back().text=="見えたよ" and link._cloud_state(1).dialogue.back()=="ルナ「見えたよ」","partner speech")
				var words: Dictionary = link._watch_dialogue.context(1,g,link.raw,Raw.Rules.for_room(g),[]).view
				check("SECRET" not in JSON.stringify(words) and not words.has("伝える記号"),"no signal in the listener's talk")
				var spec := Cloud.make_request({"provider":"openrouter","model":"mock","persona":"SECRET"},
					[{"role":"user","text":"SECRET"}],1,"SECRET",link._cloud_state(1))
				check("SECRET" not in JSON.stringify(spec.body),"no prior prompt or persona")
				link._owners[0]=1
				check(link._request(1,{"op":"act","run":link._epoch,"player":0,"action":walk}).ok,"atlas accepts input")
				link._disconnect(1)
				check(g._player_input(0,{},1.0/60.0)==Idle,"disconnect cancels input")
	app.journey.active = false
	for id in range(1,27):
		app.launch(id)
		link._observe()
		check_rules(app.room,link)
		if id in range(17,22): check_signal(app.room,link)
		await process_frame
	app.launch(1)
	link._observe()
	link._submit(1,walk)
	app.room.reset_level()
	link._observe()
	check(link.raw.results[1].is_empty(),"no stale command after restart")
	app._send_words(1,"ヒント")
	check(link.raw.dialogue.is_empty(),"no local chat fallback")
	check(link.apply_settings([{"provider":"local"},{"provider":"local"}],false,47643,false)=="","restore")
	check(app.snapshot().has("opportunities") and not link.observing_only(),"assisted mode restored")
	check(link.apply_settings([{"provider":"local"},{"provider":"local"}],false,47643,true)=="","restore raw")
	check(app.room._player_input(1,{},1.0/60.0)==Idle,"local slots stay neutral")
	app.room.mode=1
	link.unassisted=true
	check(not app.room.unassisted_watch() and app.snapshot().has("opportunities"),"human unaffected")
	var raw := Raw.new()
	check(raw.submit(0,{"cmd":"input","steps":[{"frames":2,"jump":true,"use":true,"form":true},{"frames":1,"axis":-1}]}).ok,"controller")
	var a := raw.input_for(0,true)
	var b := raw.input_for(0,true)
	check(a.jump and a.form and a.use and not b.jump and not b.form and b.use,"edges and hold")
	check(raw.input_for(0,false).axis==-1 and raw.input_for(0,false)==Idle,"duration")
	app.queue_free()
	await process_frame
	print("Unassisted rooms: %d story/EX + 26 practice, failures: %d"%[count,errors])
	quit(int(errors>0))
