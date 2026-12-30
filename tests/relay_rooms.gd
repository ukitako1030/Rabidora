extends "res://tests/extra_rooms.gd"
## Keyboard routes for human slots use the same real key event driver as the EX suite.
const Relay := preload("res://scripts/relay/relay.gd")
const RelayArt := preload("res://scripts/relay/relay_art.gd")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	trace = "--trace" in args
	var modes := [3] if "--quick" in args else [0,1,2,3]
	for n in range(17,23):
		if args.has("--boss") and n!=22:
			continue
		for m in modes:
			await play_room(n,m)
	print("LINK & BOSS checks ", runs, ", failures = ",failures)
	quit(int(failures>0))

func play_room(n:int,m:int) -> void:
	var g = ROOM.instantiate()
	g.set_script(Relay)
	g.get_node("Machinery").set_script(RelayArt)
	g.stage = n
	g.signal_seed = 6137 * (m+1) + n
	root.add_child(g)
	g.mode = m
	g.audio.set_muted(true)
	remainder = [Vector2.ZERO,Vector2.ZERO]
	var spells := 0
	var spoken := false
	var scanned := false
	var watchdog := ""
	var log := []
	for frame in 1800:
		await physics_frame
		await process_frame
		if g.cleared:
			break
		if g.phase=="input":
			scanned = g.private_signal(g.reader).size() == g.packet.size() and g.private_signal(1-g.reader).is_empty()
			spoken = spoken or not g.received.is_empty()
		if frame%40==0:
			var a = g.players[0]
			var b = g.players[1]
			var key := "%s%s%s%s%s%s%s%s" % [a.position.round(),a.form,b.position.round(),b.form,g.flags,g.presses,g.received,g.link_fill]
			if key == watchdog:
				spells += 1
			else:
				spells = 0
			watchdog = key
			if trace: print(n," ",frame," ",key," ",g.sentinel.attack," ",g.sentinel.countdown)
			if spells >= 5 and n!=22:
				break
		for i in 2:
			if not g.is_auto(i):
				_apply_keys(i,g._guide(i,{}))
		Input.flush_buffered_events()
	for key in pressed_keys.keys():
		_set_key(key,false)
	Input.flush_buffered_events()
	for e in g.event_log: log.append(e.event)
	var ok: bool = g.cleared and g.attempts==0 and (n==22 or (scanned and spoken and g.mistakes==0))
	if n==20: ok = ok and g.cycle==2
	if n>=21: ok = ok and "pandora_link" in log
	if n==22: ok = ok and "fire_laser" in log and "fire_pulse" in log and "repaired_2" in g.flags
	runs += 1
	print("PASS" if ok else "FAIL", " ",n," ",MODES[m]," ",snappedf(g.elapsed,0.01),"s, attempts ",g.attempts, "" if ok else " | "+watchdog+" "+str(log))
	var seed_before: int = g.signal_seed
	g.reset_level(false)
	if g.signal_seed==seed_before or not g.flags.is_empty() or g.phase!=("repair" if n==22 else "scan") or g.cleared:
		ok = false
	if not ok: failures += 1
	g.queue_free()
	await process_frame
