extends "res://scripts/hud.gd"

# The recording controller owns the lifetime and contents of these captions.
var captions: Array = []

func _caption_rows(value: String) -> Array:
	var words := value.left(26)
	if words.length() <= 13:
		return [words]
	var split := 13
	var best := -10000
	for k in range(maxi(1, words.length() - 13), mini(13, words.length() - 1) + 1):
		var score := -absi(k * 2 - words.length())
		if words[k - 1] in "、。！？…": score += 8
		if words[k] in "、。，．！？…」』）】〉》っゃゅょッャュョー": score -= 100
		if words[k - 1] in "「『（【〈《": score -= 100
		if score > best:
			best = score
			split = k
	return [words.left(split), words.substr(split)]

func _bubble() -> void:
	var entries: Array = []
	for item in captions:
		if entries.size() >= 2: break
		if not item is Dictionary: continue
		var who = item.get("who", -1)
		var value = item.get("text", "")
		if typeof(who) != TYPE_INT or who not in [0, 1] or typeof(value) != TYPE_STRING or value.is_empty(): continue
		entries.append({"who": who, "rows": _caption_rows(value)})
	for index in entries.size():
		var entry: Dictionary = entries[index]
		var i: int = entry.who
		var pos: Vector2 = game.get_canvas_transform() * game.players[i].position
		if game.cleared: pos = Vector2(326 if i == 0 else 1346, 418)
		var rows: Array = entry.rows
		var w := 150.0
		for row in rows:
			w = maxf(w, jp.get_string_size(row, HORIZONTAL_ALIGNMENT_LEFT, -1, 31).x + 52)
		var h := 69.0 + 43.0 * (rows.size() - 1)
		# Separate lanes leave the centre clear for the stage symbols and CLEAR.
		var mid := clampf(pos.x, w / 2 + 22, 1650 - w / 2)
		if game.cleared:
			mid = 275 if i == 0 else 1397
		else:
			# Keep the same anchor across a short interjection. Track the pair,
			# even while only one line is visible, so the first label never jumps.
			var other: Vector2 = game.get_canvas_transform() * game.players[1-i].position
			var left := pos.x < other.x or (is_equal_approx(pos.x,other.x) and i == 0)
			if absf(pos.y-other.y) < 190:
				var split := clampf((pos.x+other.x)*0.5,510,1162)
				mid = minf(mid,split-w/2-14) if left else maxf(mid,split+w/2+14)
			mid = clampf(mid,w/2+22,1650-w/2)
		var lift := 215 if game.stage in [19,20,21] and pos.y>450 and not game.cleared else 134
		if not game.cleared and game.unassisted_watch() and game.stage in [17,18,19,20,21] and game.phase in ["scan","input"]:
			lift = 245
		var y := maxf(130, pos.y - h - lift)
		var b := Rect2(roundf(mid - w / 2), roundf(y), ceilf(w), h)
		var tint: Color = YELLOW if i == 0 else PINK
		var x := clampf(pos.x, b.position.x + 33, b.end.x - 33)
		_ink_rect(b.grow(6), INK, 14)
		_ink_rect(b.grow(3), tint, 12)
		_ink_rect(b, Color("fff9eb"), 10)
		for k in [0, 1, 2]:
			var a := Vector2(x, b.end.y)
			draw_colored_polygon(PackedVector2Array([a + Vector2(-24 + 4*k, -1), a + Vector2(16 - 4*k, -1), a + Vector2(0, 28 - 6*k)]), [INK, tint, Color("fff9eb")][k])
		var name_box := Rect2(b.position + Vector2(11, -33), Vector2(112, 35))
		_ink_rect(name_box.grow(3), INK, 7)
		_ink_rect(name_box, tint, 5)
		_text("ルナ" if i == 0 else "アテナ", name_box.get_center(), 23, INK)
		for j in rows.size():
			_text(rows[j], Vector2(mid, b.position.y + 34 + 43*j), 31, INK)

func _success() -> void:
	_header()
	var ctr := Vector2(836, 228 + 10 * (1 - celebration))
	_ink_rect(Rect2(ctr - Vector2(295, 81), Vector2(590, 162)), MINT, 16)
	_ink_rect(Rect2(ctr - Vector2(291, 77), Vector2(582, 154)), INK, 13)
	_text(Data.label(game.stage) + "   CLEAR !", ctr - Vector2(0, 24), 44, YELLOW)
	_text(Data.ROOMS[game.stage].done, ctr + Vector2(0, 35), 28, WHITE)
	_bubble()
