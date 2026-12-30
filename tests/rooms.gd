extends SceneTree

const PACKED := preload("res://scenes/power_hall.tscn")
const Chamber := preload("res://scripts/chamber.gd")
const Backdrop := preload("res://scripts/chamber_art.gd")
var errors := 0
var g

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	for stage in range(1,12):
		if "--one" in args and str(stage) not in args:
			continue
		g = PACKED.instantiate()
		if stage != 8:
			g.set_script(Chamber)
			g.get_node("Machinery").set_script(Backdrop)
		g.stage = stage
		root.add_child(g)
		g.audio.set_muted(true)
		g.mode = 3
		for frame in 1800:
			await physics_frame
			if frame % 90 == 0 and "--trace" in args:
				print(stage," f", frame, " ", g.players[0].position.round(), " ",g.players[1].position.round()," ",g.flags if stage != 8 else g.feed, " ",g.players[0].form, " ",g.players[1].form)
			if g.cleared:
				break
		print("stage ",stage," ok=",g.cleared," time=",snappedf(g.elapsed,0.01)," falls=",g.attempts," ", g.players[0].position.round()," ",g.players[1].position.round(), " ",g.flags if stage !=8 else g.feed)
		if not g.cleared or g.attempts:
			errors+=1
		g.free()
		await physics_frame
	print("Rooms failures: ",errors)
	quit(int(errors>0))