extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	if "--local-voice" not in OS.get_cmdline_user_args() or DisplayServer.get_name()!="headless":
		quit(2)
		return
	var voice := preload("res://scripts/voice/narrator.gd").new()
	root.add_child(voice)
	voice.status_changed.connect(func(line): print(line))
	for i in 2:
		voice.profiles[i].source = voice.PANDORA
		voice.audition(i)
		var start := Time.get_ticks_msec()
		while voice.busy() and Time.get_ticks_msec()-start<126000:
			await process_frame
		if voice.status!="試聴が終わりました" or voice.cloud_requests:
			quit(1)
			return
		print("Local speaker ",i," completed in ",Time.get_ticks_msec()-start,"ms")
	voice.stop()
	quit()
