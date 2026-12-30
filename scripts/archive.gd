extends RefCounted

const Data := preload("res://scripts/chapters.gd")
const IDS := [1,2,3,4,5,6,7,8,9,10,12,13,14,15,16]
const STORIES := [
	["同時に踏むよ、せーの！","ぴったり。息も合ってるね。","もう一回やろう！","橋ができたから、先に進もうか。"],
	["天秤って、私たちのシーソー？","重さを預け合う仕組みだよ。","じゃあ、信頼のシーソーだ！","うん。そのおかげで上に行ける。"],
	["電気、びりっと届けるよ！","リフトが動いた。ありがとう。","明るくなったら、お祝いしよう！","まずは上のスイッチを入れるね。"],
	["扉さん、開けてくださーい！","認証が必要みたい。解析するね。","私は向こうで電源を探す！","了解。道を開けておくよ。"],
	["月になったら、配管もすいすい！","中のスイッチをお願いね。","月のお届け物でーす！","ふふ。箱はこちらで準備するよ。"],
	["フクロウの飛行、かっこいい！","三秒だけだから、着地点を確認。","じゃあ私はリフトで追いかける！","うん。上で待っているね。"],
	["回路、ちょっとご機嫌ななめ？","切れた線をつなげば大丈夫。","直ったら電気の出番だね！","その調子。向こうの足場も動かそう。"],
	["橋に電気を、えいっ！","固定できたよ。渡ろう。","次はリフトにもおすそ分け！","切り替えのタイミングは任せて。"],
	["別々の道でも、声は届くよね？","うん。合流地点は同じだよ。","じゃあ月は下から出発！","フクロウは上へ。あとで会おう。"],
	["中枢まであと少し！","天秤の先に端末があるね。","ゴールしたらハイタッチ！","約束。まずは二人でたどり着こう。"],
	["台車、二人乗り発車しまーす！","送電を確認。操縦盤を起動するね。","風が気持ちいい！","景色も回路も、よく見えるね。"],
	["この荷物、見た目より重い！","感圧床まで押せば反応するよ。","よーし、ぐいぐい！","上の中継床は私が支えるね。"],
	["光る足場、急げ急げ！","時計を操作したら時間制限だよ。","ジャンプは二回、覚えた！","落ち着いて。次の島で待ってる。"],
	["黄色は私、水色はアテナ！","交代するまで床を押さえてね。","バトンみたいで楽しい！","うん。合図を合わせて進もう。"],
	["天窓の向こう、何があるかな？","上から調べてみるね。","私は月で通気口へ！","昇降床でまた会おう。"]
]
const HINTS := ["二つのスイッチの間、上の空間を探そう。","右の皿の先、高台の手前を見上げよう。","上の足場の奥、スイッチ付近を探そう。","扉の先の段差、その上を見上げよう。","配管の出口付近、少し高い場所を探そう。","リフトの左上、空中を探そう。","移動足場の先、対岸手前の空中を探そう。","橋の先へ進み、中央付近を探そう。","配管の上方、空中を見上げよう。","右の皿の先、高台の手前を見上げよう。","台車で進む途中、線路の上を見よう。","中継床の右上を探そう。","二つ目の時限足場の上を探そう。","二枚目の隔壁の先、段の上を探そう。","通気口の上、天窓付近を探そう。"]
const RELAY_STORIES := [
	["丸、三角、それから……聞こえる？","聞こえてる。ひとつずつ押していくね。","橋が伸びた！　声で道ができちゃった。","向こうまで、ちゃんとつながったよ。"],
	["雲の上では、どんな音がする？","風がすごいけど、ルナの声は聞こえるよ。","着いたら地上からも信号を送るね。","見えた。その合図でリフトを呼ぶよ。"],
	["こちら配管ラジオ、聞こえますか？","屋根から受信中。月のルナ、どうぞ。","つぎはぎムーンから、暗号をお届け！","受信したよ。配管を上げるね。"],
	["今度は私が聞く番、だよね。","うん。受け取ったら合図してね。","届いたよ！　もう片方も開けられそう。","返事があると、安心して次を送れるね。"],
	["せーので合わせたら、光がつながった！","二人の周波数が重なったんだね。","これが、パンドラリンクかあ。","もう一度、最後の回路で合わせよう。"],
	["ATLAS、もう大丈夫？","回路が落ち着いてきた。声をかけてみよう。","聞こえたら、一回まばたきしてね。","……ほら、目が光った。届いたよ。"]
]
const RELAY_HINTS := [
	"橋の中央で、上を見上げよう。",
	"フクロウで観測台から右へ飛んでみよう。",
	"配管の屋根を右に越えた先の空中を探そう。",
	"左右をつなぐ橋の上を探そう。",
	"短い配管のてっぺんから、フクロウで上へ。",
	"光線を避けながら、中央の高台からジャンプ。"
]

const FOUNDRY_STORIES := [
	["ねえ、このベルトってどこまで続くん？","前の記録だと、出口まで七歩ね。","ずっと歩いてるのに、一歩も進んでない！","……逆向きね。記録に残しておく？"],
	["上がって、下がって。ここ、息してるみたい。","動力炉に空気を送り込む音だよ。","じゃあ、下がる時は深呼吸かな。","うん。次のひと呼吸に合わせて跳ぼう。"],
	["今、足もとでパキッていったよね？","一枚ずつ壊れるの。戻るまで待って。","あのさ、フクロウって二人乗りできる？","残念だけど、さっき試して落ちたよね。"],
	["ねえアテナ。ここの音、覚えてる？","初めて二人で配信した日の起動音ね。","あの時、緊張で心臓バクバクだったなあ。","ATLASもきっと同じだったんだね。"]
]
const FOUNDRY_HINTS := ["搬送ベルトの中央でジャンプしよう。","ピストンが上がりきったら、真上へジャンプ。","断熱層の中央、崩れる床の上空を飛んでみよう。","二人の同期装置の間で、ひと跳びしてみよう。"]

static func _owned(host, id: int) -> bool:
	return host.memory_found(id) if host.has_method("memory_found") else host.shards.has(str(id))

static func draw(menu, relay := false, chapter_button := false) -> void:
	var foundry:bool=menu.host.memory_slot>=Data.FIRST_FOUNDRY
	var entries: Array = range(Data.FIRST_FOUNDRY,Data.FINAL_FOUNDRY+1) if foundry else range(Data.FIRST_RELAY,Data.FINAL_RELAY+1) if relay else IDS
	var slot: int = menu.host.memory_slot
	var index: int = entries.find(slot)
	if index < 0: index = 0
	var id: int = entries[index]
	var info: Dictionary = Data.ROOMS[id]
	var collected := _owned(menu.host,id)
	var count := 0
	for n in entries:
		if _owned(menu.host,n): count += 1
	if foundry:
		menu.FoundryMenu.scene(menu,id)
	elif relay:
		menu._relay_scene()
	else:
		menu._scene(info.bg)
	menu._heading("記憶保管庫", "ATLAS    /    MEMORY ARCHIVE")
	menu._label("集めた記憶    %02d / %02d" % [count,entries.size()], 1260, 145, 23, menu.YELLOW)
	menu._label("動力炉の記憶" if foundry else "通信区域の記憶" if relay else "本編・EXの記憶" if chapter_button else "記憶を選ぶ", 112, 239, 22, menu.MINT)
	for i in entries.size():
		var n: int = entries[i]
		var x: int = 110 + (i % 3) * 202
		var y: int = 260 + (i / 3) * 92
		var rect := Rect2(x,y,190,80)
		var hot: bool = menu._selected("memory_%d" % n, rect)
		var owned := _owned(menu.host,n)
		menu._ink_rect(rect, menu.YELLOW if n == id else menu.MINT if hot else menu.OUTLINE, 8)
		menu._ink_rect(rect.grow(-3), menu.SURFACE if n == id or hot else menu.INK, 6)
		menu._label(("STAGE 10" if n==10 else Data.label(n)), x+12, y+30, 17, menu.YELLOW if owned else menu.PALE)
		menu._label(Data.ROOMS[n].title if owned else "未収集", x+12, y+60, 19, menu.WHITE if owned else menu.PALE)
	var panel := Rect2(742,224,820,565)
	menu._ink_rect(panel, menu.OUTLINE, 15)
	menu._ink_rect(panel.grow(-3), menu.INK, 12)
	menu._stage_plate(id, Rect2(751,233,802,176), Color("8596aa"))
	menu.draw_rect(Rect2(751,233,802,176), Color("04162b77"))
	menu._label(("STAGE 10" if id==10 else Data.label(id))+"   /   "+info.zone, 779, 275, 20, menu.MINT)
	menu._label(info.title if collected else "まだ見ぬ記憶", 779, 324, 34, menu.WHITE)
	menu._face(0, Vector2(1388,405), 142, 0)
	menu._face(1, Vector2(1495,405), 142, 0, true)
	if collected:
		var story: Array = FOUNDRY_STORIES[index] if foundry else RELAY_STORIES[index] if relay else STORIES[index]
		for line in 4:
			var y := 461 + line * 68
			menu._label("ルナ" if line % 2 == 0 else "アテナ", 783, y, 19, menu.YELLOW if line % 2 == 0 else menu.PINK)
			menu._label(story[line], 895, y, 23, menu.WHITE)
	else:
		menu._label("この記憶はまだ眠っています。", 782, 477, 25, menu.WHITE)
		menu._label("入手のヒント", 782, 548, 20, menu.MINT)
		menu._label(FOUNDRY_HINTS[index] if foundry else RELAY_HINTS[index] if relay else HINTS[index], 782, 593, 23, menu.WHITE)
		menu._label("光るかけらに近づくと回収できます。", 782, 657, 20, menu.PALE)
	if count == entries.size():
		menu._text("ATLAS「ふたりの声が、迷宮を照らしているよ」", Vector2(1150, 756), 19, menu.YELLOW)
	menu._button("back", Rect2(110,832,242,59), "Esc   戻る")
	if chapter_button:
		menu._button("archive_chapter",Rect2(378,832,296,59),"Tab   本編・EXの記憶" if foundry else "Tab   動力炉の記憶" if relay else "Tab   通信区域の記憶",menu.MINT,20)
	menu._label("選んで決定すると、記憶を読めます", 1100, 870, 19, menu.PALE)
