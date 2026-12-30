extends SceneTree

# The movie clock advances only in response to the director. While frozen,
# service the normal authenticated link without advancing physics or audio.
var host
var folder := OS.get_environment("FILM_DIR").replace("\\","/")+"/"
var limit := 0
var frame := 0
var lines := []

func _initialize():
	call_deferred("start")

func start():
	host = load("res://scenes/campaign.tscn").instantiate()
	root.add_child(host)
	current_scene = host
	host.room.hud.set_script(load("res://tools/atlas/film/display.gd"))
	host.room.hud.game = host.room
	host.room.hud._ready()
	host.room.hud.set_process(true)
	host.music.set_levels(55,80)
	process_frame.connect(tick)

func tick():
	if frame >= limit:
		var f := FileAccess.open(folder+"ready", FileAccess.WRITE)
		f.store_string(str(frame))
		f.close()
		var until := Time.get_ticks_msec()+120000
		while not FileAccess.file_exists(folder+"run"):
			host.link._process(0.0)
			OS.delay_msec(4)
			if Time.get_ticks_msec()>until:
				quit(1)
				return
		var spec = JSON.parse_string(FileAccess.get_file_as_string(folder+"run"))
		DirAccess.remove_absolute(folder+"run")
		if spec.frames <= 0:
			quit()
			return
		limit = frame+int(spec.frames)
		lines = spec.lines
		for entry in lines:
			entry.who = int(entry.who)
	host.room.hud.captions = lines.filter(func(c): return c.start <= frame and c.end > frame)
	host.room.hud.queue_redraw()
	frame += 1
