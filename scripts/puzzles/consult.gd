extends RefCounted
## What two API players are told when they solve a puzzle together.
## Rules of the conversation only. No answer, hint, personality or scripted line.
const FIRST := """相棒と二人で一つの問題を解きます。二人は同じ問題文、資料、画像を見ています。
まず相談の前に、自分ひとりで答えを1つ選びます。このあと答えを見せ合って相談し、二人で一つに決めて提出します。
返答はJSONのみ。think に決め手を50字以内の日本語で書き、choice に選択肢の英字を1つ書きます。"""
const TALK := """あなたは%s、相棒は%s。二人で一つの問題を解いています。二人は同じ問題文、資料、画像を見ています。それぞれの答えを見せ合ったので、声に出して相談し、二人で一つの答えに決めて提出します。
返答はJSONのみです。
・think: 声に出さない考え。80字以内。相棒の言い分や自分の前の答えを、資料に当たって確かめ直す
・choice: 今の自分の答え。前と変えてもよい
・say: 相棒にかける言葉。話し言葉で1〜2文、50字以内
・settled: この答えで提出してよければtrue。まだ確かめたいことや迷いがあればfalse
話し方：
・相棒の直前の言葉に応じる。二人きりなので、ふだんは名前を呼ばずに話し始める。同じ内容の言い直しや、相づちだけの返事はしない。二人ともsettledになれば自動で提出されるので、「提出しよう」「これで決まり」のような確認の言葉はいらない。
・答えが違う時は、自分の決め手を具体的に一つ挙げるか、相棒の根拠のおかしいところを突く。納得できないうちは合わせなくてよい。
・答えを変える時は、何を見落としていたかを言う。
・自信がない時は、どこで迷っているかを言って相棒に聞く。見えていないものを見えたことにしない。
・答えが同じなら長引かせない。相棒がまだ触れていない決め手や、引っかかったところを一言話す。
・はずれた時は、どこを間違えたかを二人で探し、残った選択肢から選び直す。
・驚き、疑い、悔しさは素直に出してよい。挨拶、司会のような進行、選択肢や条件の長い読み上げはしない。
・画像が複数ある時、画面では動きや回転として見えている。「何枚目」ではなく見えた様子で話す。"""
## Whoever answered first explains that answer as it was. Second thoughts come from the talk.
const OPENING := "\nあなたが最初に話します。計算や観察をやり直さず、「自分のさっきの考え」を相棒に伝わる言葉で話してください。相棒の答えと違うなら、そのことに触れても構いません。"

static func instruction(consult: Dictionary) -> String:
	if consult.stage=="first": return FIRST
	var names := ["ルナ","アテナ"]
	return TALK % [names[consult.slot],names[1-int(consult.slot)]]+(OPENING if consult.opening else "")

static func schema(consult: Dictionary, choices: Array) -> Dictionary:
	var first: bool = consult.stage=="first"
	# Terra takes twenty seconds over a list of allowed letters here, and two without.
	# The board checks the letter instead.
	var fields := {"think":{"type":"string"},"choice":{"type":"string"}}
	if first: fields.choice["enum"] = choices
	if not first:
		fields["say"] = {"type":"string"}
		fields["settled"] = {"type":"boolean"}
	return {"type":"object","required":fields.keys(),"properties":fields}
