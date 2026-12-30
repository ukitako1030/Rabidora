extends Control
## The on-screen puzzle and the image-only input to the model share this renderer.
const INK := Color("101e2b")
const MINT := Color("58e5c2")
const PALETTE := [Color("61dfcd"),Color("ff966f"),Color("bea2ff"),Color("ffcb62")]
var kind := ""
var odd := 0
var sign_x := 1
var offset := 0
var phase := 0.0
var width := 40
var moving := false
var trial := false
var start_phase := 0
var order := [0,1,2,3]

func setup(mode:String, seed_id:int) -> Dictionary:
	kind = mode
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_id + mode.hash()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	odd = rng.randi_range(0,3)
	sign_x = [-1,1][rng.randi_range(0,1)]
	rng.randi_range(0,1) # Keep the existing sequence for shadow and motion.
	offset = rng.randi_range(0,3)
	order = [0,1,2,3]
	for i in range(3,0,-1):
		var j := rng.randi_range(0,i)
		var temp: int = order[i]
		order[i] = order[j]
		order[j] = temp
	width = rng.randi_range(34,56)
	start_phase = rng.randi_range(0,width*2-1)
	phase = start_phase
	moving = mode=="motion"
	set_process(moving)
	queue_redraw()
	var letter := "ABCD"[odd]
	if mode=="motion":
		return {"title":"縞の流れ","question":"白黒の縦縞は、どちらへ流れていますか？",
			"options":["左へ","右へ"],"solution":int(sign_x>0),
			"reason":"縞の境界が時間とともに%sに移動しています。"%("右" if sign_x>0 else "左")}
	return {"title":"休憩室の光","question":"影がほかの３つと逆方向に伸びているカップはどれ？",
		"options":["カップ A","カップ B","カップ C","カップ D"],"solution":odd,
		"reason":"カップ %s の影だけが%sに伸びています。"%[letter,"左" if sign_x>0 else "右"]}

# Match the two-second direction trial at 60 Hz. No autoplay in the game.
func trial_frame(tick: int) -> void:
	trial = true
	set_process(false)
	phase = start_phase + tick * sign_x * 7
	queue_redraw()

func set_frame(index:int) -> void:
	set_process(false)
	phase = start_phase + index * sign_x * width * 0.25
	queue_redraw()

func pause_motion() -> void:
	moving = not moving
	set_process(moving)

func _process(delta:float) -> void:
	phase = fposmod(phase + sign_x*minf(delta,0.08)*width*1.5,2*width)
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(0,0,736,350),INK)
	match kind:
		"motion":
			if trial:
				draw_rect(Rect2(Vector2.ZERO,size),Color8(80,80,80))
				for j in range(-2,5):
					var a := fposmod(phase,160.0) + 80 + j*160
					var b := minf(a+80,size.x)
					a = maxf(a,0)
					if b>a: draw_rect(Rect2(a,0,b-a,size.y),Color8(168,168,168))
				return
			draw_rect(Rect2(0,31,736,288),Color("f7f8f9"))
			var x := fposmod(phase,width*2) - width*2
			while x<736:
				var start := maxf(x,0)
				draw_rect(Rect2(start,31,maxf(0,minf(x+width,736)-start),288),Color("05080b"))
				x += width*2
			for y in [16,334]:
				for i in range(-5,6):
					draw_circle(Vector2(368+i*60,y),4 if i==0 else 2,MINT if i==0 else Color("486074"))
			return
		"shadow": _table()
	for i in 4:
		var x := 92+i*184
		draw_circle(Vector2(x,330),17,Color("284050"))
		draw_string(ThemeDB.fallback_font,Vector2(x-16,337),"ABCD"[i],HORIZONTAL_ALIGNMENT_CENTER,32,20,MINT)

func _oval(at:Vector2,radii:Vector2,tint:Color) -> void:
	var pts := PackedVector2Array()
	for i in 48: pts.append(at+Vector2.from_angle(i*TAU/48)*radii)
	draw_colored_polygon(pts,tint)

func _table() -> void:
	draw_rect(Rect2(0,0,736,300),Color("253e50"))
	for i in range(0,300,24): draw_line(Vector2(0,i),Vector2(736,i),Color("304b5a"))
	for i in range(30,828,42):
		var start := Vector2(mini(i,736),maxi(0,i-736)*300.0/92)
		var end := Vector2(maxi(0,i-92),mini(92,i)*300.0/92)
		draw_line(start,end,Color("304b5a"))
	for i in 4:
		var base := Vector2(92+i*184,183+14*((i+offset)%3))
		var direction := -sign_x if i==odd else sign_x
		for step in 36:
			_oval(base+Vector2(direction*1.55,1.26)*step,Vector2(33,13),Color("0a1623"))
		var tint: Color = PALETTE[order[i]]
		draw_arc(base+Vector2(33,-45),22,-PI/2,PI/2,32,tint.darkened(0.24),11,true)
		for j in 72:
			var c := tint.lerp(tint.darkened(0.28),j/71.0)
			_oval(base-Vector2(0,j),Vector2(34+j*0.07,14),c)
		draw_line(base+Vector2(-22,-50),base+Vector2(-21,-9),Color(1,1,1,0.48),4,true)
		_oval(base-Vector2(0,72),Vector2(40,16),Color("fff7e1"))
		_oval(base-Vector2(0,72),Vector2(35,12),Color("804b32"))
		_oval(base-Vector2(0,70),Vector2(32,10),Color("412738"))
		draw_arc(base-Vector2(0,29),9,0,TAU,32,Color("fff7e1"),3,true)
