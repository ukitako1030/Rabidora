extends SceneTree
const Client=preload("res://tools/puzzle_lab/client.gd")
const DIR="res://build/motion-blind/"
var pending:=3
func _initialize():
	call_deferred("run")
func run():
	for model in ["qwen3.5:4b","openai/gpt-6.1-terra","meta/muse-ember-1.1"]:
		test(model)
func test(model:String):
	var client=Client.new()
	root.add_child(client)
	var local=not "/" in model
	var profile={"provider":"ollama" if local else "openrouter","model":model,"key":"" if local else OS.get_environment("OPENROUTER_API_KEY")}
	var tasks=JSON.parse_string(FileAccess.get_file_as_string(DIR+"tasks.json"))
	var path=DIR+model.get_file().replace(":","-")+".json"
	var results=[]
	if FileAccess.file_exists(path): results=JSON.parse_string(FileAccess.get_file_as_string(path))
	for i in range(results.size(),tasks.size()):
		var images=[]
		for k in [0,10,20,30]:
			images.append(Marshalls.raw_to_base64(FileAccess.get_file_as_bytes(DIR+"%d-%d.png"%[i,k])))
		var t=Time.get_ticks_msec()
		var answer=await client.solve_task(profile,tasks[i],images,false)
		answer.ms=Time.get_ticks_msec()-t
		results.append(answer)
		var file=FileAccess.open(path,FileAccess.WRITE)
		file.store_string(JSON.stringify(results))
		file.close()
		print(model," ",i+1," ",answer.get("error","OK"))
		if answer.has("error") and not answer.usage.has("total"): break
	pending-=1
	if pending==0: quit()
