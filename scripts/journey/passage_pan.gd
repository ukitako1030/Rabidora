extends TextureRect
## Foreground pipe between maps hides the join between different deck heights.
const Art := preload("res://scripts/chamber_art.gd")
var direction := Vector2.RIGHT
var progress := 0.0

func _init(image: Image, travel: Vector2) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture = ImageTexture.create_from_image(image)
	direction = travel

func _draw() -> void:
	var length := size.x if direction.y else size.y
	var width := smoothstep(0.0,0.04,minf(progress,1.0-progress))
	if width<=0: return
	if direction.y:
		draw_set_transform(Vector2.ZERO,0,Vector2(1,width))
	else:
		draw_set_transform(Vector2(size.x if direction.x>0 else 0.0,0.0),PI/2,Vector2(1,width))
	# The whole girder travels with the foreground, not the next camera.
	draw_rect(Rect2(0,-35,length,70),Color("031320"))
	var pieces := ceili(length/385.0)
	for k in pieces:
		var span := length/pieces
		draw_texture_rect_region(Art.SHEET,Rect2(k*span,-32,span,64),Art.PARTS.pipe,Color("96a4b5"))
		draw_rect(Rect2(k*span+span*0.25,-4,span*0.5,8),Color("031522"))
		draw_rect(Rect2(k*span+span*0.25+3,-1,span*0.5-6,2),Color("56dada"))
