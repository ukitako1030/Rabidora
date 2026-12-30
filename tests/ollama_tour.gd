extends SceneTree
## Live, local-only exercise of the same two partner profiles used in the game.
## No stage routes, steering, synthetic answers, or fallbacks in this runner.
const Campaign := preload("res://scenes/campaign.tscn")
var app
var calls := [0,0]
var errors := 0

func _initialize() -> void:
	call_deferred("run")

func observe(i:int,reply:Dictionary,_context:Dictionary) -> void:
	calls[i]+=1
	if reply.has("error"): errors+=1
	print("TURN ",i," ",reply.get("say",reply.get("error","")), " ",reply.get("targets",[]))

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if not "--verify" in args or not "--local-model" in args:
		quit(2)
		return
	var model:="qwen3.5:4b-q4_K_M"
	var stages:=range(1,27)
	for arg in args:
		if arg.begins_with("--model="): model=arg.get_slice("=",1)
		if arg.begins_with("--rooms="):
			stages.clear()
			for raw in arg.get_slice("=",1).split(","):
				if raw.to_int() in range(1,27): stages.append(raw.to_int())
	print("TOUR ",model," ",stages)
	var failed:=[]
	app=Campaign.instantiate()
	root.add_child(app)
	app.mode=3
	app.freeze_after_clear=true
	var profile:={"provider":"ollama","model":model,"autonomous":true,"budget":100}
	if not app.link.apply_settings([profile,profile],false,47643).is_empty():
		quit(2)
		return
	app.link._cloud.completed.connect(observe)
	for stage in stages:
		calls=[0,0]
		errors=0
		app.launch(stage)
		var start:=Time.get_ticks_msec()
		var previous:=[{},{}]
		while not app.room.cleared and Time.get_ticks_msec()-start<85000 and errors<4:
			await create_timer(0.1).timeout
			for i in 2:
				var status:Dictionary=app.pilot.results[i]
				if status!=previous[i]:
					previous[i]=status.duplicate()
					if status.cmd=="guide":
						push_error("Unexpected guide")
						quit(1)
						return
					if status.status=="failed": print("REPLAN ",i," ",status)
			if app.link._failures.max()>=3: break
		var success:bool=app.room.cleared and calls.min()>0
		if not success:
			failed.append(stage)
			print("BLOCKED ",app.room.objective()," ",app.pilot.results," ",app.link._recovery," ",app.snapshot().opportunities)
		print("RESULT ",stage," ","PASS" if success else "FAIL"," ",calls," ",(Time.get_ticks_msec()-start)/1000.0,"s falls=",app.room.attempts," errors=",errors)
		await process_frame
	print("TOTAL ",app.link._used)
	app.link.stop_connections()
	print("FINISH ",stages.size()," rooms. Failed ",failed)
	app.close_game(0 if failed.is_empty() else 1)
