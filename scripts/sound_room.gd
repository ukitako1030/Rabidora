extends RefCounted
## Audition the same streams and gains used in play. The SE tab silences only
## the music decks, without changing the player's saved on/off preference.

# First field is the stage argument of StageAudio.music (11 is the epilogue).
const ALBUM := [
	[0, "迷宮の灯り", "タイトル"],
	[1, "ふたりの起動音", "STAGE 01"],
	[2, "揺れる制御室", "STAGE 02"],
	[3, "電力供給、開始！", "STAGE 03・08"],
	[4, "夜間アクセス", "STAGE 04"],
	[5, "つぎはぎムーンの足音", "STAGE 05"],
	[6, "フクロウの滑空", "STAGE 06"],
	[7, "信号を追いかけて", "STAGE 07・EX 04"],
	[9, "記憶の天窓", "STAGE 09・EX 05"],
	[10, "ATLAS の鼓動", "STAGE 10"],
	[12, "ふたり乗り急行", "EX 01・02"],
	[14, "秒針とステップ", "EX 03"],
	[11, "おかえり、ATLAS", "エンディング"],
	[17, "雲海を越える信号", "通信区域 01〜05"],
	[22, "ひとみの向こうへ", "ATLAS 修復戦"],
]
const EFFECTS := [
	["power","ルナの放電"],["hack","アテナのハッキング"],["current","送電中"],
	["link","回路の接続"],["transform","つぎはぎムーン"],["owl","白フクロウに変身"],
	["revert","変身解除"],["fly","羽ばたき"],["jump","ジャンプ"],
	["land","着地"],["step","足音"],["switch","スイッチ"],["plate","感圧板"],
	["lift","リフト"],["door","扉の開放"],["denied","操作エラー"],
	["fall","落下"],["restart","リトライ"],["clear","ステージクリア"],
	["ending","システム復旧"],["ui","決定"],["select","記憶のかけら"],
	["signal","通信信号"],["warning","危険予兆"],["ray","レーザー"],["pandora","パンドラリンク"],
]

var fx := false
var track := 0
var sample := 0
var held := false
var preview_left := 0.0

func enter(app) -> void:
	fx = false
	held = false
	track = 0
	sample = 0
	preview_left = 0
	app.music.music(0)
	app.menu.focus_key = "listen_0"

func leave(app) -> void:
	app.music.reset_cues()
	app.music.music(0)
	app.music.set_music_enabled(app.bgm)

func _tab(app, effects: bool) -> void:
	fx = effects
	app.music.reset_cues()
	preview_left = 0
	app.music.set_music_enabled(app.bgm and not held and not fx)
	app.menu.focus_key = "listen_%d" % (sample if fx else track)

func navigate(app, key: int) -> bool:
	var focus: String = app.menu.focus_key
	var n := focus.trim_prefix("listen_").to_int() if focus.begins_with("listen_") else (sample if fx else track)
	match key:
		KEY_TAB,KEY_PAGEUP,KEY_PAGEDOWN:
			_tab(app,not fx)
		KEY_LEFT,KEY_RIGHT:
			if fx and ((key == KEY_RIGHT and n%2==0) or (key == KEY_LEFT and n%2==1)):
				app.menu.focus_key = "listen_%d" % (n ^ 1)
			else:
				_tab(app,not fx)
		KEY_UP,KEY_DOWN:
			var step := (1 if key == KEY_DOWN else -1) * (2 if fx else 1)
			app.menu.focus_key = "listen_%d" % posmod(n+step,EFFECTS.size() if fx else ALBUM.size())
		KEY_ENTER,KEY_KP_ENTER:
			command(app,"listen_%d" % n)
		KEY_SPACE:
			command(app,"listen_%d"%n if fx else "hold")
		_:
			return false
	return true

func command(app, key: String) -> bool:
	match key:
		"album","effects":
			_tab(app,key=="effects")
		"hold":
			if fx:
				if preview_left > 0:
					app.music.reset_cues()
					preview_left = 0
				else:
					preview_left = app.music.audition(EFFECTS[sample][0])
			else:
				held = not held
				app.music.set_music_enabled(app.bgm and not held)
		"back":
			app.show_page("settings")
			app.menu.focus_key = "sound"
		_:
			if not key.begins_with("listen_"):
				return false
			var i := key.trim_prefix("listen_").to_int()
			if i < 0 or i >= (EFFECTS.size() if fx else ALBUM.size()):
				return true
			app.menu.focus_key = key
			if fx:
				sample = i
				preview_left = app.music.audition(EFFECTS[i][0])
			else:
				track = i
				held = false
				app.music.set_music_enabled(app.bgm)
				app.music.music(ALBUM[i][0],true)
	return true

func _cover(m, stage: int, voice: String) -> void:
	var box := Rect2(114,237,561,315)
	m._ink_rect(box.grow(4),m.OUTLINE,5)
	if stage == 0 and not fx:
		m.draw_texture_rect(m.TITLE,box,false)
	elif stage == 11 and not fx:
		m.draw_texture_rect(m.END,box,false)
	else:
		var zone: int = m.Data.ROOMS[stage].bg if stage>0 else 2
		var boss: bool = voice in ["warning","ray","pandora"] or (not fx and stage==22)
		var radio: bool = voice=="signal" or (not fx and stage==17)
		if boss or radio:
			m._stage_plate(22 if boss else 17,box,Color.WHITE)
		else:
			m._plate(zone,box,Color("90a4c4"))
		var bob := roundf(4*sin(m.page_time*3.2))
		if boss:
			m.draw_texture_rect(m.atlas_eye,Rect2(260,260+bob,268,268),false)
			if voice=="pandora":
				m._face(0,Vector2(201,525),160,2)
				m._face(1,Vector2(584,525),160,2,true)
		elif radio:
			m.draw_texture_rect_region(m.ACTORS.MOON,Rect2(203,313+bob,131,175),m.ACTORS.MOON_CELLS[0])
			m.ACTORS.draw_owl(m,Vector2(501,389-bob),172,1)
		elif voice == "transform" or (not fx and stage == 5):
			m.draw_texture_rect_region(m.ACTORS.MOON,Rect2(301,268+bob,189,254),m.ACTORS.MOON_CELLS[0])
		elif voice in ["fly","owl"] or (not fx and stage == 6):
			var pose := 0
			if voice == "fly":
				pose = m.ACTORS.wing_pose(preview_left) if preview_left > 0 else 2
			m.ACTORS.draw_owl(m,Vector2(394,394+bob),252,pose)
		elif voice in ["hack","link"] or (not fx and stage == 4):
			m.draw_texture_rect_region(m.ICONS,Rect2(394,342,259,170),m.ART.PARTS.hack)
			m._face(1,Vector2(310,532+bob),258,1)
		elif voice in ["power","current"] or (not fx and stage == 3):
			m.draw_texture_rect_region(m.ICONS,Rect2(392,338,246,171),m.ART.PARTS.power)
			m._face(0,Vector2(300,531+bob),256,1)
		else:
			m._face(0,Vector2(295,531+bob),238,2)
			m._face(1,Vector2(493,531-bob),244,3,true)

func draw(m) -> void:
	var app = m.host
	var tint: Color = m.YELLOW if fx else m.MINT
	var stage: int = ALBUM[track][0]
	var playing: bool = preview_left > 0 if fx else (not held and app.bgm)
	var note := ""
	if app.muted:
		note = "消音中　 M で解除"
	elif not fx and not app.bgm:
		note = "オプションで BGM をオンにしてください"
	elif (app.sfx_level if fx else app.bgm_level) == 0:
		note = "音量が 0% です。オプションで調整できます"
	elif fx:
		note = "効果音の試聴中は BGM が止まります"
	else:
		note = "Space で一時停止・再開"
	m._scene(3)
	m._heading("サウンドルーム","ATLAS    /    SOUND ROOM")
	for i in 2:
		var key := "album" if i == 0 else "effects"
		var rect := Rect2(954+i*307,93,294,68)
		var active := fx == (i==1)
		var hot: bool = m._selected(key,rect)
		var color: Color = m.MINT if i==0 else m.YELLOW
		m._ink_rect(rect,color if active or hot else m.OUTLINE,9)
		if not active:
			m._ink_rect(rect.grow(-2),m.GLASS,8)
		m._text("BGM    15 曲" if i==0 else "効果音    26 種",rect.get_center(),24,m.INK if active else m.WHITE)
	m._ink_rect(Rect2(108,231,573,554),m.GLASS,9)
	_cover(m,stage,EFFECTS[sample][0] if fx else "")
	var title: String = EFFECTS[sample][1] if fx else ALBUM[track][1]
	m._label("SE  %02d"%(sample+1) if fx else "TRACK  %02d     /     %s"%[track+1, ALBUM[track][2]],144,601,19,tint)
	m._label(title,142,649,31,m.WHITE)
	if not fx:
		var at: Vector2 = app.music.timeline()
		var pos := clampf(at.x / maxf(1,at.y),0,1)
		m.draw_rect(Rect2(143,679,504,5),m.CAP)
		m.draw_rect(Rect2(143,679,504*pos,5),tint)
		m.draw_circle(Vector2(143+504*pos,681),6,tint)
		m._label("%d:%02d  /  %d:%02d"%[int(at.x)/60,int(at.x)%60,int(at.y)/60,int(at.y)%60],145,741,19,m.PALE)
	else:
		m._label("効果音　%d%%" % app.sfx_level,145,741,20,m.PALE)
	m._button("hold",Rect2(382,705,266,55),("停止" if playing else "もう一度聴く") if fx else ("再開" if held else "一時停止"),tint,21)
	m._text(note,Vector2(395,808),18,tint if app.muted else m.PALE)
	var rows := EFFECTS if fx else ALBUM
	for i in rows.size():
		var rect := Rect2(730+(i%2)*419,229+(i/2)*45,407,42) if fx else Rect2(730,229+i*40,826,37)
		var hot: bool = m._selected("listen_%d"%i,rect)
		var current := (i==sample if fx else i==track)
		var c: Color = tint if current or hot else m.PALE
		m._ink_rect(rect,tint if hot else m.GLASS,5)
		if hot:
			m._ink_rect(rect.grow(-2),Color("13344afb"),4)
		if current:
			m.draw_rect(Rect2(rect.position.x+2,rect.position.y+6,4,rect.size.y-12),tint)
		var mid: float = rect.get_center().y
		var x := rect.position.x
		if current and playing and not app.muted:
			for j in 4:
				var h := roundf(6+absf(sin(m.page_time*8+1.4*j))*14)
				m.draw_rect(Rect2(x+24+6*j,mid-h/2,4,h),tint)
		else:
			m._text("%02d"%(i+1),Vector2(x+34,mid),17,c)
		m._label(rows[i][1],x+72,mid+7,20,m.WHITE)
		if not fx:
			m._text(rows[i][2],Vector2(1415,mid),17,c)
	m._button("back",Rect2(110,838,313,56),"Esc   オプションに戻る",m.WHITE,20)
	m._label("Tab  切り替え　　 矢印キー  選択　　 Enter  再生",976,876,20,m.PALE)
