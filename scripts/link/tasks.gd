extends RefCounted
## An intent is a single destination or interaction. The player still has to
## choose a target, including both plates, each signal and each repair phase.
const Walk := preload("res://scripts/partner_plan.gd")
const Radio := preload("res://scripts/relay/relay_guide.gd")
const IDLE := Walk.STILL
const LABELS := {
	"a":"左の感圧床に乗って待つ","b":"右の感圧床に乗って待つ","west":"左の天秤に乗る",
	"exit":"出口で相棒と合流する","cell":"電源へ移動して送電","valve":"月に変身して配管内のスイッチを押す",
	"push":"箱を左から感圧床まで押す","motor":"対岸の移動床を起動","socket":"発電機に送電",
	"terminal":"対岸の端末で橋を固定","cross":"対岸に移動","switch":"端末で行き先をリフトに切り替える",
	"drive":"台車の電源を入れて乗る","pilot":"台車の操縦盤を起動して乗る","relay":"上段の制御盤を操作",
	"hold":"上段の中継床を踏む","supply":"時計に電源を入れる","clock_west":"左の時計を操作して中継島に渡る",
	"clock_east":"右の時計を操作して対岸に渡る","west_hold":"左の床でシャッターを保持",
	"east_hold":"右の床でシャッターを保持","west_lock":"左のシャッターを固定","east_lock":"右のシャッターを固定",
	"roof":"フクロウで屋根に着地して端末を操作","lift_power":"リフトへ送電","ascender":"昇降床に乗って待つ",
	"reader":"読取機に移動して信号を読む","circle":"丸の端末を押す","triangle":"三角の端末を押す","square":"四角の端末を押す",
	"solar":"金色の同期装置に電気を流して待つ","lunar":"水色の同期装置をハックして待つ",
	"belt_power":"ベルトへ送電","belt_lock":"ベルトの制御盤を操作","intake":"月で点検口を操作",
	"press_lock":"ピストンに乗って上段端末を操作","bridge_lock":"フクロウで対岸の橋を操作","coolant":"冷却装置へ送電",
	"vent_west":"左の排気口を開く","vent_east":"右の排気口を開く"
}

const ORDERS := {
	"belt_power":"ベルトに送電して","belt_lock":"ベルトを固定して","intake":"月で点検口に入って",
	"press_lock":"上の制御盤を操作して","bridge_lock":"飛んで補助橋を出して","coolant":"冷却装置に送電して",
	"vent_west":"左の排気口を開けて","vent_east":"右の排気口を開けて",
	"solar":"金色の装置で同期して","lunar":"水色の装置で同期して","push":"箱を一緒に押して",
	"reader":"信号を読んで","west":"左の天秤に乗って","valve":"月で配管に入って",
	"clock_west":"手前の時計で渡って","clock_east":"奥の時計で渡って","ascender":"昇降床に乗って",
	"west_hold":"左の床に乗って","east_hold":"右の床に乗って","west_lock":"左のシャッターを固定して",
	"east_lock":"右のシャッターを固定して","roof":"屋根の端末を操作して",
	"hold":"中継床を踏んで","relay":"上の制御盤を操作して","drive":"台車を起動して",
	"pilot":"台車の操縦盤を操作して","motor":"移動床を起動して","supply":"時計に送電して",
	"lift_power":"リフトに送電して","cross":"対岸に渡って","socket":"発電機に送電して",
	"terminal":"橋を固定して","switch":"リフトに切り替えて"
}

static func options(g, i: int) -> Array:
	if g.cleared or g.players[i].respawn>0:
		return []
	if g.has_method("journey_options"):
		return g.journey_options(i)
	return base_options(g,i)

static func base_options(g, i: int) -> Array:
	var items := []
	for key in _targets(g,i):
		var label: String = LABELS.get(key,"端末を操作")
		if key == "lock":
			label = {2:"右の皿から上段のスイッチへ",3:"リフトで上に行って橋を固定",6:"フクロウで上段へ飛んでハック",7:"回路を修復",9:"上層の端末を解除",10:"右の皿から上段のロック解除",11:"上層の端末を解除"}.get(g.stage,"電子ロックを解除")
		items.append({"target":key,"label":label})
	return items

static func _targets(g,i:int) -> Array:
	var a = g.players[i]
	if g.stage==8:
		if not g.latched:
			if i==0: return [] if g.feed else ["socket"]
			return ["terminal"] if g.feed else []
		if not g.crossed[0]:
			return ["cross"] if i==0 else (["switch"] if g.feed==g.Feed.LIFT else [])
		if g.feed!=g.Feed.LIFT: return ["switch"] if i==1 else []
		return [] if g.at_exit(a) else ["exit"]
	var f: Dictionary = g.flags
	if "unlock" in f:
		return [] if g.at_exit(a) else ["exit"]
	if g.stage in [1,11] and (g.stage==1 or "cell" in f):
		var pads := []
		for k in ["a","b"]:
			var plate: Dictionary = g.devices[k]
			if plate.on and absf(a.position.x-plate.x)<61 and g.near_device(i,k):
				# Two characters can share one plate. Only one yields to avoid a deadlock.
				var shared:bool=g.near_device(1-i,k) and absf(g.players[1-i].position.x-plate.x)<61
				if not shared or (g.is_auto(1-i) and i==0): return []
			if not plate.on:
				if g.host!=null and "pilot" in g.host:
					var plan:Dictionary=g.host.pilot.results[1-i]
					if plan.status=="running" and plan.get("target")==k: continue
				pads.append(k)
		return pads
	match g.stage:
		2,10:
			if i==0: return [] if g.aboard(0,"west") and g.balance>0.95 else ["west"]
			return ["lock"]
		3: return (["cell"] if not "cell" in f else []) if i==0 else ["lock"]
		4,7,9,11:
			if g.stage in [9,11] and not "valve" in f: return ["valve"] if i==0 else []
			if not "lock" in f: return ["lock"] if i==1 else []
			if not "cell" in f: return ["cell"] if i==0 else []
			if g.stage==7 and i==1: return ["motor"]
		5: return ["push"] if "valve" in f else (["valve"] if i==0 else [])
		6: return ["lock"] if i==1 else []
		12:
			var k := "drive" if i==0 else "pilot"
			return [] if k in f and g.aboard(i,"carriage") else [k]
		13:
			if i==0: return ["push"]
			if not "relay" in f: return ["relay"]
			return [] if g.devices.hold.on else ["hold"]
		14:
			if not "supply" in f: return ["supply"] if i==0 else []
			if g.checkpoints[i].x>1200: return []
			return ["clock_west"] if g.checkpoints[i].x<700 else ["clock_east"]
		15:
			var side := "east" if "west_lock" in f else "west"
			if g.devices[side+"_hold"].who==i:
				return [] if g.devices[side+"_hold"].on else [side+"_hold"]
			return [side+"_lock"]
		16:
			if not "roof" in f: return ["roof"] if i==1 else []
			if not "valve" in f: return ["valve"] if i==0 else []
			if not "lift_power" in f: return ["lift_power"] if i==0 else []
			return [] if g.aboard(i,"ascender") else ["ascender"]
		17,18,19,20,21,22:
			if g.phase=="scan": return ["reader"] if g.reader==i else []
			if g.phase=="input":
				# Only public controls here. Never inspect the private packet.
				return [] if g.reader==i else ["circle","triangle","square"]
			if g.link_age<0:
				return [g.STATIONS[i]]
		_:
			if g.stage>=23:
				if g.stage==g.CORE and g.phase=="sync":
					var station:String = g.STATIONS[i]
					return [] if g.devices[station].on and g.near_device(i,station) else [station]
				var ids := []
				if (g.stage==23 and i==1 and "belt_power" not in f) or (g.stage==24 and i==1 and "intake" not in f) or (g.stage==25 and i==0 and "bridge_lock" not in f): return []
				for d in g.devices.values():
					if d.id!="exit" and d.who==i and d.get("enabled",true) and not d.on:
						ids.append(d.id)
				return ids
	return []

static func accepts(g,i:int,target:String) -> bool:
	if g.has_method("journey_options"):
		for option in options(g,i):
			if option.target == target:
				return true
		return false
	return target in _targets(g,i)

static func step(g,i:int,job:Dictionary) -> Dictionary:
	if g.has_method("journey_step"):
		return g.journey_step(i,job)
	return base_step(g,i,job)

static func base_step(g,i:int,job:Dictionary) -> Dictionary:
	var key: String = job.target
	var a = g.players[i]
	var n: int = g.stage
	var x: float = a.position.x
	var y: float = a.position.y
	if key=="exit":
		if g.at_exit(a): return {"finished":true}
		if n>=23: return g.drive_target(i,key)
		if n>=17: return Radio._home(g,a,i)
		if n==8:
			if g.feed!=g.Feed.LIFT: return {"error":"power_changed"}
			var status:Dictionary=g.read_state()
			var riding:bool=status.players[i].riding
			if status.players[i].at_top or (y<329 and x>1345) or (riding and status.lift_y<288):
				return Walk._go(a,1505 if i==0 else 1572)
			if i==0 and g.phase_time<0.5 and x<1140: return IDLE
			return Walk._go(a,1246 if i==0 else 1320,not riding and y>612 and x>1170 and status.lift_y>595)
		return _exit(g,i,a,x,y)
	if n==8:
		if (key=="socket" and g.feed!=0) or (key=="terminal" and g.latched) or (key=="cross" and g.crossed[0]):
			return {"finished":true}
		if key=="switch" and job.has("feed") and g.feed!=job.feed: return {"finished":true}
		if not job.has("feed"): job.feed=g.feed
		if key=="switch" and g._arrival_delay>0: return IDLE
		if key=="terminal" and g.extension<0.99: return IDLE
		return Walk._go(a,308 if key=="socket" else 1001 if key=="cross" else 1088,false,key!="cross" and g.phase_time>0.68)
	if n>=17 and n<=22:
		if key in ["solar","lunar"]:
			if not job.has("part"): job.part=g.sentinel.part
			if g.link_age>=0 or job.part!=g.sentinel.part: return {"finished":true}
			if n==22: return g.sentinel.guide(g,i)
			if i==0 and g.decks.duct.y+g.decks.duct.h>628: return IDLE
			return Radio._approach(g,a,g.devices[key],not g.devices[key].on)
		if job.has("before"):
			if g.uses.get(key,0)>job.before: return {"finished":true}
			if g.mistakes!=job.mistakes: return {"error":"signal_rejected"}
			if job.cycle!=g.cycle: return {"error":"round_changed"}
		else:
			job.before=int(g.uses.get(key,0))
			job.mistakes=g.mistakes
			job.cycle=g.cycle
		if key=="reader" and g.devices.reader.on: return {"finished":true}
		if not accepts(g,i,key): return {"error":"target_unavailable"}
		return Radio._approach(g,a,g.devices[key],g.cooldown[i]<=0)
	if n>=23:
		if n==g.CORE and key in g.STATIONS:
			if g.link_age>=0: return {"finished":true}
			if not g.devices[key].enabled: return {"error":"target_unavailable"}
			return g.drive_target(i,key)
		if g.devices[key].on or "unlock" in g.flags: return {"finished":true}
		if not g.devices[key].get("enabled",true): return {"error":"target_unavailable"}
		return g.drive_target(i,key)
	if key in ["a","b"]:
		if "pads" in g.flags: return {"finished":true}
		var dx: float = g.devices[key].x-x
		if g.devices[key].on:
			if g.near_device(i,key) and absf(dx)<61: return {"finished":true}
			return {"error":"occupied"}
		return Walk._go(a,x+dx,y>g.devices[key].y+32 and absf(dx)<180)
	if key=="west":
		if (g.aboard(i,"west") and g.balance>0.99 and absf(a.position.x-405)<16) or "lock" in g.flags: return {"finished":true}
		return Walk._go(a,405,y>700 and g.balance<0.1)
	if key=="push":
		if "weight" in g.flags: return {"finished":true}
		if a.form: return Walk._go(a,946,false,false,x>905)
		return Walk._go(a,g.decks.crate.x+40)
	if key=="ascender":
		if g.aboard(i,key) or "unlock" in g.flags: return {"finished":true}
		return Walk._go(a,(1212 if i==0 else 1313) if g.decks.ascender.y>=g.LIFT_LOWER-4 else 1129)
	if key.begins_with("clock_"):
		var first := key=="clock_west"
		if g.checkpoints[i].x>(700 if first else 1200): return {"finished":true}
		var lip := 400.0 if first else 868.0
		var hop := 650.0 if first else 1130.0
		var clock := 365.0 if first else 836.0
		if x>lip+42:
			return Walk._go(a,816 if first else 1290,x>=hop-41 and x<hop+23 and y>(624 if first else 575))
		if g.pulse_left[key.trim_prefix("clock_")]<1.86 and a.grounded:
			return Walk._go(a,clock,false,true)
		return Walk._go(a,hop,x>=lip)

	if key in ["hold","west_hold","east_hold"]:
		if g.devices[key].on or (key=="west_hold" and "west_lock" in g.flags) or "unlock" in g.flags: return {"finished":true}
	elif key in g.flags and not (key in ["drive","pilot"] and not g.aboard(i,"carriage")): return {"finished":true}
	var d: Dictionary = g.devices[key]
	var fire: bool = g.cooldown[i]<=0 and not d.on
	match n:
		2,10:
			if x>988 and y<379: return Walk._go(a,1114,false,fire)
			if g.balance<0.96 or y>430: return Walk._go(a,784,y>675)
			return Walk._go(a,1114,x>848)
		3:
			if key=="lock":
				if y<355 and g.decks.elevator.y<345: return Walk._go(a,1072,false,fire)
				return Walk._go(a,648,y>683 and x>403 and g.decks.elevator.y>652)
		4:
			if key=="cell":
				if y>657: return Walk._go(a,791,x>584)
				if y>573: return Walk._go(a,1055,x>813)
		6,9,11:
			if key=="lock" and (y>d.y+10 or a.form):
				return Walk._fly(a, Vector2(991,321) if n==6 else Vector2(1012,333))
		7:
			if key=="motor":
				if g.extension<0.97: return IDLE
				if x<805: return Walk._go(a,896,y>591 and x>662)
		12:
			if g.carriage_returning and not g.aboard(i,"carriage"):
				return Walk._go(a,341-i*48)
		13:
			if i==1:
				if y>620: return Walk._go(a,350,x>230 and x<430)
				if y>506: return Walk._go(a,594,x>355 and x<442)
		15:
			if key.ends_with("_lock"):
				var left := key=="west_lock"
				var door: Dictionary = g.decks.west_shutter if left else g.decks.east_shutter
				if door.y+door.h>=g.SHUTTER_GROUND-74 and x<=(604 if left else 1068):
					return Walk._go(a,478 if left else 943)
		16:
			if key=="roof":
				if a.grounded and y<g.LIFT_UPPER+7 and not a.form: return Walk._go(a,649,false,true)
				if x>536 and x<831 and y<g.LIFT_UPPER+4: return Walk._go(a,649,false,false,a.form)
				if y<g.LIFT_UPPER-15: return Walk._go(a,649)
				var takeoff := 929.0 if x>863 else 413.0
				return Walk._go(a,takeoff,false,false,not a.form and absf(x-takeoff)<18,-1)
	if key=="valve": return Walk._go(a,d.x,false,a.form and fire,not a.form and x>260)
	if a.form: return Walk._go(a,1009,false,false,x>919)
	return Walk._go(a,d.x,false,fire and d.kind!="pad")

static func _exit(g,i:int,a,x:float,y:float) -> Dictionary:
	var finish: float = g.exit.x+(-36 if i==0 else 36)
	if g.decks.has("span") and g.extension<0.98: return IDLE
	match g.stage:
		1: return Walk._go(a,finish,y>646 and x>757)
		2,10:
			if y>361: return Walk._go(a,655)
			if g.stage==10: return Walk._ferry(g,a,i,finish)
		4:
			if y>657: return Walk._go(a,791,x>584)
			if y>573: return Walk._go(a,1055,x>813)
		5: return Walk._go(a,finish,y>660 and x>1162 and x<1384)
		6:
			if y>334: return Walk._go(a,633 if g.decks.elevator.y>695 or g.rise else 447)
		7:
			if x<805: return Walk._go(a,896,y>591 and x>662)
			return Walk._ferry(g,a,i,finish)
		9,11: return Walk._go(a,finish,y>670 and x>(1090 if g.stage==11 else 1197))
		13: return Walk._go(a,finish,y>640 and x>984 and x<1059)
	return Walk._go(a,finish)
