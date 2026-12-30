extends SceneTree

const Room := preload("res://scenes/power_hall.tscn")
const Route := preload("res://scripts/shards/late.gd")
const Runners := {
	"relay": [preload("res://scripts/relay/relay.gd"), preload("res://scripts/relay/relay_art.gd")],
	"radio": [preload("res://scripts/journey/radio.gd"), preload("res://scripts/journey/radio_art.gd")],
	"foundry": [preload("res://scripts/foundry/foundry.gd"), preload("res://scripts/foundry/foundry_art.gd")],
	"cooling": [preload("res://scripts/journey/cooling.gd"), preload("res://scripts/journey/cooling_art.gd")],
	"resonance": [preload("res://scripts/journey/resonance.gd"), preload("res://scripts/journey/resonance_art.gd")],
}

class Host extends Node:
	var pilot := Pilot.new()
	var library := Library.new()
	var link := Link.new()
	var broadcast := false
	func new_run() -> void: pass
	func memory_found(_stage: int) -> bool: return false
	func remember(_actor: int, _message: String) -> void: pass

class Link extends RefCounted:
	func controlled(_i: int) -> bool: return false

class Library extends RefCounted:
	var playing := false
	func keep(_i: int, _input: Dictionary) -> void: pass

class Pilot extends RefCounted:
	var who := 0
	var state := {}
	var order_at := 0.0
	var error := ""
	func input_for(g, i: int, _dt: float) -> Dictionary:
		if i != who or g.elapsed < order_at or not error.is_empty():
			return {}
		var input := Route.step(g, i, state)
		if input.has("error"):
			error = input.error
			return {}
		return input

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--verify" not in args:
		quit(2)
		return
	var only_stage := 0
	var only_kind := ""
	var only_actor := -1
	var order_at := 0.0
	var trace := "--trace" in args
	for arg in args:
		if arg.begins_with("--stage="): only_stage = int(arg.trim_prefix("--stage="))
		if arg.begins_with("--kind="): only_kind = arg.trim_prefix("--kind=")
		if arg.begins_with("--actor="): only_actor = int(arg.trim_prefix("--actor="))
		if arg.begins_with("--at="): order_at = float(arg.trim_prefix("--at="))
	var failures := 0
	for kind in Runners:
		if not only_kind.is_empty() and only_kind != kind: continue
		var stages := range(17, 23) if kind in ["relay", "radio"] else (range(32, 36) if kind == "resonance" else range(23, 27))
		for stage in stages:
			if only_stage > 0 and only_stage != stage: continue
			var roles := [1] if stage in [18, 19, 21, 24] or (kind == "cooling" and stage == 25) else [0, 1]
			if only_actor >= 0:
				roles = [only_actor]
			for who in roles:
				failures += int(not await play(kind, stage, who, order_at, trace))
	if only_stage == 0 and only_kind.is_empty() and only_actor < 0 and order_at == 0.0:
		for late in [["radio", 18, 12.0], ["cooling", 25, 12.0], ["resonance", 35, 23.0]]:
			failures += int(not await play(late[0], late[1], 1, late[2], trace))
	print("Shard route verification failures: ", failures)
	quit(int(failures > 0))

func play(kind: String, stage: int, who: int, order_at: float, trace: bool) -> bool:
	var host := Host.new()
	root.add_child(host)
	host.pilot.who = who
	host.pilot.order_at = order_at
	var game = Room.instantiate()
	game.set_script(Runners[kind][0])
	game.get_node("Machinery").set_script(Runners[kind][1])
	game.stage = stage
	game.host = host
	game.mode = game.Mode.WATCH
	game.signal_seed = 48
	host.add_child(game)
	game.hud.hide()
	game.audio.set_muted(true)
	var found := -1
	var previous := ""
	for frame in 4200:
		await physics_frame
		if game.signal_found and found < 0:
			for event in game.event_log:
				if event.event == "memory": found = int(event.actor)
		if trace and frame % 30 == 0:
			var a = game.players[who]
			var description := "%d %s grounded=%s form=%s memory=%s %s %s" % [frame, a.position.round(),
				a.grounded, a.form, found, str(host.pilot.state), game.objective()]
			if description.substr(description.find(" ") + 1) != previous:
				print(description)
				previous = description.substr(description.find(" ") + 1)
		if game.cleared: break
	# Athena passes through this shard while bringing out the bridge for Luna.
	var collector := 1 if kind == "foundry" and stage == 25 and who == 0 else who
	var ok: bool = game.cleared and found == collector and game.attempts == 0 and host.pilot.error.is_empty()
	print("%s %s actor=%d order_at=%.1f memory=%d clear=%s time=%.1f falls=%d %s" % [kind, stage, who,
		order_at, found, game.cleared, game.elapsed, game.attempts, host.pilot.error])
	if trace and not ok: print(game.event_log)
	game.audio.shutdown()
	host.queue_free()
	await process_frame
	return ok
