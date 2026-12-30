extends Node2D

enum { REST, BLINK, SMILE, ALARM }

# Coordinates in the original sprite sheet. Each lens ends below the fringe.
const IDLE_EYES := [
	[Vector2(172, 134), Vector2(210, 134)],
	[Vector2(181, 757), Vector2(218, 757)],
]
const JUMP_EYES := [
	[Vector2(786, 96), Vector2(826, 95)],
	[Vector2(809, 722), Vector2(846, 722)],
]
const MOUTHS := [
	[Vector2(191, 151), Vector2(807, 115)],
	[Vector2(201, 773), Vector2(830, 741)],
]
const LID := Color("59323b")
const SKIN := Color("fdd9bf")
const CHEEK := Color("e98985")
const GLINT := Color("e8ffff")

var actor_id := 0
var state := REST
var pose := 0
var pivot := Vector2.ZERO

func show_pose(id: int, next_state: int, index: int, boot: Vector2) -> void:
	if state == next_state and pose == index and pivot == boot:
		return
	actor_id = id
	state = next_state
	pose = index
	pivot = boot
	queue_redraw()

func _draw() -> void:
	draw_face(self, actor_id, state, pose, -pivot)

static func draw_face(canvas: CanvasItem, id: int, mood: int, pose_index: int, offset: Vector2, portrait := false) -> void:
	if mood == REST:
		return
	if mood == ALARM and pose_index == 3:
		var mark := offset + (Vector2(1165, 115) if id == 0 else Vector2(1173, 739))
		canvas.draw_colored_polygon(PackedVector2Array([mark + Vector2(4, -14), mark + Vector2(15, -9),
			mark + Vector2(12, 2), mark + Vector2(3, 5), mark + Vector2(-2, 0)]), Color("27779f"))
		canvas.draw_colored_polygon(PackedVector2Array([mark + Vector2(4, -12), mark + Vector2(11, -8),
			mark + Vector2(8, 2), mark + Vector2(1, 0)]), GLINT)
		for i in 3:
			var tip := offset + (Vector2(1031, 42) if id == 0 else Vector2(1017, 675)) + Vector2(i * 20, -i * 9)
			canvas.draw_rect(Rect2(tip, Vector2(4, 22 + i * 3)), Color(GLINT, 0.57))
		return
	if pose_index not in [0, 2]:
		return
	var eyes: Array = JUMP_EYES[id] if pose_index == 2 else IDLE_EYES[id]
	for i in 2:
		var eye: Vector2 = eyes[i] + offset
		var half_width := 12.0 if i == 0 else 7.0
		var lid := PackedVector2Array([eye + Vector2(-half_width, -4), eye + Vector2(-half_width+4, -8),
			eye + Vector2(half_width-2, -9), eye + Vector2(half_width+1, -4), eye + Vector2(half_width, 5),
			eye + Vector2(half_width-3, 10), eye + Vector2(-half_width+4, 11), eye + Vector2(-half_width, 6)])
		canvas.draw_colored_polygon(lid, SKIN)
		if portrait:
			# Cover the open eye's lashes, following the fringe in each pose.
			var furthest := 14 if id == 0 else 16
			var mask := PackedVector2Array([
				Vector2(-furthest, -7), Vector2(-11, -14), Vector2(-6, -18),
				Vector2(2, -18), Vector2(10, -14), Vector2(14, -8),
				Vector2(11, 1), Vector2(-11, 1)
			])
			if i == 1:
				mask = PackedVector2Array([Vector2(-9,-7), Vector2(-6,-14),
					Vector2(1,-18), Vector2(9,-18), Vector2(12,-12),
					Vector2(11,-6), Vector2(6,1), Vector2(-7,1)])
			for j in mask.size():
				mask[j] += eye
			canvas.draw_colored_polygon(mask, SKIN)
			var brow := Color("b57963") if id == 0 else Color("d78e88")
			canvas.draw_polyline(PackedVector2Array([eye+Vector2(-6,-11),
				eye+Vector2(-1,-13),eye+Vector2(5,-12)]),brow,1.6,true)
		var arch := 5.0 if mood == SMILE else -3.0
		canvas.draw_polyline(PackedVector2Array([eye + Vector2(-half_width, 4), eye + Vector2(-half_width+4, -arch+1),
			eye + Vector2(1, -arch-1), eye + Vector2(half_width-2, -arch+2), eye + Vector2(half_width, 3)]), LID, 3.5 if portrait else 4.0, portrait)
		if mood == SMILE:
			canvas.draw_line(eye + Vector2(-half_width, 13), eye + Vector2(half_width-3, 13), CHEEK, 4)
	if mood == SMILE:
		var mouth: Vector2 = MOUTHS[id][int(pose_index == 2)] + offset
		canvas.draw_rect(Rect2(mouth - Vector2(11, 9), Vector2(23, 19)), SKIN)
		var smile := PackedVector2Array([mouth + Vector2(-10, -4), mouth + Vector2(10, -5),
			mouth + Vector2(7, 3), mouth + Vector2(3, 6), mouth + Vector2(-3, 6), mouth + Vector2(-8, 2)])
		canvas.draw_colored_polygon(smile, LID)
		canvas.draw_rect(Rect2(mouth + Vector2(-4, 2), Vector2(9, 3)), CHEEK)
