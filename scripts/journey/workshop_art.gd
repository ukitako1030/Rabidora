extends "res://scripts/chamber_art.gd"

func _wire(left: Vector2, right: Vector2, live: bool, color: Color) -> void:
	var corner := Vector2(right.x,left.y)
	var path := PackedVector2Array([left,corner,right])
	draw_polyline(path,INK_DARK,12,true)
	draw_polyline(path,color if live else Color("5b7888"),3,true)
	var distance := left.distance_to(corner)+corner.distance_to(right)
	if not live or distance<2: return
	for j in ceili(distance/96.0):
		var d := fposmod(t*145+j*96,distance)
		var p := left.move_toward(corner,d) if d<left.distance_to(corner) else corner.move_toward(right,d-left.distance_to(corner))
		draw_circle(p,4,Color("fff8ca"))
		_glow(p,Vector2(33,33),color,0.28)

func _lift_rail(x: float, top: float, bottom: float, carriage: float, live: bool) -> void:
	var status := Color("5ad6d8") if live else Color("72605d")
	draw_rect(Rect2(x-12,top,24,bottom-top),INK_DARK)
	draw_rect(Rect2(x-9,top,18,bottom-top),Color("343747"))
	draw_rect(Rect2(x-7,top,3,bottom-top),Color("9f836c"))
	draw_rect(Rect2(x+4,top,3,bottom-top),Color("656675"))
	draw_rect(Rect2(x-2,top,4,bottom-top),status)
	for y in range(int(top),int(bottom),52):
		draw_texture_rect_region(SHEET,Rect2(x-15,y,30,9),LINK_STEEL,Color("a6a6b9"))
		_rivet(Vector2(x-10,y+4))
		_rivet(Vector2(x+10,y+4))
	draw_texture_rect_region(SHEET,Rect2(x-24,carriage-2,48,23),LINK_STEEL)
	draw_rect(Rect2(x-14,carriage+11,28,3),status)

func _backdrop() -> void:
	super._backdrop()
	var f: Dictionary = game.flags
	match game.stage:
		1:
			_balance_link(game.decks.west,game.decks.east,636.0,game.decks.start.y,
				AQUA if game.devices.a.on else Color("bd873f"),
				AQUA if game.devices.b.on else Color("bd873f"),"pads" in f)
		2,10:
			if "lock" in f:
				_wire(Vector2(game.devices.winch.x,374),Vector2(971,game.decks.rescue.y+21),"winch" in f,AQUA)
		3:
			_wire(Vector2(319,738),Vector2(640,game.decks.elevator.y),"cell" in f,GOLD)
			_wire(Vector2(1068,387),Vector2(853,691),"lock" in f,AQUA)
		4:
			_wire(Vector2(404,735),Vector2(793,622),"lock" in f,AQUA)
			_wire(Vector2(1052,577),Vector2(1325,469),"cell" in f,GOLD)
			for id in ["step","high","lantern"]:
				var d: Dictionary = game.decks[id]
				var live: bool = d.enabled
				draw_dashed_line(Vector2(d.x,d.y),Vector2(d.x+d.w,d.y),Color(AQUA,0.72 if live else 0.4),3,12)
				if live: _glow(Vector2(d.x+0.5*d.w,d.y),Vector2(d.w,112),GOLD,0.17)
			if game._returning():
				for id in game.Light.PATHS:
					var d: Dictionary = game.decks[id]
					var c := GOLD if id in ["amber","reflector"] else AQUA
					_glow(Vector2(d.x+d.w/2,d.y),Vector2(d.w*1.4,110),c,0.24)
				for i in 2:
					var key: String = game.Light.TARGETS[i]
					var src: Dictionary = game.devices[key]
					_wire(Vector2(src.x,src.y+31),Vector2(169+i*29,308),key in f,GOLD if i==0 else AQUA)
		7:
			_wire(Vector2(895,604),Vector2(game.devices.board.x,558),"motor" in f,AQUA)
		9:
			_wire(Vector2(1064,738),Vector2(1383,265),"cell" in f,GOLD)
		11:
			for x in [1260,1433]:
				_lift_rail(x,352,696,game.decks.deck.y+22,"pads" in f)
			_wire(Vector2(1064,737),Vector2(1260,game.decks.deck.y+22),"cell" in f,GOLD)

func _terminal(d: Dictionary) -> void:
	if not d.get("enabled",true):
		if d.id in game.Light.TARGETS: return
		draw_arc(Vector2(d.x,d.y-32),18,0,TAU,20,Color("8db9cf94"),3)
		return
	super._terminal(d)
	if (d.id in ["winch","beacon","mast","receive","board"] or d.id in game.Light.TARGETS) and not d.on:
		var p := Vector2(d.x,d.y-104+sin(t*3.6)*5)
		draw_polyline(PackedVector2Array([p+Vector2(-11,-8),p,p+Vector2(11,-8)]),GOLD if d.who==0 else AQUA,5)

func _walkable(d: Dictionary) -> void:
	super._walkable(d)
	if not d.enabled or d.id not in ["amber","reflector","prism","lens"]: return
	var c := GOLD if d.id in ["amber","reflector"] else AQUA
	draw_line(Vector2(d.x+4,d.y+1),Vector2(d.x+d.w-4,d.y+1),c,4)
	var mid := Vector2(d.x+d.w*0.5,d.y+20)
	draw_rect(Rect2(mid-Vector2(34,12),Vector2(68,24)),INK_DARK)
	for j in 3:
		var p := mid+Vector2(17*(j-1),0)
		draw_polyline(PackedVector2Array([p+Vector2(4,-6),p+Vector2(-3,0),p+Vector2(4,6)]),c,3)
