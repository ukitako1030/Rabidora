extends SceneTree

const Room := preload("res://scenes/power_hall.tscn")
const Order := preload("res://scripts/shards/early.gd")
const ChamberArt := preload("res://scripts/chamber_art.gd")
const ExtraArt := preload("res://scripts/extra/extra_art.gd")
const WorkshopArt := preload("res://scripts/journey/workshop_art.gd")
const WindArt := preload("res://scripts/journey/wind_art.gd")
const Still := preload("res://scripts/partner_input.gd").NOTHING

class Practice extends "res://scripts/chamber.gd":
	var job
	func _live_input(i: int, snapshot: Dictionary, dt: float) -> Dictionary:
		var input: Dictionary = job.control(self, i)
		return super._live_input(i, snapshot, dt) if input.is_empty() else input

class Story extends "res://scripts/journey/workshop.gd":
	var job
	func _live_input(i: int, snapshot: Dictionary, dt: float) -> Dictionary:
		var input: Dictionary = job.control(self, i)
		return super._live_input(i, snapshot, dt) if input.is_empty() else input

class Wind extends "res://scripts/journey/wind.gd":
	var job
	func _live_input(i: int, snapshot: Dictionary, dt: float) -> Dictionary:
		var input: Dictionary = job.control(self, i)
		return super._live_input(i, snapshot, dt) if input.is_empty() else input

class Hall extends "res://scripts/power_hall.gd":
	var job
	func _live_input(i: int, snapshot: Dictionary, dt: float) -> Dictionary:
		var input: Dictionary = job.control(self, i)
		return super._live_input(i, snapshot, dt) if input.is_empty() else input

class Extra extends "res://scripts/extra/extra.gd":
	var job
	func _live_input(i: int, snapshot: Dictionary, dt: float) -> Dictionary:
		var input: Dictionary = job.control(self, i)
		return super._live_input(i, snapshot, dt) if input.is_empty() else input

var target := 0
var parked_until := 0.0
var delay := 0.0
var state := {}
var done := false
var blocked := ""
var trace := false

func _initialize() -> void:
	_run.call_deferred()

func control(g, i: int) -> Dictionary:
	if i != target:
		return Still if g.elapsed < parked_until else {}
	if done or g.elapsed < delay:
		return {}
	var input := Order.step(g, i, state)
	if input.has("error"):
		blocked = input.error
		done = true
		return {}
	if input.is_empty():
		done = g.signal_found
		return {}
	return input

func _run() -> void:
	var stages := range(1, 17)
	var layouts := [false, true]
	var roles := [0, 1]
	var cases := 0
	var failures := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage="):
			stages = [arg.trim_prefix("--stage=").to_int()]
		elif arg.begins_with("--parked="):
			parked_until = arg.trim_prefix("--parked=").to_float()
		elif arg.begins_with("--delay="):
			delay = arg.trim_prefix("--delay=").to_float()
		elif arg == "--story":
			layouts = [true]
		elif arg == "--practice":
			layouts = [false]
		elif arg == "--trace":
			trace = true
		elif arg == "--luna":
			roles = [0]
		elif arg == "--athena":
			roles = [1]
	for story in layouts:
		for stage in stages:
			if story and stage > 11:
				continue
			for role in roles:
				cases += 1
				failures += int(not await _play(stage, role, story))
	print("Early shard routes: %d/%d passed" % [cases - failures, cases])
	quit(int(failures > 0))

func _play(stage: int, role: int, story: bool) -> bool:
	var g = Room.instantiate()
	if stage == 8:
		g.set_script(Hall)
	elif stage >= 12:
		g.set_script(Extra)
		g.get_node("Machinery").set_script(ExtraArt)
	elif story and stage in [5, 6]:
		g.set_script(Wind)
		g.get_node("Machinery").set_script(WindArt)
	elif story:
		g.set_script(Story)
		g.get_node("Machinery").set_script(WorkshopArt)
	else:
		g.set_script(Practice)
		g.get_node("Machinery").set_script(ChamberArt)
	target = role
	state = {}
	blocked = ""
	done = false
	g.stage = stage
	g.job = self
	root.add_child(g)
	g.mode = g.Mode.WATCH
	g.audio.set_muted(true)
	var who := -1
	var when := 0.0
	for frame in 2400:
		await physics_frame
		if trace and frame % 30 == 0:
			print("%4d %s %s done=%s state=%s" % [frame,
				g.players[0].position.round(), g.players[1].position.round(), done, state])
		if g.signal_found and who < 0:
			for event in g.event_log:
				if event.event == "memory":
					who = event.actor
					when = event.time
		if g.cleared:
			break
	var flags: Dictionary = g.flags if stage != 8 else {"feed":g.feed}
	print("%s %02d %s actor=%d time=%.2f clear=%s falls=%d %s %s" % [
		"story" if story else "practice", stage, "L" if role == 0 else "A",
		who, when, g.cleared, g.attempts, flags, blocked])
	var expected_block: bool = role == 0 and stage in [3, 9, 11, 16]
	var succeeded: bool = g.cleared and g.attempts == 0
	succeeded = succeeded and ((who == -1 and not blocked.is_empty()) if expected_block else who >= 0)
	if stage == 1:
		succeeded = succeeded and who == role
	g.queue_free()
	await process_frame
	return succeeded
