extends RefCounted

const Actor := preload("res://scripts/partner.gd")
const FRAME := 1.0 / 60.0
const BODY_RADIUS := 16.0
const SOLID_KINDS := ["wall", "pipe", "box"]

static func terrain(board: Dictionary) -> Dictionary:
	var lines: Array[Vector4] = []
	var solid: Array[Rect2] = []
	var hazards: Array[Rect2] = []
	for item in board.get("platforms", []):
		if not item.get("enabled", true) or item.w < 10:
			continue
		var right: float = item.x + item.w
		if item.has("slope"):
			var slope: Array = item.slope
			lines.append(Vector4(slope[0], slope[1], slope[2], slope[3]))
			if slope[0] > item.x:
				lines.append(Vector4(item.x, slope[1], slope[0], slope[1]))
			if right > slope[2]:
				lines.append(Vector4(slope[2], item.y, right, item.y))
		else:
			lines.append(Vector4(item.x, item.y, right, item.y))
		if item.get("kind") in SOLID_KINDS:
			solid.append(Rect2(item.x, item.y, item.w, item.get("h", 26.0)))
	for item in board.get("hazards", []):
		if item is Dictionary and item.has_all(["x", "y", "w", "h"]) and item.get("enabled", true):
			hazards.append(Rect2(item.x, item.y, item.w, item.h))
	return {"lines": lines, "solid": solid, "hazards": hazards}

static func supported_at(world: Dictionary, point: Vector2, tolerance := 7.0) -> bool:
	for line in world.lines:
		if point.x >= line.x - 2.0 and point.x <= line.z + 2.0 and absf(_height(line, point.x) - point.y) <= tolerance:
			return true
	return false

static func axis(dx: float) -> float:
	return clampf(dx / 19.0, -1, 1) if absf(dx) > 2.5 else 0.0

static func walk_ahead(world: Dictionary, start: Vector2, target: Vector2, height: float) -> bool:
	var x := move_toward(start.x, target.x, 20.0)
	for line in world.lines:
		if x >= line.x - 2.0 and x <= line.z + 2.0:
			if _can_walk(world, start, Vector2(x, _height(line, x)), height):
				return true
	return false

static func prepare_flight(world: Dictionary, start: Vector2, target: Vector2, seconds: float) -> Dictionary:
	var best := INF
	var launch := Vector2.ZERO
	for line in world.lines:
		var left := maxf(24, line.x + 12.0)
		var right := minf(1648, line.z - 12.0)
		if left > right:
			continue
		var candidates := [clampf(target.x, left, right), left, right]
		for obstacle in world.solid:
			candidates.append(clampf(obstacle.position.x - BODY_RADIUS - 5.0, left, right))
			candidates.append(clampf(obstacle.end.x + BODY_RADIUS + 5.0, left, right))
		for x in candidates:
			var point := Vector2(x, _height(line, x))
			var distance := start.distance_to(point)
			if distance < 12.0 or distance >= best or not _can_walk(world, start, point, 64.0):
				continue
			if not flight(world, point, target, seconds).is_empty():
				launch = point
				best = distance
	return {"at":launch, "jump":false} if is_finite(best) else {}

static func flight_stopover(world: Dictionary, start: Vector2, target: Vector2, seconds: float, can_walk := true) -> Dictionary:
	var best := INF
	var selected := {}
	for line in world.lines:
		var left := maxf(24, line.x + 21.0)
		var right := minf(1648, line.z - 21.0)
		if left > right:
			continue
		for x in [clampf(start.x, left, right), left, right]:
			var settle := Vector2(x, _height(line, x))
			var cost := start.distance_to(settle) + settle.distance_to(target)
			if cost >= best or settle.distance_to(start) < 35.0 or not _can_walk(world, settle, target, 64.0):
				continue
			var points := flight(world, start, settle, seconds)
			var approach := prepare_flight(world, start, settle, seconds) if points.is_empty() and can_walk else {}
			if not points.is_empty() or not approach.is_empty():
				selected = {"flight":points, "approach":approach}
				best = cost
	return selected

static func flight(world: Dictionary, start: Vector2, target: Vector2, seconds: float) -> Array[Vector2]:
	if not supported_at(world, target):
		return []
	var lift := maxf(110, minf(start.y, target.y) - 22)
	var from := Vector2(start.x, lift)
	var to := Vector2(target.x, lift)
	var travel := (absf(start.y - lift) + absf(target.y - lift)) / Actor.FLIGHT_SPEED + absf(target.x - start.x) / Actor.SPEED
	if travel + 0.45 > seconds:
		return []
	var points: Array[Vector2] = [from, to, target]
	var previous := start
	for point in points:
		var samples := maxi(1, ceili(previous.distance_to(point) / 8.0))
		for n in range(1, samples + 1):
			if not _clear(world, previous.lerp(point, float(n) / samples), 64.0):
				return []
		previous = point
	return points

static func route(world: Dictionary, start: Vector2, target: Vector2, height: float) -> Dictionary:
	if not supported_at(world, target):
		return {}
	if _can_walk(world, start, target, height):
		return {"at": target, "jump": false}
	if _can_jump(world, start, target, height):
		return {"at": target, "jump": true}
	var points: Array[Vector2] = [start, target]
	for line in world.lines:
		var left := maxf(24, line.x + 9.0)
		var right := minf(1648, line.z - 9.0)
		if left > right:
			continue
		var count := ceili((right - left) / 64.0)
		for n in count + 1:
			_add_point(points, line, lerpf(left, right, float(n) / maxi(1, count)))
		_add_point(points, line, clampf(target.x, left, right))
		_add_point(points, line, clampf(start.x, left, right))
	# A* operates on grounded points. Each edge is a feasible walk or one jump.
	var costs: Dictionary = {0: 0.0}
	var parents := {}
	var jumps := {}
	var open: Array[int] = [0]
	var closed := {}
	while not open.is_empty():
		var current: int = open[0]
		for candidate in open:
			if costs[candidate] + points[candidate].distance_to(target) < costs[current] + points[current].distance_to(target):
				current = candidate
		if current == 1:
			while parents[current] != 0:
				current = parents[current]
			return {"at": points[current], "jump": jumps[current]}
		open.erase(current)
		closed[current] = true
		for next in range(1, points.size()):
			if closed.has(next):
				continue
			var distance := points[current].distance_to(points[next])
			if distance > 235.0 or distance < 4.0:
				continue
			var cost: float = costs[current] + distance
			if cost >= costs.get(next, INF):
				continue
			var jump := not _can_walk(world, points[current], points[next], height)
			if jump:
				cost += 65.0
				if cost >= costs.get(next, INF) or not _can_jump(world, points[current], points[next], height):
					continue
			costs[next] = cost
			parents[next] = current
			jumps[next] = jump
			if next not in open:
				open.append(next)
	return {}

static func _add_point(points: Array[Vector2], line: Vector4, x: float) -> void:
	var point := Vector2(x, _height(line, x))
	for existing in points:
		if point.distance_to(existing) < 5.0:
			return
	points.append(point)

static func _height(line: Vector4, x: float) -> float:
	return lerpf(line.y, line.w, clampf(inverse_lerp(line.x, line.z, x), 0, 1))

static func _clear(world: Dictionary, foot: Vector2, height: float) -> bool:
	var body := Rect2(foot.x - BODY_RADIUS, foot.y - height + 1.0, BODY_RADIUS * 2.0, height - 3.0)
	for rect in world.solid:
		if rect.intersects(body):
			return false
	for rect in world.hazards:
		if rect.intersects(body.grow(2.0)):
			return false
	return true

static func _can_walk(world: Dictionary, start: Vector2, target: Vector2, height: float) -> bool:
	if absf(start.y - target.y) > absf(start.x - target.x) * 1.3 + 6.0:
		return false
	var samples := maxi(1, ceili(absf(target.x - start.x) / 9.0))
	var previous := start.y
	for n in range(1, samples + 1):
		var x := lerpf(start.x, target.x, float(n) / samples)
		var closest := INF
		for line in world.lines:
			if x < line.x - 2.5 or x > line.z + 2.5:
				continue
			var y := _height(line, x)
			if absf(y - previous) < absf(closest - previous):
				closest = y
		if absf(closest - previous) > 15.0 or not _clear(world, Vector2(x, closest), height):
			return false
		previous = closest
	return absf(previous - target.y) <= 8.0

static func _can_jump(world: Dictionary, start: Vector2, target: Vector2, height: float) -> bool:
	if absf(target.x - start.x) > 218.0 or target.y < start.y - 102.0 or target.y > start.y + 180.0:
		return false
	var foot := start
	var vx := 0.0
	var vy := -Actor.JUMP
	for n in 62:
		vx = move_toward(vx, axis(target.x - foot.x) * Actor.SPEED, 2300.0 * FRAME)
		if n > 0:
			vy += Actor.GRAVITY * FRAME
		var next := foot + Vector2(vx, vy) * FRAME
		if vy > 0:
			var landed := INF
			for line in world.lines:
				if next.x < line.x - 1.0 or next.x > line.z + 1.0:
					continue
				var deck := _height(line, next.x)
				if foot.y <= deck and next.y >= deck:
					landed = minf(landed, deck)
			if is_finite(landed):
				return absf(landed - target.y) <= 9.0 and absf(next.x - target.x) <= 21.0 and _clear(world, Vector2(next.x, landed), height)
		if not _clear(world, next, height):
			return false
		foot = next
	return false
