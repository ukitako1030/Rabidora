extends "res://tests/control_pilot.gd"

# Test fixture for decisions, independent from the room's autoplay.
func run() -> void:
	if "--verify" not in OS.get_cmdline_user_args():
		quit(1)
		return
	app = Campaign.instantiate()
	root.add_child(app)
	app.freeze_after_clear = true
	var start := 1
	var end: int = app.Data.ROOMS.size()
	if "--journey" in OS.get_cmdline_user_args(): end = app.Route.LAST_ROOM+1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--from="): start = int(arg.get_slice("=",1))
		if arg.begins_with("--to="): end = int(arg.get_slice("=",1))+1
	for n in range(start,end):
		if "--journey" in OS.get_cmdline_user_args():
			app.journey.select(app.Route.level_of(n))
		await room(n)
		var g = app.room
		var trace := []
		var symbols := []
		var cycle := 0
		var secret_test := false
		for turn in (370 if n>=app.Route.NEW_WINGS else 120):
			if g.cleared: break
			var state: Dictionary = app.snapshot()
			if n in [17,18,19,20,21] and g.phase=="input" and cycle!=g.cycle:
				cycle = g.cycle
				symbols = g.private_signal(g.reader)
				if app.journey.active:
					g._transmit(g.reader)
				if not secret_test:
					secret_test = true
					check(g.private_signal(1-g.reader).is_empty() and state.opportunities[1-g.reader].size()==3,"reader alone sees packet in "+str(n))
			for i in 2:
				var choices: Array = state.opportunities[i]
				if result(i).status=="running" or choices.is_empty(): continue
				var target: String = choices[0].target
				if choices.size()==2: target = choices[i].target
				if choices.size()==3 and not symbols.is_empty() and g.phase=="input": target = symbols[g.presses.size()]
				if state.get("relay",{}).get("phase")=="memory":
					var m: Dictionary = state.relay.memory
					target = ("memory_luna_" if i==0 else "memory_athena_")+m.history[-1-m.back]
				if state.get("crossing",{}).has("power"):
					var panel: Dictionary = state.crossing.power
					for pair in preload("res://scripts/journey/power_pairs.gd").solutions(panel):
						if panel.volts[0][pair.x]>panel.volts[1][pair.y]:
							target = "power_%d"%pair[i]
				var ok := submit(i,{"cmd":"task","target":target})
				if not ok.ok: trace.append(ok)
				trace.append(str(i)+target)
			await frames(23)
		if g.cleared:
			print("PASS room ",n," ",snappedf(g.play_time,0.01),"s ",g.attempts," falls | ",trace)
		else:
			failures+=1
			print("FAIL room ",n," | ",str(trace).left(200)," | ",str(app.pilot.results)," | ",g.players[0].position," ",g.players[1].position," | ",g.objective())
	app.close_game(1 if failures else 0)
