extends RefCounted

const COMMANDS := ["move_to", "jump_to", "fly_to", "interact", "hack", "discharge", "jump",
	"transform", "revert", "stop", "wait", "guide", "move_left", "move_right",
	"go_to", "hold_at", "use_device", "fly_up", "wait_until", "sequence", "task"]
const TARGETED := ["go_to", "hold_at", "use_device"]
const CONDITIONS := ["partner_crossed", "partner_at", "partner_done", "device_on"]
const MAX_STEPS := 4

static func clean(input: Variant, nested := false) -> Dictionary:
	if not input is Dictionary or not input.get("cmd") is String or input.cmd not in COMMANDS:
		return {}
	var cmd: String = input.cmd
	if nested and cmd in ["sequence", "guide", "stop"]:
		return {}
	var action := {"cmd": cmd}
	if cmd in ["move_to", "jump_to", "fly_to"]:
		if not _number(input.get("x"), 100000.0):
			return {}
		action.x = input.x
	if cmd == "fly_to":
		if not _number(input.get("y"), 100000.0):
			return {}
		action.y = input.y
	if input.has("seconds"):
		if not _number(input.seconds, 30.0) or input.seconds < 0:
			return {}
		action.seconds = input.seconds
	if cmd in TARGETED or cmd == "task":
		if not _identifier(input.get("target")):
			return {}
		action.target = input.target
		if input.has("target_type"):
			if input.target_type not in ["device", "platform"] or (cmd == "use_device" and input.target_type != "device"):
				return {}
			action.target_type = input.target_type
	if cmd == "use_device" and input.has("mode"):
		if input.mode not in ["activate", "toggle"]:
			return {}
		action.mode = input.mode
	if cmd == "fly_up" and input.has("height"):
		if not _number(input.height, 400.0) or input.height < 12:
			return {}
		action.height = input.height
	if cmd == "wait_until":
		var condition := _condition(input.get("condition"))
		if condition.is_empty():
			return {}
		action.condition = condition
	if cmd == "sequence":
		if not input.get("steps") is Array or input.steps.is_empty() or input.steps.size() > MAX_STEPS:
			return {}
		action.steps = []
		for index in input.steps.size():
			var step := clean(input.steps[index], true)
			if step.is_empty() or (step.cmd == "hold_at" and index < input.steps.size() - 1):
				return {}
			action.steps.append(step)
	return action

static func _condition(value: Variant) -> Dictionary:
	if not value is Dictionary or not value.get("kind") is String or value.kind not in CONDITIONS:
		return {}
	var condition := {"kind": value.kind}
	if value.kind in ["partner_at", "device_on"]:
		if not _identifier(value.get("target")):
			return {}
		condition.target = value.target
	if value.kind == "partner_crossed" and value.has("x"):
		if not _number(value.x, 1648.0) or value.x < 24 or value.get("direction", "right") not in ["left", "right"]:
			return {}
		condition.x = value.x
		condition.direction = value.get("direction", "right")
	if value.kind == "device_on" and value.has("on"):
		if not value.on is bool:
			return {}
		condition.on = value.on
	return condition

static func _identifier(value: Variant) -> bool:
	if not value is String or value.is_empty() or value.length() > 48:
		return false
	for character in value:
		if character not in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-.":
			return false
	return true

static func _number(value: Variant, limit: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and absf(float(value)) <= limit
