extends "res://scripts/chamber_art.gd"

const FOUNDRY_INK := Color("101419")
const STEEL := Color("2b333d")
const RAIL := Color("576171")
const COPPER := Color("9e5943")
const HOT := Color("ffad6c")
const COOL := Color("7dfff0")
const SCREEN := Color("0a2224")
const DARK_BRASS := Color("694e3b")
const CORE_SHADER := """
shader_type canvas_item;
render_mode unshaded;
uniform float cooling : hint_range(0.0, 1.0) = 0.0;
void fragment() {
	vec4 pigment = COLOR;
	float crimson = smoothstep(0.14, 0.37, pigment.r - pigment.g)
		* smoothstep(0.38, 0.68, pigment.r);
	vec3 cyan = vec3(pigment.r * 0.16, pigment.r * 0.78, pigment.r);
	COLOR = vec4(mix(pigment.rgb, cyan, crimson * cooling), pigment.a);
}
"""
var panorama: Texture2D
var contrast := GradientTexture2D.new()
var core_sprite: Sprite2D

func _ready() -> void:
	super._ready()
	panorama = _room_texture("res://art/foundry.png")
	if game.stage == game.CORE:
		var core := _room_texture("res://art/foundry_core.png")
		if core != null:
			core_sprite = Sprite2D.new()
			core_sprite.texture = core
			var size := core.get_size()
			core_sprite.scale = Vector2.ONE * minf(405.0 / size.x, 340.0 / size.y)
			var pigment := Shader.new()
			pigment.code = CORE_SHADER
			var shader_material := ShaderMaterial.new()
			shader_material.shader = pigment
			core_sprite.material = shader_material
			add_child(core_sprite)
	var shade := Gradient.new()
	shade.offsets = PackedFloat32Array([0.0, 0.27, 0.69, 1.0])
	var shadow := Color(0.04, 0.057, 0.075)
	shade.colors = PackedColorArray([Color(shadow, 0.0), Color(shadow, 0.0),
		Color(shadow, 0.45), Color(shadow, 0.58)])
	contrast.gradient = shade
	contrast.fill_to = Vector2(0, 1)
	contrast.width = 2
	contrast.height = 256

func _room_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	if FileAccess.file_exists(path):
		var fallback := Image.load_from_file(path)
		if not fallback.is_empty():
			return ImageTexture.create_from_image(fallback)
	return null

func _backdrop() -> void:
	var index: int = game.Chapters.ROOMS[game.stage].bg
	var sheet := panorama if panorama != null else EXTRA_WORLD
	var frame := sheet.get_size() * 0.5
	var corner := Vector2(index % 2, index >> 1) * frame
	draw_texture_rect_region(sheet, Rect2(0, 0, 1672, 940),
		Rect2(corner + Vector2(3, 3), frame - Vector2(6, 6)), Color("b7aaa4"))
	draw_texture_rect(contrast, Rect2(0, 0, 1672, 940), false)
	for mote in motes:
		var p := Vector2(roundf(mote.x + 19 * sin(t + mote.y)), roundf(940 - fposmod(mote.y + t * 30 * mote.z, 940)))
		var light := HOT if game.stage in [game.PRESS, game.CORE] else COOL
		draw_rect(Rect2(p, Vector2.ONE * (2.0 + floorf(mote.z * 3.0))), Color(light, 0.23 + 0.18 * sin(t * 2.0 + mote.z * 23.0)))
	match game.stage:
		game.INTAKE:
			_conduit(PackedVector2Array([Vector2(294, 678), Vector2(294, 546), Vector2(383, 546), Vector2(454, 615), Vector2(454, 678)]),
				"belt_power" in game.flags, GOLD)
			_conduit(PackedVector2Array([Vector2(1129, 678), Vector2(1129, 569), Vector2(1260, 569), Vector2(1260, 678)]),
				"belt_lock" in game.flags, COOL)
		game.PRESS:
			_hydraulics()
		game.INSULATION:
			_pit()
		game.CORE:
			_furnace()

func _conduit(points: PackedVector2Array, live: bool, color: Color) -> void:
	draw_polyline(points, FOUNDRY_INK, 25, false)
	draw_polyline(points, COPPER, 16, false)
	draw_polyline(points, DARK_BRASS, 9, false)
	if live:
		draw_polyline(points, Color(color, 0.63), 3, false)
	for p in points:
		draw_rect(Rect2(p - Vector2(10, 10), Vector2(20, 20)), STEEL)
		draw_rect(Rect2(p - Vector2(6, 6), Vector2(12, 12)), COPPER)
		draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), color if live else RAIL)

func _hydraulics() -> void:
	var press: Dictionary = game.decks.press
	var y: float = press.y + 26.0
	for side in [-1, 1]:
		var x: float = press.x + press.w * 0.5 + 77.0 * side
		draw_rect(Rect2(x - 21, 327, 42, 398), FOUNDRY_INK)
		draw_rect(Rect2(x - 12, 335, 24, 374), STEEL)
		draw_rect(Rect2(x - 7, 335, 5, 374), RAIL)
		for j in 7:
			draw_rect(Rect2(x - 15, 353 + j * 51, 30, 5), COPPER)
		draw_rect(Rect2(x - 8, y, 16, 740 - y), Color("e1b39d"))
		draw_rect(Rect2(x + 3, y, 5, 740 - y), COPPER)
		draw_rect(Rect2(x - 21, 662, 42, 115), STEEL)
		for j in 3:
			draw_rect(Rect2(x - 21, 662 + j * 11, 42, 4), RAIL)
	_conduit(PackedVector2Array([Vector2(485, 565), Vector2(656, 565), Vector2(700, 608), Vector2(700, 759), Vector2(887, 759)]),
		"intake" in game.flags, GOLD)
	if "intake" in game.flags:
		_glow(Vector2(886, y), Vector2(271, 96), GOLD if game.press_motion == "rising" else COOL, 0.23)

func _pit() -> void:
	draw_rect(Rect2(476, 721, 659, 219), Color(0.12, 0.05, 0.045, 0.58))
	_glow(Vector2(797, 928), Vector2(660, 193), HOT, 0.22)
	for j in 12:
		var x := 510 + j * 49
		var y := 938.0 - fposmod(t * (21 + j % 4 * 9) + j * 28, 172.0)
		draw_rect(Rect2(x, roundf(y), 3 + j % 4 * 2, 4), Color(HOT, 0.66 * smoothstep(748, 907, y)))
	for id in game.TILES:
		var deck: Dictionary = game.decks[id]
		_conduit(PackedVector2Array([Vector2(deck.x + 16, deck.y + 9), Vector2(deck.x + 16, 747), Vector2(deck.x + 48, 778)]),
			false, HOT)

func _furnace() -> void:
	var origin := Vector2(836, 318 + roundf(sin(t * 1.55) * 4.0))
	var heat: float = 1.0 - clampf(game.link_age / 1.42, 0.0, 1.0)
	var tint := COOL.lerp(HOT, heat)
	for i in 2:
		var panel: Dictionary = game.devices[game.VENTS[i]]
		var side := -1.0 if i == 0 else 1.0
		_conduit(PackedVector2Array([Vector2(panel.x, 662), Vector2(panel.x, 470), Vector2(origin.x + side * 296, 470),
			Vector2(origin.x + side * 198, 371)]), panel.on, COOL)
	_glow(origin, Vector2(486, 450), tint, 0.28)
	for ring in 3:
		var r := 150.0 + ring * 27.0
		var angle := t * (0.4 + ring * 0.16) + ring * 0.7
		for side in 3:
			var a := angle + side * TAU / 3.0
			draw_arc(origin, r, a, a + 0.91, 13, Color(tint, 0.45 - ring * 0.08), 4)
	if core_sprite != null:
		core_sprite.position = origin
		core_sprite.material.set_shader_parameter("cooling", 1.0 - heat)
	else:
		_part("eye", Rect2(origin - Vector2(161, 134), Vector2(322, 268)), Color("e6b58f"))
		_glow(origin, Vector2(175, 102), tint, 0.26)
	_pressure_strip(Vector2(origin.x, 91))

func _pressure_strip(p: Vector2) -> void:
	draw_rect(Rect2(p - Vector2(94, 13), Vector2(188, 26)), FOUNDRY_INK)
	for j in 2:
		var ready: bool = game.devices[game.VENTS[j]].on
		var base := p + Vector2(-84 + j * 86, -5)
		for tick in 6:
			var color := COOL if ready else (HOT if tick < 4 + int(sin(t * 4.0) > 0) else COPPER)
			draw_rect(Rect2(base + Vector2(tick * 14, 0), Vector2(11, 10)), color)
	if game.phase == "sync" or game.link_age >= 0.0:
		draw_rect(Rect2(p.x - 84, p.y + 20, 168, 7), FOUNDRY_INK)
		draw_rect(Rect2(p.x - 84, p.y + 20, roundf(168.0 * game.link_fill), 7), COOL)

func _walkable(d: Dictionary) -> void:
	match d.style:
		"belt":
			_belt(d)
		"span":
			_span(d)
		"piston":
			_machine_panel(Rect2(d.x, d.y, d.w, d.h), COOL if game.press_motion == "latched" else GOLD)
		"crumble":
			_crumble(d)
		_:
			super._walkable(d)

func _belt(d: Dictionary) -> void:
	var area := Rect2(d.x, d.y, d.w, d.h)
	var color := COOL if "belt_power" in game.flags else HOT
	for j in 3:
		var a := Vector2(d.x + 38.0 + j * 210.0, d.y + d.h)
		var b := a + Vector2(148, 99)
		draw_polyline(PackedVector2Array([a, b, b + Vector2(33, 0), b + Vector2(33, -99)]), FOUNDRY_INK, 21)
		draw_polyline(PackedVector2Array([a, b, b + Vector2(33, 0), b + Vector2(33, -99)]), STEEL, 12)
		draw_line(a, b, RAIL.darkened(0.20), 4)
	_machine_panel(area, color)
	for x in range(int(d.x) + 25, int(d.x + d.w) - 15, 43):
		var p := Vector2(x, d.y + 45)
		for r in [17, 12, 4]:
			draw_circle(p, r, {17:FOUNDRY_INK, 12:RAIL, 4:COLOR_BRONZE}[r])
		var spoke := Vector2.from_angle(game.belt_offset * TAU / 42.0) * 10.0
		draw_line(p - spoke, p + spoke, Color("c8b3a0"), 2)
		draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), HOT)
	for j in ceili(d.w / 42.0):
		var x: float = d.x + 6 + fposmod(j * 42.0 + game.belt_offset, d.w - 19.0)
		var dir := 1.0 if game.belt_speed > 0.0 else -1.0
		var p := Vector2(roundf(x), d.y + 14)
		draw_polyline(PackedVector2Array([p - Vector2(dir * 6, 6), p + Vector2(dir * 2, 0), p - Vector2(dir * 6, -6)]), color, 3)

const COLOR_BRONZE := Color("d18d64")

func _machine_panel(rect: Rect2, light: Color) -> void:
	draw_rect(rect.grow(3), FOUNDRY_INK)
	draw_rect(rect, STEEL)
	draw_rect(Rect2(rect.position + Vector2(0, 7), Vector2(rect.size.x, 19)), FOUNDRY_INK)
	draw_rect(Rect2(rect.position, Vector2(rect.size.x, 4)), light)
	draw_rect(Rect2(rect.position + Vector2(0, rect.size.y - 7), Vector2(rect.size.x, 3)), COPPER)
	for j in range(9, int(rect.size.x) - 8, 25):
		draw_rect(Rect2(rect.position + Vector2(j, rect.size.y - 15), Vector2(5, 4)), RAIL)

func _crumble(d: Dictionary) -> void:
	var tile: Dictionary = game.tiles.get(d.id, {"phase":"solid"})
	if tile.phase == "covered":
		return
	var rect := Rect2(d.x, d.y, d.w, d.h)
	if tile.phase == "broken":
		draw_rect(rect, Color(STEEL, 0.68), false, 3)
		draw_dashed_line(rect.position, rect.position + Vector2(d.w, 0), Color(HOT, 0.53), 3, 12)
		return
	var cracked: bool = tile.phase == "warning"
	_machine_panel(rect, HOT if cracked else Color("bfa78b"))
	for j in 3:
		var p := Vector2(d.x + 19 + j * 46, d.y)
		draw_polyline(PackedVector2Array([p, p + Vector2(12, 9), p + Vector2(5, 16), p + Vector2(22, 27)]),
			HOT if cracked else COLOR_BRONZE.darkened(0.21), 4 if cracked else 3)
	if cracked:
		_glow(rect.get_center(), Vector2(d.w, 110), HOT, 0.2 + 0.15 * sin(t * 20.0))

func _span(d: Dictionary) -> void:
	var length: float = d.w * game.extension
	var x: float = d.x + d.w - length
	var warning := Color(COOL, 0.36)
	if length <= 0.0:
		return
	if not d.enabled:
		draw_dashed_line(Vector2(x, d.y), Vector2(d.x + d.w, d.y), warning, 9, 13)
		_glow(Vector2(x, d.y), Vector2(91, 65), COOL, 0.38)
		return
	_machine_panel(Rect2(x, d.y, length, 32), COOL)
	for pane in range(roundi(x) + 9, roundi(x + length) - 12, 36):
		draw_rect(Rect2(pane, d.y + 10, 27, 9), Color("326c67"))
		draw_rect(Rect2(pane, d.y + 10, 27, 2), Color(COOL, 0.54))

func _steam_plumes() -> void:
	var ground: float = game.decks.reactor_floor.y
	for side in 2:
		for row in 2:
			var x: float = game.jet_x(side, row)
			draw_rect(Rect2(x - 33, ground - 5, 66, 18), FOUNDRY_INK)
			for j in 4:
				draw_rect(Rect2(x - 26 + j * 15, ground - 2, 9, 5), COPPER)
	for jet in game.steam:
		var x: float = jet.x
		var half: float = game.STEAM_HALF
		var top: float = game.STEAM_TOP
		if jet.left > 0.0:
			var pulse := 0.52 + 0.27 * sin(t * 17.0)
			draw_rect(Rect2(x - half, top, half * 2.0, ground - top), Color(HOT, 0.15))
			for edge in [-1.0, 1.0]:
				var wall: float = x + edge * half
				draw_dashed_line(Vector2(wall, top), Vector2(wall, ground), Color(HOT, pulse), 4, 11)
			for j in 5:
				var p := Vector2(x - 52 + j * 26, ground - 11)
				draw_line(p + Vector2(-8, 8), p + Vector2(8, -8), GOLD, 6)
			continue
		draw_rect(Rect2(x - half, top, half * 2.0, ground - top), Color(HOT, 0.27))
		_glow(Vector2(x, ground - 62), Vector2(239, 224), HOT, 0.42)
		for plume in 20:
			var speed := 230.0 + (plume % 6) * 36.0
			var height: float = fposmod(t * speed + plume * 22, ground - top)
			var offset: float = (plume % 5 - 2) * 17.0 + sin(height * 0.08 + plume) * 8.0
			var size := 19.0 + (plume % 4) * 3.0
			var spot := Rect2(roundf(x + offset - size * 0.5), roundf(ground - height), size, 12 + plume % 3 * 9)
			draw_rect(spot, Color(Color("ffe4ca"), 0.76 - height * 0.0035))

func _terminal(d: Dictionary) -> void:
	if d.kind != "goal" and d.who >= 0:
		var p := Vector2(d.x, d.y)
		var color := GOLD if d.who == 0 else COOL
		if not d.get("enabled", true):
			draw_rect(Rect2(p.x - 46, p.y - 12, 92, 12), STEEL)
			draw_rect(Rect2(p.x - 38, p.y - 9, 76, 4), RAIL)
			return
		draw_rect(Rect2(p.x - 51, p.y - 8, 102, 11), SCREEN)
		draw_rect(Rect2(p.x - 44, p.y - 5, 88, 4), color)
	super._terminal(d)

func _draw() -> void:
	if not is_instance_valid(game) or game.players.size() < 2:
		return
	_backdrop()
	for d in game.decks.values():
		_walkable(d)
	if game.stage == game.CORE:
		_steam_plumes()
	for d in game.devices.values():
		_terminal(d)
	_foreground()
