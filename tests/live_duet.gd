extends SceneTree
## Run with -- --verify --live-duet [--seconds=150].
## Opens the campaign through its normal menu and records local LLM input.
const Campaign := preload("res://scenes/campaign.tscn")
const Route := preload("res://scripts/journey/route.gd")
const MODEL := "qwen3.5:4b"
const NAMES := ["ルナ", "アテナ"]
const OUTPUT := "res://build"
var app
var beginning := 0
var stage := 0
var stage_origin: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var moved := [false, false]
var replies := [0, 0]
var accepted := [0, 0]
var accepted_id := [0, 0]
var consumed := [0, 0]
var observed_id := [0, 0]
var cleared: Array[int] = []
var previous_devices := ""
var pilot_used := false
var have_capture := false
var jump_choices := [0,0]
var jump_presses := [0,0]
var takeoffs := [0,0]

func _physics_sample() -> void:
	if not app.room or app.room.stage!=1: return
	for slot in 2:
		var actor = app.room.players[slot]
		var pressed: bool = app.room.last_inputs[slot].jump
		if pressed: jump_presses[slot] += 1
		if actor.jump_started: takeoffs[slot] += 1
		if pressed or actor.jump_started:
			_record("jump",{"actor":NAMES[slot],"pressed":pressed,"launched":actor.jump_started,
				"position":actor.position,"vy":actor.velocity.y})


func _initialize() -> void:
	call_deferred("_run")

func _record(kind: String, data: Dictionary) -> void:
	print(JSON.stringify({"kind":kind,"elapsed_s":snappedf((Time.get_ticks_msec()-beginning)/1000.0,0.01),
		"stage":stage,"data":data}))

func _reply(slot: int, answer: Dictionary, context: Dictionary) -> void:
	if slot >= 2: # Speech lanes carry words only.
		_record("line",{"actor":NAMES[slot-2],"say":answer.get("say"),"error":answer.get("error")})
		return
	replies[slot] += 1
	var action: Variant = answer.get("action")
	if action is Dictionary:
		for step in action.get("steps",[]):
			if step.get("jump",false): jump_choices[slot] += 1
	var input: Dictionary = app.link.raw.results[slot]
	var id: int = input.get("id",0)
	var applied: bool = context.get("autonomous",false) and action is Dictionary and action.get("cmd")=="input" \
		and id > accepted_id[slot] and input.get("steps")==action.get("steps")
	if applied:
		accepted_id[slot] = id
		accepted[slot] += 1
	_record("ollama_reply",{"actor":NAMES[slot],"request":context.get("id"),"action_id":id if applied else null,
		"say":answer.get("say"),"action":action,"error":answer.get("error"),"usage":answer.get("usage",{})})

func _sample() -> void:
	if not is_instance_valid(app.room) or app.page!="game":
		return
	var room: Node = app.room
	if stage!=room.stage:
		stage = room.stage
		stage_origin = [room.players[0].position, room.players[1].position]
		previous_devices = ""
		_record("entered",{"positions":stage_origin,"level":app.journey.level})
	for slot in 2:
		pilot_used = pilot_used or not app.link.observing_only() or app.link._guide[slot] \
			or not app.pilot.jobs[slot].is_empty() or app.pilot.results[slot].status!="idle"
		var input: Dictionary = app.link.raw.results[slot]
		var id: int = input.get("id",0)
		if id==accepted_id[slot] and id>observed_id[slot] and input.has("starts"):
			observed_id[slot] = id
			consumed[slot] += 1
			_record("applied_input",{"actor":NAMES[slot],"input":input,"position":room.players[slot].position})
		var position: Vector2 = room.players[slot].position
		if not moved[slot] and consumed[slot]>0 and absf(position.x-stage_origin[slot].x)>=24:
			moved[slot] = true
			_record("moved",{"actor":NAMES[slot],"from":stage_origin[slot],"to":position,"action_id":observed_id[slot]})
	var devices := {}
	for key in room.devices:
		var device: Dictionary = room.devices[key]
		devices[key] = {"on":device.on,"enabled":device.get("enabled",true)}
	var device_stamp := JSON.stringify(devices)
	if device_stamp!=previous_devices:
		previous_devices = device_stamp
		_record("devices",devices)
	if room.cleared and stage not in cleared:
		cleared.append(stage)
		_record("clear",{"falls":room.attempts,"play_time":room.play_time})

func _capture(name: String) -> void:
	if DisplayServer.get_name()=="headless":
		return
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path(OUTPUT.path_join(name+".png"))
	var result := root.get_texture().get_image().save_png(path)
	_record("screenshot",{"path":path,"saved":result==OK})

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not "--verify" in args or not "--live-duet" in args:
		quit(2)
		return
	var seconds := 150
	for arg in args:
		if arg.begins_with("--seconds="):
			seconds = clampi(arg.get_slice("=",1).to_int(),15,600)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	beginning = Time.get_ticks_msec()
	app = Campaign.instantiate()
	root.add_child(app)
	app.link._cloud.completed.connect(_reply)
	var local := {"provider":"ollama","model":MODEL,"autonomous":true,"budget":100}
	var error: String = app.link.apply_settings([local,local],false,47643,true)
	if not error.is_empty():
		_record("configuration_failed",{"error":error})
		app.close_game(2)
		return
	app.command("start")
	app.command("watch")
	physics_frame.connect(_physics_sample)
	if not app.journey.active or app.journey.level!=1 or app.mode!=3 or not app.link.observing_only():
		_record("campaign_start_failed",{"page":app.page,"mode":app.mode,"level":app.journey.level})
		app.close_game(2)
		return
	_record("started",{"model":MODEL,"provider":"ollama","unassisted":true,"actors":NAMES,"seconds":seconds})
	_sample()
	while Time.get_ticks_msec()-beginning < seconds*1000 and not pilot_used:
		await process_frame
		var earlier_clears := cleared.size()
		_sample()
		if not have_capture and moved==[true,true]:
			have_capture = true
			await _capture("live-duet-moved")
		if cleared.size()>earlier_clears:
			await _capture("live-duet-clear-%d"%stage)
		if Route.ROOMS[1].back() in cleared or app.link._failures==[3,3]:
			break
	await _capture("live-duet-final")
	physics_frame.disconnect(_physics_sample)
	var passed: bool = accepted.min()>0 and consumed.min()>0 and moved==[true,true] and not pilot_used
	_record("finished",{"jump_choices":jump_choices,"jump_presses":jump_presses,"takeoffs":takeoffs,"passed":passed,"replies":replies,"accepted":accepted,"consumed":consumed,"moved":moved,
		"cleared":cleared,"first_level_cleared":Route.ROOMS[1].back() in cleared,"pilot_used":pilot_used,
		"falls":app.room.attempts,"positions":[app.room.players[0].position,app.room.players[1].position]})
	app.close_game(0 if passed else 1)
