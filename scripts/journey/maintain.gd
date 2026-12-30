extends RefCounted
## The mechanical latch is set by the receiving bank. Until then the
## designated player must actually be at the live end of the cable.
const GRACE := 0.65
const RANGE := 68.0
const Walk := preload("res://scripts/partner_plan.gd")
const NAMES := ["ルナ","アテナ"]
const STAY := "そこに留まって"
const STAY_WORDS := [STAY,"そこにとどまって","そこに留まってて","その場に留まって","その場にとどまって",
	"そこにいて","そこに居て","そこにいてね","その場にいて","そこで待機して","そこで待って","そのまま支えて",
	"押し続けて","そのまま押し続けて","押してて","長押しして","レバーを押し続けて","そのまま押してて","支え続けて"]

static func stay_request(text: String) -> bool:
	return text.replace(" ","").replace("　","").replace("、","").trim_suffix("。").trim_suffix("！").trim_suffix("!") in STAY_WORDS

static func build(g,d: Dictionary) -> void:
	d.sustain = not (g.previous_journey or g.before_puzzles or g.before_hold)
	d.press = d.sustain and g.stage>=31 and d.kind!="switchlift"
	d.returning = false
	d.secured = false
	d.charge = 0.0
	d.feeding = false

static func keeper(d: Dictionary) -> int:
	return 1-d.holder if d.returning else d.holder

static func active(d: Dictionary) -> bool:
	return d.get("sustain",false) and d.holder>=0 and not d.secured

static func at_post(g,d: Dictionary,i: int,side: int) -> bool:
	var post: Dictionary = g.devices[d.switches[side]]
	var a = g.players[i]
	return g.aboard(i,d.order[post.slot]) and absf(a.position.x-post.x)<=RANGE and a.respawn<=0

static func feeding(g,d: Dictionary) -> bool:
	var i := keeper(d)
	return at_post(g,d,i,int(d.returning)) and (not d.press or g.last_inputs[i].use)

static func begin(d: Dictionary) -> void:
	d.feeding = true
	d.charge = GRACE

static func _power(g,d: Dictionary,on: bool) -> void:
	var id: String = d.switches[int(d.returning)]
	g.devices[id].on = on
	if on: g.flags[id] = true
	else: g.flags.erase(id)
	# On a lift the carriage stays solid and comes back down with its rider.
	if d.kind=="switchlift":
		if not on:
			d.rider = false
			d.arrived = false
	else:
		g._enable(d.order[2],on)
	g._enable(d.order[3],on)
	if not d.returning: g.devices[d.switches[1]].enabled = on
	d.remaining = -1.0
	g.audio.cue("power" if on else "denied")
	g._event("feed_back" if on else "feed_cut",keeper(d))
	if on:
		var panel: Dictionary = g.devices[id]
		g.art.burst(Vector2(panel.x,panel.y-22),Color("67eeee"),12)
	else:
		g._say(1-keeper(d),"電気が切れた！　もう一度長押しして！" if d.press else "電気が切れた！　レバーの所へ戻って！",1.6)

static func tick(g,d: Dictionary,dt: float) -> void:
	if not active(d): return
	d.feeding = feeding(g,d)
	if d.feeding:
		if d.charge<=0: _power(g,d,true)
		d.charge = GRACE
	elif d.charge>0:
		d.charge = maxf(0.0,d.charge-dt)
		if d.charge<=0: _power(g,d,false)
	# If power was lost on the last jump, a runner may already have reached
	# the next dock when their partner resumes holding the receiver.
	if d.returning and d.feeding and (g.aboard(d.holder,d.order[4]) or g.aboard(d.holder,d.order.back())):
		d.secured = true
		d.returning = false
		d.feeding = false
		g.audio.cue("link")
		g._event("both_across",d.holder)
		g._say(d.holder,"着いた！　もう離していいよ。",1.65)

static func guide(g,d: Dictionary,i: int,slot: int) -> Dictionary:
	if not active(d): return {}
	if keeper(d)==i:
		var side := int(d.returning)
		var post: Dictionary = g.devices[d.switches[side]]
		if slot!=post.slot: return {}
		if d.kind=="switchlift" and d.charge>0: return {}
		var action := Walk._go(g.players[i],post.x)
		action.use = d.press and at_post(g,d,i,side)
		return action
	if slot==1 and not d.feeding:
		return Walk._go(g.players[i],g.devices[d.switches[0]].x+41)
	if slot==4 and not d.returning and not d.feeding:
		return Walk._go(g.players[i],g.devices[d.switches[1]].x)
	return {}

static func objective(g,d: Dictionary) -> String:
	if d.holder<0:
		if d.press: return "手前で操作キーを長押し　相棒は橋を渡ろう"
		return "手前のレバーを操作し、その場に残ろう"
	var who: String = NAMES[keeper(d)]
	var other: String = NAMES[1-keeper(d)]
	if not d.feeding: return who+("は持ち場で長押しして復旧" if d.press else "はレバーに戻って送電")
	if d.returning: return who+"は対岸で長押し　"+other+"も渡ろう"
	if g.rest[1-d.holder]>=4:
		return other+("は端末を長押しして交代" if d.press else "は対岸の端末を操作")
	if d.kind=="switchlift":
		if d.rider: return who+"はその場に残り、"+other+"は上の端末へ"
		if g.aboard(1-d.holder,d.order[2]): return "搭乗確認　"+who+"はレバーをもう一度操作"
		return who+"はレバーに残り、"+other+"はリフトへ"
	var order: String = who+("は長押し" if d.press else "はその場で待機")
	return order+("　残り %.1f 秒"%d.remaining if d.remaining>=0 else "　"+other+"は対岸へ")

static func hint(g,d: Dictionary) -> String:
	if d.holder<0 and d.press: return "手前の端末を長押し。渡った相棒が右の端末を長押ししたら交代しよう。"
	if d.holder<0: return "レバーを操作したら、その場に残ろう。先に渡りたいときは台の右端へ。"
	if not d.feeding or d.kind=="switchlift": return objective(g,d)
	if d.returning: return NAMES[keeper(d)]+"は対岸で長押しを続けよう。二人がそろったら離してOK。"
	if d.press: return NAMES[d.holder]+"は手前で長押し。"+NAMES[1-d.holder]+"は対岸で長押しして送電を引き継ごう。"
	return NAMES[d.holder]+"は左のレバーから動かず、"+NAMES[1-d.holder]+"は渡って右の端末を操作しよう。"

# Keep the two names in the same on-screen order across the handoff.
# Direction, text and remaining charge all convey the state independently.
static func paint(h,g,d: Dictionary) -> void:
	if not active(d): return
	var i := keeper(d)
	var tint: Color = h.YELLOW if i==0 else h.MINT
	var c: Color = tint if d.feeding else Color("ff876a")
	var side := -1.0 if d.returning else 1.0
	var p := Vector2(836,122)
	var box := Rect2(476,87,720,70)
	h._ink_rect(box.grow(2),c,12)
	h._ink_rect(box,Color("061523f5"),11)
	var point := p-Vector2(side*231,0)
	var key := "X" if not Input.get_connected_joypads().is_empty() else ("E" if i==0 else "Enter")
	var player: bool = not g.is_auto(i) and not (g.host and g.host.library.playing)
	var prompt := "持ち場を維持" if d.feeding else "持ち場へ戻る"
	if d.press and at_post(g,d,i,int(d.returning)):
		prompt = key+" 長押し" if player else "長押し中" if d.feeding else "送電待ち"
	elif d.kind=="switchlift" and d.feeding and not d.rider and g.aboard(1-i,d.order[2]):
		prompt = key+" で上昇" if player else "リフト操作"
	h._text(NAMES[i]+"　"+prompt,point,23,c)
	var other := "橋を渡る"
	if not d.feeding: other = "足場に注意" if d.charge>0 else "送電待ち"
	elif d.kind=="switchlift" and not d.rider: other = "リフトに乗る"
	elif not d.returning and g.rest[1-i]>=4: other = "長押しで交代" if d.press else "端末を操作"
	h._text(NAMES[1-i]+"　"+other,p+Vector2(side*231,0),22,h.WHITE)
	var state := "返送中" if d.returning else "送電中"
	if not d.feeding: state = "残り %.1f 秒"%d.charge if d.charge>0 else "送電停止"
	h._text(state,p-Vector2(0,12),20,c)
	for n in 9:
		var q := p+Vector2((n-4)*side*17,14)
		var tooth := PackedVector2Array([q-Vector2(4*side,7),q+Vector2(3*side,0),q+Vector2(-4*side,7)])
		var lit: bool = n<ceili(9*d.charge/GRACE)
		var pulse: bool = d.feeding and n==int(g.station_time*10)%9
		h.draw_polyline(tooth,h.WHITE if pulse else c if lit else h.CAP,4)
