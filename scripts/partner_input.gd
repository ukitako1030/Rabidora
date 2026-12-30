extends RefCounted

# Horizontal movement, jump, interaction, transformation, and vertical movement.
const KEYS := [
	[[KEY_A], [KEY_D], [KEY_W], [KEY_E], [KEY_Q], [KEY_W], [KEY_S]],
	[[KEY_LEFT], [KEY_RIGHT], [KEY_UP], [KEY_ENTER, KEY_KP_ENTER],
		[KEY_SHIFT, KEY_SLASH], [KEY_UP], [KEY_DOWN]]
]
const ACTIONS := [
	["lun_l", "lun_r", "lun_jump", "lun_use", "lun_form", "lun_up", "lun_down"],
	["ath_l", "ath_r", "ath_jump", "ath_use", "ath_form", "ath_up", "ath_down"],
]
const PADS := [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_A,
	JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN]
const NOTHING := {"axis": 0.0, "jump": false, "use": false, "form": false, "vertical": 0.0}

static func bind(only_athena := false) -> void:
	var devices := Input.get_connected_joypads()
	for i in 2:
		var slot := 0 if only_athena and i == 1 else i
		for j in ACTIONS[i].size():
			var key: String = ACTIONS[i][j]
			if InputMap.has_action(key):
				InputMap.action_erase_events(key)
			else:
				InputMap.add_action(key, 0.30)
			for code in KEYS[i][j]:
				var event := InputEventKey.new()
				event.physical_keycode = code
				if code == KEY_SHIFT:
					event.location = KEY_LOCATION_RIGHT
				InputMap.action_add_event(key, event)
			if devices.size() <= slot or (only_athena and i == 0):
				continue
			var pad := InputEventJoypadButton.new()
			pad.device = devices[slot]
			pad.button_index = PADS[j]
			InputMap.action_add_event(key, pad)
			if j < 2 or j >= 5:
				var stick := InputEventJoypadMotion.new()
				stick.device = devices[slot]
				stick.axis = JOY_AXIS_LEFT_X if j < 2 else JOY_AXIS_LEFT_Y
				stick.axis_value = -1.0 if j == 0 or j == 5 else 1.0
				InputMap.action_add_event(key, stick)

static func local(i: int) -> Dictionary:
	var actions: Array = ACTIONS[i]
	return {"axis": Input.get_axis(actions[0], actions[1]),
		"jump": Input.is_action_just_pressed(actions[2]),
		"use": Input.is_action_just_pressed(actions[3]),
		"form": Input.is_action_just_pressed(actions[4]),
		"vertical": Input.get_axis(actions[5], actions[6])}

# Stage-specific demo partner. No network, LLM, privileged movement or state writes.
static func guide(i: int, scene: Dictionary) -> Dictionary:
	var actor: Dictionary = scene.players[i]
	var x: float = actor.x
	var y: float = actor.y
	var target := x
	var jump := false
	var use := false
	var ready: bool = scene.since_change > 0.68 and actor.grounded
	if scene.elapsed < 1.1 or actor.recovering:
		return NOTHING
	if not scene.latched:
		if i == 0:
			if not scene.channel:
				target = 308.0
				use = absf(x - target) < 8 and ready
		elif scene.bridge > 0.99:
			target = 1088.0
			# Vault past Luna instead of briefly hiding her at the socket.
			jump = actor.grounded and x > 200 and x < 230 and scene.players[0].x > x + 42
			use = absf(x - target) < 12 and ready and absf(actor.vx) < 5
		elif x < 390:
			target = 198.0
	elif not scene.elevator_power or not scene.luna_across:
		target = 1001.0 if i == 0 else 1088.0
		if i == 0 and x < 960 and scene.bridge < 0.99:
			target = minf(x, 306.0)
		if i == 1 and absf(x - target) < 18 and ready and scene.arrival_delay == 0:
			use = scene.elevator_power if not scene.luna_across else not scene.elevator_power
	elif actor.at_top or (actor.riding and scene.lift_y < 288) or (x > 1345 and y < 329):
		target = 1505.0 if i == 0 else 1572.0
	else:
		target = 1246.0 if i == 0 else 1320.0
		if i == 0 and scene.since_change < 0.5 and x < 1140:
			target = x
		if not actor.riding and actor.grounded and y > 612 and x > 1170:
			jump = scene.lift_y > 595
	var distance := target - x
	var axis := clampf(distance / 16.0, -1.0, 1.0) if absf(distance) > 3.0 else 0.0
	return {"axis": axis, "jump": jump, "use": use, "form": false, "vertical": 0.0}
