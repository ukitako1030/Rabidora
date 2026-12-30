extends SceneTree

const ROOM := preload("res://scenes/power_hall.tscn")
const CHAMBER_ART := preload("res://scripts/chamber_art.gd")
const EXTRA_ART := preload("res://scripts/extra/extra_art.gd")

class HallRoute extends "res://scripts/power_hall.gd":
	var scout
	func _guide(i: int, snapshot: Dictionary) -> Dictionary:
		var variation: Dictionary = scout.route(self, i)
		return super._guide(i, snapshot) if variation.is_empty() else variation

class ChamberRoute extends "res://scripts/chamber.gd":
	var scout
	func _guide(i: int, snapshot: Dictionary) -> Dictionary:
		var variation: Dictionary = scout.route(self, i)
		return super._guide(i, snapshot) if variation.is_empty() else variation

class ExtraRoute extends "res://scripts/extra/extra.gd":
	var scout
	func _guide(i: int, snapshot: Dictionary) -> Dictionary:
		var variation: Dictionary = scout.route(self, i)
		return super._guide(i, snapshot) if variation.is_empty() else variation

var started_detour := false
var jumped := false
var vaulting := false
var trace := false

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var stages := [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 13, 14, 15, 16]
	for arg in OS.get_cmdline_user_args():
		if arg == "--story":
			stages = range(1, 11)
		elif arg == "--extra":
			stages = range(12, 17)
		elif arg.begins_with("--stage="):
			stages = [arg.trim_prefix("--stage=").to_int()]
		elif arg == "--trace":
			trace = true
	var failures := 0
	for stage in stages:
		if stage not in range(1, 17):
			push_error("Stage must be between 1 and 16.")
			quit(2)
			return
		failures += int(not await _play(stage))
	print("Shard routes: %d/%d passed" % [stages.size() - failures, stages.size()])
	quit(int(failures > 0))

func _play(stage: int) -> bool:
	var game = ROOM.instantiate()
	if stage == 8:
		game.set_script(HallRoute)
	elif stage >= 12:
		game.set_script(ExtraRoute)
		game.get_node("Machinery").set_script(EXTRA_ART)
	else:
		game.set_script(ChamberRoute)
		game.get_node("Machinery").set_script(CHAMBER_ART)
	game.stage = stage
	game.scout = self
	started_detour = false
	jumped = false
	vaulting = false
	root.add_child(game)
	game.mode = game.Mode.WATCH
	game.audio.set_muted(true)
	var closest := INF
	var closest_feet := Vector2.ZERO
	var collector := -1
	var collected_at := -1.0
	for frame in 2400:
		await physics_frame
		for actor in game.players:
			if actor.respawn > 0.0:
				continue
			var distance: float = (actor.position - Vector2(0, 22 if actor.form else 43)).distance_to(game.signal_point)
			if distance < closest:
				closest = distance
				closest_feet = actor.position
		if game.signal_found and collected_at < 0:
			for event in game.event_log:
				if event.event == "memory":
					collector = event.actor
					collected_at = event.time
		if trace and frame % 30 == 0:
			print("%d frame %d L%s A%s active=%s jump=%s memory=%s" % [stage, frame,
				game.players[0].position.round(), game.players[1].position.round(), started_detour, jumped, game.signal_found])
		if game.cleared:
			break
	var result: bool = collected_at >= 0.0 and game.cleared
	var label: String = game.Chapters.label(stage)
	if result:
		print("%s  memory %.2fs (%s)  clear %.2fs  falls %d" % [label, collected_at,
			"Luna" if collector == 0 else "Athena", game.elapsed, game.attempts])
	else:
		push_error("%s  clear=%s  memory=%s  closest %.1f px at %s  held objective=%s" %
			[label, game.cleared, game.signal_found, closest, closest_feet.round(), game.objective()])
		if trace:
			print(game.event_log)
	game.queue_free()
	await process_frame
	return result

func _move(actor, x: float, jump := false, form := false, vertical := 0.0) -> Dictionary:
	var dx: float = x - actor.position.x
	return {"axis": clampf(dx / 14.0, -1.0, 1.0) if absf(dx) > 3.0 else 0.0,
		"jump": jump and actor.grounded, "use": false, "form": form, "vertical": vertical}

func _jump_to(actor, approach: float, landing: float, moving_right := true) -> Dictionary:
	var x: float = actor.position.x
	var takeoff: bool = not jumped and actor.grounded and not actor.cast and (x >= approach if moving_right else x <= approach)
	jumped = jumped or takeoff
	return _move(actor, landing, takeoff)

func route(g, i: int) -> Dictionary:
	var a = g.players[i]
	if g.signal_found:
		if g.stage == 5 and i == 0:
			if started_detour and "weight" not in g.flags and not a.grounded:
				return _move(a, 932.0)
			if "weight" in g.flags and a.position.x < 1395.0:
				# Back up for a running jump after pushing against the crate.
				var takeoff: bool = not vaulting and a.grounded and absf(a.position.x - 1204.0) < 5.0
				vaulting = vaulting or takeoff
				return _move(a, 1450.0 if vaulting else 1204.0, takeoff)
		return {}
	if a.respawn > 0.0:
		return {}
	var p: Vector2 = a.position
	match g.stage:
		1:
			if i == 0 and "pads" in g.flags:
				started_detour = true
				return _jump_to(a, 479.0, 645.0)
		3:
			if i == 1 and (started_detour or (p.x > 1015.0 and p.y < 350.0 and a.grounded)):
				started_detour = true
				return _jump_to(a, 1068.0, 1175.0)
		5:
			if i == 0 and "valve" in g.flags and p.x > 880.0:
				started_detour = true
				if a.form:
					return _move(a, 913.0, false, p.x > 902.0)
				return _jump_to(a, 905.0, 932.0)
		6:
			if i == 1 and (started_detour or p.x > 387.0):
				started_detour = true
				return _move(a, 494.0, false, not a.form, -1.0 if p.y > 250.0 else 0.0)
		7:
			if i == 0 and (started_detour or (p.x > 1168.0 and g.aboard(i, "ferry"))):
				started_detour = true
				return _jump_to(a, 1170.0, 1275.0)
		8:
			if i == 1 and (started_detour or (p.x > 684.0 and p.x < 749.0 and a.grounded)):
				started_detour = true
				return _jump_to(a, 685.0, 830.0)
		9, 11:
			if i == 1 and (started_detour or (a.grounded and not a.form and p.y < 342.0 and p.x > 678.0)):
				started_detour = true
				return _jump_to(a, 815.0, 711.0, false)
		12:
			if i == 0 and (started_detour or (g.carriage_running and p.x > 928.0 and a.grounded)):
				started_detour = true
				return _jump_to(a, 928.0, 1118.0)
		13:
			if i == 1 and (started_detour or ("relay" in g.flags and p.x > 680.0 and p.y < 498.0 and a.grounded and not a.cast)):
				started_detour = true
				return _jump_to(a, 684.0, 744.0)
		15:
			if i == 0 and "east_lock" in g.flags:
				started_detour = true
				return _jump_to(a, 1212.0, 1360.0)
		16:
			if i == 1 and (started_detour or ("roof" in g.flags and a.grounded and not a.cast)):
				started_detour = true
				return _jump_to(a, 655.0, 816.0)
	return {}
