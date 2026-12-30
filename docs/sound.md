# ラビドラのサウンドと技の演出

タイトルの「オプション」から「サウンドルーム」を開く。Tab で BGM と効果音を切り替える。矢印で選択し Enter で再生。BGM は Space で一時停止と再開ができる。効果音タブでは曲を止めて各音を単独で試聴できる。試聴を終えると、元の BGM オン・オフ設定に戻る。

音量は BGM と効果音で独立。初期値はそれぞれ80%。メーター、±ボタン、方向キーで10%ずつ設定できる。設定は既存の進行データと同じファイルに保存する。消音、BGM オフ、音量0%は試聴中も有効。

## BGM

| 曲名 | 使用シーン | ゲーム内ファイル |
| --- | --- | --- |
| 迷宮の灯り | タイトル | title.ogg |
| ふたりの起動音 | 01 | stage_a.ogg |
| 揺れる制御室 | 02 | balance.ogg |
| 電力供給、開始！ | 03・08 | stage_c.ogg |
| 夜間アクセス | 04 | stage_b.ogg |
| つぎはぎムーンの足音 | 05 | moon.ogg |
| フクロウの滑空 | 06 | flight.ogg |
| 信号を追いかけて | 07・EX 04 | signal_line.ogg |
| 記憶の天窓 | 09・EX 05 | skylight.ogg |
| ATLAS の鼓動 | 10 前後半 | core.ogg |
| ふたり乗り急行 | EX 01・02 | rails.ogg |
| 秒針とステップ | EX 03 | clockwork.ogg |
| おかえり、ATLAS | エンディング | ending.ogg |
| 雲海を越える信号 | 通信区域 01〜05 | relay.ogg |
| ひとみの向こうへ | ATLAS 修復戦 | atlas_repair.ogg |

通信区域の効果音は [relay_score.py](../tools/sound/relay_score.py) で合成。端末ごとに高さの違う受信音、攻撃の1.35秒前から3回鳴る警告、照射音、二つのアルペジオが重なるパンドラリンクの4種類。

BGM 全15曲はローカルの Stable Audio 3 で作った各90秒のステレオ原音から、リズムと音色が近い区間を探して切り出した。波形の位相を合わせ、約0.48秒のクロスフェードを曲中に置き、再生末尾と先頭が原音で連続したサンプルになるように書き出している。[生成条件と編集位置](../tools/sound/score.json) の samples は開始点、長さ、クロスフェード長で、すべて原音のサンプル数。

[stage_audio.gd](../scripts/stage_audio.gd) が、違う曲に移るときだけ0.65秒かけて切り替える。同じ曲を使う区間やリトライでは途切れない。技を発動した直後とクリア画面では曲を2.4 dB、Windows 読み上げ中は6 dB下げる。手元での音量設定を保持したまま、徐々に元へ戻す。

## 効果音と視覚効果

- ルナの放電は電弧と衝撃音。03と08での継続送電には、3秒で一周する電流音と稲妻が続く。リセット、一時停止、送電解除で停止する。
- アテナが端末に触れると通信音とともに回路を光が進み、錠前が開く。EX 01の台車では装置の移動にも追従する。
- 技名は操作が成立したときにだけ表示する。物理演算、AIやリプレイの入力、イベントのタイミングは演出から独立している。
- [効果音のソース](../tools/sound/render_sfx.py) は NumPy と SciPy で短い音を合成する。放電、ハッキング、月への変身はローカルで生成した電弧・通信・きらめきの音も重ねる。各素材は tools/sound/textures に保存し、編集後の 48 kHz・16 bit・ステレオ WAV だけをゲームで使う。

## 制作と確認

通常のプレイ・書き出しは同梱の Ogg と WAV を使う。音源の再生成は不要。BGM を再編集する場合は build/music に score.json の source 名と同じ WAV が必要。旧版の tools/music は以前の楽曲用で、現在のファイルと出力名が重なる。

```powershell
python -B tools/sound/render_sfx.py
python -B tools/sound/score.py
godot --headless --path . --import
godot --headless --path . --fixed-fps 60 --script tests/sound.gd -- --verify
godot --headless --path . --script tools/sound/package_audio.gd
godot --path . --fixed-fps 30 --write-movie build/SoundMaster.avi --script tests/sound_showcase.gd -- --verify
```

[音響テスト](../tests/sound.gd) は素材の形式、設定の保存・復元、試聴とゲーム内の送電の開始・解除を検証する。Windows の [一括検証](../tests/verify.ps1) に -Capture を付けると、Godot ウィンドウで試聴画面の操作と[技の実演](../tests/sound_showcase.gd)の撮影まで行う。通常の進行データには書き込まない。
