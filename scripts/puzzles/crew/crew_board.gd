extends Control
## The solver sees only the four full figures. Markers and the close-up
## comparison are drawn in a separate pass on the human screen.
const TEAMS := [preload("res://scripts/puzzles/crew/team_one.png"),preload("res://scripts/puzzles/crew/team_two.png")]
const EXPRESSION := preload("res://scripts/puzzles/crew/crew.gdshader")
# Eyes, brows, mouth, medal and ankles in source coordinates, then iris height
# and mouth half-width. Landmarks follow each member's own illustration.
const LANDMARKS := [
	[[205,270],[296,269],[190,203],[295,204],[251,326],[250,444],[163,815],[322,815],26,40],
	[[614,271],[715,270],[613,244],[717,236],[665,325],[672,441],[588,815],[740,815],15,14],
	[[1061,269],[1153,268],[1052,197],[1155,197],[1107,328],[1120,443],[1038,814],[1182,814],26,9],
	[[1509,280],[1605,279],[1507,217],[1606,217],[1562,325],[1570,441],[1493,815],[1622,815],15,28],
	[[180,265],[279,264],[182,225],[279,225],[230,323],[232,446],[148,803],[299,803],21,34],
	[[616,273],[714,272],[621,209],[710,208],[666,326],[669,447],[596,804],[729,804],28,13],
	[[1054,270],[1155,269],[1047,196],[1160,196],[1104,324],[1107,448],[1035,803],[1169,803],28,22],
	[[1494,274],[1594,273],[1480,214],[1602,214],[1545,332],[1555,448],[1468,803],[1615,803],14,10]
]
const KEYS := ["left_eye","right_eye","left_brow","right_brow","mouth","medal"]
const CREW := preload("res://scripts/puzzles/crew/crew.png")
const LEVELS := ["標準", "微差", "くっきり", "旧版"]
const LEGACY := 3
enum Feature { GAZE, BROW, SMILE, BOOT, BADGE, LEGACY_EYE }
const FEATURES := ["視線","眉の角度","笑顔","靴の左右","バッジの重なり","黒目の高さ"]
const CYCLE := [Feature.BOOT,Feature.BROW,Feature.BADGE,Feature.SMILE,Feature.GAZE]
const MID := [237.0,665.0,1104.0,1543.0]
const INK := Color("091439")
const GOLD := Color("ffca66")
const MINT := Color("58e5c2")
const FACTOR := 312.0 / 887.0
var face_level := 0
var odd := 0
var side := 0
var feature := 0
var order := [0,1,2,3]
var expressions := []
var marker:Node2D
var revealed := false:
	set(value):
		revealed = value
		if marker: marker.queue_redraw()
var comparison := false


static func feature_for(seed_id:int) -> int:
	return CYCLE[posmod(seed_id-1,5)]

func setup(_mode:String,seed_id:int) -> Dictionary:
	# Retain the old answer slot and side for reproducible comparisons.
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_id + "face".hash()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	odd = rng.randi_range(0,3)
	rng.randi_range(0,1)
	side = rng.randi_range(0,1)
	rng.randi_range(0,3)
	order = [0,1,2,3]
	for i in range(3,0,-1):
		var j := rng.randi_range(0,i)
		var temp: int = order[i]
		order[i] = order[j]
		order[j] = temp
	feature = Feature.LEGACY_EYE if face_level==LEGACY else feature_for(seed_id)
	revealed = false
	for child in get_children():
		remove_child(child)
		child.queue_free()
	marker = null
	if face_level!=LEGACY:
		_cast(rng)
		if comparison:
			_add_member(odd,false,0)
			_add_member(odd,true,1)
		else:
			for i in 4: _add_member(i,i==odd,i)
	marker = Node2D.new()
	add_child(marker)
	marker.draw.connect(_mark)
	queue_redraw()
	var where := "向かって右" if side else "向かって左"
	var reasons := [
		where+"の目が外を向き、左右の視線がそろっていません。",
		where+"の眉だけ、眉頭が上がって傾いています。",
		"口は笑っていますが、"+where+"の目だけ見開き、反対の目は細くなっています。",
		where+"の靴が反対足用です。留め具が内側にあります。",
		"胸の星形バッジの上をベルトが横切っています。",
		where+"の黒目だけが上にずれています。"
	]
	return {"title":"観測チーム","question":"この４人の中で、ひとりだけ違和感のある隊員は誰？",
		"options":["隊員 A","隊員 B","隊員 C","隊員 D"],"solution":odd,
		"reason":"隊員 %s　%s"%["ABCD"[odd],reasons[feature]]}

func _cast(rng:RandomNumberGenerator) -> void:
	# A smile, a scowl or raised brows can be completely ordinary. Choose a
	# mixed group first, then vary the facial muscles for this particular shot.
	var smiles := [0,3,4,6]
	var others := [1,2,5,7]
	var members := []
	for pool in [smiles,others]:
		for j in 2: members.append(pool.pop_at(rng.randi_range(0,pool.size()-1)))
	if feature==Feature.SMILE and members[order[odd]] not in [0,3,4,6]:
		var from:int = rng.randi_range(0,1)
		var temp:int = members[from]
		members[from] = members[order[odd]]
		members[order[odd]] = temp
	expressions.clear()
	for i in 4:
		order[i] = members[order[i]]
		expressions.append(Vector4(rng.randf_range(-4.5,4.5),rng.randf_range(-2.5,5.5),
			rng.randf_range(-4.5,5.5),rng.randf_range(-5.0,7.0)))

func _add_member(index:int,changed:bool,slot:int) -> void:
	var id:int = order[index]
	var sprite := Sprite2D.new()
	sprite.texture = TEAMS[int(id/4.0)]
	sprite.region_enabled = true
	sprite.region_rect = Rect2((id%4)*443.5,0,443.5,887)
	sprite.centered = false
	sprite.position = Vector2(14+184*slot,0)
	sprite.scale = Vector2.ONE*FACTOR
	if comparison:
		var center := _local_focus()
		center.x = 78
		if feature==Feature.BOOT: center.y = 242
		if feature in [Feature.GAZE,Feature.SMILE,Feature.BROW]: center.y = 92
		var zoom := 2.25
		sprite.position = Vector2(184+368*slot,175)-center*zoom
		sprite.scale *= zoom
	var mat := ShaderMaterial.new()
	mat.shader = EXPRESSION
	var points:Array = LANDMARKS[id]
	for i in KEYS.size(): mat.set_shader_parameter(KEYS[i],Vector2(points[i][0],points[i][1]))
	mat.set_shader_parameter("boot",Vector2(points[6+side][0],points[6+side][1]))
	mat.set_shader_parameter("other_boot",Vector2(points[7-side][0],points[7-side][1]))
	mat.set_shader_parameter("eye_height",float(points[8]))
	mat.set_shader_parameter("mouth_width",float(points[9]))
	mat.set_shader_parameter("mood",expressions[index])
	mat.set_shader_parameter("feature",feature if changed else -1)
	mat.set_shader_parameter("strength",[1.0,0.68,1.36][face_level])
	mat.set_shader_parameter("right_side",side==1)
	sprite.material = mat
	add_child(sprite)

func _origin(i:int) -> Vector2:
	return Vector2(14+i*184+(MID[order[i]]-order[i]*443.5)*FACTOR,0)

func _local_focus() -> Vector2:
	if face_level==LEGACY:
		return Vector2((MID[order[odd]]-order[odd]*443.5)*FACTOR+(20 if side else -20),96)
	var id:int = order[odd]
	var points:Array = LANDMARKS[id]
	var idx:int = [side,2+side,4,6+side,5][feature]
	var center := Vector2(points[idx][0]-(id%4)*443.5,points[idx][1])
	if feature==Feature.SMILE: center.y = 278
	return center*FACTOR

func _mark() -> void:
	if not revealed or comparison: return
	var focus := Vector2(14+184*odd,0)+_local_focus()
	var radius := 38.0 if feature==Feature.SMILE else 24.0
	marker.draw_arc(focus,radius,0,TAU,80,INK,5,true)
	marker.draw_arc(focus,radius,0,TAU,80,GOLD,2.5,true)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("101e2b"))
	if comparison:
		if face_level==LEGACY:
			for i in 2:
				draw_set_transform(Vector2(184+368*i,175-91*2.25),0,Vector2.ONE*2.25)
				_person(order[odd],i==1)
			draw_set_transform(Vector2.ZERO)
		return
	for i in 4:
		if face_level==LEGACY:
			draw_set_transform(_origin(i))
			_person(order[i],i==odd)
			draw_set_transform(Vector2.ZERO)
		var label_pos := Vector2(92+i*184,330)
		draw_circle(label_pos,17,MINT if revealed and i==odd else Color("284050"))
		draw_string(ThemeDB.fallback_font,label_pos+Vector2(-16,7),"ABCD"[i],HORIZONTAL_ALIGNMENT_CENTER,32,20,INK if revealed and i==odd else MINT)

func _person(col:int,changed:bool) -> void:
	var rect := Rect2((col*443.5-MID[col])*FACTOR,0,156,312)
	draw_texture_rect_region(CREW,rect,Rect2(col*443.5,0,443.5,887))
	for s in 2:
		var dx := 1 if s else -1
		var affected := changed and s==side
		var p := Vector2(dx*37,275)*FACTOR
		_oval(p,Vector2(5.85,8.55),Color.WHITE)
		p.x += dx*6.5
		if affected: p.y -= 7.5
		_oval(p,Vector2(5.8,8.2),Color("080f38"))
		draw_circle(p+Vector2(0.7,4),2.6,Color("159cf2"),true,-1,true)
		draw_circle(p-Vector2(0.8,3.2),2.3,Color.WHITE,true,-1,true)

func _oval(at:Vector2,radii:Vector2,tint:Color) -> void:
	var pts := PackedVector2Array()
	for i in 48: pts.append(at+Vector2.from_angle(i*TAU/48)*radii)
	draw_colored_polygon(pts,tint)
