extends "res://scripts/chamber.gd"

const Walk := preload("res://scripts/partner_plan.gd")
const TITLES := ["空に浮く中継桟橋", "屋根から管の中へ", "共鳴の天秤", "ATLASの死角"]
const OPENING := [
	"下の給電線が切れてる。先に奥まで行って、手前へ電気を返すね。",
	"管の中のルナが見えない。屋根の踏み板なら隔壁を上げられそう。",
	"下の皿からじゃ届かない。上の皿に体重をかけてみて。",
	"あの光、まだ私たちを探してる。見つかる前に受信機を向け直そう。"
]
const WAITING := "相棒の操作を待とう。足元の足場はそのまま使えるよ。"
const REPLY_PERIOD := 3.7
const REPLY_OPEN := 0.65
const REPLY_CLOSE := 3.10

var signal_seed := 1
var checkpoints: Array[Vector2] = []
var jobs := {}
var orders: Array = [[], []]
var motion := {}
var shutters := {}
var routes := {}
var ground_cover_at := 0.0
var reply_at := 0.0


func _build_bodies() -> void:
	jobs.clear()
	orders = [[], []]
	motion.clear()
	shutters.clear()
	routes.clear()

	match stage:
		32: _build_piers()
		33: _build_underroof()
		34: _build_weights()
		35: _build_blind_spots()
	_device("exit", "goal", exit.x, exit.y)

func _station(key: String, who: int, kind: String, deck: String, x: float, need: String,
		label: String, line: String, path: String) -> void:
	var d: Dictionary = decks[deck]
	_device(key, kind, x, d.y, who)
	devices[key].enabled = need.is_empty()
	_job(key, who, need, label, deck, x, path, line, kind)

func _job(key: String, who: int, need: String, label: String, deck: String, x: float,
		path: String, line := "", kind := "visit") -> void:
	jobs[key] = {"who":who, "need":need, "label":label, "deck":deck, "x":x, "path":path, "line":line, "kind":kind}
	orders[who].append(key)

func _route(id: String, list: Array) -> void:
	routes[id] = list

func _carrier(id: String, left: float, width: float, y: float, finish: Vector2,
		speed: float, needs: String, seats: Array, cue_actor: int, parked: String, landing: String) -> void:
	_floor(id, left, left + width, y, "car" if is_equal_approx(finish.y, y) else "lift")
	motion[id] = {"from":Vector2(left, y), "to":finish, "speed":speed, "needs":needs,
		"seats":seats, "actor":cue_actor, "parked":parked, "landing":landing, "phase":"dock", "t":0.0, "unattended":0.0}

func _build_piers() -> void:
	starts = [Vector2(108, 722), Vector2(110, 380)]
	_floor("bank", -12, 437, 726)
	_floor("crest", 499, 898, 648, "step")
	_floor("bank_east", 952, 1269, 714)
	_floor("dock_west", -12, 369, 384, "step")
	_floor("middle", 790, 1053, 384, "step")
	_floor("summit", 1426, 1684, 384, "step")
	_floor("memory_perch", 1212, 1324, 298, "step")
	_carrier("cradle", 364, 146, 384, Vector2(647, 384), 71.0, "reverse_feed", [1], 1, "crossed_cradle", "middle")
	_carrier("mirror", 1048, 156, 384, Vector2(1276, 384), 71.0, "beam_feed", [1], 1, "crossed_mirror", "summit")
	_carrier("rescue", 1265, 144, 714, Vector2(1265, 384), 85.0, "winch", [0], 0, "reunited", "summit")
	_route("bank", ["bank", "crest", "bank_east", "rescue", "summit"])
	_route("pier", ["dock_west", "cradle", "middle", "mirror", "summit"])
	_station("east_feed", 0, "power", "bank_east", 1180, "", "右下の受信柱まで登って予備電源を入れる", "右の柱に電気が入った。来た道を戻って、上へ送り直すね。", "bank")
	_station("reverse_feed", 0, "power", "bank", 271, "east_feed", "手前へ引き返し、アテナの中継ゴンドラへ送電", "アテナ、ゴンドラに乗って。電気を奥まで渡せるよ。", "bank")
	_job("crossed_cradle", 1, "reverse_feed", "第一ゴンドラに乗り、中継桟橋へ渡る", "middle", 842, "pier", "中継桟橋に着いたよ。奥の鏡を合わせるね。")
	_station("aim_mirror", 1, "hack", "middle", 930, "crossed_cradle", "桟橋に着いたら鏡の向きを合わせる", "上の鏡を下の受信柱へ向けた。もう一度電気を送れる？", "pier")
	_station("beam_feed", 0, "power", "bank_east", 1080, "aim_mirror", "右下へ戻り、上の鏡に光を返す", "光が返ったよ。二台目で向こう岸へ！", "bank")
	_job("crossed_mirror", 1, "beam_feed", "第二ゴンドラを渡り、東の引き上げ機へ", "summit", 1462, "pier", "対岸に着いた。今度は私がルナを引き上げるね。")
	_station("winch", 1, "hack", "summit", 1515, "crossed_mirror", "ルナ用の引き上げ機にロープをつなぐ", "下の足場を動かせるよ。ルナ、リフトに乗って！", "pier")
	_job("reunited", 0, "winch", "右下のリフトに乗り、桟橋の出口へ", "summit", 1461, "bank", "同じ高さまで来た。次は私たちの声を飛ばそう。")
	exit = Vector2(1570, 384)
	signal_point = Vector2(1265, 255)

func _build_underroof() -> void:
	starts = [Vector2(115, 722), Vector2(1557, 492)]
	_floor("drain", -12, 1374, 726)
	_floor("west_pipe", 262, 653, 570, "pipe", 103)
	_floor("inspect", 668, 813, 501, "step")
	_floor("east_pipe", 835, 1166, 570, "pipe", 103)
	_floor("roof", 1206, 1684, 496, "step")
	_floor("memory_rail", 1432, 1563, 398, "step")
	_floor("vent", 361, 509, 315, "step")
	_floor("main_shutter", 506, 532, 673, "wall", 56)
	_floor("return_shutter", 1036, 1062, 673, "wall", 56)
	shutters.main_shutter = {"pad":"west_pad", "latch":"drain_seal", "reached":"west_held"}
	shutters.return_shutter = {"pad":"east_pad", "latch":"return_seal", "reached":"east_held"}
	_carrier("service", 678, 132, 726, Vector2(678, 501), 78, "roof_winch", [0], 0, "roof_landing", "inspect")
	_route("roof", ["west_pipe", "inspect", "east_pipe", "roof"])
	_route("service", ["drain", "service", "inspect", "east_pipe", "roof"])
	_station("west_pad", 1, "pad", "west_pipe", 478, "", "西の管の屋根を渡り、隔壁の踏み板を押さえる", "", "roof")
	_job("west_held", 1, "", "西の屋根の踏み板へ行き、管の隔壁を開ける", "west_pipe", 478, "roof", "踏み板を押さえたよ。月の姿なら管をくぐれる。")
	_station("drain_seal", 0, "mini", "drain", 601, "west_held", "月になって西の管をくぐり、奥から隔壁を固定", "ここから隔壁を固定できた。アテナ、もう踏み板を離していいよ。", "service")
	_station("east_pad", 1, "pad", "east_pipe", 1011, "drain_seal", "東の管の隔壁を踏み板で開く", "", "roof")
	_job("east_held", 1, "drain_seal", "屋根を東へ渡り、次の隔壁の踏み板を押さえる", "east_pipe", 1011, "roof", "二つ目も浮いた。今度は終点まで行けそう。")
	_station("return_seal", 0, "mini", "drain", 1122, "east_held", "東の管の隔壁を通り、奥から開いた状態に固定", "東の隔壁も固定した。管を出てから排水を戻すね。", "service")
	_station("drain_pump", 0, "power", "drain", 1310, "return_seal", "管を抜けて元の姿に戻り、排水ポンプに送電", "水が引いたね。途中にあった点検リフトまで戻るよ。", "service")
	_station("vent_air", 1, "hack", "vent", 436, "drain_pump", "フクロウで西の高い通気口に飛び、点検筒の空気を抜く", "空気が抜けた。これで点検台を巻き上げても管が傷まないよ。", "roof")
	_station("roof_winch", 1, "hack", "roof", 1329, "vent_air", "東の屋根で点検リフトの巻き上げ機を操作", "点検リフトが動くよ。さっき渡った屋根の切れ目にある。", "roof")
	_job("roof_landing", 0, "roof_winch", "管の間に戻って点検リフトに乗り、屋根へ", "inspect", 752, "service", "屋根に上がれた。ここなら、今度はアテナの声がよく聞こえる。")
	exit = Vector2(1570, 496)
	signal_point = Vector2(1488, 355)

func _build_weights() -> void:
	starts = [Vector2(108, 711), Vector2(105, 362)]
	_floor("low_bank", -12, 441, 715)
	_floor("high_bank", -12, 307, 366, "step")
	_floor("mid_floor", 635, 1000, 465, "step")
	_floor("upper_bridge", 1182, 1390, 337, "step")
	_floor("high_spur", 1250, 1401, 207, "step")
	_floor("receiver", 1404, 1684, 624)
	_floor("choir", 611, 926, 207, "step")
	_floor("memory_balcony", 1075, 1174, 275, "step")
	_carrier("east_pan", 436, 205, 715, Vector2(436, 465), 64, "counterweight", [0], 0, "pan_landing", "mid_floor")
	_carrier("west_pan", 302, 138, 366, Vector2(302, 465), 29, "counterweight", [], 1, "balance_west", "")
	_carrier("tuning_pan", 996, 188, 465, Vector2(996, 337), 61, "raise_athena", [1], 1, "bridge_landing", "upper_bridge")
	_carrier("return_pan", 1068, 166, 465, Vector2(1240, 624), 77, "return_weight", [0], 0, "receiver_landing", "receiver")
	# The right-hand drum connects the loading deck to the return pan only when needed.
	_floor("transfer", 997, 1070, 465, "step")
	_enable("transfer", false)
	_route("left", ["low_bank", "east_pan", "mid_floor"])
	_route("middle", ["high_bank", "west_pan", "east_pan", "mid_floor", "tuning_pan", "upper_bridge"])
	_route("return", ["mid_floor", "transfer", "return_pan", "receiver"])
	_route("drop", ["high_spur", "upper_bridge", "receiver"])
	_route("choir", ["receiver", "twin_car", "choir"])
	_carrier("twin_car", 1325, 171, 624, Vector2(920, 207), 75, "tune_receiver", [0, 1], 0, "choir_landing", "choir")
	_job("counterweight", 1, "", "左上の皿に乗って下の皿を持ち上げる", "west_pan", 383, "middle", "ルナ、下の皿へ！　私が上の皿を沈める。")
	_job("pan_landing", 0, "counterweight", "下の皿に乗って中央の整備床まで上がる", "mid_floor", 686, "left", "同じ高さまで来たね。次はアテナを上の橋まで送るよ。")
	_station("raise_athena", 0, "power", "mid_floor", 903, "pan_landing", "中央からアテナの調律皿を起動する", "右側の皿を動かせる。アテナが乗ったら上がるよ。", "left")
	_job("bridge_landing", 1, "raise_athena", "中央の調律皿で上の橋へ上がる", "upper_bridge", 1218, "middle", "上の橋に着いた。フクロウで高い調律器を見に行く。")
	_station("return_weight", 1, "hack", "high_spur", 1326, "bridge_landing", "フクロウで上の調律器へ飛び、ルナの帰りの皿を開く", "受信機は下だよ。さっきと違う皿で対岸に降りられる！", "drop")
	_job("receiver_landing", 0, "return_weight", "中央から新しい皿に乗り、右下の受信機へ降りる", "receiver", 1450, "return", "受信機に着いた。ここなら二人の音を同時に受け取れる。")
	_job("athena_drop", 1, "return_weight", "上の橋を右へ渡り、対岸の受信機へ降りる", "receiver", 1520, "drop", "")
	_station("tune_receiver", 0, "power", "receiver", 1489, "receiver_landing", "受信機に二人の調律を記録する", "音が重なった。パンドラリンクへ送ってみよう。", "return")
	_job("choir_landing", 0, "tune_receiver", "二人で受信台に乗って上の出口へ向かう", "choir", 842, "choir", "二つの音がずれずに届いたよ。")
	_job("choir_athena", 1, "tune_receiver", "ルナと受信台に乗り、上の出口へ向かう", "choir", 876, "choir")
	exit = Vector2(735, 207)
	signal_point = Vector2(1169, 195)

func _build_blind_spots() -> void:
	starts = [Vector2(106, 704), Vector2(1329, 406)]
	_floor("trench", -12, 891, 708)
	_floor("bunker", 898, 1155, 647, "step")
	_floor("far_dock", 1194, 1684, 708)
	_floor("west_crow", -12, 396, 407, "step")
	_floor("crown_near", 445, 705, 463, "step")
	_floor("crown_far", 760, 1050, 380, "step")
	_floor("east_crow", 1100, 1684, 410, "step")
	_floor("screen", 1144, 1184, 415, "wall", 233)
	_floor("exit_screen", 1419, 1455, 404, "wall", 306)
	_floor("eyebrow", 1379, 1518, 333, "step")
	_floor("observatory", 1561, 1684, 256, "step")
	_floor("memory_eye", 1320, 1430, 231, "step")
	_floor("hearing", 626, 847, 256, "step")
	_carrier("reflector", 1150, 151, 644, Vector2(1150, 410), 77, "floor_reflect", [0], 0, "mirror_landing", "east_crow")
	_carrier("scope_ferry", 1411, 154, 256, Vector2(842, 256), 96, "heard_atlas", [0, 1], 1, "heard_landing", "hearing")
	_route("trench", ["trench", "bunker", "reflector", "east_crow"])
	_route("scaffold", ["west_crow", "crown_near", "crown_far", "east_crow", "eyebrow", "observatory"])
	_route("scope", ["east_crow", "eyebrow", "observatory"])
	_route("hearing", ["observatory", "scope_ferry", "hearing"])
	_station("shade_low", 1, "hack", "east_crow", 1398, "", "東のハッキング端末で、地上の走査を遮る", "地上の光を遠くへそらした。ルナ、右の遮蔽台へ！", "scaffold")
	_station("shade_top", 0, "power", "bunker", 1058, "shade_low", "地上の遮蔽台に登り、上の走査も遮る", "上も光が消えた。西側に見える鏡を動かせるよ。", "trench")
	_station("tilt_mirror", 1, "hack", "west_crow", 302, "shade_top", "上の足場を西まで戻り、反射鏡を受信機から外す", "もう受信機は照らされない。東の端末へ光を返して！", "scaffold")
	_job("reroute_light", 0, "tilt_mirror", "左下の採光器に戻り、アテナの光を受け取る", "trench", 286, "trench", "受け取れたよ。地上の線をこの光が通っていく。")
	_station("floor_reflect", 0, "power", "bunker", 1113, "reroute_light", "地上から反射板を起動し、乗って上へ向かう", "反射板が起きるよ。私も一緒に上がってみる。", "trench")
	_job("mirror_landing", 0, "floor_reflect", "反射板に乗って東の桟橋へ上がる", "east_crow", 1244, "trench", "桟橋に着いた。光の通り道がよく見える。")
	_station("east_receiver", 1, "hack", "east_crow", 1332, "tilt_mirror", "上の足場を東まで渡り直し、ATLASの受信機へ送信", "ATLAS、聞こえる？　私たち、ここにいるよ。", "scaffold")
	_job("listen_atlas", 0, "focus_ready", "反射板の上から小さな足場を跳び渡って観測台へ", "observatory", 1586, "scope", "見て、向こうから返事の光がきた。")
	_job("follow_atlas", 1, "focus_ready", "向きの変わった照準の先、観測台へ登る", "observatory", 1608, "scope")
	if not previous_journey:
		_station("reply_luna", 0, "power", "observatory", 1588, "observatory_pair", "左の受光器が開いたら、ルナがATLASの光を受け取る", "光を受け取った。アテナ、そっちへ送るね！", "scope")
		_station("reply_athena", 1, "hack", "observatory", 1648, "reply_luna", "右の受光器が開いたら、アテナがルナの光を受け継ぐ", "届いた！　私たちの返事も向こうに伝わったよ。", "scope")
	_job("heard_landing", 1, "heard_atlas", "二人で返事のゴンドラに乗り、瞳の隣へ戻る", "hearing", 810, "hearing", "こっちだね。今度は光じゃなくて、声で返事をくれた。")
	_job("heard_luna", 0, "heard_atlas", "アテナと返事のゴンドラで瞳の隣に降りる", "hearing", 763, "hearing")
	exit = Vector2(744, 256)
	signal_point = Vector2(1375, 156)

func reset_level(with_sound := true) -> void:
	ground_cover_at = 0.0
	reply_at = 0.0
	super.reset_level(with_sound)
	checkpoints.assign(starts)

func _opening_line() -> void:
	_say(0 if stage in [32, 34] else 1, OPENING[stage - 32], 4.0)

func can_change(i: int) -> bool:
	return (stage == 33 and i == 0) or i == 1

func near_device(i: int, id: String) -> bool:
	var d: Dictionary = devices[id]
	var a = players[i]
	return a.grounded and a.respawn <= 0 and absf(a.position.x - d.x) < 40.0 and absf(a.position.y - d.y) < 13.0

func _use(i: int) -> void:
	if cooldown[i] > 0.0:
		return
	for id in orders[i]:
		if not devices.has(id) or not devices[id].enabled or devices[id].kind == "pad" or not near_device(i, id):
			continue
		var d: Dictionary = devices[id]
		if players[i].form != (d.kind == "mini"):
			hud.notify("月の姿で隔壁の下へ" if d.kind == "mini" else "元の姿に戻って操作しよう")
			return
		if id.begins_with("reply_") and not reply_open():
			hud.notify("光が届くと、受光器が開く")
			return
		cooldown[i] = 0.28
		players[i].facing = 1 if players[i].position.x < d.x else -1
		players[i].velocity.x = 0
		_finish(id)
		return
	hud.notify(objective() if stage >= 34 and not previous_journey else journey_hint())

func _finish(key: String) -> void:
	if key in flags:
		return
	var j: Dictionary = jobs[key]
	var line: String = j.line
	if not previous_journey:
		match key:
			"counterweight": line = "ルナ、下の皿へ。中央に着くまで私がここで支えるね。"
			"raise_athena": line = "今度は私が支える番。アテナ、右の皿から上の橋へ！"
			"shade_low": line = "私が光をそらす。ルナ、右の遮蔽台まで走って！"
			"listen_atlas": line = "向こうから光がきた。観測台で拾ってみよう。"
	if key == "reply_luna":
		reply_at = elapsed
	_mark(key, j.who, line, j.kind if j.kind in ["power", "hack"] else "switch")
	for id in jobs:
		if devices.has(id):
			devices[id].enabled = _available(id)

func _available(key: String) -> bool:
	return key not in flags and (jobs[key].need.is_empty() or jobs[key].need in flags)

func _machine_step(dt: float) -> void:
	for id in shutters:
		_step_shutter(id)
	for id in motion:
		if stage == 34 and not previous_journey and id == "west_pan":
			_link_west_pan()
			continue
		_step_carrier(id, dt)
	match stage:
		32:
			if "reunited" in flags:
				_unlock()
		33:
			if "roof_landing" in flags:
				_unlock()
		34:
			if _available("counterweight") and _seated(1, "west_pan"):
				_finish("counterweight")
			if _available("athena_drop") and aboard(1, "receiver"):
				_finish("athena_drop")
			if "return_weight" in flags and not decks.transfer.enabled:
				_enable("tuning_pan", false)
				_enable("transfer", true)
			if "choir_landing" in flags:
				_unlock()
		35:
			_enable("screen", "tilt_mirror" not in flags)
			if not previous_journey and ground_cover_held():
				ground_cover_at = elapsed
			if _available("reroute_light") and aboard(0, "trench") and absf(players[0].position.x - 286.0) < 26.0:
				_finish("reroute_light")
			if "east_receiver" in flags and "mirror_landing" in flags:
				_enable("exit_screen", false)
				flags.focus_ready = true
			if _available("listen_atlas") and aboard(0, "observatory"):
				_finish("listen_atlas")
			if _available("follow_atlas") and aboard(1, "observatory"):
				_finish("follow_atlas")
			if "listen_atlas" in flags and "follow_atlas" in flags:
				if previous_journey or "reply_athena" in flags:
					flags.heard_atlas = true
				elif "observatory_pair" not in flags:
					reply_at = elapsed
					flags.observatory_pair = true
					devices.reply_luna.enabled = true
			if "heard_landing" in flags:
				_unlock()
	if "unlock" in flags:
		door = move_toward(door, 1.0, dt * 2.25)

func _link_west_pan() -> void:
	var east: Dictionary = motion.east_pan
	var west: Dictionary = motion.west_pan
	west.phase = east.phase
	west.t = east.t
	var at: Vector2 = west.from.lerp(west.to, smoothstep(0.0, 1.0, west.t))
	_move("west_pan", at.x, at.y)
	if east.t >= 1.0:
		flags.balance_west = true

func brace_ready(id: String) -> bool:
	match id:
		"east_pan": return _seated(1, "west_pan")
		"tuning_pan": return near_device(0, "raise_athena")
	return true

func _step_shutter(id: String) -> void:
	var s: Dictionary = shutters[id]
	var holding: bool = devices[s.pad].enabled and near_device(1, s.pad) and not players[1].form
	if holding:
		_finish(s.reached)
	var d: Dictionary = decks[id]
	var a = players[0]
	# Leave the shutter open while Luna is underneath, even if Athena moves.
	var occupied: bool = absf(a.position.x - d.x - d.w * 0.5) < 31.0 and a.position.y > d.y + 15.0 and a.respawn <= 0.0
	var open: bool = holding or occupied or s.latch in flags
	if d.enabled == open:
		_enable(id, not open)
	devices[s.pad].on = holding or s.latch in flags

func _seated(i: int, id: String) -> bool:
	var d: Dictionary = decks[id]
	return aboard(i, id) and players[i].position.x > d.x + 16.0 and players[i].position.x < d.x + d.w - 16.0

func _step_carrier(id: String, dt: float) -> void:
	var ride: Dictionary = motion[id]
	if ride.phase == "parked" or not is_instance_valid(decks[id].body):
		return
	var braced_pan := stage == 34 and not previous_journey and id in ["east_pan", "tuning_pan"]
	if ride.phase == "dock":
		if ride.needs not in flags or (braced_pan and not brace_ready(id)):
			return
		for i in ride.seats:
			if not _seated(i, id) and not (not ride.landing.is_empty() and aboard(i, ride.landing)):
				return
		ride.phase = "transit"
		ride.unattended = 0.0
		audio.cue("lift")
		_event(id + "_moving", ride.actor)
	if ride.phase == "transit" or ride.phase == "return":
		if braced_pan and ride.phase == "transit":
			var rider: int = ride.seats[0]
			var present := _seated(rider, id) or aboard(rider, ride.landing)
			ride.unattended = 0.0 if present else ride.unattended + dt
			if ride.unattended > 1.15 or players[rider].respawn > 0.0:
				ride.phase = "return"
			elif not brace_ready(id) and not aboard(rider, ride.landing):
				return
		var direction := 1.0 if ride.phase == "transit" else -1.0
		var span: float = ride.from.distance_to(ride.to)
		ride.t = clampf(ride.t + direction * dt * ride.speed / span, 0.0, 1.0)
		var at: Vector2 = ride.from.lerp(ride.to, smoothstep(0.0, 1.0, ride.t))
		_move(id, at.x, at.y)
		if ride.t >= 1.0:
			ride.phase = "arrival"
			if braced_pan:
				ride.unattended = 0.0
		elif ride.t <= 0.0:
			ride.phase = "dock"
		return
	if ride.landing.is_empty():
		ride.phase = "parked"
		flags[ride.parked] = true
		return
	var landed := true
	var recovering := false
	var boarded := false
	for i in ride.seats:
		landed = landed and aboard(i, ride.landing)
		recovering = recovering or players[i].respawn > 0.0
		boarded = boarded or _seated(i, id)
	ride.unattended = 0.0 if boarded else ride.unattended + dt
	if landed:
		ride.phase = "parked"
		_finish(ride.parked)
		if id == "twin_car":
			_finish("choir_athena")
		elif id == "scope_ferry":
			_finish("heard_luna")
	elif recovering or ride.unattended > 1.15:
		ride.phase = "return"

func _standing(i: int, path: Array) -> String:
	var support = players[i].surface
	for id in path:
		if support == decks[id].body and aboard(i, id):
			return id
	for id in path:
		if aboard(i, id):
			return id
	return ""

func _advance_player(i: int, action: Dictionary, dt: float) -> void:
	var a = players[i]
	if a.respawn > 0.0:
		a.respawn -= dt
		if a.respawn <= 0.0:
			a.spawn(checkpoints[i])
			art.burst(checkpoints[i], Color("8afcfe"), 16)
			_event("respawn", i)
		return
	super._advance_player(i, action, dt)
	if a.respawn > 0.0:
		return
	if a.position.y > _fall_y(i) or _scan_hit(i):
		attempts += 1
		audio.cue("fall")
		_event("fall", i)
		a.respawn = 0.36
		a.visible = false
		a.grounded = false
		ai_memory[i].clear()
		_say(1 - i, "大丈夫。先に進んだところで待ってる。", 1.7)
		return
	var id := _standing(i, decks.keys())
	if id.is_empty() or motion.has(id) or (stage == 33 and i == 0 and a.form):
		return
	var d: Dictionary = decks[id]
	if d.style in ["wall", "pipe"] and a.position.y >= 640.0:
		return
	var x := clampf(a.position.x, d.x + 26.0, d.x + d.w - 26.0)
	if stage != 35 or not _in_scan_lane(i, x, a.position.y):
		checkpoints[i] = Vector2(x, d.y - 4.0)

func _fall_y(i: int) -> float:
	# Once a rider has left a lower path, keep their recovery on a reachable deck.
	match stage:
		32:
			if i == 1 or "reunited" in flags:
				return 586.0
		33:
			if i == 1 or "roof_landing" in flags:
				return 658.0
		34:
			if "choir_landing" in flags:
				return 415.0
			if (i == 1 and "return_weight" not in flags) or (i == 0 and "pan_landing" in flags):
				return 678.0
		35:
			if i == 1 or "mirror_landing" in flags:
				return 560.0
	return 871.0

func scan_active(i: int) -> bool:
	if stage != 35 or "shade_top" in flags:
		return false
	if i == 1:
		return true
	if previous_journey:
		return "shade_low" not in flags
	return not ground_cover_held()

func ground_cover_held() -> bool:
	return "shade_low" in flags and near_device(1, "shade_low") and not players[1].form

func scan_phase(i := 0) -> float:
	if not previous_journey and i == 0 and "shade_low" in flags:
		return fposmod(elapsed - ground_cover_at, 5.8)
	return fposmod(elapsed, 5.8)

func scan_x(i: int) -> float:
	var u := smoothstep(0.9, 3.5, scan_phase(i))
	return lerpf(418.0, 861.0, u) if i == 0 else lerpf(1043.0, 426.0, u)

func _in_scan_lane(i: int, x: float, y: float) -> bool:
	return scan_active(i) and (x > 387.0 and x < 892.0 and y > 568.0 if i == 0 else x > 408.0 and x < 1062.0 and y < 542.0)

func _scan_hit(i: int) -> bool:
	var a = players[i]
	if scan_phase(i) < 0.90 or scan_phase(i) > 3.52 or not _in_scan_lane(i, a.position.x, a.position.y):
		return false
	var shelters := [542.0, 772.0] if i == 0 else [581.0, 883.0]
	for x in shelters:
		if absf(a.position.x - x) < 39.0:
			return false
	return absf(a.position.x - scan_x(i)) < 24.0

func reply_phase() -> float:
	return fposmod(elapsed - reply_at, REPLY_PERIOD)

func reply_open() -> bool:
	var clock := reply_phase()
	return clock >= REPLY_OPEN and clock < REPLY_CLOSE

func objective() -> String:
	if "unlock" in flags:
		return "二人で出口に合流しよう"
	if not previous_journey:
		match stage:
			34:
				if "pan_landing" not in flags:
					return "二つの皿で中央の整備床へ"
				if "bridge_landing" not in flags:
					return "支え役を交代し、上の橋へ"
				if "return_weight" not in flags:
					return "橋の上で帰りの皿を探そう"
				if "tune_receiver" not in flags:
					return "右下の受信機で合流しよう"
				return "二人の音を上の出口へ"
			35:
				if "shade_top" not in flags:
					return "走査をそらして遮蔽台へ"
				if "tilt_mirror" not in flags:
					return "西の反射鏡で光の向きを変えよう"
				if "focus_ready" not in flags:
					return "返した光でATLASに呼びかけよう"
				if "heard_atlas" not in flags:
					return "観測台でATLASの光に応えよう"
				return "返事のゴンドラで瞳のそばへ"
	for id in jobs:
		if _available(id) and jobs[id].kind != "pad":
			return jobs[id].label
	return TITLES[stage - 32]

func journey_hint() -> String:
	if "unlock" in flags:
		return "光る出口で二人そろうと先へ進めるよ。"
	if stage == 34 and not previous_journey:
		if "pan_landing" not in flags:
			return "アテナは左上の皿に乗り、ルナが下の皿から中央に着くまで支えよう。"
		if "bridge_landing" not in flags:
			return "ルナは中央の調律器を操作し、その場で踏み台を押さえる。アテナは右の皿に乗って上の橋へ。"
	if stage == 35 and not previous_journey:
		if "shade_top" not in flags:
			return "アテナは右上の青い端末を操作してその場を守る。ルナは右下の黄色い端末を操作し、走査を止めよう。"
		if "observatory_pair" in flags and "heard_atlas" not in flags:
			return "観測台の受光器が開いたら操作。左のルナでATLASの光を受け、右のアテナで届いた光を返そう。"
	if stage == 33:
		for id in shutters:
			var s: Dictionary = shutters[id]
			if s.reached in flags and s.latch not in flags:
				return "アテナは屋根の踏み板を押さえたまま、ルナは月で隔壁の奥の留め具へ。"
	if stage == 35 and ("shade_low" not in flags or "shade_top" not in flags):
		return "照準は薄く光ってから動くよ。途中の遮蔽屋根に入るか、相棒に走査をそらしてもらおう。"
	for id in jobs:
		if _available(id) and jobs[id].kind != "pad":
			return jobs[id].label + "。"
	return objective() + "。"

func _target(i: int) -> String:
	if "unlock" in flags:
		return "" if at_exit(players[i]) else "exit"
	for id in orders[i]:
		if jobs[id].kind != "pad" and _available(id):
			return id
	return ""

func journey_options(i: int) -> Array[Dictionary]:
	var target := _target(i)
	if cleared or players[i].respawn > 0.0 or target.is_empty():
		return []
	return [{"target":target, "label":("反対側から出口に合流" if target == "exit" else jobs[target].label)}]

func journey_step(i: int, job: Dictionary) -> Dictionary:
	var id: String = job.get("target", "")
	if players[i].respawn > 0.0:
		return Walk.STILL
	if id == "exit":
		return {"finished":true} if at_exit(players[i]) else _go_exit(i)
	if id not in jobs or jobs[id].who != i:
		return {"error":"target_unknown"}
	if id in flags:
		return {"finished":true}
	if not _available(id):
		return {"error":"route_closed"}
	var j: Dictionary = jobs[id]
	if stage == 33 and i == 0:
		if id in ["drain_seal", "return_seal", "drain_pump"]:
			return _crawl(i, id)
		if id == "roof_landing":
			return _service(i)
	if stage == 33 and id == "vent_air":
		return _fly_to(i, Vector2(j.x, decks.vent.y), true)
	if stage == 33 and id == "roof_winch" and aboard(i, "vent"):
		ai_memory[i].air_target = 561.0
		return Walk._go(players[i], 561.0)
	if stage == 34 and id in ["choir_landing", "choir_athena"]:
		return _choir(i)
	if stage == 34 and id == "return_weight":
		return _fly_to(i, Vector2(j.x, decks.high_spur.y), true)
	if stage == 34 and id == "athena_drop":
		return _drop_from_bridge(i)
	if stage == 35 and id == "east_receiver" and "shade_top" not in flags:
		return Walk.STILL
	if stage == 35 and not previous_journey and id == "shade_top" and scan_active(0):
		var x: float = players[0].position.x
		if x <= 400.0:
			return Walk._go(players[0], 371.0)
		if x < 880.0:
			return Walk._go(players[0], 542.0 if x < 657.0 else 772.0)
	if id.begins_with("reply_"):
		return _travel(i, routes.scope, j.deck, j.x, reply_open())
	if stage == 35 and id in ["heard_landing", "heard_luna"] and motion.scope_ferry.phase in ["dock", "transit"]:
		var ferry: Dictionary = decks.scope_ferry
		return Walk._go(players[i], ferry.x + ferry.w * (0.33 if i == 0 else 0.70), false, false, players[i].form)
	return _travel(i, routes[j.path], j.deck, j.x, devices.has(id) and j.kind != "pad")

func _guide(i: int, _snapshot: Dictionary) -> Dictionary:
	if players[i].respawn > 0.0 or elapsed < 0.40:
		return Walk.STILL
	var target := _target(i)
	if not target.is_empty():
		var step := journey_step(i, {"target":target})
		if not step.has("finished") and not step.has("error"):
			return step
	if stage == 33 and i == 1:
		for id in shutters:
			var s: Dictionary = shutters[id]
			if s.reached in flags and s.latch not in flags:
				var d: Dictionary = devices[s.pad]
				return _travel(i, routes.roof, jobs[s.pad].deck, d.x, false)
	if not previous_journey:
		if stage == 34:
			if i == 1 and "counterweight" in flags and "pan_landing" not in flags:
				return Walk._go(players[1], 383.0, false, false, players[1].form)
			if i == 0 and "raise_athena" in flags and "bridge_landing" not in flags:
				return _travel(i, routes.left, "mid_floor", devices.raise_athena.x)
		if stage == 35 and i == 1:
			if "shade_low" in flags and "shade_top" not in flags:
				return _travel(i, routes.scaffold, "east_crow", devices.shade_low.x)
			if "follow_atlas" in flags and "reply_luna" not in flags:
				return Walk._go(players[1], devices.reply_athena.x, false, false, players[1].form)
	return Walk.STILL

func _go_exit(i: int) -> Dictionary:
	var x: float = exit.x + (-34 if i == 0 else 34)
	match stage:
		32:
			return _travel(i, routes.bank if i == 0 else routes.pier, "summit", x)
		33:
			return _travel(i, routes.service if i == 0 else routes.roof, "roof", x)
		34:
			return _travel(i, routes.choir, "choir", x)
		35:
			return _travel(i, routes.hearing, "hearing", x)
	return Walk.STILL

func _choir(i: int) -> Dictionary:
	var size: float = decks.twin_car.w
	var seat: float = decks.twin_car.x + size * (0.60 if i == 0 else 0.80)
	if motion.twin_car.phase in ["dock", "transit", "return"] and not aboard(i, "choir"):
		return Walk._go(players[i], seat, false, false, players[i].form)
	return _travel(i, routes.choir, "choir", 842.0 if i == 0 else 876.0)

func _crawl(i: int, id: String) -> Dictionary:
	var a = players[i]
	var x: float = a.position.x
	var dest: float = devices[id].x
	# Use the lower profile until Luna has fully cleared the final pipe.
	var under := x > 213.0 and x < 1190.0
	var transform: bool = (under or id != "drain_pump") != a.form
	return Walk._go(a, dest, false, a.form == (id != "drain_pump"), transform)

func _service(i: int) -> Dictionary:
	var a = players[i]
	var lift_: Dictionary = decks.service
	if aboard(i, "inspect") or aboard(i, "service"):
		return Walk._go(a, 744.0, false, false, a.form)
	var x: float = a.position.x
	if lift_.y < 720.0:
		return Walk._go(a, 836.0 if x > 744.0 else 654.0, false, false, not a.form and x > 814.0 and x < 1200.0)
	var clear_pipe := x > 823.0 and x < 1200.0
	return Walk._go(a, 743.0, false, false, clear_pipe != a.form)

func _fly_to(i: int, target: Vector2, use := false) -> Dictionary:
	var a = players[i]
	if a.grounded and absf(a.position.y - target.y) < 9.0:
		return Walk._go(a, target.x, false, use and not a.form, a.form)
	var vertical := -1.0 if a.position.y > target.y - 23.0 else 0.0
	if a.position.y < target.y and absf(a.position.x - target.x) < 13.0:
		vertical = 0.68
	return Walk._go(a, target.x, false, false, not a.form, vertical)

func _drop_from_bridge(i: int) -> Dictionary:
	var a = players[i]
	if aboard(i, "receiver"):
		return Walk._go(a, 1543.0, false, false, a.form)
	var x := 1431.0 if a.position.y < 400.0 else 1518.0
	return Walk._go(a, x, false, false, a.form)

func _travel(i: int, path: Array, goal: String, target: float, use := false) -> Dictionary:
	var a = players[i]
	if not a.grounded:
		return Walk._go(a, ai_memory[i].get("air_target", a.position.x), false, false, a.form)
	var here := _standing(i, path)
	if here == goal:
		return Walk._go(a, target, false, use and not a.form, a.form)
	if here.is_empty():
		return _find_route(i, path, goal, target)
	var at := path.find(here)
	var goal_index := path.find(goal)
	var next: String = path[at + (1 if goal_index > at else -1)]
	var d: Dictionary = decks[here]
	var b: Dictionary = decks[next]
	if motion.has(here) and motion[here].phase in ["transit", "return"]:
		return Walk._go(a, d.x + d.w * 0.5)
	var right: bool = b.x + b.w * 0.5 > d.x + d.w * 0.5
	if motion.has(next) and motion[next].phase not in ["dock", "parked"]:
		return Walk._go(a, d.x + d.w * (0.74 if right else 0.26))
	if not b.enabled or b.y < d.y - 103.0:
		if i == 1 and b.enabled and not motion.has(next):
			return _fly_to(i, Vector2(b.x + b.w * 0.5, b.y))
		return Walk._go(a, d.x + d.w * (0.72 if right else 0.28))
	var gap: float = b.x - d.x - d.w if right else d.x - b.x - b.w
	var launch: float = d.x + d.w - 31.0 if right else d.x + 31.0
	var land: float = b.x + minf(b.w * 0.5, 53.0) if right else b.x + b.w - minf(b.w * 0.5, 53.0)
	if gap < -26.0 and b.y < d.y - 12.0:
		land = b.x + b.w * 0.5
		launch = land - 38.0 if a.position.x < land else land + 38.0
		right = a.position.x < land
	if motion.has(next):
		land = b.x + b.w * 0.5
	var jump: bool = gap > 13.0 or (gap >= 0.0 and b.y > d.y + 20.0) or b.y < d.y - 12.0
	if jump and (a.position.x < launch if right else a.position.x > launch):
		# Carry full running speed into the jump.
		return Walk._go(a, launch + (20.0 if right else -20.0))
	ai_memory[i].air_target = land
	return Walk._go(a, land, jump)

func _find_route(i: int, path: Array, goal: String, target: float) -> Dictionary:
	var a = players[i]
	if stage == 34 and i == 1:
		if goal == "west_pan":
			return Walk._go(a, target)
		if aboard(i, "west_pan"):
			if motion.west_pan.phase != "parked":
				return Walk._go(a, 380.0)
			return Walk._go(a, 478.0)
		if a.position.y > 550.0:
			return _fly_to(i, Vector2(727, 465))
	var closest := ""
	var distance := INF
	for id in path:
		var d: Dictionary = decks[id]
		if not d.enabled or motion.has(id) or d.y < a.position.y - 103.0:
			continue
		var score := Vector2(d.x + d.w * 0.5, d.y).distance_squared_to(a.position)
		if score < distance:
			closest = id
			distance = score
	if closest.is_empty():
		return Walk.STILL
	var d: Dictionary = decks[closest]
	var x: float = d.x + d.w * 0.5
	var jump: bool = d.y < a.position.y - 12.0 and absf(a.position.x - x) < 155.0
	ai_memory[i].air_target = x
	return Walk._go(a, x, jump, false, a.form)

func read_state() -> Dictionary:
	var state := super.read_state()
	state.checkpoints = checkpoints.duplicate()
	state.moving_floors = {}
	for id in motion:
		state.moving_floors[id] = motion[id].phase
	return state



