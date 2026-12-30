extends "res://scripts/chamber.gd"

const Guide := preload("res://scripts/foundry/foundry_guide.gd")
const INTAKE := 23
const PRESS := 24
const INSULATION := 25
const CORE := 26
const PRESS_LOW := 620.0
const PRESS_HIGH := 395.0
const CRUMBLE_WARNING := 1.15
const CRUMBLE_RESET := 1.75
const TILES := ["slag_0", "slag_1", "slag_2"]
const VENTS := ["vent_west", "vent_east"]
const STATIONS := ["solar", "lunar"]
const STEAM_WARN := 1.35
const STEAM_FIRE := 0.65
const STEAM_HALF := 64.0
const STEAM_TOP := 512.0
const CORE_BEACON := Vector2(836, 330)

var signal_seed := 0
var checkpoints := []
var belt_speed := -331.0
var belt_offset := 0.0
var press_motion := "unpowered"
var tiles := {}
var steam := []
var steam_due := 0.25
var steam_cycle := 0
var phase := "work"
var link_fill := 0.0
var link_age := -1.0

func _build_bodies() -> void:
	starts = [Vector2(127, 675), Vector2(232, 675)]
	exit = Vector2(1530, 678)
	match stage:
		INTAKE:
			_floor("west_dock", -16, 474, 678)
			_floor("belt", 474, 1122, 678, "belt", 68.0)
			_floor("east_dock", 1122, 1690, 678)
			_device("belt_power", "power", 294, 678, 0)
			_device("belt_lock", "hack", 1260, 678, 1)
			signal_point = Vector2(818, 539)
		PRESS:
			starts = [Vector2(136, 679), Vector2(234, 679)]
			_floor("service_floor", -16, 1688, 682)
			_floor("intake", 334, 636, 511, "pipe", 122.0)
			_floor("press", 755, 1018, PRESS_LOW, "piston", 38.0)
			_floor("upper_dock", 1018, 1384, PRESS_HIGH, "step")
			_device("intake", "mini", 484, 682, 0)
			_device("press_lock", "hack", 1256, PRESS_HIGH, 1)
			exit.y = 682
			signal_point = Vector2(916, 266)
		INSULATION:
			starts = [Vector2(127, 647), Vector2(232, 647)]
			_floor("west_dock", -16, 490, 650)
			_floor(TILES[0], 490, 628, 650, "crumble", 37.0)
			_floor(TILES[1], 687, 826, 642, "crumble", 37.0)
			_floor(TILES[2], 887, 1027, 650, "crumble", 37.0)
			_floor("east_dock", 1132, 1690, 650)
			_bridge_slot(476, 1140, 650)
			_device("bridge_lock", "hack", 1262, 650, 1)
			_device("coolant", "power", 1406, 650, 0)
			exit.y = 650
			signal_point = Vector2(820, 490)
		CORE:
			starts = [Vector2(742, 679), Vector2(930, 679)]
			_floor("reactor_floor", -16, 1688, 682)
			_device(VENTS[0], "power", 302, 682, 0)
			_device(VENTS[1], "hack", 1370, 682, 1)
			_device(STATIONS[0], "power", 722, 682, 0)
			_device(STATIONS[1], "hack", 950, 682, 1)
			for station in STATIONS:
				devices[station].enabled = false
			exit.y = 682
			signal_point = Vector2(836, 555)
	_device("exit", "goal", exit.x, exit.y)

func reset_level(with_sound := true) -> void:
	if signal_seed == 0:
		signal_seed = randi_range(1, 2147483646)
	belt_speed = -331.0
	belt_offset = 0.0
	press_motion = "unpowered"
	tiles.clear()
	if stage == INSULATION:
		for id in TILES:
			tiles[id] = {"phase":"solid", "left":0.0}
	steam.clear()
	steam_due = 0.25
	steam_cycle = 0
	phase = "work"
	link_fill = 0.0
	link_age = -1.0
	super.reset_level(with_sound)
	checkpoints = starts.duplicate()

func can_change(i: int) -> bool:
	return (stage == PRESS and i == 0) or (stage == INSULATION and i == 1)

func near_device(i: int, id: String) -> bool:
	return devices.has(id) and devices[id].get("enabled", true) and devices[id].who in [-1, i] and super.near_device(i, id)

func _use(i: int) -> void:
	if cooldown[i] > 0.0 or "unlock" in flags:
		return
	for panel in devices.values():
		if panel.kind == "goal" or panel.on or not near_device(i, panel.id):
			continue
		var actor = players[i]
		if actor.form != (panel.kind == "mini"):
			hud.notify("月に変身して点検口へ" if panel.kind == "mini" else "元の姿で装置を操作")
			return
		if panel.id == "belt_lock" and "belt_power" not in flags:
			hud.notify("ルナが搬送ベルトに送電")
			return
		if panel.id == "coolant" and "bridge_lock" not in flags:
			hud.notify("アテナが先に補助橋を起動")
			return
		cooldown[i] = 0.28
		actor.facing = 1 if actor.position.x < panel.x else -1
		actor.velocity.x = 0.0
		var cue: String = panel.kind if panel.kind in ["hack", "power"] else "switch"
		match panel.id:
			"belt_power":
				_mark(panel.id, i, "右向きになった！　アテナ、向こうの制御盤をお願い！", cue)
			"belt_lock":
				_mark(panel.id, i, "直ったよ！　ベルトに乗ってこっちに来て。", cue)
				_unlock()
			"intake":
				_mark(panel.id, i, "空気が入ったよ。アテナ、ピストンに乗って！", cue)
			"press_lock":
				_mark(panel.id, i, "上で固定したよ。下の出口へ向かおう！", cue)
				_unlock()
			"bridge_lock":
				_mark(panel.id, i, "補助橋を出すね。青い線が端まで伸びたら渡って！", cue)
			"coolant":
				_mark(panel.id, i, "冷却水が流れた！　この先が炉心だね。", cue)
				_unlock()
			"vent_west", "vent_east":
				_mark(panel.id, i, "片側の排気口が開いた！", cue)
				for hazard in steam.duplicate():
					if VENTS[hazard.side] == panel.id:
						steam.erase(hazard)
				if "vent_west" in flags and "vent_east" in flags:
					phase = "purge"
					for side in 2:
						steam.append({"side":side, "x":jet_x(side, 1), "left":STEAM_WARN})
					_event("purge_warning")
					audio.cue("warning")
					_say(i, "両方開いた！　最後の蒸気が抜けるまで待とう。", 2.1)
			"solar", "lunar":
				_mark(panel.id, i, "", cue)
		return
	hud.notify(objective())

func _machine_step(dt: float) -> void:
	match stage:
		INTAKE:
			var propulsion := 94.0 if "belt_lock" in flags else 148.0
			belt_speed = move_toward(belt_speed, propulsion if "belt_power" in flags else -331.0, dt * 1190.0)
			belt_offset = fposmod(belt_offset + belt_speed * dt, 42.0)
			_checkpoint_far(1194, 678)
		PRESS:
			_step_press(dt)
		INSULATION:
			_step_insulation(dt)
		CORE:
			_step_core(dt)
	if "unlock" in flags:
		phase = "exit"
		door = move_toward(door, 1.0, dt * 2.25)

func _checkpoint_far(west: float, height: float) -> void:
	for i in 2:
		var actor = players[i]
		if actor.respawn <= 0.0 and actor.grounded and actor.position.x >= west:
			checkpoints[i] = Vector2(west + i * 64.0, height - 3.0)

func _step_press(dt: float) -> void:
	if "intake" not in flags:
		return
	_vertical("intake", 470.0, 96.0, dt)
	var press_y: float = decks.press.y
	if "press_lock" in flags:
		press_motion = "latched"
		_vertical("press", PRESS_HIGH, 157.0, dt)
		return
	var athena = players[1]
	if aboard(1, "press") and press_y >= PRESS_LOW - 2.0:
		if press_motion != "rising":
			_event("press_raise", 1)
			audio.cue("lift")
		press_motion = "rising"
	elif not aboard(1, "press") and (athena.position.y > press_y + 65 or athena.respawn > 0):
		press_motion = "boarding"
	if press_motion in ["rising", "raised"]:
		_vertical("press", PRESS_HIGH, 157.0, dt)
		if decks.press.y <= PRESS_HIGH and press_motion != "raised":
			press_motion = "raised"
			_event("press_raised")
	else:
		press_motion = "boarding"
		_vertical("press", PRESS_LOW, 181.0, dt)

func _step_insulation(dt: float) -> void:
	for id in TILES:
		var tile: Dictionary = tiles[id]
		# The deployed span takes over and permanently supports the crumbling path.
		if extension >= 0.99:
			if tile.phase != "covered":
				tile.phase = "covered"
				tile.left = 0.0
				_enable(id, false)
			continue
		match tile.phase:
			"solid":
				if aboard(0, id) or aboard(1, id):
					tile.phase = "warning"
					tile.left = CRUMBLE_WARNING
					_event("crack_" + id)
					audio.cue("warning")
			"warning":
				tile.left = maxf(0, tile.left - dt)
				if tile.left <= 0.0:
					tile.phase = "broken"
					tile.left = CRUMBLE_RESET
					_enable(id, false)
					_event("break_" + id)
					var d: Dictionary = decks[id]
					art.burst(Vector2(d.x + d.w * 0.5, d.y + 6), Color("ffb178"), 29)
			"broken":
				tile.left = maxf(0, tile.left - dt)
				if tile.left <= 0.0 and _tile_clear(id):
					_enable(id, true)
					tile.phase = "solid"
	if "bridge_lock" in flags and extension < 1.0:
		extension = move_toward(extension, 1.0, dt * 0.9)
		# Build from the control panel toward the starting side.
		# Warm-up is visual. Enabling the span only when complete avoids
		# intersecting a player already standing on a lower crumbling tile.
		if extension >= 1.0:
			_enable("span", true)
	_checkpoint_far(1176, 650)

func _tile_clear(id: String) -> bool:
	var d: Dictionary = decks[id]
	for actor in players:
		if actor.respawn <= 0 and actor.position.x > d.x - 18 and actor.position.x < d.x + d.w + 18 and absf(actor.position.y - d.y) < 80:
			return false
	return true

func jet_x(side: int, row: int) -> float:
	var west := 502.0 if row == 0 else 602.0
	return west if side == 0 else 1672.0 - west

func _step_core(dt: float) -> void:
	if not started or "unlock" in flags:
		return
	if link_age >= 0.0:
		link_age += dt
		if link_age >= 1.42:
			_unlock()
		return
	if phase == "sync":
		var paired := true
		for i in 2:
			var id: String = STATIONS[i]
			paired = paired and devices[id].on and near_device(i, id)
		link_fill = move_toward(link_fill, 1.0 if paired else 0.0, dt * (0.94 if paired else 1.55))
		if link_fill >= 1.0:
			link_age = 0.0
			phase = "cooling"
			_mark("pandora_link", 1, "二人で冷却水を炉心へ！", "link")
			effects.pandora_link(CORE_BEACON)
		return
	if phase == "work":
		steam_due -= dt
		if steam_due <= 0.0:
			var row := posmod(signal_seed + steam_cycle, 2)
			steam_cycle += 1
			for side in 2:
				if not devices[VENTS[side]].on:
					steam.append({"side":side, "x":jet_x(side, row), "left":STEAM_WARN})
			steam_due = STEAM_WARN + STEAM_FIRE + 2.8
			_event("steam_warning")
			audio.cue("warning")
	var firing := false
	for hazard in steam.duplicate():
		var was_warning: bool = hazard.left > 0.0
		hazard.left -= dt
		firing = firing or (was_warning and hazard.left <= 0.0)
		if hazard.left <= -STEAM_FIRE:
			steam.erase(hazard)
	if firing:
		_event("steam_fire")
		audio.cue("ray")
	if phase == "purge" and steam.is_empty():
		phase = "sync"
		for station in STATIONS:
			devices[station].enabled = true
		_say(1, "圧力が下がった！　中央の二つの装置で同期しよう。", 2.6)

func _advance_player(id: int, action: Dictionary, dt: float) -> void:
	var actor = players[id]
	var original: Vector2 = starts[id]
	if actor.respawn > 0.0:
		starts[id] = checkpoints[id]
	super._advance_player(id, action, dt)
	starts[id] = original
	if actor.respawn > 0.0:
		return
	if stage == INTAKE and aboard(id, "belt") and actor.position.x > decks.belt.x and actor.position.x < decks.belt.x + decks.belt.w:
		actor.move_and_collide(Vector2(belt_speed * dt, 0.0))
	if stage == CORE:
		for hazard in steam:
			if hazard.left <= 0.0 and actor.position.y > STEAM_TOP and absf(actor.position.x - hazard.x) < STEAM_HALF:
				_steam_hit(id)
				break

func _steam_hit(id: int) -> void:
	var actor = players[id]
	attempts += 1
	actor.respawn = 0.52
	actor.visible = false
	actor.grounded = false
	_event("steam_hit", id)
	audio.cue("fall")
	art.burst(actor.position - Vector2(0, 30), Color("ffc4a4"), 24)
	_say(1 - id, "排気口は開いたままだよ。蒸気が引くのを待とう。", 1.8)

func _guide(i: int, _snapshot: Dictionary) -> Dictionary:
	return Guide.decide(self, i)

func drive_target(i: int, target: String) -> Dictionary:
	return Guide.drive(self, i, target)

func objective() -> String:
	if "unlock" in flags:
		return "二人で光る出口に入ろう"
	match stage:
		INTAKE:
			return "アテナが右の制御盤でベルトを固定" if "belt_power" in flags else "ルナが黄色い電源に送電し、ベルトを右向きにする"
		PRESS:
			if "intake" not in flags: return "ルナが月になり、点検口の奥のバルブを開く"
			if press_motion in ["rising", "raised"]: return "アテナが上の制御盤でピストンを固定"
			return "アテナが中央のピストンに跳び乗る"
		INSULATION:
			if "bridge_lock" not in flags: return "アテナがフクロウで崩落床を越え、右で補助橋を起動"
			if extension < 1.0: return "補助橋が組み上がるまで待とう"
			return "ルナも橋を渡り、黄色い電源で冷却水を流す"
		CORE:
			if phase == "cooling": return "二人の力で炉心を冷却中"
			if phase == "sync": return "中央の装置を一人一台起動し、その場に立って同期する"
			if phase == "purge": return "排気口が開いた。最後の蒸気が抜けるまで待とう"
			if not steam.is_empty(): return "点滅する噴出口から離れ、蒸気が引くのを待とう"
			return "ルナが左、アテナが右の排気口を開く"
	return ""

func read_state() -> Dictionary:
	var state := super.read_state()
	var hazards := []
	for jet in steam:
		hazards.append({"type":"steam", "side":jet.side, "x":[jet.x], "half_width":STEAM_HALF,
			"top":STEAM_TOP, "active":jet.left <= 0.0, "time_to_fire":maxf(0, jet.left),
			"duration_left":STEAM_FIRE + minf(0, jet.left)})
	for id in tiles:
		if tiles[id].phase == "warning":
			var tile: Dictionary = decks[id]
			hazards.append({"type":"collapse", "platform":id, "x":[tile.x + tile.w * 0.5],
				"half_width":tile.w * 0.5, "active":false, "time_to_fall":tiles[id].left})
	if stage == INSULATION:
		for platform in state.platforms:
			if platform.id == "span" and not platform.enabled:
				platform.w = 0.0
	state.room = stage
	state.chapter = "foundry"
	state.hazards = hazards
	state.machinery = {"phase":phase, "belt_speed":belt_speed if stage == INTAKE else 0.0,
		"press_motion":press_motion if stage == PRESS else "", "press_y":decks.press.y if stage == PRESS else 0.0,
		"tiles":tiles.duplicate(true), "pressure":2 - int(devices[VENTS[0]].on) - int(devices[VENTS[1]].on) if stage == CORE else 0,
		"next_steam_warning":maxf(0.0, steam_due) if stage == CORE and phase == "work" else -1.0,
		"link":link_fill, "cooling":clampf(link_age / 1.42, 0.0, 1.0)}
	return state
