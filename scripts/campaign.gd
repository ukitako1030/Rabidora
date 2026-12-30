extends Node

const Data := preload("res://scripts/chapters.gd")
const Packed := preload("res://scenes/power_hall.tscn")
const Chamber := preload("res://scripts/chamber.gd")
const ChamberArt := preload("res://scripts/chamber_art.gd")
const Extra := preload("res://scripts/extra/extra.gd")
const ExtraArt := preload("res://scripts/extra/extra_art.gd")
const Foundry := preload("res://scripts/foundry/foundry.gd")
const FoundryArt := preload("res://scripts/foundry/foundry_art.gd")
const Relay := preload("res://scripts/relay/relay.gd")
const RelayArt := preload("res://scripts/relay/relay_art.gd")
const Recordings := preload("res://scripts/recordings.gd")
const Controls := preload("res://scripts/partner_input.gd")
const Audio := preload("res://scripts/stage_audio.gd")
const Menus := preload("res://scripts/menus.gd")
const Pilot := preload("res://scripts/pilot.gd")
const Link := preload("res://scripts/link/link.gd")
const Route := preload("res://scripts/journey/route.gd")
const PassagePan := preload("res://scripts/journey/passage_pan.gd")
const Wind := preload("res://scripts/journey/wind.gd")
const WindArt := preload("res://scripts/journey/wind_art.gd")
const Radio := preload("res://scripts/journey/radio.gd")
const RadioArt := preload("res://scripts/journey/radio_art.gd")
const Cooling := preload("res://scripts/journey/cooling.gd")
const CoolingArt := preload("res://scripts/journey/cooling_art.gd")
const Workshop := preload("res://scripts/journey/workshop.gd")
const WorkshopArt := preload("res://scripts/journey/workshop_art.gd")
const Corridor := preload("res://scripts/journey/corridor.gd")
const CorridorArt := preload("res://scripts/journey/corridor_art.gd")
const Resonance := preload("res://scripts/journey/resonance.gd")
const ResonanceArt := preload("res://scripts/journey/resonance_art.gd")
const Emergency := preload("res://scripts/puzzles/emergency.gd")
const PuzzlePanel := preload("res://scripts/puzzles/panel.gd")
const PUZZLE_FROM := 29
const Visual := preload("res://scripts/puzzles/visual.gd")
const VisualPanel := preload("res://scripts/puzzles/visual_panel.gd")
const Course := preload("res://scripts/puzzles/course.gd")
const BREAKS := Course.BREAKS
const TalkStrip := preload("res://scripts/puzzles/talk_strip.gd")
var quiz_topic := "tour"
var course: Array = []
var course_index := 0
var quiz_session := 0
var course_results: Array = []
var pending_course: Array = []
var pending_index := 0
var story_draw := 0
var watch_draw := 0
var catalog_origin := "title"
var _skip_held := false
var puzzle_from := PUZZLE_FROM
var puzzle: Emergency
var puzzle_panel: Control
var talk_strip: Control
var puzzle_pending := 0
var puzzle_entry := ""
var puzzle_practice := false
var _puzzle_skip := 0.0
var _puzzle_last := {}
var journey := Route.new()
var save_file := "user://progress.cfg"

var room
var library := Recordings.new()
var memory_slot := 1
var relay_archive := false
var ex_checkpoint := 12
var last_extra := false
var relay_checkpoint := Data.FIRST_RELAY
var foundry_checkpoint := Data.FIRST_FOUNDRY
var last_foundry := false
var last_relay := false
var broadcast := false
var broadcast_hold := true
var broadcast_started := false
var broadcast_error := ""
var local_order := [-1,-1]
var guide_before_stream := true
var speech_before_stream := false
var freeze_after_clear := false
var music := Audio.new()
var menu := Menus.new()
var pilot := Pilot.new()
var link := Link.new()
var layer := CanvasLayer.new()
var chat := LineEdit.new()
var voice := preload("res://scripts/voice_input.gd").new()
var quick_lines := PackedStringArray()
var quick_focus := -1
var page := "title"
var selected := 1
var prev_page := "title"
var mode := 1
var muted := false
var bgm := true
var bgm_level := 80
var sfx_level := 80
var speech := false
var show_keys := true
var close_up := false
var welcomed := false
var progress := ConfigFile.new()
var finished := {}
var shards := {}
var best := {}
var checkpoint := 1
var part_one := 0.0
var part_falls := 0
var first_shard := false
var campaign_time := 0.0
var campaign_falls := 0
var run_id := 0
var dialogue := []
var completed := false
var delay := 0.0
var watched := false
var manual_prev := 1
var verifying := false
var self_test := false
var verified_rooms := 0
var chat_id := 0
var chat_was_paused := false
var busy := false
var closing := false
var current_stage := 0
var show_debug := false
var saved := true
var success_time := 0.0
var success_falls := 0
var record := false
var narration := preload("res://scripts/voice/narrator.gd").new()
var voice_settings := preload("res://scripts/voice/settings.gd").new()
var mic_confirmation := false

func _ready() -> void:
	var arguments := OS.get_cmdline_user_args()
	self_test = "--self-test" in arguments
	verifying = self_test or "--verify" in arguments
	if get_tree().current_scene == self:
		get_tree().auto_accept_quit = false
		get_window().close_requested.connect(close_game)
	if not verifying:
		_load_progress()
	if "--broadcast" in arguments and not self_test:
		broadcast = true
		guide_before_stream = show_keys
		speech_before_stream = speech
		speech = false
		freeze_after_clear = true
	if "--clean" in arguments or broadcast:
		show_keys = false
	if DisplayServer.get_name() != "headless":
		get_window().min_size = Vector2i(864,486)
	add_child(narration)
	narration.load_settings(progress)
	narration.status_changed.connect(_voice_report)
	add_child(music)
	music.set_muted(muted)
	music.set_levels(bgm_level, sfx_level)
	music.set_music_enabled(bgm)
	layer.layer = 7
	add_child(layer)
	menu.host = self
	layer.add_child(menu)
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(link)
	link.configure(self)
	link.talk.answered.connect(_talk_answer)
	_build_chat()
	voice.unrecognized.connect(func(): report("うまく聞き取れませんでした。もう一度どうぞ"))
	layer.add_child(voice_settings)
	voice_settings.setup(narration,menu.jp)
	voice_settings.hide()
	voice_settings.settings_changed.connect(_store)
	voice_settings.speech_changed.connect(_set_speech)
	voice_settings.close_requested.connect(_leave_voice_settings)
	get_window().focus_exited.connect(_stop_mic)
	if broadcast:
		broadcast_error = link.prepare_broadcast(OS.get_environment("RABIDORA_PORT").to_int(),OS.get_environment("RABIDORA_HANDSHAKE"))
		OS.unset_environment("RABIDORA_HANDSHAKE")
		OS.unset_environment("RABIDORA_PORT")
		if not broadcast_error.is_empty():
			push_error(broadcast_error)
			show_page("title")
			close_game(2)
			return
	var direct := 0
	var route_id := 0
	for arg in arguments:
		if arg.begins_with("--stage="):
			direct = clampi(arg.trim_prefix("--stage=").to_int(),1,Data.ROOMS.size()-1)
		elif arg.begins_with("--journey="):
			route_id = clampi(arg.trim_prefix("--journey=").to_int(),1,17)
	if self_test:
		show_page("title")
		if route_id in [1,13]:
			mode = 3
			call_deferred("launch",journey.select(route_id))
		else:
			call_deferred("command","watch")
	elif "--partner-game" in arguments and not broadcast:
		show_page("title")
		_prepare_quiz_partners()
	elif "--partner-quiz" in arguments and not broadcast:
		show_page("title")
		if _prepare_quiz_partners():
			command("quiz")
	elif "--emergency" in arguments:
		if "--watch" in arguments or broadcast: mode = 3
		_launch_puzzle("practice")
	elif direct or route_id or "--watch" in arguments or broadcast:
		if "--watch" in arguments or broadcast:
			mode = 3
		launch(journey.select(route_id) if route_id else maxi(1,direct))
	else:
		show_page("title")

func _load_progress() -> void:
	if progress.load(save_file) != OK:
		return
	journey.load_save(progress)
	story_draw = clampi(int(progress.get_value("emergency","draw",0)),0,2147483647)
	if _break_before(journey.checkpoint)>0 and progress.get_value("emergency","version",0)==Emergency.VERSION:
		puzzle_pending = clampi(int(progress.get_value("emergency","layout",0)),0,2147483647)
		if puzzle_pending:
			pending_course = Course.saved(_break_before(journey.checkpoint),progress.get_value("emergency","course",[]))
			if pending_course: pending_index = clampi(int(progress.get_value("emergency","position",0)),0,pending_course.size()-1)
	var data = progress.get_value("story","completed",{})
	if data is Dictionary: finished = data
	data = progress.get_value("story","shards",{})
	if data is Dictionary: shards = data
	data = progress.get_value("story","best",{})
	if data is Dictionary: best = data
	checkpoint = clampi(int(progress.get_value("story","checkpoint",1)),1,11)
	ex_checkpoint = clampi(int(progress.get_value("story","extra",12)),12,16)
	last_extra = bool(progress.get_value("story","last_extra",false))
	relay_checkpoint = clampi(int(progress.get_value("story","relay",Data.FIRST_RELAY)),Data.FIRST_RELAY,Data.FINAL_RELAY)
	foundry_checkpoint = clampi(int(progress.get_value("story","foundry",Data.FIRST_FOUNDRY)),Data.FIRST_FOUNDRY,Data.FINAL_FOUNDRY)
	last_foundry = bool(progress.get_value("story","last_foundry",false))
	last_relay = bool(progress.get_value("story","last_relay",false))
	library.enabled = bool(progress.get_value("settings","replay",true))
	welcomed = bool(progress.get_value("story","intro",false))
	mode = clampi(int(progress.get_value("settings","player",1)),0,2)
	muted = bool(progress.get_value("settings","silent",false))
	bgm = bool(progress.get_value("settings","music",true))
	bgm_level = clampi(int(progress.get_value("settings","bgm_level",80)),0,100)
	sfx_level = clampi(int(progress.get_value("settings","sfx_level",80)),0,100)
	show_keys = bool(progress.get_value("settings","guide",true))
	close_up = bool(progress.get_value("settings","zoom",false))
	speech = bool(progress.get_value("settings","speech",false))
	part_one = float(progress.get_value("story","first_time",0))
	part_falls = int(progress.get_value("story","first_falls",0))
	first_shard = bool(progress.get_value("story","first_shard",false))

func close_game(exit_code := 0) -> void:
	if closing:
		return
	closing = true
	voice.cancel()
	library.stop()
	busy = true
	link.stop_connections()
	_stop_mic()
	narration.stop()
	if room:
		room.ui_paused = true
		room.audio.shutdown()
	music.shutdown()
	# The mixer runs in wall time even when rendering accelerated replays or tests.
	if DisplayServer.get_name() != "headless":
		var drained_at := Time.get_ticks_msec() + 180
		while Time.get_ticks_msec() < drained_at:
			await get_tree().process_frame
	else:
		await get_tree().create_timer(0.18).timeout
	get_tree().quit(exit_code)

func continue_at() -> int:
	if last_foundry:
		return foundry_checkpoint
	if last_relay:
		return relay_checkpoint
	return ex_checkpoint if last_extra else checkpoint

func count_entries(data: Dictionary, extra := false) -> int:
	var total := 0
	for n in (range(Data.FIRST_EX,Data.FIRST_RELAY) if extra else range(1,11)):
		total += int(data.has(str(n)))
	return total

func count_relay(data: Dictionary) -> int:
	var total := 0
	for n in range(Data.FIRST_RELAY,Data.FINAL_RELAY+1):
		total += int(data.has(str(n)))
	return total

func count_foundry(data: Dictionary) -> int:
	var count := 0
	for n in range(Data.FIRST_FOUNDRY,Data.FINAL_FOUNDRY+1):
		if data.has(str(n)): count += 1
	return count

func _store() -> void:
	if verifying or library.playing or broadcast:
		return
	journey.store(progress)
	progress.set_value("emergency","version",Emergency.VERSION)
	progress.set_value("emergency","draw",story_draw)
	progress.set_value("emergency","layout",puzzle_pending)
	progress.set_value("emergency","course",pending_course if puzzle_pending else [])
	progress.set_value("emergency","position",pending_index if puzzle_pending else 0)
	progress.set_value("story","completed",finished)
	progress.set_value("story","shards",shards)
	progress.set_value("story","best",best)
	progress.set_value("story","checkpoint",checkpoint)
	progress.set_value("story","intro",welcomed)
	progress.set_value("story","extra",ex_checkpoint)
	progress.set_value("story","last_extra",last_extra)
	progress.set_value("story","foundry",foundry_checkpoint)
	progress.set_value("story","last_foundry",last_foundry)
	progress.set_value("story","relay",relay_checkpoint)
	progress.set_value("story","last_relay",last_relay)
	progress.set_value("settings","replay",library.enabled)
	progress.set_value("settings","player",mode if mode!=3 else manual_prev)
	progress.set_value("settings","silent",muted)
	progress.set_value("settings","music",bgm)
	progress.set_value("settings","bgm_level",bgm_level)
	progress.set_value("settings","sfx_level",sfx_level)
	if not broadcast:
		progress.set_value("settings","guide",show_keys)
	progress.set_value("settings","zoom",close_up)
	if not broadcast:
		progress.set_value("settings","speech",speech)
	narration.store_settings(progress)
	progress.set_value("story","first_time",part_one)
	progress.set_value("story","first_falls",part_falls)
	progress.set_value("story","first_shard",first_shard)
	saved = progress.save(save_file) == OK
	if not saved:
		report("記録できませんでした。保存先の空き容量をご確認ください。")

func _build_chat() -> void:
	layer.add_child(chat)
	chat.visible = false
	chat.position = Vector2(340,680)
	chat.size = Vector2(773,66)
	chat.max_length = 160
	chat.keep_editing_on_text_submit = true
	chat.add_theme_font_override("font",menu.jp)
	chat.add_theme_font_size_override("font_size",24)
	chat.add_theme_color_override("font_color",Color("fff4dc"))
	chat.add_theme_color_override("font_placeholder_color",Color("94abb9"))
	var box := StyleBoxFlat.new()
	box.bg_color = Color("061623")
	box.border_color = Color("4cdccd")
	box.set_border_width_all(3)
	box.set_corner_radius_all(8)
	box.content_margin_left = 18
	box.content_margin_right = 18
	chat.add_theme_stylebox_override("normal",box)
	chat.add_theme_stylebox_override("focus",box)
	chat.text_submitted.connect(_sent)

func _open_chat() -> void:
	if link.observing_only():
		report("攻略補助なしの観戦中は、二人の相談を見守ります")
		return
	if broadcast or library.playing or room == null or room.cleared or room.ui_paused or chat.visible:
		return
	if room.mode == 0:
		report("Tab でひとり操作に切り替えると相棒に話せます")
		return
	_stop_mic()
	chat_id = 0 if room.mode==2 else 1
	chat_was_paused = room.ui_paused
	room.ui_paused = true
	room.hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room.hud.visible = false
	menu.visible = true
	menu.mouse_filter = Control.MOUSE_FILTER_STOP
	menu.regions.clear()
	menu.focus_key = ""
	quick_focus = -1
	_quick_choices()
	chat.text = ""
	_chat_prompt()
	chat.show()
	chat.grab_focus()

func _chat_prompt() -> void:
	if link.talk.active(chat_id):
		chat.placeholder_text = "好きなことを話そう。例「ここ、何か気になる？」"
	elif "記録を読んで" in quick_lines:
		chat.placeholder_text = "記録を読んで ／ 4つ前の入力って何？ ／ ヒント"
	elif "上の道で計算して" in quick_lines:
		chat.placeholder_text = "上の道で計算して ／ 下の道で計算して ／ ヒント"
	elif Pilot.Hold.STAY in quick_lines:
		chat.placeholder_text = "そこに留まって ／ 進んで ／ ヒント"
	else:
		chat.placeholder_text = "記憶のかけら取って ／ ここで待って ／ ヒント"

func _quick_choices() -> void:
	var context := "ヒント"
	if room.stage in [1,11] and not room.flags.has("pads"):
		context = "右のスイッチに乗って" if chat_id==1 else "左のスイッチに乗って"
	elif room.stage==8 and chat_id==1 and room.latched and not room.crossed[0]:
		context = "私が渡ったら切り替えて"
	elif room.door>=1:
		context = "出口に向かって"
	elif chat_id==1 and room.stage in [4,6,7,8,9,10,12,13,15,16]:
		context = "端末を操作して"
	elif chat_id==0 and room.stage in [3,4,7,8,9,12,14,15,16]:
		context = "送電して"
	var options:=pilot.Tasks.options(room,chat_id)
	if "power_gate" in room and room.power_gate:
		quick_lines = PackedStringArray(["上の道で計算して","下の道で計算して","ヒント","進んで"])
		return
	if room.has_method("memory_actor") and room.phase=="memory":
		quick_lines = PackedStringArray(["記録を読んで","ヒント","進んで","待って"])
		return
	if room.has_method("role_choices") and room.role_choices():
		quick_lines = PackedStringArray(["レバーお願い","先に渡って",Pilot.Hold.STAY,"進んで"])
		return
	if room.has_method("support_order") and room.support_order(chat_id,Pilot.Hold.STAY):
		quick_lines = PackedStringArray([Pilot.Hold.STAY,"ヒント","進んで","ストップ"])
		return
	if journey.active and room.stage==6 and "relay_power" in room.flags and room.route.is_empty():
		quick_lines = PackedStringArray(["待って","手前の足場にして","奥の足場にして","進んで",Pilot.ShardIntent.PHRASE])
		return
	if options.size()==1 and not (room.stage==8 and room.latched and not room.crossed[0]):
		context=pilot.Tasks.ORDERS.get(options[0].target,"ヒント" if journey.active else context)
	quick_lines = PackedStringArray(["待って","こっちに来て",context,"進んで",Pilot.ShardIntent.PHRASE])

func _set_speech(on: bool) -> void:
	speech = on
	if not on: narration.stop()
	_store()

func _voice_report(line:String) -> void:
	if not line.is_empty() and not busy and page=="game" and not chat.visible:
		report(line)

func _leave_voice_settings() -> void:
	voice_settings.close()
	show_page("settings")
	menu.focus_key = "voice_settings"
	_store()

func _stop_mic() -> void:
	voice.stop_hands_free()
	voice.cancel()

func _toggle_mic() -> void:
	if voice.hands_free:
		_stop_mic()
		report("音声会話を停止しました")
		return
	if library.playing or broadcast or room==null or room.cleared or room.ui_paused: return
	if room.mode not in [1,2]:
		report("ひとり操作で F6 を押すと、相棒と音声で話せます")
		return
	_open_chat()
	chat.release_focus()
	chat.hide()
	mic_confirmation=true
	menu.focus_key="mic_on"

func _confirm_mic(enable:bool) -> void:
	if not mic_confirmation: return
	mic_confirmation=false
	_close_chat()
	if enable and is_instance_valid(room) and room.mode in [1,2] and not broadcast and not library.playing:
		voice.start_hands_free(verifying)

func _tick_mic() -> void:
	if not voice.hands_free: return
	var allowed:bool = is_instance_valid(room) and not room.ui_paused and not room.cleared and room.mode in [1,2] and not busy and not chat.visible and not library.playing and not broadcast and not link.is_open()
	var words := voice.tick_hands_free(allowed,narration.busy() or link.reply_pending(chat_id))
	if not voice.hands_free:
		if allowed: report(voice.message)
	elif not words.is_empty():
		if voice.high_confidence:
			voice.resume_hands_free()
			report("送信　"+words.left(28)+("…" if words.length()>28 else ""))
			_send_words(chat_id,words)
		else:
			var notice:=voice.message
			_open_chat()
			voice.message=notice+"　F6 で再開"
			chat.text=words
			chat.caret_column=words.length()

func _voice_input() -> void:
	if voice.hands_free: _stop_mic()
	narration.stop()
	if voice.active:
		voice.cancel()
		return
	if not chat.visible:
		_open_chat()
	if chat.visible:
		voice.start(verifying or "--verify" in OS.get_cmdline_user_args())
		chat.grab_focus()

func _chat_action(key: String) -> void:
	var talk=link.talk
	if key=="talk_toggle" or key=="talk_retry":
		voice.cancel()
		if key=="talk_retry": talk.close_picker()
		link.toggle_talk(chat_id)
		_chat_prompt()
		chat.grab_focus()
	elif key=="talk_enable":
		if talk.picking!=chat_id or talk.available.is_empty(): return
		talk.models[chat_id]=talk.available[talk.selected]
		talk.close_picker()
		_chat_prompt()
		chat.grab_focus()
	elif key in ["talk_next","talk_prev"]:
		var step:=1 if key=="talk_next" else -1
		if talk.picking==chat_id and not talk.available.is_empty():
			talk.selected=posmod(talk.selected+step,talk.available.size())
		elif not talk.turns[chat_id].is_empty():
			talk.offset[chat_id]=clampi(talk.offset[chat_id]-step,0,talk.turns[chat_id].size()-1)
		chat.grab_focus()
	elif key=="talk_offer":
		_accept_offer()
	elif key=="dictate":
		_voice_input()
	elif key=="chat_back":
		_close_chat()
	elif key=="chat_send":
		if talk.picking==chat_id:
			_chat_action("talk_enable")
		elif not voice.active and not chat.text.strip_edges().is_empty():
			_sent(chat.text)
		else:
			chat.grab_focus()
	elif key.begins_with("phrase_"):
		voice.cancel()
		talk.close_picker()
		quick_focus = key.get_slice("_",1).to_int()
		chat.text = quick_lines[quick_focus]
		chat.grab_focus()
		chat.caret_column = chat.text.length()

func _accept_offer() -> void:
	var i:=chat_id
	var key:=link.take_offer(i)
	if key.is_empty(): return
	if chat.visible: _close_chat()
	if key=="memory":
		_send_words(i,Pilot.ShardIntent.PHRASE)
		return
	var result:=link.accept_proposal(i,key)
	if not result.get("ok",false):
		speak(i,"今はそこへ行けないみたい。もう一度相談しよう。")
		return
	if result.status=="running": local_order[i]=result.action_id
	speak(i,{"stay":"ここで待つね。","resume":"うん、進もう！","follow":"そっちに行くね。"}.get(key,"任せて！"))

func _talk_answer(i: int, line: String) -> void:
	if not is_instance_valid(room) or room.cleared or library.playing or broadcast: return
	if line.is_empty():
		if not chat.visible: report(link.talk.notice[i])
		return
	# Keep private conversation out of the shared gameplay transcript.
	if not chat.visible or chat_id!=i:
		room.speaker=i
		room.message=line
		room.message_left=clampf(1.5+line.length()*0.11,2.5,12.0)
		room.hud.keep_reply(i,line)
		if not link.talk.offer[i].is_empty() and not chat.visible:
			report("提案　"+link.talk.offer_text[i]+"　／　T で確認")
	if speech and not muted and not verifying: narration.enqueue(i,line)

func _exit_tree() -> void:
	_stop_mic()
	library.stop()

func _close_chat() -> void:
	link.talk.close_picker()
	voice.cancel()
	chat.release_focus()
	chat.hide()
	chat.text = ""
	menu.hide()
	menu.mouse_filter = Control.MOUSE_FILTER_STOP
	if room:
		room.hud.show()
		room.hud.mouse_filter = Control.MOUSE_FILTER_STOP
		room.ui_paused = chat_was_paused

func _sent(text: String) -> void:
	if voice.active or not chat.visible:
		return
	var query := text.strip_edges()
	var target := chat_id
	if link.talk.picking==target:
		_chat_action("talk_enable")
		return
	if _confirms_offer(target,query):
		_accept_offer()
		return
	if link.talk.active(target) and not _direct_order(query):
		if not query.is_empty() and link.ask(target,query):
			chat.clear()
			quick_focus=-1
			voice.cancel()
		chat.grab_focus()
		return
	_close_chat()
	if query.is_empty() or room == null:
		return
	_send_words(target,query)

func _direct_order(query: String) -> bool:
	var clean:=query.replace(" ","").replace("　","").trim_suffix("。").trim_suffix("！")
	return clean in link.talk.DIRECT or clean in quick_lines or Pilot.Hold.stay_request(clean)

func _confirms_offer(i: int,query: String) -> bool:
	if link.talk.offer[i].is_empty() or link.talk.offset[i]!=0 or not link.talk.notice[i].is_empty(): return false
	return query.replace(" ","").replace("、","").trim_suffix("。").trim_suffix("！") in ["それお願い","それおねがい","それでお願い","それをお願い"]

func _send_words(target:int,query:String) -> void:
	if link.observing_only(): return
	if not is_instance_valid(room) or not room.is_auto(target) or room.cleared or broadcast or library.playing:
		return
	if link.talk.active(target):
		if target==chat_id and _confirms_offer(target,query):
			_accept_offer()
			return
		if not _direct_order(query):
			if not link.ask(target,query): report(link.talk.notice[target])
			return
		link.interrupt_talk(target)
	remember(1-target,query,false)
	room._event("chat",1-target)
	if not link.chat(target,query):
		var before: int = pilot.results[target].get("id",-1)
		speak(target,pilot.local_chat(room,target,query))
		var result: Dictionary = pilot.results[target]
		if result.status=="running" and result.id!=before:
			local_order[target] = result.id

func _order_feedback() -> void:
	for slot in 2:
		if local_order[slot]<0:
			continue
		var result: Dictionary = pilot.results[slot]
		var pickup: bool = result.cmd=="collect_memory"
		if result.get("id",-1)!=local_order[slot] or (not pickup and link.controlled(slot)):
			local_order[slot] = -1
			continue
		if result.status=="running":
			if pickup and result.has("advice"):
				speak(slot,result.advice)
				result.erase("advice")
			continue
		local_order[slot] = -1
		if pickup and result.status=="done":
			var actor := -1
			for event in room.event_log:
				if event.event=="memory": actor=event.actor
			speak(slot,"かけら、取れたよ！" if actor==slot else "取ってくれたんだね。ありがとう！")
		elif result.status=="failed":
			var line: String = {
				"form_required":"変身してからもう一度やってみよう。",
				"normal_form_required":"いつもの姿に戻ってから操作しよう。",
				"fall":"落ちちゃった。戻ったらもう一度指示してね。",
				"timeout":"今は進めないみたい。ここで待ってるね。",
				"no_safe_route":"ここから届かないよ。先に道を作れる？",
				"wrong_player":"その仕掛けは私には動かせないよ。"
			}.get(result.get("reason",""),"今はできなかったよ。「進んで」で自分で動くね。")
			speak(slot,result.get("detail",line))
		elif journey.active and room.stage==6 and result.get("target","") in ["route_near","route_far","recommend_near","recommend_far"]:
			pilot.held[slot] = false
		elif result.cmd=="task" and result.get("target")=="reader" and room.has_method("private_signal") and room.private_signal(slot).size()>0:
			room._transmit(slot)
		elif result.cmd=="hold_at":
			speak(slot,"乗ったよ。ここで待ってるね。")
		elif result.cmd=="go_to":
			speak(slot,"着いたよ！")

func speak(id: int, text: String) -> void:
	if room and id in [0,1]:
		room._say(id, text,clampf(1.5+text.length()*0.11,2.5,10.0),true)
		if not broadcast: room.hud.keep_reply(id,text)

func remember(id: int, text: String, read_aloud := true) -> void:
	dialogue.append({"actor":id, "text":text.left(240)})
	if dialogue.size()>8:
		dialogue.pop_front()
	if read_aloud and speech and not muted and not broadcast and not verifying and not library.playing:
		narration.enqueue(id,text)

func snapshot() -> Dictionary:
	if not is_instance_valid(room) or library.playing:
		return {}
	if puzzle:
		var board := puzzle.observation()
		board.phase = puzzle.phase
		return {"puzzle_session":quiz_session if puzzle_practice else 0,"run_id":run_id,"stage":puzzle_from,"room":puzzle_from,"journey":{"level":Route.level_of(puzzle_from)},
			"chapter":"story","paused":false,"cleared":false,"broadcast":broadcast,
			"on_hold":broadcast and broadcast_hold,"unassisted":mode==3 and link.unassisted,
			"players":[{"auto":puzzle.is_ai(0)},{"auto":puzzle.is_ai(1)}],"puzzle":board}
	var state: Dictionary = room.read_state()
	var source := Route.scenery(room.stage)
	state.room = room.stage
	state.chapter = "foundry" if source >= Data.FIRST_FOUNDRY else "relay" if source >= Data.FIRST_RELAY else "EX" if source >= Data.FIRST_EX else "story"
	state.label = Data.label(source)
	state.zone = Route.area(room.stage)
	state.broadcast = broadcast
	state.on_hold = broadcast and broadcast_hold
	state.run_id = run_id
	if link.observing_only():
		state.unassisted = true
		if journey.active: state.journey = {"level":journey.level}
		for i in 2: state.players[i].last_action = link.raw.results[i].duplicate()
		return state
	state.title = Data.ROOMS[source].title
	state.opportunities = [pilot.Tasks.options(room,0),pilot.Tasks.options(room,1)]
	state.goal_condition = "排気口を二つ開き、二人同時に炉心を冷やして出口へ" if room.stage == Data.FINAL_FOUNDRY else "左右の回路を修復し、パンドラリンクでATLASの暴走を止める" if room.stage == Data.FINAL_RELAY else "扉を開き、二人が同時に出口に入る"
	state.objective = room.objective()
	if journey.active:
		state.title = Route.title(journey.level)
		state.label = Route.label(journey.level)+Route.section(room.stage)
		state.journey = {"level":journey.level, "section":Route.ROOMS[journey.level].find(room.stage)+1,
			"sections":Route.ROOMS[journey.level].size(), "next_room":Route.next_room(room.stage)}
		state.goal_condition = Route.OBJECTIVES[room.stage]+"。二人で出口に合流する"
	state.dialogue = dialogue.duplicate(true)
	state.memory = {"x":room.signal_point.x,"y":room.signal_point.y,"found":room.signal_found}
	for i in 2:
		state.players[i].last_action = pilot.results[i].duplicate()
	return state

func broadcast_lost() -> void:
	if broadcast and room:
		broadcast_hold = true
		broadcast_started = false
		room.set_physics_process(false)
		room.message_left = 0.0
		pilot.clear()

func session_command(operation: String) -> Dictionary:
	if not broadcast or library.playing or not is_instance_valid(room) or busy or closing:
		return {"ok":false,"error":"not_broadcasting"}
	if puzzle:
		match operation:
			"start","resume":
				broadcast_started = true
				broadcast_hold = false
			"pause": broadcast_hold = true
			"stop": broadcast_lost()
			_: return {"ok":false,"error":"not_playable"}
		return {"ok":true}
	match operation:
		"start","resume":
			if room.ui_paused or room.cleared:
				return {"ok":false,"error":"not_playable"}
			broadcast_started = true
			broadcast_hold = false
			room.set_physics_process(true)
		"pause":
			broadcast_hold = true
			room.set_physics_process(false)
		"stop":
			broadcast_lost()
		"next":
			if not completed or broadcast_hold:
				return {"ok":false,"error":"not_cleared"}
			_step_next()
		_: return {"ok":false,"error":"unknown_operation"}
	return {"ok":true}

func submit(id: int, action: Dictionary) -> Dictionary:
	if puzzle:
		if broadcast and broadcast_hold: return {"ok":false,"error":"not_playable"}
		return puzzle.reserve(id,action)
	if link.observing_only():
		if id not in [0,1] or room.ui_paused or room.cleared: return {"ok":false,"error":"not_playable"}
		return link.raw.submit(id,action)
	if library.playing:
		return {"ok":false,"error":"replay"}
	var result := pilot.accept(room,id,action)
	if result.ok and action.get("cmd")=="stop":
		# The link owns its own idle state. Release returns control to the local partner.
		pilot.held[id] = false
	return result

func report(text: String) -> void:
	if room and not room.ui_paused and not room.cleared:
		room.hud.notify(text,true)
	else:
		menu.notify(text, true)

func new_run() -> void:
	_stop_mic()
	link.cancel_talk()
	narration.stop()
	room.hud.reply_left=0
	room.hud.reply_text=""
	link.raw.reset()
	run_id += 1
	local_order = [-1,-1]
	watched = mode == 3 or library.playing or (journey.active and journey.assisted)
	if journey.active:
		journey.last_objective = ""
		journey.idle = 0
		journey.hint_left = 0
		journey.assisted = watched
	var signal_seed: int = room.signal_seed if current_stage >= Data.FIRST_RELAY else 0
	library.start(current_stage,3 if watched else mode,verifying,signal_seed,journey.active)
	pilot.clear()
	dialogue.clear()
	completed = false
	delay = 0
	record = false
	success_time = 0.0
	success_falls = 0

func _drop_room() -> void:
	if puzzle:
		puzzle_panel.hide()
		puzzle_panel.queue_free()
		puzzle_panel = null
		puzzle = null
		_puzzle_last = {}
		puzzle_practice = false
	link.cancel_talk()
	if mic_confirmation: _confirm_mic(false)
	if chat.visible:
		_close_chat()
	if is_instance_valid(room):
		remove_child(room)
		room.queue_free()
	room = null
	pilot.clear()
	_stop_mic()
	narration.stop()

func launch(index: int, backdrop := false) -> void:
	_drop_room()
	current_stage = index
	selected = 10 if index == 11 else index
	page = "game"
	menu.hide()
	menu.regions.clear()
	room = Packed.instantiate()
	if journey.active and index >= Route.NEW_WINGS:
		var radio := index in [32,33,34,35]
		room.set_script(Resonance if radio else Corridor)
		room.get_node("Machinery").set_script(ResonanceArt if radio else CorridorArt)
		if library.playing:
			room.signal_seed = library.tape.signal_seed
		elif index in [31,38]:
			room.signal_seed = randi()
	elif journey.active and index >= Data.FIRST_RELAY:
		room.set_script(Cooling if index >= Data.FIRST_FOUNDRY else Radio)
		if index >= Data.FIRST_FOUNDRY:
			room.classic_tape = library.playing and library.tape.preview_rules
		room.get_node("Machinery").set_script(CoolingArt if index >= Data.FIRST_FOUNDRY else RadioArt)
		if library.playing:
			room.signal_seed = library.tape.signal_seed
	elif journey.active and index in [5,6]:
		room.set_script(Wind)
		room.get_node("Machinery").set_script(WindArt)
	elif journey.active and index < Data.FIRST_EX and index!=8:
		room.set_script(Workshop)
		room.classic_tape = library.playing and library.tape.preview_rules
		room.get_node("Machinery").set_script(WorkshopArt)
	elif index >= Data.FIRST_RELAY:
		room.set_script(Foundry if index >= Data.FIRST_FOUNDRY else Relay)
		room.get_node("Machinery").set_script(FoundryArt if index >= Data.FIRST_FOUNDRY else RelayArt)
		if library.playing:
			room.signal_seed = library.tape.signal_seed
	elif index != 8:
		room.set_script(Extra if index >= Data.FIRST_EX else Chamber)
		room.get_node("Machinery").set_script(ExtraArt if index >= Data.FIRST_EX else ChamberArt)
	room.stage = index
	room.previous_journey = library.playing and library.tape.previous_journey
	room.before_puzzles = library.playing and library.tape.before_puzzles
	room.before_hold = library.playing and library.tape.before_hold
	room.host = self
	if mode==3 and link.unassisted: room.mode = mode
	add_child(room)
	room.mode = 3 if library.playing else mode
	if broadcast:
		room.set_physics_process(not broadcast_hold)
	room.last_mode = manual_prev if mode == 3 else mode
	room.muted = muted
	room.audio.set_muted(muted)
	room.audio.set_levels(bgm_level, sfx_level)
	room.close_up = close_up
	room.show_keys = show_keys
	room.hud.clear_focus()
	Controls.bind(mode==2)
	music.music(10 if index==11 else Route.scenery(index))
	if backdrop:
		busy = false
		return
	if journey.active:
		if not watched and not broadcast:
			if journey.level<=12: puzzle_pending = 0
			journey.bookmark(index)
			_store()
	elif mode != 3 and not library.playing:
		last_foundry = index >= Data.FIRST_FOUNDRY
		last_relay = index >= Data.FIRST_RELAY and not last_foundry
		last_extra = index >= Data.FIRST_EX and index < Data.FIRST_RELAY
		if last_foundry:
			foundry_checkpoint = index
		elif last_relay:
			relay_checkpoint = index
		elif last_extra:
			ex_checkpoint = index
		else:
			checkpoint = index
			welcomed = true
		_store()
	busy = false

func show_page(next: String) -> void:
	if next!="modes": puzzle_entry = ""
	if page == "sound" and next != "sound":
		menu.sound_room.leave(self)
	if room != null:
		_drop_room()
	library.stop()
	page = next
	menu.regions.clear()
	menu.page_time = 0
	menu.quiz_choices = false
	menu.visible = true
	menu.focus_key = ""
	menu.toast_time = 0
	menu.mouse_filter = Control.MOUSE_FILTER_STOP
	match next:
		"title":
			journey.active = false
			music.music(0)
			menu.focus_key = "start"
		"puzzles": menu.focus_key = "tour"
		"quiz_results": menu.focus_key = "puzzles"
		"more": menu.focus_key = "select"
		"modes":
			menu.focus_key = "play1" if puzzle_entry=="quiz" else "play%d" % mode
			if puzzle_entry=="quiz" and link.mcp_quiz_pair(): menu.focus_key = "play3"
		"select": menu.focus_key = ("j%d" % journey.level) if journey.active else ("s%d" % (10 if selected==11 else selected))
		"archive": menu.focus_key = "memory_%d"%memory_slot
		"records":
			journey.active = false
			library.refresh()
			menu.focus_key = "view_%d"%(library.page*library.PAGE_SIZE) if library.rows else "back"
		"erase": menu.focus_key = "cancel_erase"
		"story": menu.focus_key = "begin"
		"end":
			music.music(11)
			music.cue("ending")
			menu.focus_key = "title"
			if self_test:
				print("Ending reached. Rooms verified = ",verified_rooms)
				var total := Data.ROOMS.size()-1
				if journey.active:
					total = 0
					for n in (range(13,18) if journey.level>12 else range(1,13)):
						total += Route.ROOMS[n].size()
				close_game(0 if verified_rooms==total and campaign_falls==0 else 1)
		"settings": menu.focus_key = "music"
		"sound": menu.sound_room.enter(self)
	menu.queue_redraw()
	busy = false

func _process(dt: float) -> void:
	if puzzle:
		if not closing: _tick_puzzle(dt)
		return
	var accent: bool = is_instance_valid(room) and (room.cleared or room.effects.pulses.any(func(p): return p.age < 0.90))
	music.duck(narration.playing(), accent)
	_tick_mic()
	if chat.visible and voice.active:
		var recognition := voice.poll()
		if not recognition.is_empty():
			chat.text = recognition
			chat.caret_column = chat.text.length()
		if not voice.active:
			chat.grab_focus()
	if not is_instance_valid(room) or busy:
		return
	if library.playing:
		if not library.ended and (room.cleared or not library.tape.has_next_frame() or library.failed):
			room.ui_paused = true
			room.hud.clear_focus()
			library.finish(room)
		return
	if not room.ui_paused and not room.cleared and not broadcast and local_order!=[-1,-1]:
		_order_feedback()
	if journey.active and not room.cleared and not room.ui_paused and not (broadcast and broadcast_hold):
		journey.tick(room,dt)
	if self_test and room.elapsed>(150.0 if room.stage>=Route.NEW_WINGS else 60.0):
		push_error("Timed out in room %d" % room.stage)
		close_game(1)
		return
	if room.cleared and not completed:
		complete()
	if completed and (room.mode == 3 or intermediate()) and not link.is_open() and not freeze_after_clear:
		delay -= dt
		if delay <= 0:
			_step_next()

func intermediate() -> bool:
	return journey.active and Route.HANDOFF.has(current_stage)

func memory_found(id: int) -> bool:
	return shards.has(str(id)) or journey.collected.has(str(id)) or (id == 10 and journey.collected.has("11"))

func complete() -> void:
	completed = true
	delay = 3.0
	var n: int = room.stage
	var id := str(10 if n==11 else n)
	success_time = room.play_time + (part_one if n==11 and not watched else 0.0)
	success_falls = room.attempts + (part_falls if n==11 and not watched else 0)
	campaign_time += room.play_time
	campaign_falls += room.attempts
	if self_test:
		if journey.active:
			verified_rooms += 1
		else:
			verified_rooms += int(n == verified_rooms+1)
		print("Clear ",n," | ",room.play_time," s | ",room.attempts," falls")
	if journey.active:
		if intermediate(): delay = 1.05 if saved or watched else 2.3
		var keep: bool = not watched and room.mode != 3 and not broadcast
		record = journey.finish_section(room,keep)
		if keep and n in BREAKS:
			if n==Course.INTRO or not story_draw: story_draw = randi_range(1,2147483647)
			puzzle_pending = randi_range(1,2147483647)
			pending_index = 0
			pending_course = Course.story(n,mode,_puzzle_connections(),story_draw)
		success_time = journey.carried_time
		success_falls = journey.carried_falls
		if keep:
			library.finish(room)
			_store()
		return
	if watched or room.mode==3:
		return
	library.finish(room)
	if n == 10:
		part_one = room.play_time
		part_falls = room.attempts
		first_shard = room.signal_found
		checkpoint = 11
	else:
		finished[id] = true
		if room.signal_found or (n==11 and first_shard):
			shards[id] = true
		if not best.has(id) or success_time<float(best[id]):
			best[id] = success_time
			record = true
		if n >= Data.FIRST_FOUNDRY:
			foundry_checkpoint = Data.FIRST_FOUNDRY if n==Data.FINAL_FOUNDRY else n+1
		elif n >= Data.FIRST_RELAY:
			relay_checkpoint = Data.FIRST_RELAY if n==Data.FINAL_RELAY else n+1
		elif n >= Data.FIRST_EX:
			ex_checkpoint = Data.FIRST_EX if n==Data.FIRST_RELAY-1 else n+1
		else:
			checkpoint = 1 if n==11 else n+1
	_store()

func _puzzle_connections() -> Array:
	if mode==3 and link.quiz_pair(): return [true,true]
	return [link.visual_external(0),link.visual_external(1)]

func puzzle_follows() -> bool:
	return journey.active and room.stage in BREAKS and not library.playing and (
			room.stage==Course.INTRO or mode!=3 or link.quiz_pair())

func _step_next() -> void:
	if not completed or busy or puzzle:
		return
	if puzzle_follows():
		puzzle_from = room.stage
		_open_puzzle(false)
		return
	busy = true
	if journey.active:
		var n := Route.next_room(room.stage)
		if not n:
			call_deferred("show_page","end")
		else:
			if not intermediate():
				journey.select(Route.level_of(n))
			elif not freeze_after_clear and not broadcast and DisplayServer.get_name()!="headless":
				call_deferred("_scroll_to",n,room.passage_direction())
				return
			call_deferred("launch",n)
		return
	if room.stage == Data.FINAL_FOUNDRY or (room.stage in [11,Data.FIRST_RELAY-1,Data.FINAL_RELAY] and not self_test):
		call_deferred("show_page","end")
	else:
		call_deferred("launch",room.stage+1)

func _break_before(bookmark: int) -> int:
	for id in BREAKS:
		if Route.next_room(id)==bookmark: return id
	return 0

func puzzle_kind(pending := false) -> String:
	if not pending and puzzle_entry=="quiz": return quiz_topic
	if pending_course and (pending or puzzle_entry=="resume"):
		return pending_course[pending_index]
	var id := _break_before(journey.checkpoint) if pending else puzzle_from
	return BREAKS.get(id,"emergency")

func puzzle_name(pending := false) -> String:
	var kind := puzzle_kind(pending)
	return "全12問チャレンジ" if kind=="tour" else Course.TITLES[kind]

func _prepare_quiz_partners() -> bool:
	var partner := {"provider":"openrouter","model":"meta/muse-ember-1.1",
		"autonomous":true,"key":link.router_env_key()}
	var problem := link.apply_settings([partner,partner],false,47643,true)
	if problem:
		menu.notify("OpenRouter のキーを確認してください。AI設定から設定できます",true)
		return false
	mode = 1
	return true

func _launch_puzzle(entry: String) -> void:
	puzzle_entry = ""
	journey.select(Route.level_of(puzzle_from))
	launch(puzzle_from,true)
	_open_puzzle(entry in ["practice","quiz"],entry=="quiz")

func _open_puzzle(practice: bool, quiz := false) -> void:
	course_index = 0
	course_results = []
	if practice: quiz_session += 1
	if quiz:
		course = Course.TOUR if quiz_topic=="tour" else [quiz_topic]
	elif practice:
		course = [BREAKS[puzzle_from]]
	elif puzzle_pending and not watched:
		# Older saves have only one layout and no sequence.
		course = pending_course if pending_course else [BREAKS[puzzle_from]]
		course_index = pending_index if pending_course else 0
		if not Course.hybrid(mode,_puzzle_connections()):
			var safe := Course.for_humans(course,course_index,puzzle_pending)
			if safe!=course:
				course = safe
				pending_course = course
				_store()
	else:
		if puzzle_from==Course.INTRO or not watch_draw: watch_draw = randi_range(1,2147483647)
		course = Course.story(puzzle_from,mode,_puzzle_connections(),watch_draw)
		if course.is_empty():
			# A resumed intermission can switch to a local spectator.
			launch(journey.select(Route.level_of(Route.next_room(puzzle_from))))
			return
	_show_question(practice)

func _show_question(practice: bool) -> void:
	if puzzle_panel:
		puzzle_panel.hide()
		puzzle_panel.queue_free()
		_puzzle_last = {}
	var kind: String = course[course_index]
	puzzle_practice = practice
	run_id += 1
	room.process_mode = Node.PROCESS_MODE_DISABLED
	room.hide()
	room.hud.hide()
	_stop_mic()
	link.cancel_talk()
	narration.stop()
	library.stop()
	pilot.clear()
	completed = false
	var layout := puzzle_pending if not practice and puzzle_pending>0 and not watched else randi_range(1,2147483647)
	if kind=="emergency" or kind in Emergency.TOPICS:
		puzzle = Emergency.new()
		if kind in Emergency.TOPICS:
			puzzle.setup_quiz(kind,layout,mode,_puzzle_connections())
		else:
			puzzle.setup(layout,mode,[link.puzzle_external(0),link.puzzle_external(1)],not link.unassisted)
		puzzle.coach = puzzle.mode=="hybrid" and link.visual_external(1-puzzle.human)
		puzzle_panel = PuzzlePanel.new()
		layer.add_child(puzzle_panel)
	else:
		var panel := VisualPanel.new()
		puzzle_panel = panel
		layer.add_child(panel)
		var board := Visual.new()
		puzzle = board
		board.setup_visual(kind,panel.setup(kind,layout),mode,_puzzle_connections())
		if board.mode=="watch" and not board.external.has(false): _capture_visual(board,panel)
	puzzle.consult = puzzle.mode=="watch" and not broadcast and link.quiz_pair()
	puzzle.require_agreement = puzzle.consult and link.mcp_quiz_pair()
	talk_strip = null
	if puzzle.consult:
		talk_strip = TalkStrip.new()
		puzzle_panel.add_child(talk_strip)
	puzzle_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	puzzle_panel.command.connect(_puzzle_command)
	_puzzle_skip = 0
	_skip_held = Input.is_key_pressed(KEY_S)
	_present_puzzle()

func _capture_visual(board: Visual, panel: VisualPanel) -> void:
	var images: Array = await panel.capture()
	if puzzle!=board: return
	board.frames = images
	if images.is_empty():
		for i in 2:
			if board.is_ai(i): puzzle_error(i,"画像を取得できませんでした")

func _present_puzzle() -> void:
	var view := puzzle.view()
	if puzzle.require_agreement:
		view.mcp_waiting = [link.awaiting_mcp(0),link.awaiting_mcp(1)]
	view.single = puzzle_practice and course.size()==1
	view.story_set = not puzzle_practice and course.size()>1
	view.back_label = "問題一覧" if puzzle_practice else "タイトルへ"
	view.next_label = "次の問題" if course_index+1<course.size() else ("冒険へ戻る" if not puzzle_practice else "問題一覧" if view.single else "結果を見る")
	view.progress = ""
	if not puzzle_practice and course.size()==1:
		view.progress = "物語 %02d     ・     %s" % [Route.level_of(puzzle_from),Course.TITLES[course[0]]]
	elif course.size()>1:
		view.progress = "%s     %02d  /  %02d     ・     %s" % ["相棒クイズ" if puzzle_practice else "物語 %02d"%Route.level_of(puzzle_from),course_index+1,course.size(),Course.TITLES[course[course_index]]]

	if broadcast and broadcast_hold: view.message = "ATLASの再開を待っています"
	elif _puzzle_skip>0: view.message = "スキップ中  %d％　離すとキャンセル" % int(_puzzle_skip*100)
	if view!=_puzzle_last:
		_puzzle_last = view
		puzzle_panel.present(view)
		if talk_strip: talk_strip.present(view)

func puzzle_error(slot: int, reason: String) -> void:
	if puzzle and slot in [0,1]: puzzle.errors[slot] = reason

func _tick_puzzle(dt: float) -> void:
	if not Input.is_key_pressed(KEY_S): _skip_held = false
	if not _skip_held and not puzzle.reading and Input.is_key_pressed(KEY_S):
		_puzzle_skip += dt
		if _puzzle_skip>=1.0:
			_finish_puzzle()
			return
	else: _puzzle_skip = 0
	if not (broadcast and broadcast_hold):
		var previous := puzzle.phase
		match puzzle.advance(dt):
			"next":
				_finish_puzzle()
				return
			"said":
				var line: Dictionary = puzzle.talk.back()
				if speech and not muted and not verifying: narration.enqueue(line.who,line.text)
			"retry":
				run_id += 1
				puzzle.retry()
			"stop":
				if self_test:
					close_game(1)
					return
				puzzle.reason = "自動再試行を停止。Enter で再挑戦、S 長押しで先へ"
		if previous!=puzzle.phase: _puzzle_cue()
	_present_puzzle()

func _puzzle_cue() -> void:
	music.cue("clear" if puzzle.phase=="won" else "denied" if puzzle.phase=="wrong" else "ui")

func _finish_puzzle(to_title := false, leave_set := false) -> void:
	if not puzzle: return
	if not to_title and not leave_set:
		course_results.append({"kind":course[course_index],"won":puzzle.phase=="won","attempts":puzzle.attempts+1})
		if course_index+1<course.size():
			course_index += 1
			if not puzzle_practice and not watched and not broadcast and puzzle_pending:
				pending_index = course_index
				puzzle_pending = randi_range(1,2147483647)
				_store()
			_show_question(puzzle_practice)
			return
	if to_title or puzzle_practice:
		if broadcast: _leave_stream()
		if mode==3: mode = manual_prev
		if puzzle_practice:
			show_page("quiz_results" if not to_title and course.size()>1 else "puzzles")
		else:
			show_page("title")
		return
	launch(journey.select(Route.level_of(Route.next_room(puzzle_from))))

func puzzle_explained(slot: int, answer: String, error: String) -> void:
	if not puzzle or slot==puzzle.human or not puzzle.explaining: return
	puzzle.explaining = false
	puzzle.explanation_error = error
	if not error:
		if answer: puzzle.explanation = answer.left(180)
		else: puzzle.explanation_error = "説明が届きませんでした"

func _coach_command(key: String) -> bool:
	var slot := 1-puzzle.human
	if puzzle.reading:
		if key in ["exit","confirm","close","ask"]:
			puzzle.reading = false
			return true
		if key!="explain" or not puzzle.explanation_error: return true
	if puzzle.phase!="play" and key!="explain": return false
	if key=="ask":
		puzzle.thinking = false
		if puzzle.ready[slot]: puzzle.reveal = true
		return true
	if key in ["left","right","up","down","A","B","C","D","E","F"]:
		puzzle.thinking = true
		return false
	if not puzzle.reveal or puzzle.thinking: return false
	match key:
		"think": puzzle.thinking = true
		"trust","confirm":
			puzzle.select(puzzle.human,puzzle.picks[slot])
			puzzle.confirm(puzzle.human)
		"explain":
			puzzle.reading = true
			if not puzzle.explaining and not puzzle.explanation:
				puzzle.explaining = true
				puzzle.explanation_error = link.explain_puzzle(slot,Emergency.IDS[puzzle.picks[slot]])
				if puzzle.explanation_error: puzzle.explaining = false
		_: return false
	return true

func _puzzle_command(key: String, actor := -1) -> void:
	if not puzzle or closing: return
	if puzzle.coach and _coach_command(key):
		_puzzle_cue()
		_present_puzzle()
		return
	if key=="skip" and (not puzzle_practice or course.size()>1) and not (broadcast and broadcast_hold):
		_finish_puzzle()
		return
	if key=="adventure" and not puzzle_practice and mode!=3:
		_finish_puzzle(false,true)
		return
	if puzzle_practice and course.size()==1 and (key=="refresh" or (puzzle.topic and key in Emergency.TOPICS)):
		if key!="refresh":
			quiz_topic = key
			course = [key]
		_show_question(true)
		return
	if key=="exit":
		_finish_puzzle(true)
		return
	if key=="translate":
		if puzzle is Visual: return
		puzzle.translated = not puzzle.translated
		_present_puzzle()
		return
	if broadcast and broadcast_hold: return
	if puzzle.phase!="play":
		if key!="confirm": return
		if puzzle.phase=="won":
			_finish_puzzle()
			return
		run_id += 1
		puzzle.retry()
	elif puzzle.mode=="watch": return
	elif key=="ask":
		if puzzle.mode=="hybrid":
			if puzzle.asked and puzzle.ready[1-puzzle.human]: puzzle.reveal = true
			if not puzzle.asked and puzzle is Visual and puzzle.frames.is_empty():
				_capture_visual(puzzle,puzzle_panel)
			puzzle.asked = true
	else:
		var i := maxi(0,actor) if puzzle.mode=="pair" else puzzle.human
		match key:
			"left","right","up","down":
				var stride := 1 if puzzle is Visual or puzzle.topic else 3
				puzzle.select(i,puzzle.picks[i]+int({"left":-1,"right":1,"up":-stride,"down":stride}[key]))
			"confirm": puzzle.confirm(i)
			_:
				if key.length()!=1 or not Emergency.IDS.contains(key): return
				if puzzle is Visual and Emergency.IDS.find(key)>=puzzle.task.options.size(): return
				puzzle.select(i,Emergency.IDS.find(key))
	_puzzle_cue()
	_present_puzzle()

func _puzzle_input(event: InputEvent) -> void:
	var key := ""
	var actor := 0
	if event is InputEventKey and event.pressed and not event.echo:
		if puzzle is Visual and puzzle.kind in ["cube","space"]:
			var turn: String = {KEY_I:"up",KEY_J:"left",KEY_K:"down",KEY_L:"right",KEY_HOME:"reset"}.get(event.keycode,"")
			if turn:
				get_viewport().set_input_as_handled()
				puzzle_panel.rotate_view(turn)
				return
		if event.keycode in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN,KEY_ENTER,KEY_KP_ENTER]: actor = 1
		key = {KEY_A:"left",KEY_D:"right",KEY_E:"confirm",KEY_ESCAPE:"exit",KEY_T:"ask",KEY_J:"translate",KEY_H:"explain",KEY_R:"trust",KEY_C:"think",
			KEY_LEFT:"left",KEY_RIGHT:"right",KEY_UP:"up",KEY_DOWN:"down",
			KEY_ENTER:"confirm",KEY_KP_ENTER:"confirm"}.get(event.keycode,"")
	elif event is InputEventJoypadButton and event.pressed:
		actor = clampi(event.device,0,1)
		key = {JOY_BUTTON_A:"confirm",JOY_BUTTON_B:"exit",JOY_BUTTON_X:"ask",JOY_BUTTON_Y:"explain",
			JOY_BUTTON_DPAD_LEFT:"left",JOY_BUTTON_DPAD_RIGHT:"right",
			JOY_BUTTON_DPAD_UP:"up",JOY_BUTTON_DPAD_DOWN:"down"}.get(event.button_index,"")
	if key:
		get_viewport().set_input_as_handled()
		_puzzle_command(key,actor)

func _scroll_to(next_room: int, direction: Vector2) -> void:
	# Keep one frame of the old map. Only the new map needs a physics world,
	# and no input, clock or replay frame runs underneath the pan.
	var image := get_viewport().get_texture().get_image()
	launch(next_room)
	if image==null or image.is_empty() or direction==Vector2.ZERO: return
	busy = true
	room.set_physics_process(false)
	room.hud.hide()
	var pane := PassagePan.new(image,direction)
	pane.size = get_viewport().get_visible_rect().size
	layer.add_child(pane)
	var distance := direction*pane.size
	var incoming = room
	var slide := func(f: float):
		if not is_instance_valid(incoming) or incoming!=room: return
		var offset := (distance*(1.0-f)).round()
		pane.position = offset-distance
		pane.progress = f
		pane.queue_redraw()
		incoming.camera.offset = -offset/incoming.camera.zoom
		incoming.camera.force_update_scroll()
		for actor in incoming.players: actor.modulate.a = smoothstep(0.71,1.0,f)
	slide.call(0.0)
	var tween := create_tween()
	tween.tween_method(slide,0.0,1.0,0.66).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tween.finished
	pane.queue_free()
	if not is_instance_valid(incoming) or incoming!=room: return
	room.hud.show()
	room.set_physics_process(true)
	busy = false

func room_changed(key: String) -> void:
	if library.playing:
		music.set_muted(room.muted)
		return
	mode = room.mode
	manual_prev = room.last_mode
	if mode == 3:
		watched = true
		if journey.active: journey.assisted = true
		library.recording = false
	muted = room.muted
	show_keys = room.show_keys
	close_up = room.close_up
	music.set_muted(muted)
	if muted:
		narration.stop()
	if key in ["mode","watch","pause","restart"]: _stop_mic()
	if key in ["mode","watch"]:
		if link.unassisted:
			room.hud.toast_time = 0
			link.raw.reset()
			local_order.fill(-1)
			link._observe()
		link.cancel_talk()
		pilot.clear()
	_store()

func _replay_command(key: String) -> bool:
	match key:
		"records","next","map","title":
			music.set_muted(muted)
			busy = true
			call_deferred("show_page","records")
		"restart":
			busy = true
			call_deferred("launch",room.stage)
		"rate": library.faster()
		"view","fullscreen","keys","mute": return false
		"pause": return library.ended
	return true

func _leave_stream() -> void:
	link.stop_connections()
	broadcast = false
	freeze_after_clear = false
	speech = speech_before_stream
	narration.blocked = verifying
	show_keys = guide_before_stream

func intercept(key: String) -> bool:
	if link.is_open() or busy or chat.visible:
		return true
	if library.playing:
		return _replay_command(key)
	if broadcast:
		if key in ["link","chat","mode","map","next"]: return true
		if key in ["watch","title"]:
			_leave_stream()
			room.set_physics_process(true)
			room.show_keys = show_keys
	match key:
		"next": _step_next()
		"map","title":
			selected = room.stage
			busy = true
			call_deferred("show_page","select" if key=="map" else "title")
		"link": link.open_settings()
		"music":
			bgm = not bgm
			music.set_music_enabled(bgm)
			_store()
		"chat": _open_chat()
		"restart":
			if room.cleared:
				busy = true
				call_deferred("launch",journey.select(journey.level) if journey.active else room.stage)
			else:
				room.reset_level()
		"restart_level":
			if journey.active:
				busy = true
				call_deferred("launch",journey.select(journey.level))
		"guidance":
			journey.guidance = not journey.guidance
			_store()
		"hint":
			if room.unassisted_watch(): return true
			journey.hint_left = 7
			if not room.show_keys: report(journey.hint(room))
		"watch":
			if room.cleared:
				mode = room.last_mode if room.mode==3 else 3
				busy = true
				call_deferred("launch",journey.select(journey.level) if journey.active else room.stage)
			else:
				return false
		_: return false
	return true

func capture_input(event: InputEvent) -> bool:
	if puzzle: return true
	if mic_confirmation: return true
	if link.is_open() or chat.visible or busy:
		return true
	if library.playing:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode in [KEY_ESCAPE,KEY_BACKSPACE] or (library.ended and event.keycode in [KEY_ENTER,KEY_KP_ENTER]):
				return intercept("records")
			if event.keycode==KEY_SPACE:
				room.command("pause")
				return true
			if event.keycode in [KEY_RIGHT,KEY_X]:
				return intercept("rate")
			if event.keycode==KEY_T:
				return true
			if event.keycode==KEY_R:
				return intercept("restart")
		if event is InputEventJoypadButton and event.pressed:
			if event.button_index==JOY_BUTTON_B or (library.ended and event.button_index==JOY_BUTTON_A):
				return intercept("records")
			if event.button_index==JOY_BUTTON_Y:
				return intercept("rate")
			if event.button_index==JOY_BUTTON_X:
				return intercept("restart")
			if event.button_index in [JOY_BUTTON_START,JOY_BUTTON_A]:
				room.command("pause")
				return true
	if event is InputEventKey and event.pressed and not event.echo:
		if journey.active and event.keycode == KEY_F1 and not room.ui_paused and not room.cleared:
			return intercept("hint")
		if event.keycode == KEY_F3:
			show_debug = not show_debug
			return true
		if event.keycode==KEY_F6:
			_toggle_mic()
			return true
		if event.keycode==KEY_F4 and not library.playing:
			_voice_input()
			return true
		if event.keycode==KEY_T:
			_open_chat()
			return true
		if room.cleared and event.keycode==KEY_ESCAPE:
			intercept("map")
			return true
		if room.ui_paused or room.cleared:
			return room.hud.navigate(event.keycode,"next" if room.cleared else "pause")
	if event is InputEventJoypadButton and event.pressed and event.button_index==JOY_BUTTON_BACK and not room.cleared:
		_open_chat()
		return true
	if event is InputEventJoypadButton and event.pressed and room.cleared and event.button_index==JOY_BUTTON_START:
		_step_next()
		return true
	return false

func _input(event: InputEvent) -> void:
	if puzzle:
		_puzzle_input(event)
		return
	if page=="voice_settings": return
	if link.is_open() or busy:
		return
	if mic_confirmation:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode in [KEY_ESCAPE,KEY_F6]: _confirm_mic(false)
			elif event.keycode in [KEY_ENTER,KEY_KP_ENTER]: _confirm_mic(true)
			get_viewport().set_input_as_handled()
		elif event is InputEventJoypadButton and event.pressed and event.button_index==JOY_BUTTON_B:
			_confirm_mic(false)
			get_viewport().set_input_as_handled()
		return
	if chat.visible:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode==KEY_F5:
				_chat_action("talk_toggle")
				get_viewport().set_input_as_handled()
			elif event.keycode==KEY_F8 and link.talk.active(chat_id):
				_chat_action("talk_offer")
				get_viewport().set_input_as_handled()
			elif event.keycode in [KEY_PAGEUP,KEY_PAGEDOWN] and (link.talk.picking==chat_id or link.talk.active(chat_id)):
				_chat_action("talk_next" if event.keycode==KEY_PAGEDOWN else "talk_prev")
				get_viewport().set_input_as_handled()
			elif event.keycode == KEY_ESCAPE:
				_close_chat()
				get_viewport().set_input_as_handled()
			elif event.keycode==KEY_F4:
				_voice_input()
				get_viewport().set_input_as_handled()
			elif event.keycode == KEY_TAB and mode == 3:
				link.talk.close_picker()
				chat_id = 1-chat_id
				_quick_choices()
				_chat_prompt()
				get_viewport().set_input_as_handled()
		elif event is InputEventJoypadButton and event.pressed:
			match event.button_index:
				JOY_BUTTON_B,JOY_BUTTON_BACK: _close_chat()
				JOY_BUTTON_X: _chat_action("talk_toggle")
				JOY_BUTTON_A: _chat_action("talk_enable" if link.talk.picking==chat_id else "talk_offer" if not link.talk.offer[chat_id].is_empty() and chat.text.is_empty() else "chat_send")
				JOY_BUTTON_LEFT_SHOULDER: _chat_action("talk_prev")
				JOY_BUTTON_RIGHT_SHOULDER: _chat_action("talk_next")
				JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT:
					var step := -1 if event.button_index==JOY_BUTTON_DPAD_LEFT else 1
					_chat_action("phrase_%d"%posmod(quick_focus+step,quick_lines.size()))
				JOY_BUTTON_Y:
					if mode==3:
						link.talk.close_picker()
						chat_id = 1-chat_id
						_quick_choices()
						_chat_prompt()
			get_viewport().set_input_as_handled()
		return
	if page=="game":
		return
	var key := 0
	if event is InputEventKey and event.pressed and not event.echo:
		key = event.keycode
	elif event is InputEventJoypadButton and event.pressed:
		key = {JOY_BUTTON_A:KEY_ENTER,JOY_BUTTON_START:KEY_ENTER,JOY_BUTTON_B:KEY_ESCAPE,
			JOY_BUTTON_DPAD_LEFT:KEY_LEFT,JOY_BUTTON_DPAD_RIGHT:KEY_RIGHT,JOY_BUTTON_DPAD_UP:KEY_UP,JOY_BUTTON_DPAD_DOWN:KEY_DOWN}.get(event.button_index,0)
	if key != 0:
		get_viewport().set_input_as_handled()
		if page=="sound" and menu.sound_room.navigate(self,key):
			return
		if key == KEY_ESCAPE:
			if page!="title":
				command("back")
		elif page=="select" and journey.active and key in [KEY_TAB,KEY_PAGEUP,KEY_PAGEDOWN]:
			command("journey_ex" if journey.level<=12 else "journey_map")
		elif page=="select" and key in [KEY_TAB,KEY_PAGEUP,KEY_PAGEDOWN]:
			var maps := ["main_map","ex_map","relay_map","foundry_map"]
			var chapter := 3 if selected >= Data.FIRST_FOUNDRY else 2 if selected >= Data.FIRST_RELAY else 1 if selected >= Data.FIRST_EX else 0
			var backwards:bool = key==KEY_PAGEUP or (key==KEY_TAB and event is InputEventKey and event.shift_pressed)
			command(maps[posmod(chapter+(-1 if backwards else 1),maps.size())])
		elif page=="archive" and key==KEY_TAB:
			command("archive_chapter")
		elif key==KEY_F11:
			command("fullscreen")
		elif key==KEY_M:
			command("mute")
		elif key==KEY_F2 and page!="sound":
			command("watch")
		elif page=="puzzles" and key in [KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT] and menu.regions.has(menu.focus_key):
			var keys: Array = menu.regions.keys()
			var idx: int = keys.find(menu.focus_key)
			if key in [KEY_LEFT,KEY_RIGHT]:
				if idx>0: idx += 1 if idx%2 else -1
			elif idx==0:
				idx = 1 if key==KEY_DOWN else keys.size()-1
			else:
				idx += 2 if key==KEY_DOWN else -2
				if idx<0 or idx>=keys.size(): idx = 0
			menu.focus_key = keys[idx]
		elif page=="settings" and key==KEY_RIGHT and menu.focus_key in ["music","mute","voice","keys","replay_setting","zoom","fullscreen"]:
			menu.focus_key = "bgm_down" if menu.focus_key in ["music","mute"] else "sfx_down"
		elif page=="settings" and key in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN] and menu.focus_key in ["bgm_down","bgm_up","sfx_down","sfx_up"]:
			var is_music: bool = menu.focus_key.begins_with("bgm")
			if key == KEY_UP:
				menu.focus_key = "music" if is_music else "bgm_down"
			elif key == KEY_DOWN:
				menu.focus_key = "sfx_down" if is_music else "sound"
			else:
				menu.focus_key = ("bgm" if is_music else "sfx")+("_down" if key==KEY_LEFT else "_up")
				_adjust_level("bgm" if is_music else "sfx", -10 if key==KEY_LEFT else 10)
		else:
			menu.navigate(key, "")

func _adjust_level(which: String, delta: int) -> void:
	if which == "bgm":
		bgm_level = clampi(bgm_level + delta, 0, 100)
	else:
		sfx_level = clampi(sfx_level + delta, 0, 100)
	music.set_levels(bgm_level, sfx_level)
	if room != null:
		room.audio.set_levels(bgm_level, sfx_level)
	music.cue("select")
	_store()

func command(key: String) -> void:
	if link.is_open() or busy:
		return
	if mic_confirmation:
		if key in ["mic_on","mic_off"]: _confirm_mic(key=="mic_on")
		return
	if page == "sound" and menu.sound_room.command(self,key):
		return
	if page == "settings" and key in ["bgm_down","bgm_up","sfx_down","sfx_up"]:
		menu.focus_key = key
		_adjust_level("bgm" if key.begins_with("bgm") else "sfx", -10 if key.ends_with("down") else 10)
		return
	music.cue("ui")
	if chat.visible:
		_chat_action(key)
		return
	if page=="end" and broadcast:
		_leave_stream()
	if key.begins_with("memory_"):
		var target := key.get_slice("_",1).to_int()
		if target > 0 and target < Data.ROOMS.size() and target != 11:
			memory_slot = target
			menu.focus_key = key
		return
	if key.begins_with("view_") or key.begins_with("erase_"):
		var which := key.get_slice("_",1).to_int()
		if page!="records" or which<0 or which>=library.rows.size():
			return
		if key.begins_with("erase_"):
			library.chosen = which
			show_page("erase")
		elif library.load_row(which):
			journey.active = library.tape.journey
			if journey.active: journey.select(Route.level_of(library.tape.stage))
			launch(library.tape.stage)
		else:
			report("読み込めませんでした。破損またはバージョン違いの記録です。")
		return
	if puzzle_entry=="quiz" and quiz_topic!="emergency" and key in ["watch","play3"] and not link.quiz_pair():
		menu.notify("観戦するには、二人とも MCP または自律AI に設定してください",true)
		return
	if key.begins_with("play"):
		mode = int(key.trim_prefix("play"))
		if mode != 3:
			manual_prev = mode
		if puzzle_entry:
			_launch_puzzle(puzzle_entry)
			return
		if selected==1 and mode!=3 and (not journey.checkpoint if journey.active else not welcomed):
			show_page("story")
		else:
			launch(selected)
		return
	if key.begins_with("j") and key.substr(1).is_valid_int():
		var n := key.substr(1).to_int()
		if n<1 or n>17: return
		selected = journey.select(n)
		prev_page = "select"
		show_page("modes")
		return
	if key.begins_with("s") and key.substr(1).is_valid_int():
		selected = int(key.substr(1))
		prev_page = "select"
		show_page("modes")
		return
	match key:
		"puzzles":
			if page=="select": catalog_origin = "select"
			elif page=="modes" and prev_page=="title": catalog_origin = "title"
			show_page("puzzles")
		"more": show_page("more")
		"quiz_connect":
			if _prepare_quiz_partners():
				menu.regions.clear()
				menu.focus_key = "play1"
		"quiz_choices":
			menu.quiz_choices = true
			menu.regions.clear()
			menu.focus_key = "play1"
		"quiz","tour","emergency","face","dots","shadow","motion","cube","space","language","circuit","restore","logic","logs":
			if page=="title":
				selected = journey.select(1)
				catalog_origin = "title"
			quiz_topic = "tour" if key=="quiz" else key
			puzzle_from = PUZZLE_FROM
			puzzle_entry = "quiz"
			prev_page = "puzzles" if page in ["puzzles","quiz_results"] else "title"
			show_page("modes")
		"journey_map","journey_ex":
			var resume_level := Route.level_of(journey.checkpoint)
			if key == "journey_ex":
				resume_level = maxi(13,Route.level_of(journey.extra_checkpoint))
			elif resume_level not in range(1,13):
				resume_level = 1
			selected = journey.select(resume_level)
			show_page("select")
		"start","resume_journey","resume_extra":
			campaign_time = 0
			campaign_falls = 0
			var bookmark := journey.extra_checkpoint if key=="resume_extra" else journey.checkpoint
			selected = journey.select(maxi(1,Route.level_of(bookmark)),true)
			if key!="resume_extra" and puzzle_pending>0 and _break_before(selected)>0:
				puzzle_from = _break_before(selected)
				puzzle_entry = "resume"
			prev_page = page
			show_page("modes")
		"practice","new":
			journey.active = false
			campaign_time = 0
			campaign_falls = 0
			selected = 1 if key == "new" else continue_at()
			prev_page = "title"
			show_page("modes")
		"begin":
			launch(selected)
		"archive":
			show_page("archive")
		"archive_chapter":
			memory_slot = 1 if memory_slot>=Data.FIRST_FOUNDRY else Data.FIRST_FOUNDRY if memory_slot>=Data.FIRST_RELAY else Data.FIRST_RELAY
			relay_archive = memory_slot==Data.FIRST_RELAY
			show_page("archive")
		"ex_map","main_map","relay_map","foundry_map":
			journey.active = false
			selected = foundry_checkpoint if key=="foundry_map" else relay_checkpoint if key=="relay_map" else ex_checkpoint if key=="ex_map" else mini(10,checkpoint)
			campaign_time = 0
			campaign_falls = 0
			show_page("select")
		"records","prev_tape","next_tape","cancel_erase":
			if key=="records":
				library.page = 0
			elif key!="cancel_erase":
				library.page += 1 if key=="next_tape" else -1
			show_page("records")
		"confirm_erase":
			if page=="erase":
				var ok := library.remove_chosen()
				show_page("records")
				report("リプレイを削除しました" if ok else "削除できませんでした")
		"replay_setting": library.enabled = not library.enabled
		"watch":
			campaign_time = 0
			campaign_falls = 0
			manual_prev = mode if mode!=3 else manual_prev
			mode = 3
			if page=="modes" and puzzle_entry:
				_launch_puzzle(puzzle_entry)
				return
			if page in ["title","more"] and not self_test:
				selected = journey.select(1)
			elif page=="select" and journey.active:
				var choice: String = menu.focus_key if menu.focus_key else menu._hit(menu.mouse)
				if choice.begins_with("j") and choice.substr(1).is_valid_int():
					selected = journey.select(choice.substr(1).to_int())
			elif page not in ["select","modes","story"]:
				journey.active = false
			launch(selected if page in ["select","modes"] else 1)
		"sound","settings","select","title","story":
			if key == "select":
				journey.active = false
				if page in ["title","more"]:
					selected = continue_at()
				campaign_time = 0
				campaign_falls = 0
			if key == "title" and mode == 3:
				mode = manual_prev
			if key == "story":
				selected = 1
			show_page(key)
		"back":
			if page in ["puzzles","quiz_results"]:
				show_page(catalog_origin)
				menu.focus_key = "puzzles" if catalog_origin=="select" else "quiz"
				return
			if page=="modes" and menu.quiz_choices:
				show_page("modes")
				return
			show_page(prev_page if page=="modes" else "modes" if page=="story" else "records" if page=="erase" else "title")
		"music":
			bgm = not bgm
			music.set_music_enabled(bgm)
		"mute":
			muted = not muted
			if muted: narration.stop()
			music.set_muted(muted)
		"voice":
			_set_speech(not speech)
			if speech and not muted: narration.audition(0)
		"voice_settings":
			show_page("voice_settings")
			narration.stop()
			voice_settings.open(speech,not verifying and not broadcast)
		"keys": show_keys = not show_keys
		"zoom": close_up = not close_up
		"fullscreen":
			get_window().mode = Window.MODE_WINDOWED if get_window().mode==Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
		"link": link.open_settings()
		"quit": close_game()
	_store()
