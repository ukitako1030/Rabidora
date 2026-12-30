extends SceneTree
## Introduce missed jumps and real hazard contact during continuous autoplay.
const Packed := preload("res://scenes/power_hall.tscn")
const Corridor := preload("res://scripts/journey/corridor.gd")
const Art := preload("res://scripts/journey/corridor_art.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,what: String) -> void:
	if not ok:
		failures += 1
		push_error(what)

func run() -> void:
	if not "--verify" in OS.get_cmdline_user_args():
		quit(2)
		return
	for id in [29,30,36,37]:
		var g = Packed.instantiate()
		g.set_script(Corridor)
		g.get_node("Machinery").set_script(Art)
		g.stage = id
		root.add_child(g)
		g.mode = 3
		g.audio.set_muted(true)
		var induced := 0
		var stopped := false
		var limit := 2 if id>=36 else 1
		for frame in 2100:
			await physics_frame
			if g.stretch>0: break
			var d: Dictionary = g.here()
			var i := 1 if id==29 else 0
			var a = g.players[i]
			if a.respawn>0 or induced==limit: continue
			if id==29 and g.devices[d.switches[1]].on and a.position.x>738:
				# Lose the roof after opening its switch.
				a.position.y=1010
				induced+=1
			if id==30 and d.rider and not d.arrived and g.decks[d.order[2]].x>866:
				a.position.y=1010
				induced+=1
			if id==36 and g.aboard(i,d.order[2]) and d.pressure>2.46:
				var jet: Dictionary = g.decks[d.order[3]]
				a.position=Vector2(jet.x+jet.w/2,jet.y)
				induced+=1
			if id==37 and g.aboard(i,d.order[1]) and not stopped:
				# Pause on a damaged floor long enough for it to break.
				g.mode=1
				stopped=true
				induced+=1
			if stopped and not g.aboard(i,d.order[1]):
				g.mode=3
				stopped=false
			if stopped and induced==limit:
				for f in 120: await physics_frame
				g.mode=3
				stopped=false
		check(induced==limit and g.attempts==limit,"Fall count %d, requested %d, actual %d"%[id,induced,g.attempts])
		check(g.stretch==1 and not g.here().guarded,"Partner recovery %d %s %s"%[id,g.players[0].position,g.players[1].position])
		check(g.passages[0].guarded==(id>=36) and g._wired(g.passages[0]),"Local assistance and switch retention %d"%id)
		g.reset_level(false)
		check(g.stretch==0 and g.attempts==0 and not g.here().guarded and not g._wired(g.here()),"Restart %d"%id)
		print("Recovery ",id," injected=",induced," cumulative failures=",failures)
		g.audio.shutdown()
		g.queue_free()
		await process_frame
	quit(int(failures>0))
