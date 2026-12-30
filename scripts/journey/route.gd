extends RefCounted
## Physical room IDs stay stable for old saves, the link protocol and replay files.
const Chapters := preload("res://scripts/chapters.gd")
const ROOMS := [[],[1,2,27],[3,4,28],[5,6,29],[7,30,8],[9,10,31,11],[17,32,18],[19,33,20],[34,21],[35,22],[23,24,36],[25,37],[38,26],[12],[13],[14],[15],[16]]
const NEW_WINGS := 27
const LAST_ROOM := 38
const SCENERY := [2,4,6,7,10,18,19,21,22,23,25,26]
const WING_NAMES := ["釣り合いの回廊","灯りの水路","上昇気流","送電線を追って","中枢への搬入路","中継塔の回廊","双方向の回線","共鳴路","瞳の防壁","蒸気の運搬路","反響する足場","最終放熱路"]

static func scenery(id: int) -> int:
	return SCENERY[id-NEW_WINGS] if id>=NEW_WINGS else id

static func area(id: int) -> String:
	return WING_NAMES[id-NEW_WINGS] if id>=NEW_WINGS else Chapters.ROOMS[id].zone
const TITLES := ["","二人分の重さ","灯りを返す","風を起こす二人","最後の一系統","中枢の再起動",
	"声の届く高さ","離れても届く","ふたりの周波数","ATLASの瞳","息を吹き返す工場","足もとの残響","炉心の鼓動"]
const OBJECTIVES := ["","二枚の感圧床に、二人分の重さを届けよう","天秤で高台を目指し、相棒を迎えに行こう",
	"上の階まで電気を届けよう","灯りをつないで、階段の先へ","箱の重さで吸気口を開こう","風をつかまえて、塔のてっぺんへ",
	"途切れた電力を対岸に届けよう","一つの電源で橋とリフトを動かそう","配管と屋根、上下の回路をつなごう",
	"天秤と移動床で中枢へ渡ろう","二人の信号を中央に集めよう","台車に二人で乗って対岸へ","貨物を計量台まで運ぼう",
	"一つずつ時計を動かし、中継島を渡ろう","交代で二つの隔壁をくぐろう","天窓へ続く昇降床を動かそう",
	"相棒にだけ見える図形を伝え合おう","空の信号を地上へ届けよう","配管から屋根に信号を通そう",
	"送り手を交代して、二本の回線をつなごう","二つの道を登り、パンドラリンクを起動しよう",
	"照準を避けて、ATLASに声を届けよう","ベルトの流れを取り戻そう","圧縮機を動かし、上の通路へ",
	"崩れる床を支えて、相棒に道を返そう","蒸気を避けて炉心を冷やし、一緒に帰ろう",
	"二人の重さを使い分けて回廊を渡ろう","灯りで互いの足場を照らし、水路を越えよう",
	"空と地上に分かれて、向かい風を味方につけよう","移動床に電力を引き継いで送電線の先へ",
	"搬入路で二人の力を合わせ、中枢へたどり着こう","中継塔を抜けて空へつなごう",
	"経路を切り替えて相棒の道を作ろう","二つの信号を重ね、共鳴路を渡ろう","防壁を開いてATLASの瞳へ",
	"蒸気を抜き、搬送路を乗り継ごう","足音をつないで崩れる足場の先へ","放熱路を渡り、最後の炉心へ"]
const HANDOFF := {1:"二人の重みで天秤が動き始めた",3:"上の灯りが暗い階段を照らす",5:"箱の重みで塔に風が届いた",
	7:"残る電力は一系統。次は二人で使おう",9:"上下の電流が中枢へ流れ込む",10:"最深部から二人の信号が返ってくる",
	17:"受信成功。中継塔を抜けて空へ",19:"向こう岸からも呼びかけが聞こえる",23:"シリンダーが圧縮室に着いた",
	2:"天秤が奥の回廊も動かした",4:"流れ始めた光を追いかけよう",6:"塔を抜けた風が回廊へ吹き込む",
	30:"あとは橋とリフトに電気を届けよう",31:"二人分の信号を中枢へ",
	32:"空から返事を送れるよ",33:"両岸の回線がつながった",34:"二つの波が重なり始めた",35:"防壁の奥で瞳が開く",
	24:"空気が搬送路に届いた",25:"足音がもっと奥から返ってくる",38:"炉心の音がすぐそこに聞こえる"}
const OUTCOMES := {1:"二人の重みで、高台へ！",2:"下の道にも灯りが戻った",3:"風に乗って、塔頂へ！",4:"最後の電力、届いた！",
	5:"中枢が目を覚ました",6:"空からの返事が届いた！",7:"双方向の回線、復旧！",8:"パンドラリンク、起動！",
	9:"ATLAS「聞こえてるよ」",10:"工場が息を吹き返した",11:"二人の足場がつながった",12:"炉心に、穏やかな鼓動が戻る"}
var active := false
var level := 1
var checkpoint := 0
var extra_checkpoint := 0
var completed := {}
var best := {}
var collected := {}
var saved_time := 0.0
var saved_falls := 0
var saved_count := 0
var carried_time := 0.0
var carried_falls := 0
var carried_count := 0
var assisted := false
var guidance := false
var last_objective := ""
var idle := 0.0
var hint_left := 0.0

static func level_of(room_id: int) -> int:
	for n in range(1,ROOMS.size()):
		if room_id in ROOMS[n]: return n
	return 0

static func title(n: int) -> String:
	return TITLES[n] if n <= 12 else Chapters.ROOMS[ROOMS[n][0]].title

static func label(n: int) -> String:
	return "物語 %02d" % n if n <= 12 else "EX %02d" % (n-12)

static func section(room_id: int) -> String:
	var rooms: Array = ROOMS[level_of(room_id)]
	return "   %d/%d" % [rooms.find(room_id)+1,rooms.size()] if rooms.size()>1 else ""

static func next_room(room_id: int) -> int:
	var n := level_of(room_id)
	var rooms: Array = ROOMS[n]
	if room_id != rooms.back(): return rooms[rooms.find(room_id)+1]
	return 0 if n in [12,17] else ROOMS[n+1][0]

func select(n: int, resume := false) -> int:
	active = true
	level = n
	assisted = false
	var keep: bool = resume and checkpoint in ROOMS[n]
	carried_time = saved_time if keep else 0.0
	carried_falls = saved_falls if keep else 0
	carried_count = saved_count if keep else 0
	return checkpoint if keep else ROOMS[n][0]

func bookmark(room_id: int) -> void:
	if level > 12:
		extra_checkpoint = room_id
		return
	checkpoint = room_id
	saved_time = carried_time
	saved_falls = carried_falls
	saved_count = carried_count

func finish_section(g, save: bool) -> bool:
	carried_time += g.play_time
	carried_falls += g.attempts
	carried_count += int(g.signal_found)
	if not save: return false
	if g.signal_found:
		collected[str(g.stage)] = true
	var following := next_room(g.stage)
	if g.stage != ROOMS[level].back():
		bookmark(following)
		return false
	var id := str(level)
	completed[id] = true
	if level > 12:
		extra_checkpoint = following if following else 12
	else:
		checkpoint = following if following else 1
		saved_time = 0.0
		saved_falls = 0
		saved_count = 0
	if id in best and float(best[id]) <= carried_time: return false
	best[id] = carried_time
	return true

func load_save(cfg: ConfigFile) -> void:
	var user_data = cfg.get_value("journey","completed",{})
	if user_data is Dictionary: completed = user_data
	user_data = cfg.get_value("journey","best",{})
	if user_data is Dictionary: best = user_data
	user_data = cfg.get_value("journey","collected",{})
	if user_data is Dictionary: collected = user_data
	checkpoint = int(cfg.get_value("journey","room",0))
	if checkpoint<0 or checkpoint>LAST_ROOM: checkpoint = 0
	if checkpoint in range(12,17): checkpoint = 0
	if int(cfg.get_value("journey","layout",1))<2:
		# Retain the short-course records separately. EX timings are still comparable.
		var previous := {}
		best = best.duplicate()
		for n in range(1,13):
			if str(n) in best:
				previous[str(n)] = best[str(n)]
				best.erase(str(n))
		if not previous.is_empty(): cfg.set_value("journey","short_course_best",previous)
		checkpoint = {8:30,11:31,18:32,20:33,21:34,22:35,26:38}.get(checkpoint,checkpoint)
	elif int(cfg.get_value("journey","layout",1))==2:
		var old_times := {}
		for n in [3,4,5,6,8,9,10,11,12]:
			var key := str(n)
			if key in best:
				old_times[key] = best[key]
				best.erase(key)
		if not old_times.is_empty(): cfg.set_value("journey","v16_best",old_times)
	if int(cfg.get_value("journey","layout",1)) in [2,3]:
		var pre_puzzle := {}
		for key in ["5","7","12"]:
			if best.has(key):
				pre_puzzle[key] = best[key]
				best.erase(key)
		if not pre_puzzle.is_empty(): cfg.set_value("journey","before_puzzles_best",pre_puzzle)
	if int(cfg.get_value("journey","layout",1)) < 5:
		var before_hold := {}
		for n in [3,4,5,10,11,12]:
			var key := str(n)
			if best.has(key):
				before_hold[key] = best[key]
				best.erase(key)
		if not before_hold.is_empty(): cfg.set_value("journey","before_hold_best",before_hold)
	extra_checkpoint = int(cfg.get_value("journey","extra",0))
	if extra_checkpoint not in range(12,17): extra_checkpoint = 0
	if checkpoint and checkpoint != ROOMS[level_of(checkpoint)][0]:
		saved_time = maxf(0,float(cfg.get_value("journey","seconds",0)))
		saved_falls = maxi(0,int(cfg.get_value("journey","falls",0)))
		saved_count = clampi(int(cfg.get_value("journey","count",0)),0,ROOMS[level_of(checkpoint)].find(checkpoint))
	guidance = bool(cfg.get_value("journey","guide",false))

func store(cfg: ConfigFile) -> void:
	cfg.set_value("journey","layout",5)
	cfg.set_value("journey","completed",completed)
	cfg.set_value("journey","best",best)
	cfg.set_value("journey","collected",collected)
	cfg.set_value("journey","room",checkpoint)
	cfg.set_value("journey","extra",extra_checkpoint)
	cfg.set_value("journey","seconds",saved_time)
	cfg.set_value("journey","falls",saved_falls)
	cfg.set_value("journey","count",saved_count)
	cfg.set_value("journey","guide",guidance)

func tick(g, dt: float) -> void:
	var objective: String = g.objective()
	if g.has_method("role_choices") and g.here().get("remaining",-1.0)>=0:
		# Tenths on a discharging bridge are not separate objectives.
		objective = "crossing_%d"%g.stretch
	if objective != last_objective:
		idle = 0
		hint_left = 0
		last_objective = objective
	idle += dt
	hint_left = maxf(0,hint_left-dt)

func hint(g) -> String:
	if g.has_method("journey_hint"):
		return g.journey_hint()
	return g.objective()

func mission(g) -> String:
	if guidance or hint_left > 0: return hint(g)
	# Give the pair time to discuss the board. An explicit hint can reveal a solution.
	if "power_gate" in g and g.power_gate: return g.objective()
	if g.stage>=29 and idle>16: return hint(g)
	if g.stage>=NEW_WINGS: return g.objective()
	if g.stage==6 and "relay_power" in g.flags and g.route.is_empty(): return hint(g)
	if g.has_method("_special") and not g._special().is_empty(): return g.objective()
	if g.door >= 1: return "二人で光る出口に入ろう"
	if idle > 14 or g.stage in [14,17,18,19,20,21,22,25,26]: return g.objective()
	return OBJECTIVES[g.stage]
