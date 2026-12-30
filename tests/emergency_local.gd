extends "res://tests/flow.gd"
## Optional local integration test. Use an installed Ollama model, never a paid endpoint.
func run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--verify" not in args or "--local-model" not in args:
		quit(2)
		return
	captures = "--capture" in args
	app = Campaign.instantiate()
	root.add_child(app)
	app.music.set_muted(true)
	var profile := {"provider":"ollama","model":"qwen3.5:4b-q4_K_M","autonomous":true,"budget":6}
	check(app.link.apply_settings([profile,profile],false,47643,true).is_empty(),"local settings")
	for mode in ([1] if "--single" in args else [1,2,3]):
		app.mode = mode
		app._launch_puzzle("practice")
		var b = app.puzzle
		var start := Time.get_ticks_msec()
		await frames(12)
		print("Mode ",mode," assigned ",b.mode," external ",b.external," requested ",app.link._puzzle_requested," in flight ",app.link._cloud.active.keys())
		while b.ready.count(true)<(2 if mode==3 else 1) and b.errors==["",""] and Time.get_ticks_msec()-start<95000:
			await create_timer(0.05).timeout
		check(b.ready.count(true)==(2 if mode==3 else 1),"response %d %s"%[mode,b.errors])
		var duration := Time.get_ticks_msec()-start
		if mode!=3:
			check(b.view().picks[1-b.human]==-1,"sealed before asking")
			await tap(KEY_T)
			await shot("Emergency-Local%d"%mode)
			await tap(KEY_T)
		for slot in 2:
			if b.is_ai(slot) and b.ready[slot]:
				print("Mode ",mode," slot ",slot," received by ",duration," ms, candidates ",b.candidates,
					" choice ",b.IDS[b.picks[slot]]," correct ",b.picks[slot]==b.solution)
		if mode==3 and b.ready==[true,true]:
			while b.phase=="play" and Time.get_ticks_msec()-start<110000:
				await create_timer(0.05).timeout
			check(b.phase!="play","automatic evaluation")
			await shot("Emergency-LocalWatch")
		app._finish_puzzle(true)
	print("Local transport failures: ",errors)
	app.close_game(int(errors>0))
