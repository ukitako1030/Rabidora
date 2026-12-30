extends "res://tests/flow.gd"
const Lab := preload("res://tools/puzzle_lab/main.tscn")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--verify" not in args:
		quit(2)
		return
	captures = "--capture" in args
	root.content_scale_size = Vector2i(1440,940)
	root.size = Vector2i(1296,846)
	app = Lab.instantiate()
	root.add_child(app)
	await frames(8)
	if "--face" in args:
		await check_faces()
		print("Lab failures: ",errors)
		quit(int(errors>0))
		return
	if "--suite" in args:
		await suite(args)
		print("Lab failures: ",errors)
		quit(int(errors>0))
		return
	app._category(app.KINDS.find("emergency"))
	app.number.text = "913"
	await click(677,117)
	check(app.seed_id==913,"load numbered problem")
	await shot("Lab-Start")
	await click(150,270)
	check(app.manual==0,"manual answer")
	await click(684,505)
	check(app.translate,"translation")
	await click(684,505)
	await click(1012,823)
	check(not app.busy and app.records.is_empty(),"no key no fallback")
	await click(1360,181)
	check(app.comparison.button_pressed,"compare")
	for i in 2:
		app.forms[i].provider.select(2)
		app._change_provider(2,i)
	if "--local-model" in args:
		await app._open_catalog(0)
		await shot("Lab-Models")
		check(app.models_list.item_count>0,"local models")
		app.search.text = "qwen3.5:4b"
		app._filter_models(app.search.text)
		if app.models_list.item_count: app._choose_model(0)
		else: app._close_catalog()
		for f in app.forms: f.model.text = app.forms[0].model.text
		if "--different" in args: app.forms[1].model.text = "gemma4:e4b"
		app.explain.select(1)
		app._refresh_setup()
		await shot("Lab-Setup")
		await click(1142,820)
		var deadline := Time.get_ticks_msec()+110000
		while app.busy and Time.get_ticks_msec()<deadline:
			await create_timer(0.1).timeout
		check(not app.busy and app.records.size()==1,"run comparison")
		if app.records.size():
			print("RESULT ",app.records[0])
			check(app.records[0].answers.size()==2,"2 replies")
			for a in app.records[0].answers:
				check(a.has("choice"),"valid answer")
			check(not app.shown,"sealed")
			await shot("Lab-Sealed")
			await click(672,821)
			check(app.shown,"reveal")
			await shot("Lab-Result")
			if "--batch" in args:
				app.comparison.button_pressed = false
				app.explain.select(0)
				app.count.select(1)
				await app._run_batch()
				check(app.records.size()==4 and app.seed_id==915,"3 sequential boards")
				for row in app.records.slice(1):
					check(row.answers.size()==1 and row.answers[0].has("choice"),"game format")
				app._history_select(1)
				check(app.seed_id==913 and not app.shown,"load previous hidden")
				app._reveal()
				await shot("Lab-Batch")
			var sample := "res://build/lab-run.csv"
			app._export(ProjectSettings.globalize_path(sample))
			check(FileAccess.file_exists(sample),"export")
			app._run_batch()
			app._cancel()
			check(not app.busy and app.records[-1].answers[0].has("error"),"stop")
	print("Lab failures: ",errors)
	quit(int(errors>0))

func check_faces() -> void:
	app._category(app.KINDS.find("face"))
	app._set_seed(614477)
	var d = app.detail
	var prior := ""
	for i in 4:
		d.level.select(i)
		d.level.item_selected.emit(i)
		await frames(4)
		check(d.samples.is_empty() and app.manual==-1 and not app.shown,"reset each level")
		check(app.task.solution==0 and d.art.face_level==i,"same answer as original trial")
		var images:Array = await d.capture(614477)
		check(images.size()==1 and images[0]!=prior,"distinct image")
		prior = images[0]
		await shot("Crew-"+str(i))
		await click(169,647)
		await click(680,821)
		check(app.records[-1].level==d.level_name() and app.shown,"record level")
	app._history_select(0)
	check(d.level.selected==0 and d.art.face_level==0,"recover level")
	var usage := {}
	var client = app.clients[0]
	var response := {"choices":[{"message":{"content":""},"finish_reason":"length"}]}
	client._record_finish("openrouter",response,usage)
	check(usage.get("finish")=="length" and "上限" in client._missing_answer("openrouter",response,usage),"limit")
	check("空" in client._missing_answer("openrouter",response,{}),"empty")
	response.choices[0].message.content = "other"
	check("JSON" in client._missing_answer("openrouter",response,{}),"format")
	var row = app._record(false)
	row.answers.append({"provider":"test","model":"test","error":"test","ms":100,"usage":usage})
	row.published = true
	app._open_stats()
	await frames(3)
	check(app.stats_list.get_child_count()==5,"levels and no replies")
	await shot("Crew-stats")
	app.stats.hide()
	var features := {}
	var question := ""
	for seed_id in range(614476,614481):
		app._set_seed(seed_id)
		await frames(3)
		var feature:int = d.art.feature
		features[feature] = true
		if question.is_empty(): question = app.task.question
		check(question==app.task.question and not d.compare.visible and not d.art.revealed,"blind question")
		var shot_data:Array = await d.capture(seed_id)
		check(shot_data.size()==1,"one image")
		if captures: d.samples[0].save_png("res://build/Item-%d.png"%feature)
		await shot("Game-%d"%feature)
		var at:Vector2 = d.buttons[app.task.solution].get_global_rect().get_center()
		await click(at.x,at.y)
		await click(680,821)
		check(d.compare.visible and d.art.revealed,"reveal")
		await shot("Marked-%d"%feature)
		await click(395,576)
		check(d.zoom.visible,"open comparison")
		await shot("Pair-%d"%feature)
		await click(1014,208)
		check(not d.zoom.visible,"close comparison")
		d.samples.clear()
		check(await d.capture(seed_id)==shot_data,"no answer marker in image")
	check(features.size()==5,"all five cases")
	for i in 20:
		var old:int = d.art.feature
		app._new_problem()
		check(d.art.feature!=old,"fresh feature")
	app._export(ProjectSettings.globalize_path("res://build/crew-trials.csv"))

func suite(args:PackedStringArray) -> void:
	app._set_seed(913)
	var f:Dictionary = app.forms[0]
	if "--local-model" in args:
		f.provider.select(2)
		app._change_provider(2,0)
		f.model.text = "qwen3.5:4b"
		app.explain.select(1)
	for i in 10:
		app._tab(0)
		app._category(i)
		var k:String = app.kind
		print("TEST ",k)
		await frames(4)
		await shot("Suite-"+k)
		var detail = app.detail
		var solution:int = app.task.solution
		if k in detail.VISUAL:
			await click(705,577)
			while detail.loading: await process_frame
			check(detail.overlay.visible and detail.samples.size()==detail.SHOTS[k].size(),k+" frame count")
			for j in range(1,detail.samples.size()):
				check(detail.samples[j].get_data()!=detail.samples[j-1].get_data(),k+" image change")
			await shot("Preview-"+k)
			await click(1080,200)
			check(not detail.overlay.visible,"preview closed")
			if k in ["cube","space"]:
				await click(77,576)
				await frames(3)
				await shot("Turn-"+k)
			if k=="motion":
				await click(104,576)
				check(not detail.art.moving,"pause")
		elif k=="language":
			await click(710,216)
			check(detail.translated,"translation")
			await shot("Suite-jp")
			await click(710,216)
		var at:Vector2 = detail.buttons[solution].get_global_rect().get_center()
		await click(at.x,at.y)
		check(app.manual==solution and app.human_ms>=0,k+" choice")
		await click(670,821)
		check(app.shown and app.records[-1].human==solution,k+" verdict")
		if "--local-model" in args:
			await app._run_batch()
			var a:Dictionary = app.records[-1].answers[0]
			print("LLM ",k," ",a)
			check(a.has("choice") and not app.shown,k+" real answer sealed")
			app._reveal()
			await frames(3)
			await shot("Answer-"+k)
	app._history_select(0)
	check(app.kind=="language" and app.seed_id==913 and not app.shown,"history reload")
	app._reveal()
	app._tab(1)
	await shot("Suite-history")
	await click(1210,186)
	check(app.stats.visible,"stats window")
	await frames(4)
	check(app.stats_list.get_child_count()==(20 if "--local-model" in args else 10),"unique trials in stats")
	await shot("Suite-stats")
	app.stats.hide()
	app._export(ProjectSettings.globalize_path("res://build/suite.csv"))
