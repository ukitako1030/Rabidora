extends RefCounted
## Public rule cards only. Select by room, public activity and assigned roles.
## Never interpolate a puzzle state, scripted hint, planner target or private display.
const ROOMS := {
	1: ["感圧床を同時に点灯", "感圧床は上に乗ると点灯する", "ルナとは別の感圧床に重さをかける"],
	2: ["天秤で昇降装置を復旧", "天秤に乗ると自分の重さで皿が動く", "天秤を使い、昇降装置のスイッチを操作する"],
	3: ["リフトの電源を復旧", "電源を操作してリフトに送電する", "リフトとスイッチを使って回路をつなぐ"],
	4: ["扉の認証と電力を復旧", "黄色い電源で回路に電気を送る", "水色の端末でロックを解除する"],
	5: ["箱の重さで吸気口を開く", "月の姿で弁を操作し、二人で箱を押す", "箱は二人で同じ方向に押すと動く"],
	6: ["送風塔を起動する", "昇降床に乗って塔頂を目指す", "フクロウの飛行は３秒まで。制御端末を担当"],
	7: ["断線した回路を復旧", "電源で断線した区間に電気を送る", "回路の修理と移動床の制御を担当する"],
	8: ["橋とリフトで渡る", "橋とリフトで共有する電源に送電する", "端末で回路の固定と電力の切り替えを行う"],
	9: ["上下の回路をつなぐ", "月の姿で使う弁と送電を担当する", "フクロウに変身できる。端末の解除を担当する"],
	10: ["二人で中枢に到達", "天秤に重さをかけ、移動床で合流する", "天秤を使い、中枢の端末を操作する"],
	11: ["二人の信号で中枢を再起動", "月の弁と送電を担当し、感圧床で同期する", "端末の解除を担当し、別の感圧床で同期する"],
	12: ["二人乗り台車で渡る", "台車に乗り、動力の送電を担当する", "台車に乗り、操縦盤を操作する"],
	13: ["貨物の重さを測る", "貨物を押して運ぶ。計量台は貨物だけに反応", "中継端末の操作と踏み板の保持を担当する"],
	14: ["時限式の橋を渡る", "電源を担当する。時計は二人とも操作できる", "時計で足場が点灯するのは一定時間だけ"],
	15: ["二枚の隔壁を固定", "黄色の踏み板と固定装置を担当する", "水色の踏み板と固定装置を担当する"],
	16: ["昇降床で天窓へ", "月の弁と昇降床への送電を担当する", "フクロウに変身できる。屋根の端末を担当する"],
	22: ["ATLASの暴走を止める", "攻撃を避けながら黄色の回路を修復する", "攻撃を避けながら水色の回路を修復する"],
	23: ["搬送ベルトを復旧", "搬送ベルトに電気を送る", "制御盤でベルトの流れを直す"],
	24: ["圧縮機を保守位置に固定", "月の姿で圧縮機の吸気口を操作する", "制御盤でピストンを固定する"],
	25: ["崩れる床を越えて冷却", "冷却管に電気を送る。ひびのある床は崩れる", "足場を支える端末を担当する。飛行もできる"],
	26: ["蒸気を逃がして炉心を冷却", "蒸気を避け、黄色の排気口を操作する", "蒸気を避け、水色の排気口を操作する"],
	32: ["中継塔の光をつなぐ", "受信柱とゴンドラへの送電を担当する", "鏡の調整と引き上げ機の操作を担当する"],
	33: ["二つの隔壁を開く", "月の姿で使う留め具と排水ポンプを担当する", "隔壁の踏み板と通気口、昇降機を担当する"],
	34: ["二人の音を重ねる", "調律皿で相棒を支え、受信機に音を届ける", "調律皿で相棒を支え、調律器を操作する"],
	35: ["ATLASの光に応える", "遮蔽装置と反射板に送電し、光を受け取る", "走査の遮断と反射鏡を担当し、光を送り返す"],
}

# The story has additional machinery in some of the practice rooms.
const STORY := {
	2: ["天秤で昇降装置を復旧", "天秤に重さをかけ、昇降床で合流する", "スイッチと昇降床の感圧板を担当する"],
	3: ["リフトの電源を復旧", "送電と受電の両方を担当する", "リフトとスイッチを使って回路をつなぐ"],
	4: ["灯台と扉の電力を復旧", "黄色い電源で回路に電気を送る", "扉の認証と灯台の端末・レンズを担当する"],
	5: ["箱の重さで吸気口を開く", "月の弁を担当する。箱は二人で押す", "荷止めを担当する。箱は二人で押す"],
	6: ["送風塔を起動する", "送電とブレーキを担当し、止まり木を選ぶ", "フクロウに変身できる。羽根と止まり木を制御"],
	9: ["上下の回路をつなぐ", "月の姿で使う弁と送電を担当する", "フクロウに変身できる。端末とアンテナを担当"],
	10: ["二人で中枢に到達", "天秤に重さをかけ、移動床で合流する", "中枢の端末と昇降床の感圧板を担当する"],
	23: ["シリンダーを搬送する", "ベルトの電源と中継器を担当する", "制御盤で搬送ベルトを固定する"],
	24: ["圧縮機を保守位置に固定", "月の姿で使う吸気口と戻り台の電源を担当", "制御盤でピストンを固定し、戻り台で合流する"],
}

const SYNC := ["二人の信号を同期", "黄色の同期装置を起動し、そばで信号を保つ", "水色の同期装置を起動し、そばで信号を保つ"]
const EXIT := ["出口で同時に合流", "出口は二人がそろうと通過できる", "先に着いた方は相棒を待つ"]
# Public state again: these mechanisms latch, so their first instruction would
# be out of date for the rest of the crossing.
const DONE := ["仕掛けは作動済み", "先へ進む。次の着地点に二人がそろうと次へ", "先へ進む。次の着地点に二人がそろうと次へ"]
const LATCHING := ["steps","lamps","scale","duct","soar"]
const MEMORY_QUESTIONS := ["印の形に従って右へ。着いた先の図形は？", "4つ前の入力は？"]

static func _radio(stage: int, phase: String, reader: int) -> Array:
	match phase:
		"exit": return EXIT
		"sync": return SYNC
		"runway": return ["地上と空の回路を同期", "地上の管制板に乗り、空の着陸と合わせる", "着陸台に降りて、地上の信号と合わせる"]
		"mast","roof": return ["支柱と受信器をつなぐ", "支柱への送電を担当する", "受信器の固定を担当する"]
		"memory": return ["通信記録を照合する", "記録の印についての問いに記号で答える", "過去の入力についての問いに記号で答える"]
		"meet","crossing": return ["橋で二人が合流する", "橋の合流地点に二人がそろうと通信が完了", "合流地点の照明端末を担当する"]
		"repair": return ROOMS[22]
	var goal := "交代で二回通信する" if stage == 20 else "記号の順番を合わせる"
	if reader == 1:
		return [goal, "アテナから聞いた順番で記号の端末を操作する", "読取機で記号の順番を確認し、ルナに伝える"]
	var read := "月の姿で読取機の記号の順番を読み、アテナに伝える" if stage in [19,21] else "読取機で記号の順番を確認し、アテナに伝える"
	return [goal, read, "ルナから聞いた順番で記号の端末を操作する"]

static func _passage(kind: String, press: bool) -> Array:
	match kind:
		"steps": return ["階段の感圧床を点灯", "黄色の踏み板に重さをかける", "水色の踏み板に重さをかける"]
		"lamps": return ["二つの灯りをつなぐ", "黄色の電源から光を送る", "水色の端末から光を返す"]
		"scale": return ["天秤を釣り合わせる", "黄色の皿に重さをかける", "水色の皿に重さをかける"]
		"duct": return ["二重配管を開く", "月の姿で配管の弁を操作する", "屋根の端末を操作する"]
		"soar": return ["二つの留め金を外す", "地上の電源を担当する", "フクロウに変身できる。空の端末を担当する"]
		"pursuit": return ["熱波から逃げ切る", "熱波に追いつかれるとやり直し", "二人とも熱波より先に対岸に着く"]
		"switchlift": return ["昇降機で二人が渡る", "操作役と乗る役を相談する。レバーで発車", "どちらも操作役になれる。乗る役は端末を担当"]
		"relay","surge":
			var hold := "長押しで送電を保つ" if press else "レバーのそばで送電を保つ"
			return ["制限時間内に送電する", "送電役はどちらでもよい。" + hold, "渡る役は端末を担当。役割は二人で決める"]
		"car","hoist":
			var vehicle := "台車" if kind == "car" else "リフト"
			return ["二人乗りの" + vehicle + "で渡る", "黄色の装置を担当。踏み板は乗ると反応する", "水色の装置を担当。踏み板は乗ると反応する"]
	var goal: String = {"draft":"上昇気流で高台へ","wave":"波打つ床を渡る","steam":"蒸気を避けて渡る","break":"崩れる床を渡る"}[kind]
	var task := "端末を操作する" if kind == "wave" else "踏み板に乗る"
	return [goal, "黄色の印ならルナが" + task, "水色の印ならアテナが" + task]

static func for_room(g) -> Dictionary:
	var card: Array
	if g.stage in range(17,23):
		card = _radio(g.stage, g.phase, g.reader)
	elif g.has_method("here"):
		if g.power_gate:
			card = ["合計を目標電圧に合わせる", "左右で電源を一つ選び、操作ボタンで確定", "左右で電源を一つ選び、操作ボタンで確定"]
			if g.power_gate.board.limit: card[0] = "目標電圧と熱の上限を守る"
		else:
			var area: Dictionary = g.here()
			if "unlock" in g.flags: card = EXIT
			elif area.kind in LATCHING and g._wired(area): card = DONE
			else: card = _passage(area.kind, area.get("press",false))
	elif g.stage == 1 and "unlock" in g.flags:
		card = EXIT
	elif g.stage == 2 and "lock" in g.flags:
		card = ["昇降装置は復旧済み", "昇降床に乗って上の出口へ。二人そろうと通過", "昇降床に乗って上の出口へ。二人そろうと通過"]
	elif g.stage in [23,24,25,26] and g.phase == "exit":
		card = EXIT
	elif g.stage == 25 and g.phase == "echo":
		card = ["足音をつないで合流", "足場に着地して足音を響かせる", "足音を受け取る受信器を担当する"]
	elif g.stage == 26 and g.phase == "relay":
		var roles := ["蒸気を避けて渡る。渡り切ると役割が交代", "踏み板を押さえて相棒の横断を支える"]
		var runner: int = g.relay_runner()
		card = ["交代で蒸気を越える", roles[runner], roles[1-runner]]
	elif g.stage == 26 and g.phase == "purge":
		card = ["放熱中の蒸気を避ける", "縞模様は蒸気の予告", "蒸気に触れると復帰地点に戻る"]
	elif g.stage == 26 and g.phase == "sync":
		card = SYNC
	elif g.stage == 26 and g.phase in ["cooling","boarding","lifting"] and g.host.journey.active:
		card = ["炉心から脱出する", "炉心の台は二人乗り", "炉心の台は二人乗り"]
	elif g.stage == 26 and g.phase == "cooling":
		card = EXIT
	elif g.host and g.host.journey.active and g.stage in STORY:
		card = STORY[g.stage]
	else:
		card = ROOMS[g.stage]
	return {"goal":card[0], "luna":card[1], "athena":card[2], "finish":"二人で出口へ"}
