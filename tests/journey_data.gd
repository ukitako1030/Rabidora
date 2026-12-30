extends SceneTree
## Isolated data-only test. No campaign, game scenes, input, model or audio.
const Route := preload("res://scripts/journey/route.gd")
const Tape := preload("res://scripts/replay/tape.gd")
class EarlierTape extends "res://scripts/replay/tape.gd":
	var old_rules := 0x1002
	func _encode_metadata(result: Dictionary, created_at: int, compressed_size: int) -> PackedByteArray:
		var metadata := super._encode_metadata(result,created_at,compressed_size)
		metadata.encode_u16(6,old_rules)
		return metadata

const NO_INPUT := {"axis":0.0,"jump":false,"use":false}
var errors := 0
var checks := 0

func _check(condition: bool, what: String) -> void:
	checks += 1
	if not condition:
		errors += 1
		push_error(what)

func _initialize() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("story","checkpoint",9)
	cfg.set_value("story","best",{"3":16.3})
	var route := Route.new()
	route.load_save(cfg)
	_check(route.checkpoint==0 and route.best.is_empty(),"No implicit migration")
	var seen := {}
	for n in range(1,18):
		var rooms: Array = Route.ROOMS[n]
		_check(route.select(n)==rooms[0] and route.carried_time==0,"New attempt")
		_check(not Route.title(n).is_empty() and not Route.label(n).is_empty(),"Map names")
		for i in rooms.size():
			var room: int = rooms[i]
			var last := i==rooms.size()-1
			_check(room not in seen and Route.level_of(room)==n,"Unique room "+str(room))
			seen[room] = true
			_check(not Route.OBJECTIVES[room].is_empty() and Route.HANDOFF.has(room)!=last,"Direction "+str(room))
			route.bookmark(room)
			var result := {"stage":room,"play_time":9.25,"attempts":2,"signal_found":i==0}
			var record := route.finish_section(result,true)
			_check(record==last and route.completed.has(str(n))==last,"End-of-level only")
			_check(route.carried_time==9.25*(i+1) and route.carried_falls==2*(i+1) and route.carried_count==1,"Complete totals")
			var next := Route.next_room(room)
			_check(next==(0 if n in [12,17] and last else (Route.ROOMS[n+1][0] if last else rooms[i+1])),"Next "+str(room))
			route.store(cfg)
			var fresh := Route.new()
			var round_trip := ConfigFile.new()
			_check(round_trip.parse(cfg.encode_to_text())==OK,"Config syntax")
			fresh.load_save(round_trip)
			_check(fresh.completed==route.completed and fresh.best==route.best and fresh.collected==route.collected,"Round-trip")
			if not last:
				_check(fresh.select(n,true)==next and fresh.carried_time==route.carried_time and fresh.carried_falls==route.carried_falls and fresh.carried_count==1,"Resume "+str(next))
				route = fresh
			else:
				_check(route.best[str(n)]==9.25*rooms.size() and fresh.saved_count==0 and fresh.saved_time==0 and fresh.saved_falls==0,"Clear bookmark")
	_check(seen.size()==Route.LAST_ROOM and route.completed.size()==17,"All chambers")
	_check(cfg.get_value("story","checkpoint")==9 and cfg.get_value("story","best")=={"3":16.3},"Practice values intact")
	var before := cfg.encode_to_text()
	route.select(3)
	route.finish_section({"stage":5,"play_time":4.5,"attempts":2,"signal_found":true},false)
	route.store(cfg)
	_check(before==cfg.encode_to_text(),"Watching cannot touch progress")
	route.select(3)
	route.finish_section({"stage":5,"play_time":12.5,"attempts":2,"signal_found":true},true)
	route.select(13)
	route.bookmark(12)
	route.finish_section({"stage":12,"play_time":8.5,"attempts":0,"signal_found":false},true)
	route.store(cfg)
	var restored := Route.new()
	restored.load_save(cfg)
	_check(restored.extra_checkpoint==13 and restored.select(3,true)==6 and restored.carried_time==12.5 and restored.carried_count==1,"EX preserves story checkpoint")
	var legacy := ConfigFile.new()
	legacy.set_value("journey","room",11)
	legacy.set_value("journey","best",{"1":13.5,"13":19.0})
	legacy.set_value("journey","completed",{"1":true})
	legacy.set_value("journey","collected",{"2":true})
	legacy.set_value("journey","seconds",21.5)
	var upgraded := Route.new()
	upgraded.load_save(legacy)
	_check(upgraded.select(5,true)==31 and upgraded.carried_time==21.5,"Insert new room before legacy bookmark")
	_check(upgraded.best=={"13":19.0} and legacy.get_value("journey","short_course_best")=={"1":13.5},"Separate old timers, retain EX")
	_check(upgraded.completed=={"1":true} and upgraded.collected=={"2":true},"Retain clears and memories")
	upgraded.best["2"]=52.0
	upgraded.store(legacy)
	restored.load_save(legacy)
	_check(restored.best.get("2")==52.0 and restored.checkpoint==31,"Run migration only once")
	var v16 := ConfigFile.new()
	v16.set_value("journey","layout",2)
	v16.set_value("journey","room",26)
	v16.set_value("journey","seconds",64.3)
	v16.set_value("journey","best",{"1":50.0,"7":44.0,"12":78.0,"13":16.0})
	v16.set_value("journey","collected",{"38":true})
	var v17 := Route.new()
	v17.load_save(v16)
	_check(v17.select(12,true)==26 and v17.carried_time==64.3 and v17.collected.has("38"),"Keep in-progress journey")
	_check(v17.best=={"1":50.0,"13":16.0} and v16.get_value("journey","v16_best")=={"12":78.0} and v16.get_value("journey","before_puzzles_best")=={"7":44.0},"Older times isolated only for changed rooms")
	v17.best["12"]=113.5
	v17.store(v16)
	restored.load_save(v16)
	_check(restored.best["12"]==113.5,"New course records persist")
	var prior := ConfigFile.new()
	prior.set_value("journey","layout",3)
	prior.set_value("journey","best",{"5":96.0,"6":58.0,"7":78.0,"12":94.0})
	prior.set_value("journey","room",20)
	var current := Route.new()
	current.load_save(prior)
	_check(current.best=={"6":58.0} and prior.get_value("journey","before_puzzles_best").size()==3 and current.checkpoint==20,"v1.7 keeps unrelated records and location")
	var v18 := ConfigFile.new()
	v18.set_value("journey","layout",4)
	v18.set_value("journey","best",{"3":3.0,"4":4.0,"5":5.0,"10":10.0,"11":11.0,"12":12.0,"6":6.0,"13":13.0})
	var latest := Route.new()
	latest.load_save(v18)
	_check(latest.best=={"6":6.0,"13":13.0} and v18.get_value("journey","before_hold_best").size()==6,"v1.8 hold records isolated")
	latest.best["3"] = 30.0
	latest.store(v18)
	var again := Route.new()
	again.load_save(v18)
	_check(again.best["3"]==30.0 and v18.get_value("journey","layout")==5,"hold migration runs once")
	_tapes()
	print("Journey data: %d/%d passed" % [checks-errors,checks])
	quit(int(errors>0))

func _tapes() -> void:
	var dir := OS.get_temp_dir().path_join("rabidora-rules-"+Crypto.new().generate_random_bytes(12).hex_encode())
	var tape := Tape.new(dir)
	var earlier := EarlierTape.new(dir)
	_check(earlier.begin(38,"pair",13,true)==OK,"v1.6 room")
	_check(earlier.record_input(0,NO_INPUT)==OK and earlier.record_input(1,NO_INPUT)==OK,"v1.6 inputs")
	var old := earlier.save({"cleared":true,"falls":0,"seconds":0.01,"shard":false})
	_check(tape.load_saved(old)==OK and tape.previous_journey and not tape.preview_rules and tape.stage==38,"v1.6 corridor rules")
	_check(Tape.delete_saved(old,dir)==OK,"Clean older tape")
	earlier.old_rules=0x1003
	earlier.begin(31,"pair",13,true)
	earlier.record_input(0,NO_INPUT)
	earlier.record_input(1,NO_INPUT)
	old = earlier.save({"cleared":true,"falls":0,"seconds":0.01,"shard":false})
	_check(tape.load_saved(old)==OK and tape.before_puzzles and not tape.previous_journey and tape.stage==31,"v1.7 crossings without power lock")
	_check(Tape.delete_saved(old,dir)==OK,"Clean v1.7 tape")
	earlier.old_rules=0x1004
	earlier.begin(31,"pair",13,true)
	earlier.record_input(0,NO_INPUT)
	earlier.record_input(1,NO_INPUT)
	old = earlier.save({"cleared":true,"falls":0,"seconds":0.01,"shard":false})
	_check(tape.load_saved(old)==OK and tape.before_hold and not tape.before_puzzles,"v1.8 retains puzzles and old relay")
	_check(tape.next_input(0)=={"axis":0.0,"vertical":0.0,"jump":false,"use":false,"form":false} and tape.next_input(1)=={"axis":0.0,"vertical":0.0,"jump":false,"use":false,"form":false},"v1.8 input playback")
	_check(Tape.delete_saved(old,dir)==OK,"Clean v1.8 tape")
	for story in [true,false]:
		for room in ([1,6,11,15,17,20,22,25,26,27,34,38] if story else [1,6,11,15,17,20,22,25,26]):
			_check(tape.begin(room,"luna",745,story)==OK,"Start tape")
			_check(tape.record_input(0,NO_INPUT)==OK and tape.record_input(1,NO_INPUT)==OK,"Write inputs")
			var id := tape.save({"cleared":true,"falls":0,"seconds":0.01,"shard":false})
			_check(not id.is_empty() and tape.load_saved(id)==OK,"Load protected metadata")
			_check(tape.journey==story and not tape.before_hold and not tape.before_puzzles and not tape.previous_journey and tape.stage==room and tape.signal_seed==(745 if room>=17 else 0),"Correct rules and seed")
			var rows := Tape.list_saved(dir)
			_check(rows.size()==1 and rows[0].get("journey",false)==story,"Record list")
			_check(Tape.delete_saved(id,dir)==OK,"Clean temporary record")
	DirAccess.remove_absolute(dir)
