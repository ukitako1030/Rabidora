extends RefCounted
## The order and the save cursor never contain a solution or an AI response.
const TITLES := {
	"language":"多言語読解", "circuit":"電気回路", "logs":"通信ログ", "restore":"文章復元",
	"logic":"論理推理", "emergency":"非常電源", "shadow":"カップの影", "face":"人物の違和感",
	"space":"立体認識", "motion":"縞の流れ", "cube":"回転立方体", "dots":"動く隠し絵"
}
const TOUR := ["language","face","circuit","shadow","logs","motion","restore","space","logic","dots","emergency","cube"]
## Keys are the last rooms of chapters 01, 03, 06 and 09 in story order.
## Values are fallbacks for old saves with a layout but no question list.
const INTRO := 27
const BREAKS := {INTRO:"shadow",29:"emergency",18:"face",22:"dots"}
const VISUAL := ["shadow","face","space","motion","cube","dots"]
const READING := ["language","circuit","logs","restore","logic","emergency"]
const OPENERS := ["shadow","face","dots"]
const SHORT := [0,1,3,5,7]
const FULL := [0,1,4,8,12]

static func _shuffle(items: Array, rng: RandomNumberGenerator) -> Array:
	var result := items.duplicate()
	for i in range(result.size()-1,0,-1):
		var j := rng.randi_range(0,i)
		var tmp = result[i]
		result[i] = result[j]
		result[j] = tmp
	return result

static func hybrid(player_mode: int, ai: Array) -> bool:
	return player_mode in [1,2] and ai[2-player_mode]

static func _opening_order(pool: Array, rng: RandomNumberGenerator) -> Array:
	var first: String = OPENERS[rng.randi_range(0,OPENERS.size()-1)]
	var rest := pool.duplicate()
	rest.erase(first)
	return [first]+_shuffle(rest,rng)

## Rebuild the same shuffled deck at every break without reseeding gameplay RNG.
static func story(stage: int, player_mode: int, ai: Array, draw_seed: int) -> Array:
	var section := BREAKS.keys().find(stage)
	if section<0: return []
	var rng := RandomNumberGenerator.new()
	rng.seed = draw_seed
	var deck := []
	var offsets := SHORT
	if player_mode==3:
		# A local guide or ATLAS participant only handles emergency power.
		if not (ai[0] and ai[1]): return ["emergency"] if stage==INTRO else []
		var reading := _shuffle(READING,rng).slice(0,5)
		var visual := _shuffle(VISUAL,rng).slice(0,2)
		deck = _shuffle(reading+visual,rng)
	elif hybrid(player_mode,ai):
		# Alternate roles, beginning with a quick observation or a joint inspection.
		offsets = FULL
		var visual := _opening_order(VISUAL,rng)
		var reading := _shuffle(READING,rng)
		var inspect_first := rng.randf()<0.5
		if inspect_first:
			reading.erase("emergency")
			reading.push_front("emergency")
		for i in visual.size():
			deck.append_array([reading[i],visual[i]] if inspect_first else [visual[i],reading[i]])
	else:
		deck = _opening_order(VISUAL+["emergency"],rng)
	return deck.slice(offsets[section],offsets[section+1])

## A human may resume a hybrid save without an AI. Keep the cursor and any
## compatible questions, replacing only remaining AI-oriented text tasks.
static func for_humans(data: Array, start: int, draw_seed: int) -> Array:
	var available := VISUAL+["emergency"]
	for kind in data: available.erase(kind)
	var rng := RandomNumberGenerator.new()
	rng.seed = draw_seed
	var result := data.duplicate()
	for i in range(start,result.size()):
		if result[i] in READING and result[i]!="emergency":
			result[i] = available.pop_at(rng.randi_range(0,available.size()-1))
	return result

static func saved(stage: int, data: Variant) -> Array:
	if stage not in BREAKS or not data is Array: return []
	# v1.14 had up to four questions after 03 and three after 09.
	if data.is_empty() or data.size()>(1 if stage==INTRO else 4): return []
	for kind in data:
		if not kind is String or not TITLES.has(kind) or data.count(kind)!=1: return []
	return data
