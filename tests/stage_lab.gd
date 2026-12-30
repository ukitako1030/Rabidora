extends SceneTree
## Offline laboratory for two-plate layouts. Never runs code from a proposal.
const Scene:=preload("res://scenes/power_hall.tscn")
const Art:=preload("res://scripts/chamber_art.gd")
const Bounds:=[[300,530],[680,880],[550,640],[550,640],[155,245]]
const Names:=["west_x","east_x","west_y","east_y","width"]
const Report:="res://build/stage-lab.json"

class Draft extends "res://scripts/chamber.gd":
	var plan:Dictionary
	var swap:=false
	var solo:=false
	var pressed:=[-1.0,-1.0]
	const Tasks:=preload("res://scripts/link/tasks.gd")
	const Walk:=preload("res://scripts/partner_plan.gd")
	func _build_bodies()->void:
		starts=[Vector2(104,670),Vector2(204,670)]
		_floor("start",-12,1040,678)
		var half:float=plan.width*0.5
		for side in ["west","east"]:
			var x:float=plan[side+"_x"]
			var y:float=plan[side+"_y"]
			_floor(side,x-half,x+half,y,"step")
			_device("a" if side=="west" else "b","pad",x,y)
		_bridge_slot(plan.east_x+half-8,1330,plan.east_y)
		_floor("goal",1327,1684,plan.east_y)
		exit.y=plan.east_y
		signal_point=Vector2((plan.west_x+plan.east_x)*0.5,minf(plan.west_y,plan.east_y)-72)
		_device("exit","goal",exit.x,exit.y)
	func _guide(i:int,_snapshot:Dictionary)->Dictionary:
		if solo and i==1: return Walk.STILL
		var a=players[i]
		if a.respawn>0 or elapsed<0.4: return Walk.STILL
		if "unlock" in flags:
			if extension<0.98: return Walk.STILL
			var jump:bool=a.position.y>plan.east_y+18 and a.position.x>plan.east_x-132
			return Walk._go(a,exit.x+(-36 if i==0 else 36),jump)
		var id:="a" if (i==0)!=swap else "b"
		var move:=Tasks.step(self,i,{"target":id})
		if move.has("finished"):
			if pressed[i]<0: pressed[i]=elapsed
			return Walk.STILL
		return Walk.STILL if move.has("error") else move

func _initialize()->void:
	call_deferred("_run")

func _candidate(raw:Variant)->Dictionary:
	if not raw is Dictionary: return {}
	var draft:={}
	for i in Names.size():
		var field:Variant=raw.get(Names[i])
		if not (field is float or field is int) or not is_finite(float(field)): return {}
		if field<Bounds[i][0] or field>Bounds[i][1]: return {}
		draft[Names[i]]=roundi(field)
	if draft.east_x-draft.west_x<draft.width+55: return {}
	return draft

func _similar(a:Dictionary,b:Dictionary)->bool:
	for i in Names.size():
		if absf(a[Names[i]]-b[Names[i]])>=[68,68,34,34,56][i]: return false
	return true

func _trial(plan:Dictionary,swap:bool,solo:bool)->Dictionary:
	var g=Scene.instantiate()
	g.set_script(Draft)
	g.stage=1
	g.plan=plan
	g.swap=swap
	g.solo=solo
	g.get_node("Machinery").set_script(Art)
	root.add_child(g)
	g.mode=3
	g.audio.set_muted(true)
	for frame in (255 if solo else 800):
		await physics_frame
		if g.cleared or g.attempts>0 or (solo and g.flags.has("unlock")): break
	var result:={"cleared":g.cleared,"falls":g.attempts,"opened":g.flags.has("unlock"),
		"seconds":snappedf(g.elapsed,0.01),"plates":g.pressed.duplicate()}
	g.free()
	await physics_frame
	return result

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if "--verify" not in args or DisplayServer.get_name()!="headless":
		quit(2)
		return
	var proposals:=[]
	var custom:="res://build/stage-proposals.json"
	if "--proposals" in args:
		var input:=FileAccess.open(custom,FileAccess.READ)
		if not input or input.get_length()>65536:
			quit(2)
			return
		var offered:Variant=JSON.parse_string(input.get_as_text())
		if not offered is Array or offered.is_empty() or offered.size()>32:
			quit(2)
			return
		proposals=offered
	else:
		var rng:=RandomNumberGenerator.new()
		rng.seed=714
		for n in 12:
			var draft:={}
			for i in Names.size(): draft[Names[i]]=rng.randi_range(Bounds[i][0],Bounds[i][1])
			proposals.append(draft)
		proposals.append(proposals[0].duplicate())
		proposals.append({"west_x":-1})
	var report:={"submitted":proposals.size(),"invalid":0,"duplicates":0,"passed":[],"rejected":[]}
	var tested:=[]
	for raw in proposals:
		var candidate:=_candidate(raw)
		if candidate.is_empty():
			report.invalid+=1
			continue
		if tested.any(func(prev):return _similar(candidate,prev)):
			report.duplicates+=1
			continue
		tested.append(candidate)
		var normal:=await _trial(candidate,false,false)
		var reverse:=await _trial(candidate,true,false)
		var solo:=await _trial(candidate,false,true)
		var row:={"layout":candidate,"normal":normal,"reversed":reverse,"one_actor":solo}
		if normal.cleared and reverse.cleared and not solo.opened and normal.plates.min()>=0 and reverse.plates.min()>=0:
			row.max_wait=snappedf(maxf(absf(normal.plates[1]-normal.plates[0]),absf(reverse.plates[1]-reverse.plates[0])),0.01)
			report.passed.append(row)
		else: report.rejected.append(row)
	report.passed.sort_custom(func(a,b):return a.max_wait<b.max_wait)
	var out:=FileAccess.open(Report,FileAccess.WRITE)
	if not out:
		quit(2)
		return
	out.store_string(JSON.stringify(report,"\t"))
	out.close()
	print("Stage lab: %d submitted / %d invalid / %d similar / %d accepted / %d rejected"%[report.submitted,report.invalid,report.duplicates,report.passed.size(),report.rejected.size()])
	quit(int(report.passed.is_empty()))
