extends RefCounted
## Shared by chat and dictation. Test the object before generic 「来て」「進んで」.
const PHRASE := "記憶のかけら取って"

static func parse(text: String) -> String:
	var line := text.replace(" ","").replace("　","").replace("、","").replace("。","")
	if not _contains(line, ["かけら","カケラ","欠片","欠けら","欠け片"]):
		return ""
	if _contains(line,["取らないで","とらないで","拾わないで","ひろわないで","回収しないで","集めないで","いらない","やめて","やめよう","無視して","取らなくて","とらなくて","取ってこないで","とってこないで","取りに行かないで","後回し","自分で取る","私が取る"]):
		return "cancel"
	if _contains(line,["どこ","何処","どうやって","取り方","場所","どの辺","どっち","もう取った","もうとった"]):
		return "locate"
	if _contains(line,["取って","とって","拾って","ひろって","採って","獲って","回収して","かいしゅうして","集めて","あつめて","取りに","とりに","拾いに","ひろいに","取れる","とれる","取れそう","お願い","おねがい","ゲットして","探して","取ろう","とろう"]):
		return "collect"
	line = line.trim_suffix("！").trim_suffix("!")
	if line.ends_with("回収") or line.ends_with("取れ"):
		return "collect"
	return ""

static func _contains(line: String, words: Array) -> bool:
	for word in words:
		if word in line: return true
	return false
