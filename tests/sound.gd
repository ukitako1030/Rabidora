extends SceneTree
## Test both imported assets and actual menu/pad/key paths in an isolated session.
const Scene := preload("res://scenes/campaign.tscn")
const Sound := preload("res://scripts/stage_audio.gd")
const Desk := preload("res://scripts/sound_room.gd")
var app
var captures := false
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, why: String) -> void:
	if not ok:
		push_error("FAIL "+why)
		errors += 1

func frames(count: int) -> void:
	for i in count:
		await process_frame

func shot(label: String) -> void:
	if captures:
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png("res://build/"+label+".png")==OK,label)

func click(at: Vector2) -> void:
	for press in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = root.get_final_transform() * at
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = press
		Input.parse_input_event(event)
		await frames(2)

func tap(key: Key) -> void:
	for press in [true,false]:
		var e := InputEventKey.new()
		e.physical_keycode = key
		e.keycode = key
		e.pressed = press
		Input.parse_input_event(e)
		await frames(2)

func pad(button: JoyButton) -> void:
	for press in [true,false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = press
		Input.parse_input_event(e)
		await frames(2)

func assets() -> void:
	var ids := {}
	for row in Desk.ALBUM:
		var file: String = Sound.TRACKS[row[0]]
		var music := load("res://audio/"+file+".ogg") as AudioStreamOggVorbis
		check(music != null and music.get_length() > 40,"track "+file)
		ids[file] = true
	check(ids.size()==15 and Sound.TRACKS.all(func(t):return ids.has(t)),"complete music list")
	ids.clear()
	for row in Desk.EFFECTS:
		var effect := load("res://audio/sfx/"+row[0]+".wav") as AudioStreamWAV
		check(effect!=null and effect.mix_rate==48000 and effect.stereo,"stereo "+row[0])
		check((effect.loop_mode != AudioStreamWAV.LOOP_DISABLED)==(row[0]=="current"),"loop "+row[0])
		if row[0] == "current":
			check(effect.loop_begin==0 and effect.loop_end==144000,"full cycle %d"%effect.loop_end)
		ids[row[0]]=true
	check(ids.size()==26 and Sound.CUES.all(func(s):return ids.has(s)),"complete effects list")

func run() -> void:
	if "--verify" not in OS.get_cmdline_user_args():
		quit(2)
		return
	captures = "--capture" in OS.get_cmdline_user_args()
	assets()
	app = Scene.instantiate()
	root.add_child(app)
	await frames(10)
	app.command("settings")
	await frames(21)
	await tap(KEY_RIGHT)
	await tap(KEY_LEFT)
	await pad(JOY_BUTTON_DPAD_DOWN)
	await pad(JOY_BUTTON_DPAD_RIGHT)
	check(app.bgm_level==70 and app.sfx_level==90,"keyboard and gamepad level adjustments")
	if captures:
		await click(Vector2(1208,335))
		check(app.bgm_level==50,"music meter")
		await click(Vector2(1050,405))
		check(app.sfx_level==80,"SE minus")
		await shot("MixOptions")
	# Deliberately redirect both store and load to a unique throwaway path.
	app.save_file = "res://build/sound-test-%d.cfg" % OS.get_process_id()
	app.verifying = false
	app._store()
	app.verifying = true
	var pair := Vector2i(app.bgm_level,app.sfx_level)
	app.bgm_level = -1
	app.sfx_level = -1
	app._load_progress()
	check(Vector2i(app.bgm_level,app.sfx_level)==pair, "level persistence")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(app.save_file))
	if captures:
		await click(Vector2(980,854))
	else:
		app.command("sound")
	await frames(22)
	check(app.page == "sound","sound menu")
	if captures:
		await click(Vector2(1280,449))
		check(app.music._music_stage==5,"mouse track")
	var desk = app.menu.sound_room
	for i in Desk.ALBUM.size():
		app.command("listen_%d"%i)
		await frames(2)
		check(app.music._music_stage == Desk.ALBUM[i][0],"listen "+str(i))
		if i==5:
			await frames(42)
			await shot("SoundRoom")
	await tap(KEY_SPACE)
	check(desk.held and not app.music._music_enabled,"hold BGM")
	await tap(KEY_SPACE)
	await tap(KEY_TAB)
	check(desk.fx and not app.music._music_enabled,"isolate SE")
	await pad(JOY_BUTTON_DPAD_RIGHT)
	await pad(JOY_BUTTON_A)
	check(desk.sample==1, "controller audition")
	await shot("SoundEffects")
	for i in Desk.EFFECTS.size():
		app.command("listen_%d"%i)
		if captures:
			check(desk.preview_left>0 and desk.preview_left<=3.01,"finite SE "+str(i))
		await frames(2)
	if captures:
		await click(Vector2(836,251))
		check(desk.sample == 0 and desk.preview_left > 0,"mouse SE")
		await click(Vector2(490,725))
		check(desk.preview_left == 0,"stop audition")
	await tap(KEY_ESCAPE)
	check(app.page=="settings" and app.music._music_enabled and app.music._music_stage==0,"restore music")
	app.command("music")
	app.command("sound")
	await tap(KEY_TAB)
	await tap(KEY_ESCAPE)
	check(not app.bgm and not app.music._music_enabled, "honour music off")
	app.command("music")
	app.mode = 0
	app.launch(8)
	var g = app.room
	await frames(18)
	check(is_equal_approx(g.audio._sfx_gain,app.music._sfx_gain),"matching levels")
	g._athena_use()
	check(g.effects.pulses.is_empty(),"invalid use doesn't confirm")
	g._luna_use()
	await frames(30)
	check(g.effects.channeling and g.effects.pulses.size()==1,"continuous arc")
	if captures:
		check(g.audio._hum.playing,"power running")
	g.command("pause")
	var frozen: float = g.effects.pulses[0].age
	await frames(15)
	check(g.effects.pulses[0].age==frozen and g.audio._hum_level==0,"suspended on pause")
	g.command("pause")
	await frames(20)
	g.command("mute")
	check(not g.audio._hum or not g.audio._hum.playing,"mute hum")
	g.command("mute")
	await frames(25)
	g._luna_use()
	await frames(36)
	check(not g.effects.channeling and g.effects.pulses.is_empty() and g.audio._hum_level==0,"switch off")
	g._luna_use()
	g.reset_level(false)
	check(g.effects.pulses.is_empty() and not g.audio._charging, "reset clears feedback")
	print("Sound tests: 15 music loops, 26 cues. Failures = ",errors)
	app.close_game(int(errors>0))

