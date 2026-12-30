extends RefCounted

const FIRST_EX := 12
const FIRST_RELAY := 17
const FINAL_RELAY := 22
const FIRST_FOUNDRY := 23
const FINAL_FOUNDRY := 26

# Sector index matches the four quadrants in the scenery atlas.
const ROOMS := [
	{},
	{"title":"再起動", "zone":"起動区画", "bg":0, "done":"起動信号、同期！",
	 "intro":"二つのスイッチ、同時に踏もう！",
	 "hint":"ジャンプで台に乗り、二人で別々のスイッチを踏む。"},
	{"title":"釣り合い", "zone":"制御区域", "bg":0, "done":"昇降制御、復旧！",
	 "intro":"ルナが左に乗ったら、私が上がれる！",
	 "hint":"左の皿を下げ、右の皿から高台のスイッチへジャンプ。"},
	{"title":"停電", "zone":"電力供給区域", "bg":1, "done":"予備電源、起動！",
	 "intro":"リフトに乗るね。電気をお願い！",
	 "hint":"ルナが送電している間にアテナが上のスイッチを入れる。"},
	{"title":"アクセス拒否", "zone":"制御区域", "bg":3, "done":"認証ロック、解除！",
	 "intro":"この扉、私の端末から開けられそう。",
	 "hint":"アテナがロックを解除。ルナは段差を登って奥の電源へ。"},
	{"title":"狭い配管", "zone":"冷却区域", "bg":2, "done":"冷却水、循環開始！",
	 "intro":"この隙間、月になったら通れるかも！",
	 "hint":"月で配管に入り、内側のスイッチを操作。箱は二人で押す。"},
	{"title":"飛行訓練", "zone":"冷却区域", "bg":2, "done":"送風装置、運転再開！",
	 "intro":"フクロウで飛べるのは３秒。行くよ！",
	 "hint":"アテナが飛んで上の端末へ。呼び戻したリフトにルナが乗る。"},
	{"title":"断線", "zone":"通信区域", "bg":1, "done":"通信ケーブル、接続！",
	 "intro":"回路を直すから、送電はその後で！",
	 "hint":"回路を直してから送電。対岸の端末で往復する足場を起動。"},
	{"title":"電力不足", "zone":"電力供給区域", "bg":0, "done":"電力供給、復旧！",
	 "intro":"ルナ、橋に電気を！",
	 "hint":"橋に送電し、対岸で回路を固定。二人が渡ったらリフトへ切り替える。"},
	{"title":"別行動", "zone":"記憶領域", "bg":3, "done":"記憶データ、復元！",
	 "intro":"私が上、ルナは下。向こうで合流ね！",
	 "hint":"月が下で起動、フクロウが上で解除。ルナは出口に送電する。"},
	{"title":"システム復旧", "zone":"中枢区域", "bg":3, "done":"中枢システム、再起動！",
	 "intro":"中枢だ！　まずは天秤を動かそう。",
	 "hint":"天秤で上の端末へ。昇降床で合流し、二人で中枢に入る。"},
	{"title":"システム復旧", "zone":"中枢・最深部", "bg":1, "done":"ATLAS、復旧完了！",
	 "intro":"あと少しだよ、ルナ。最後も二人で！",
	 "hint":"月とフクロウで回路をつなぎ、送電後に二人で信号を同期する。"},
	{"title":"二人乗りの軌道", "zone":"搬送線", "bg":4, "done":"搬送台車、対岸に到着！",
	 "intro":"黄色と水色の操作盤、両方使えば一緒に渡れそう。",
	 "hint":"台車に乗り、ルナが送電してアテナが操縦盤を起動。二人で対岸まで乗る。"},
	{"title":"荷重検査", "zone":"貨物選別室", "bg":5, "done":"貨物の重量を確認！",
	 "intro":"人が乗っても反応しないね。荷物を運ぼう。",
	 "hint":"アテナは上の中継床をハックして保持。ルナは貨物を左から押して感圧床へ。"},
	{"title":"脈動橋", "zone":"パルス実験室", "bg":6, "done":"パルス実験、走破！",
	 "intro":"足場が光っている間に、次の島へ渡ろう。",
	 "hint":"ルナが送電。各島の時計を操作して時限足場を出し、二回ずつジャンプ。"},
	{"title":"交代の合図", "zone":"隔壁制御室", "bg":7, "done":"二枚の隔壁を固定！",
	 "intro":"私が向こうで固定するまで、黄色い床にいてね。",
	 "hint":"ルナが黄色い床を保持してアテナが一枚目を固定。次は水色の床を保持して役割を交代。"},
	{"title":"天窓の彼方", "zone":"保管庫・天窓", "bg":7, "done":"天窓まで到達！",
	 "intro":"私は屋根から。ルナは下の通気口を探して！",
	 "hint":"フクロウが上の端末を解除。月が通気口を開け、送電したら二人で昇降床へ。"},
	{"title":"聞こえる？", "zone":"通信区域", "bg":1, "done":"最初の交信、成功！",
	 "intro":"ルナ、読取機に何が出てる？　こっちで入力するよ。",
	 "hint":"ルナが読んだ図形の順に、アテナが端末を操作して橋を伸ばす。"},
	{"title":"雲の上の暗号", "zone":"通信区域", "bg":2, "done":"空中回線、接続！",
	 "intro":"私がフクロウで読んでくる。ルナは下の端末をお願い！",
	 "hint":"フクロウで上の信号を読み、下のルナに伝えてリフトを動かす。"},
	{"title":"配管ラジオ", "zone":"通信区域", "bg":2, "done":"配管の回線、開通！",
	 "intro":"配管のルナから、屋根のアテナに信号を送ってね。",
	 "hint":"月で配管に入って読み取り、フクロウで屋根に飛んで入力する。"},
	{"title":"交信リレー", "zone":"通信区域", "bg":1, "done":"双方向通信、復旧！",
	 "intro":"最初は私が受け取る。次はルナの番だよ。",
	 "hint":"送信役と受信役を交代し、左右の回路を一つずつ開く。"},
	{"title":"ふたりの周波数", "zone":"通信区域", "bg":3, "done":"パンドラリンク、起動！",
	 "intro":"別々の信号を届けたら、最後は二人の息を合わせよう。",
	 "hint":"月とフクロウで信号を届け、二台の同期装置でパンドラリンク。"},
	{"title":"ATLASの瞳", "zone":"通信区域", "bg":3, "done":"ATLASの暴走、停止！",
	 "intro":"光線の予告に気をつけて。左右の回路を直そう！",
	 "hint":"光線を避けて左右の回路を修復し、パンドラリンクでATLASを止める。"},
	{"title":"逆流するベルト", "zone":"動力炉・搬送路", "bg":0, "done":"搬送路、復旧！",
	 "intro":"止めたはずの炉が、まだ熱を送り出してる。まずは搬送路を戻そう！",
	 "hint":"ルナがベルトに送電。アテナが向こうの制御盤を直し、二人で渡る。"},
	{"title":"息をする工場", "zone":"動力炉・圧縮室", "bg":1, "done":"圧縮機、保守位置に固定！",
	 "intro":"ピストンが奥の通路を塞いでる。点検口から制御盤に回れるかな。",
	 "hint":"月で点検口を通って圧縮機に送電。アテナは上の制御盤でピストンを固定する。"},
	{"title":"足もとの残響", "zone":"動力炉・断熱層", "bg":2, "done":"補助冷却管、開通！",
	 "intro":"床が熱でもろくなってる。先に飛んで、向こうから足場を出すね！",
	 "hint":"フクロウで崩落床を越えて補助橋を出す。ルナは対岸の冷却管に送電する。"},
	{"title":"炉心の鼓動", "zone":"動力炉・炉心", "bg":3, "done":"炉心、冷却完了！",
	 "intro":"左右の排気口を開けて、炉心を冷やそう！",
	 "hint":"蒸気の予告を見て左右の排気口を開く。中央で二人の信号を同期して冷却する。"}
]

static func number(index: int) -> int:
	if index>FINAL_FOUNDRY: return index-FINAL_FOUNDRY
	if index >= FIRST_FOUNDRY:
		return index - FIRST_FOUNDRY + 1
	if index >= FIRST_RELAY:
		return index - FIRST_RELAY + 1
	return index - FIRST_EX + 1 if index >= FIRST_EX else mini(10, index)

static func label(index: int) -> String:
	if index == FINAL_RELAY or index == FINAL_FOUNDRY:
		return "BOSS"
	if index >= FIRST_FOUNDRY:
		return "CORE %02d" % number(index)
	if index >= FIRST_RELAY:
		return "LINK %02d" % number(index)
	if index >= FIRST_EX:
		return "EX %02d" % number(index)
	return "STAGE %02d" % number(index) + ("  1/2" if index == 10 else ("  2/2" if index == 11 else ""))

static func time_text(seconds: float) -> String:
	return "%d:%02d.%d" % [int(seconds / 60.0), int(seconds) % 60, int(seconds * 10) % 10]
