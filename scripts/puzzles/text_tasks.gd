extends RefCounted

const CLUE_TAGS := ["EN", "FR", "ZH", "KO", "HI"]
const PROFILE_NAMES := ["トワ", "ナギ", "ユイ", "レオ", "ミナ", "リオ"]
const PROFILE_CASES := [
	{
		"title": "五言語の帰還証",
		"question": "五つの証言が指す帰還者は誰？",
		"header": "照合表　名前｜道具・紋章・外套・鍵・出発",
		"marks": [["灯", "鈴"], ["丸", "星"], ["白", "黒"], ["銀", "銅"], ["朝", "夜"]],
		"clues": [
			["They carried a lantern.", "They carried a bell."],
			["Son insigne était rond.", "Son insigne avait la forme d’une étoile."],
			["斗篷不是黑色。", "斗篷不是白色。"],
			["은색 열쇠를 가지고 있었다.", "구리색 열쇠를 가지고 있었다."],
			["प्रस्थान सुबह हुआ।", "प्रस्थान रात को हुआ।"],
		],
		"translations": [
			["灯を持っていた。", "鈴を持っていた。"],
			["紋章は丸かった。", "紋章は星形だった。"],
			["外套は黒ではなかった。", "外套は白ではなかった。"],
			["銀色の鍵を持っていた。", "銅色の鍵を持っていた。"],
			["朝に出発した。", "夜に出発した。"],
		],
	},
	{
		"title": "五言語の積荷票",
		"question": "五つの伝票が指す積荷はどれ？",
		"header": "照合表　荷名｜箱材・印・保管・搬入口・中身",
		"marks": [["木", "鉄"], ["月", "星"], ["冷", "常"], ["東", "西"], ["本", "布"]],
		"clues": [
			["The crate is made of wood.", "The crate is made of iron."],
			["Le cachet représente une lune.", "Le cachet représente une étoile."],
			["这批货需要冷藏。", "这批货在常温下保存。"],
			["동쪽 입구로 들어왔다.", "서쪽 입구로 들어왔다."],
			["बक्से में किताबें हैं।", "बक्से में कपड़ा है।"],
		],
		"translations": [
			["木製の箱に入っている。", "鉄製の箱に入っている。"],
			["印には月が描かれている。", "印には星が描かれている。"],
			["冷蔵保存する。", "常温で保存する。"],
			["東の搬入口を通った。", "西の搬入口を通った。"],
			["箱に本が入っている。", "箱に布が入っている。"],
		],
		"names": ["牡羊", "燕", "海猫", "鹿", "子狐", "梟"],
	},
	{
		"title": "五言語の採集記録",
		"question": "五つの記録が指す標本はどれ？",
		"header": "照合表　標本名｜色・形・産地・表面・硬さ",
		"marks": [["赤", "青"], ["角", "丸"], ["山", "浜"], ["滑", "粗"], ["硬", "軟"]],
		"clues": [
			["The specimen was red.", "The specimen was blue."],
			["Le spécimen avait des angles.", "Le spécimen était rond."],
			["标本采自山里。", "标本采自海滩。"],
			["표면이 매끄러웠다.", "표면이 거칠었다."],
			["नमूना कठोर था।", "नमूना मुलायम था।"],
		],
		"translations": [
			["標本は赤かった。", "標本は青かった。"],
			["標本は角ばっていた。", "標本は丸かった。"],
			["山で採集された。", "浜で採集された。"],
			["表面は滑らかだった。", "表面は粗かった。"],
			["標本は硬かった。", "標本は柔らかかった。"],
		],
		"names": ["小雨", "夏雲", "凪波", "黄昏", "朝霧", "初雪"],
	},
]

const SWITCHES := "ABCDEFGH"
const CHANNELS := ["赤", "緑", "青"]
const LOG_CASES := [
	["水門の試験ログ", "開門", ["圧", "流", "温"]],
	["孵卵器の試験ログ", "加温", ["熱", "湿", "風"]],
	["観測塔の試験ログ", "起動", ["光", "音", "速"]],
	["標本庫の試験ログ", "解錠", ["熱", "圧", "光"]],
	["船渠の試験ログ", "排水", ["深", "潮", "流"]],
]

const RESTORE_CASES := [
	["雨水採取の手順書", "採った雨を受け皿から測定器へ移す。",
		["空の受け皿を屋根の下へ運ぶ。", "屋根の下に据えた受け皿に採取管をつなぐ。",
		"管を開き、受け皿に雨水を集める。", "集めた雨水を測定器の容器へ移す。",
		"測定器が示した水量を台帳に記す。"]],
	["灯台点検の手順書", "外したレンズは洗い、乾かしてから戻す。",
		["灯を消し、レンズを台座から外す。", "外したレンズを洗い場の水ですすぐ。",
		"濡れたレンズを乾燥台で乾かす。", "乾いたレンズを台座に取り付ける。",
		"取り付けたレンズ越しに灯の光を確かめる。"]],
	["録音復旧の手順書", "複製を変換した後、雑音を除去して書き出す。",
		["古い録音データを作業用に複製する。", "複製したデータを新しい形式に変換する。",
		"変換した録音から無音区間を探す。", "見つけた無音区間を基準に雑音を除去する。",
		"雑音を除去した録音を書き出す。"]],
	["星図製本の手順書", "乾いた星図を折り、穴を開けて綴じる。",
		["星図の版にインクを塗る。", "インクを塗った版から紙へ星図を刷る。",
		"刷った紙を乾燥棚で乾かす。", "乾いた紙を折り、折り目に綴じ穴を開ける。",
		"綴じ穴に糸を通して星図をまとめる。"]],
	["貝殻展示の手順書", "水ですすいだ貝殻を乾かし、展示札を付ける。",
		["浜で拾った貝殻を流し台へ置く。", "流し台に置いた貝殻の砂を水ですすぐ。",
		"濡れた貝殻を乾燥かごへ移す。", "乾いた貝殻を展示箱に入れる。",
		"貝殻を入れた展示箱の縁に名札を付ける。"]],
	["時計工房の手順書", "測った寸法で裁断し、枠にはめて取り付ける。",
		["時計からガラスの割れた枠を外す。", "外した枠から破片を除き、内側を測る。",
		"測った寸法に合わせて新しいガラスを切る。", "切り出したガラスを枠にはめる。",
		"ガラスが入った枠を時計に取り付ける。"]],
	["夜行列車の業務記録", "連絡を受けて番線を変え、表示後に放送する。",
		["係員が到着番線の変更連絡を受ける。", "連絡に従って案内端末で番線を変更する。",
		"端末に入力した新しい番線を表示板に送る。", "表示板に出た新しい番線を確認する。",
		"確認した番線をホームの放送で案内する。"]],
	["観測写真の現像記録", "フィルムを現像して乾かし、読み取る。",
		["カメラから露光済みフィルムを取り出す。", "取り出したフィルムを現像液に浸す。",
		"現像したフィルムを干して乾かす。", "乾いたフィルムを読み取り機に通す。",
		"読み取った画像に観測時刻を記録する。"]],
	["船庫の補修記録", "板を剥がしたあと、型紙を作って板を替える。",
		["傷んだ床板を船庫から剥がす。", "剥がした板の輪郭を型紙に写す。",
		"型紙に沿って交換用の板を切る。", "切った板を剥がした跡にはめる。",
		"はめた板の表面に防水塗料を塗る。"]],
	["瓶詰めの作業記録", "濾した果汁を詰め、栓を閉めて日付を付ける。",
		["果物を搾って容器に果汁を集める。", "集めた果汁を布で濾す。",
		"濾した果汁を瓶へ注ぐ。", "果汁を入れた瓶の栓を閉める。",
		"栓を閉めた瓶に作業日を記した札を貼る。"]],
]

const LOGIC_CASTS := [
	["葵", "凛", "澪", "蓮", "紬", "桜"],
	["空", "陸", "楓", "遥", "凪", "玲"],
	["椿", "蘭", "柊", "榛", "杏", "梓"],
]

# Each case uses seat numbers in the constraints. Names and clue order vary per problem.
const SEAT_CASES := [
	[["left", 3, 5], ["gap", 3, 2], ["xor", 1, 4, 3, 2],
		["same_gap", 0, 3, 5, 2], ["same_gap", 4, 3, 1, 2],
		["same_gap", 5, 4, 1, 0], ["closer", 2, 4, 5]],
	[["left", 0, 4], ["xor", 3, 0, 2, 4], ["same_gap", 3, 2, 1, 0],
		["same_gap", 4, 1, 2, 5], ["same_gap", 4, 2, 1, 3],
		["closer", 3, 2, 0], ["closer", 5, 3, 1]],
	[["left", 2, 4], ["xor", 1, 5, 3, 2], ["xor", 2, 1, 0, 5],
		["xor", 4, 3, 0, 2], ["parity", 1, 0],
		["same_gap", 3, 4, 2, 1], ["closer", 5, 4, 3]],
	[["left", 3, 4], ["between", 3, 5, 1], ["between", 4, 5, 0],
		["xor", 1, 0, 2, 4], ["same_gap", 2, 0, 1, 3],
		["closer", 5, 2, 1], ["closer", 5, 4, 2]],
	[["left", 1, 3], ["between", 3, 1, 4], ["implies", 2, 5, 0, 3],
		["parity", 4, 1], ["same_gap", 2, 4, 5, 3], ["closer", 1, 0, 4],
		["closer", 2, 0, 5], ["closer", 5, 4, 1]],
	[["left", 0, 5], ["gap", 3, 4], ["between", 4, 5, 2],
		["xor", 3, 4, 5, 1], ["same_gap", 0, 1, 4, 5],
		["same_gap", 2, 0, 5, 3], ["closer", 5, 1, 0]],
	[["left", 0, 5], ["between", 3, 2, 4], ["xor", 0, 3, 4, 2],
		["xor", 1, 2, 5, 4], ["xor", 2, 0, 1, 3], ["implies", 1, 0, 3, 2],
		["same_gap", 0, 1, 3, 4], ["closer", 3, 4, 1]],
	[["left", 2, 4], ["between", 2, 0, 5], ["xor", 4, 2, 0, 1],
		["xor", 5, 3, 1, 2], ["implies", 4, 1, 0, 5],
		["same_gap", 1, 4, 2, 5], ["same_gap", 3, 5, 4, 2], ["closer", 3, 2, 1]],
]

static var _seat_distractors: Dictionary = {}


static func make(kind: String, seed_id: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_id
	match kind:
		"language": return _language(rng)
		"circuit": return _circuit(rng)
		"logs": return _logs(rng)
		"restore": return _restore(rng)
		"logic": return _logic(rng)
	return {}


static func _shuffle(items: Array, rng: RandomNumberGenerator) -> void:
	for i in range(items.size() - 1, 0, -1):
		var other := rng.randi_range(0, i)
		var item: Variant = items[i]
		items[i] = items[other]
		items[other] = item


static func _result(title: String, question: String, lines: Array, options: Array,
		correct: String, reason: String, translations: Array = []) -> Dictionary:
	var text_lines: Array[String] = []
	var choices: Array[String] = []
	text_lines.assign(lines)
	choices.assign(options)
	var result := {
		"title": title, "question": question, "lines": text_lines, "options": choices,
		"solution": choices.find(correct), "reason": reason,
	}
	if not translations.is_empty():
		var translated: Array[String] = []
		translated.assign(translations)
		result["translations"] = translated
	return result


static func _language(rng: RandomNumberGenerator) -> Dictionary:
	var case_data: Dictionary = PROFILE_CASES[rng.randi_range(0, PROFILE_CASES.size() - 1)]
	var target := rng.randi_range(0, 31)
	var profiles: Array = case_data.get("names", PROFILE_NAMES).duplicate()
	_shuffle(profiles, rng)
	var lines: Array = []
	var translations: Array = []
	for i in CLUE_TAGS.size():
		var value := (target >> i) & 1
		lines.append("%s  %s" % [CLUE_TAGS[i], case_data.clues[i][value]])
		translations.append("%s  %s" % [CLUE_TAGS[i], case_data.translations[i][value]])
	var rows: Array[String] = []
	for i in profiles.size():
		# Each decoy differs in just one column, so every language clue is needed.
		var fields := target if i == 0 else target ^ (1 << (i - 1))
		var symbols: Array[String] = []
		for column in CLUE_TAGS.size():
			symbols.append(case_data.marks[column][(fields >> column) & 1])
		rows.append("%s｜%s" % [profiles[i], " ".join(symbols)])
	_shuffle(rows, rng)
	var correct: String = profiles[0]
	_shuffle(profiles, rng)
	for output in [lines, translations]:
		output.append(case_data.header)
		for i in range(0, rows.size(), 2):
			output.append("%s　　%s" % [rows[i], rows[i + 1]])
	return _result(case_data.title, case_data.question, lines, profiles, correct,
		"%sの行だけが五つの条件をすべて満たす。" % correct, translations)


static func _circuit(rng: RandomNumberGenerator) -> Dictionary:
	var patterns: Array[int] = []
	for mask_value in range(1, 256):
		if _switch_text(mask_value).length() == 4:
			patterns.append(mask_value)
	for attempt in 96:
		var wiring: Array = []
		for i in SWITCHES.length():
			wiring.append(rng.randi_range(1, 7))
		var target: int = patterns[rng.randi_range(0, patterns.size() - 1)]
		var switches: Array = range(SWITCHES.length())
		_shuffle(switches, rng)
		var interlock := 1 << int(switches[0])
		for switch_index in switches:
			var bit := 1 << int(switch_index)
			if bool(target & interlock) != bool(target & bit):
				interlock |= bit
				break
		var expected := _switch_counts(target, wiring, interlock)
		if 0 in expected:
			continue
		var decoys := _circuit_decoys(patterns, target, wiring, interlock, expected, rng)
		if not decoys.is_empty():
			return _circuit_result(wiring, target, interlock, expected, decoys, rng)

	# A verified fallback topology, relabeled to preserve the seed variation.
	var order: Array = range(SWITCHES.length())
	_shuffle(order, rng)
	var channel_order: Array = range(CHANNELS.size())
	_shuffle(channel_order, rng)
	var base := [7, 4, 7, 5, 6, 3, 5, 2]
	var wiring: Array = []
	var target := 0
	var interlock := 0
	for i in order.size():
		var connections := 0
		for channel in CHANNELS.size():
			connections |= ((base[order[i]] >> channel) & 1) << int(channel_order[channel])
		wiring.append(connections)
		if order[i] in [1, 2, 3, 6]:
			target |= 1 << i
		if order[i] in [0, 3]:
			interlock |= 1 << i
	var expected := _switch_counts(target, wiring, interlock)
	return _circuit_result(wiring, target, interlock, expected,
		_circuit_decoys(patterns, target, wiring, interlock, expected, rng), rng)


static func _switch_text(mask_value: int) -> String:
	var labels := ""
	for i in SWITCHES.length():
		if mask_value & (1 << i):
			labels += SWITCHES[i]
	return labels


static func _switch_counts(mask_value: int, wiring: Array, interlock: int) -> Array[int]:
	var counts: Array[int] = [0, 0, 0, 0]
	for i in wiring.size():
		if mask_value & (1 << i):
			for channel in CHANNELS.size():
				counts[channel] += int(bool(int(wiring[i]) & (1 << channel)))
			counts[3] += int(bool(interlock & (1 << i)))
	return counts


static func _circuit_decoys(patterns: Array[int], target: int, wiring: Array,
		interlock: int, expected: Array[int], rng: RandomNumberGenerator) -> Array:
	var by_failure: Array = [[], [], [], []]
	for pattern in patterns:
		if pattern == target:
			continue
		var counts := _switch_counts(pattern, wiring, interlock)
		var failures: Array[int] = []
		for i in counts.size():
			if counts[i] != expected[i]:
				failures.append(i)
		if failures.is_empty():
			return []
		if failures.size() == 1:
			by_failure[failures[0]].append(pattern)
	var decoys: Array = []
	var remaining: Array = []
	for bucket in by_failure:
		if bucket.is_empty():
			return []
		_shuffle(bucket, rng)
		decoys.append(bucket.pop_back())
		remaining.append_array(bucket)
	if remaining.is_empty():
		return []
	decoys.append(remaining[rng.randi_range(0, remaining.size() - 1)])
	return decoys


static func _circuit_result(wiring: Array, target: int, interlock: int,
		expected: Array[int], decoys: Array, rng: RandomNumberGenerator) -> Dictionary:
	var lines: Array = [
		"配線表　入れたスイッチは接続先すべてに各１本通電。",
	]
	for i in range(0, wiring.size(), 2):
		var row: Array[String] = []
		for j in range(i, i + 2):
			var connections := ""
			for channel in CHANNELS.size():
				if int(wiring[j]) & (1 << channel):
					connections += CHANNELS[channel]
			row.append("%s → %s" % [SWITCHES[j], connections])
		lines.append("　　　".join(row))
	var pair := _switch_text(interlock)
	lines.append("通電本数は 赤%d本・緑%d本・青%d本。" % [expected[0], expected[1], expected[2]])
	lines.append("%s と %s は片方だけ入れる。" % [pair[0], pair[1]])
	var correct := _switch_text(target)
	var options: Array = [correct]
	for decoy in decoys:
		options.append(_switch_text(decoy))
	_shuffle(options, rng)
	return _result("三系統の配線試験", "条件を満たすように入れる４つのスイッチは？",
		lines, options, correct, "%sなら赤%d・緑%d・青%dで、%sと%sの片方だけが入る。" %
		[correct, expected[0], expected[1], expected[2], pair[0], pair[1]])


static func _logs(rng: RandomNumberGenerator) -> Dictionary:
	var case_data: Array = LOG_CASES[rng.randi_range(0, LOG_CASES.size() - 1)]
	var labels: Array = case_data[2].duplicate()
	_shuffle(labels, rng)
	var even := rng.randi_range(0, 1) == 0
	var high := rng.randi_range(9, 11)
	var low := rng.randi_range(10, 12)
	var rules := [
		"%s＞%s" % [labels[0], labels[1]],
		"%sは%s数" % [labels[2], "偶" if even else "奇"],
		"%s＋%s≧%d" % [labels[0], labels[1], high],
		"%s＋%s≦%d" % [labels[0], labels[2], low],
	]
	var buckets: Array = []
	for i in 16:
		buckets.append([])
	for a in range(1, 10):
		for b in range(1, 10):
			for c in range(1, 10):
				var flags := int(a > b) | (int((c % 2 == 0) == even) << 1)
				flags |= (int(a + b >= high) << 2) | (int(a + c <= low) << 3)
				buckets[flags].append([a, b, c])

	var checks: Array = [1, 2, 4, 8]
	_shuffle(checks, rng)
	var first: int = checks[0]
	var second: int = checks[1]
	var third: int = checks[2]
	var correct := ""
	var options: Array = []
	for a in rules.size():
		for b in range(a + 1, rules.size()):
			var option := "%s・%s" % [rules[a], rules[b]]
			options.append(option)
			if ((1 << a) | (1 << b)) == (first | second):
				correct = option
	var records: Array = []
	# Successes fit three conditions. The failures rule out the extra condition
	# and make both parts of the correct rule necessary.
	for flags in [first | second | third, 15, first | third, second | third]:
		var matching: Array = buckets[flags]
		_shuffle(matching, rng)
		for i in 2:
			var values: Array = matching[i]
			var state: String = case_data[1] if (flags & (first | second)) == (first | second) else "拒否"
			records.append("%s%d  %s%d  %s%d　→　%s" %
				[labels[0], values[0], labels[1], values[1], labels[2], values[2], state])
	_shuffle(records, rng)
	_shuffle(options, rng)
	records.push_front("２条件を両方満たすと%s。以下は試験結果。" % case_data[1])
	return _result(case_data[0], "すべての試験結果に一致する規則は？", records, options,
		correct, "全ての%s例で%sが成立し、拒否例では少なくとも片方が不成立。" %
		[case_data[1], correct])


static func _restore(rng: RandomNumberGenerator) -> Dictionary:
	var case_data: Array = RESTORE_CASES[rng.randi_range(0, RESTORE_CASES.size() - 1)]
	var fragments: Array = case_data[2]
	var labels: Array = range(fragments.size())
	_shuffle(labels, rng)
	var lines: Array = []
	var sequence: Array[String] = []
	sequence.resize(fragments.size())
	for i in fragments.size():
		var label := SWITCHES[i]
		var slot: int = labels[i]
		sequence[slot] = label
		lines.append("%s　%s" % [label, fragments[slot]])
	var correct := "→".join(sequence)
	var options: Array = [correct]
	for i in range(sequence.size() - 1):
		var swapped := sequence.duplicate()
		swapped[i] = sequence[i + 1]
		swapped[i + 1] = sequence[i]
		options.append("→".join(swapped))
	var shifted := sequence.duplicate()
	shifted.push_front(shifted.pop_back())
	options.append("→".join(shifted))
	_shuffle(options, rng)
	return _result(case_data[0], "断片を作業の順に並べると？", lines, options, correct, case_data[1])


static func _logic(rng: RandomNumberGenerator) -> Dictionary:
	var case_index := rng.randi_range(0, SEAT_CASES.size() - 1)
	var rules: Array = SEAT_CASES[case_index]
	var cast: Array = LOGIC_CASTS[rng.randi_range(0, LOGIC_CASTS.size() - 1)]
	var names := cast.duplicate()
	_shuffle(names, rng)
	var lines: Array = []
	for rule in rules:
		lines.append(_seat_clue(rule, names))
	_shuffle(lines, rng)
	lines.push_front("座る人　%s" % "　".join(cast))
	var correct := "→".join(names)
	var near_misses := _seat_options(case_index).duplicate()
	_shuffle(near_misses, rng)
	var options: Array = [correct]
	for bucket in near_misses.slice(0, 5):
		var positions: Array = bucket[rng.randi_range(0, bucket.size() - 1)]
		var order: Array[String] = []
		order.resize(names.size())
		for i in positions.size():
			order[positions[i]] = names[i]
		options.append("→".join(order))
	_shuffle(options, rng)
	return _result("観測席の配置", "条件に合う６人の並びは？ 左から順に選べ。",
		lines, options, correct, "左から%sの順で全条件を満たす。" % correct)


static func _seat_clue(rule: Array, names: Array) -> String:
	var a: String = names[rule[1]]
	var b: String = names[rule[2]]
	match rule[0]:
		"left": return "%sは%sより左。" % [a, b]
		"gap": return "%sと%sは隣り合う。" % [a, b]
		"between": return "%sは%sと%sの間に座る。" % [a, b, names[rule[3]]]
		"xor":
			return "「%sは%sより左」「%sは%sより左」の片方だけ成立。" % [
				a, b, names[rule[3]], names[rule[4]]]
		"implies":
			return "%sが%sより左なら、%sは%sより左。" % [a, b, names[rule[3]], names[rule[4]]]
		"parity": return "%sと%sは、左から数えて片方だけ奇数番目。" % [a, b]
		"same_gap":
			return "%sと%sの間の人数は、%sと%sの間の人数と同じ。" % [
				a, b, names[rule[3]], names[rule[4]]]
		"closer": return "%sの席からは、%sより%sのほうが近い。" % [a, names[rule[3]], b]
	return ""


static func _seat_matches(rule: Array, positions: Array) -> bool:
	var a: int = positions[rule[1]]
	var b: int = positions[rule[2]]
	match rule[0]:
		"left": return a < b
		"gap": return absi(a - b) == 1
		"between":
			var c: int = positions[rule[3]]
			return mini(b, c) < a and a < maxi(b, c)
		"xor": return (a < b) != (positions[rule[3]] < positions[rule[4]])
		"implies": return a >= b or positions[rule[3]] < positions[rule[4]]
		"parity": return a % 2 != b % 2
		"same_gap": return absi(a - b) == absi(positions[rule[3]] - positions[rule[4]])
		"closer": return absi(a - b) < absi(a - positions[rule[3]])
	return false


static func _seat_options(case_index: int) -> Array:
	if _seat_distractors.has(case_index):
		return _seat_distractors[case_index]
	var rules: Array = SEAT_CASES[case_index]
	var buckets: Array = []
	for i in rules.size():
		buckets.append([])
	var permutations: Array = []
	_seat_permutations(range(6), [], permutations)
	for positions in permutations:
		var misses: Array[int] = []
		for i in rules.size():
			if not _seat_matches(rules[i], positions):
				misses.append(i)
		if misses.size() == 1:
			buckets[misses[0]].append(positions)
	_seat_distractors[case_index] = buckets
	return buckets


static func _seat_permutations(available: Array, used: Array, out: Array) -> void:
	if available.is_empty():
		out.append(used)
		return
	for i in available.size():
		var rest := available.duplicate()
		var next := used.duplicate()
		next.append(rest.pop_at(i))
		_seat_permutations(rest, next, out)
