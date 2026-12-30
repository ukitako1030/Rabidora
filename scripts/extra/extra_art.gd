extends "res://scripts/chamber_art.gd"

const STEEL := Color("405765")
const COPPER := Color("a86b51")
const TRACK_BLACK := Color("071522")
const SILVER := Color("add0d4")

func _backdrop() -> void:
	super._backdrop()
	match game.stage:
		12:
			var rail_y := 692.0
			var x0 := 363.0
			var x1 := 1450.0
			for x in range(435, 1400, 75):
				draw_line(Vector2(x, rail_y + 5.0), Vector2(x + 31.0, rail_y + 43.0), TRACK_BLACK, 16.0)
				draw_line(Vector2(x, rail_y + 5.0), Vector2(x + 31.0, rail_y + 43.0), COPPER, 4.0)
			_track(Vector2(x0, rail_y), Vector2(x1, rail_y), game.carriage_running, GOLD)
			_track(Vector2(x0, rail_y + 48.0), Vector2(x1, rail_y + 48.0), "pilot" in game.flags, AQUA)
		13:
			var live: bool = game.devices.hold.on
			var wire := PackedVector2Array([Vector2(705, 500), Vector2(705, 540), Vector2(1120, 540), Vector2(1120, 650)])
			draw_polyline(wire, TRACK_BLACK, 12.0)
			draw_polyline(wire, AQUA if live else STEEL, 3.0)
			if live:
				for j in 6:
					var x := 705.0 + fposmod(t * 105.0 + j * 72.0, 415.0)
					draw_rect(Rect2(x, 537.0, 11.0, 6.0), Color("c6fffb"))
			for x in range(652, 1096, 52):
				var at := Vector2(x, 641)
				_chevron(at, GOLD if live else COPPER)
		14:
			for side in ["west", "east"]:
				var d: Dictionary = game.decks["pulse_" + side]
				var start := Vector2(d.x + 5.0, d.y + 51.0)
				_track(start, start + Vector2(d.w - 10.0, 0.0), d.enabled, AQUA)
		15:
			for side in ["west", "east"]:
				var d: Dictionary = game.decks[side + "_shutter"]
				var lamp := GOLD if side == "west" else AQUA
				var active: bool = game.devices[side + "_hold"].on or side + "_lock" in game.flags
				for x in [d.x - 12.0, d.x + d.w + 12.0]:
					_track(Vector2(x, 210.0), Vector2(x, 650.0), active, lamp)
				var cap := Vector2(d.x + d.w / 2.0, 209.0)
				draw_rect(Rect2(cap - Vector2(48.0, 18.0), Vector2(96.0, 32.0)), TRACK_BLACK)
				for k in 3:
					draw_circle(cap + Vector2((k - 1) * 22, 0.0), 4, lamp if active else STEEL)
		16:
			for x in [1194.0, 1335.0]:
				_track(Vector2(x, 345.0), Vector2(x, 723.0), "lift_power" in game.flags, AQUA)
			var vent_lit: bool = "roof" in game.flags
			_track(Vector2(498.0, 671.0), Vector2(859.0, 671.0), vent_lit, GOLD)

func _track(from: Vector2, to: Vector2, live: bool, tint: Color) -> void:
	draw_line(from, to, TRACK_BLACK, 15.0)
	draw_line(from, to, STEEL, 9.0)
	draw_line(from, to, Color(tint, 0.73) if live else SILVER, 1.9)
	var delta := to - from
	var direction := delta.normalized()
	var width := delta.length()
	for i in ceili(width / 51.0):
		var travel := fposmod(i * 51.0 + (t * 90.0 if live else 0.0), width)
		var p := from + direction * travel
		draw_line(p, p + direction * minf(7.0, width - travel), Color("e3ffff") if live else TRACK_BLACK, 4.0)

func _chevron(at: Vector2, tint: Color) -> void:
	draw_polyline(PackedVector2Array([at + Vector2(-6, -5), at + Vector2(1, 0), at + Vector2(-6, 5)]), tint, 2.5, true)

func _walkable(d: Dictionary) -> void:
	if d.id.begins_with("pulse_"):
		_pulse_panel(d)
		return
	if d.id.ends_with("_shutter"):
		_shutter(d)
		return
	super._walkable(d)
	if d.id == "carriage":
		for x in [d.x + 31.0, d.x + d.w - 31.0]:
			var p := Vector2(x, d.y + 37.0)
			draw_circle(p, 14.0, TRACK_BLACK)
			draw_circle(p, 10.0, STEEL)
			draw_circle(p, 6.0, COPPER)
			draw_line(p - Vector2.from_angle(d.x / 18.0) * 8.0, p + Vector2.from_angle(d.x / 18.0) * 8.0, GOLD, 2.2)
	if d.id == "ascender":
		var ready: bool = "lift_power" in game.flags
		for i in 2:
			var x: float = d.x + (48.0 if i == 0 else 149.0)
			var at := Vector2(x, d.y + 18.0)
			var color := GOLD if i == 0 else AQUA
			draw_circle(at, 11.0, TRACK_BLACK)
			draw_circle(at, 6.0, color if ready and game.aboard(i, "ascender") else STEEL)
			if ready:
				_glow(at, Vector2(53, 45), color, 0.12)

func _pulse_panel(d: Dictionary) -> void:
	var frame := Rect2(d.x, d.y, d.w, 28.0)
	if not d.enabled:
		draw_rect(frame, Color(TRACK_BLACK, 0.51), false, 2.0)
		draw_dashed_line(frame.position, frame.position + Vector2(d.w, 0), Color(SILVER, 0.45), 3, 9)
		return
	var side: String = d.id.trim_prefix("pulse_")
	var remaining: float = game.pulse_left[side] / game.PULSE_DURATION
	var light := Color("ffa677") if remaining < 0.31 else AQUA
	_part("step", Rect2(d.x, d.y - 3.0, d.w, 35.0))
	draw_rect(Rect2(d.x, d.y, d.w, 3.0), Color("d5fffd"))
	draw_rect(Rect2(d.x + 12.0, d.y + 11.0, d.w - 24.0, 9.0), TRACK_BLACK)
	draw_rect(Rect2(d.x + 12.0, d.y + 11.0, (d.w - 24.0) * remaining, 9.0), light)
	_glow(frame.get_center(), Vector2(d.w + 30.0, 73), light, 0.2 + 0.12 * sin(t * 18.0))

func _shutter(d: Dictionary) -> void:
	var panel := Rect2(d.x, d.y, d.w, d.h)
	var color := GOLD if d.id.begins_with("west") else AQUA
	draw_rect(panel, TRACK_BLACK)
	_part("gate", panel.grow(3.0), Color("c4bfc3"))
	for y in range(211, 643, 29):
		if y > panel.position.y and y < panel.end.y - 10.0:
			draw_line(Vector2(panel.position.x + 4.0, y), Vector2(panel.end.x - 4.0, y), Color("233549"), 4.0)
	draw_rect(Rect2(panel.position.x, panel.end.y - 8.0, panel.size.x, 8.0), TRACK_BLACK)
	draw_rect(Rect2(panel.position.x + 5.0, panel.end.y - 5.0, panel.size.x - 10.0, 4.0), color)
	_glow(Vector2(panel.get_center().x, panel.end.y - 8.0), Vector2(124.0, 71.0), color, 0.21)

func _terminal(d: Dictionary) -> void:
	if d.id in ["drive", "pilot"]:
		var pos := Vector2(d.x, d.y)
		var tint := GOLD if d.id == "drive" else AQUA
		_part(d.kind, Rect2(pos.x - 37.0, pos.y - 52.0, 74.0, 51.0))
		draw_rect(Rect2(pos.x - 19.0, pos.y - 4.0, 38.0, 3.0), tint if d.on else STEEL)
		_glow(pos - Vector2(0.0, 34.0), Vector2(100.0, 72.0), tint, 0.31 if d.on else 0.15)
		return
	if d.id.begins_with("clock_"):
		var center := Vector2(d.x, d.y - 55.0)
		var left: float = game.pulse_left[d.id.trim_prefix("clock_")] / game.PULSE_DURATION
		var light := AQUA if d.on else GOLD
		_part("power", Rect2(d.x - 45.0, d.y - 72.0, 90.0, 72.0))
		draw_circle(center, 23.0, TRACK_BLACK)
		draw_circle(center, 20.0, Color(light, 0.35), false, 2.0, true)
		if left > 0.0:
			draw_arc(center, 19.0, -PI / 2.0, -PI / 2.0 + TAU * left, 24, light, 3.0, true)
		draw_line(center, center + Vector2.from_angle(-PI / 2.0 + TAU * left) * 13.0, light, 2.0, true)
		return
	super._terminal(d)
	if d.kind == "pad" and d.who >= 0:
		var color := GOLD if d.who == 0 else AQUA
		var yy: float = d.y - (9.0 if d.on else 26.0)
		for x in [d.x - 28.0, d.x + 28.0]:
			draw_rect(Rect2(x - 5.0, yy, 10.0, 5.0), color)
