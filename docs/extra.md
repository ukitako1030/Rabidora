# ラビドラのEXステージ

EXの内部IDは12〜16。`chapters.gd` の `number()` は1〜5、`label()` は `EX 01`〜`EX 05` を返す。`power_hall.tscn` のルートに `scripts/extra/extra.gd`、`Machinery` に `scripts/extra/extra_art.gd` を設定し、ルートをツリーに追加する前に `stage` を指定する。

| 面 | 協力の流れ | 記憶のかけら |
| --- | --- | --- |
| EX 01 二人乗りの軌道 | ルナが送電し、アテナが操縦盤を起動する。二人が乗れば発進する。途中で落ちると台車が戻る。 | 渡航中、レール中央の少し先で前方にジャンプする。 |
| EX 02 荷重検査 | アテナは上の端末をハックし、水色の床を保持する。ルナは床が光っている間に貨物を左から押す。黄色の感圧床は貨物の重量で反応する。 | 中継床の右端付近でジャンプする。 |
| EX 03 脈動橋 | ルナが電源を入れ、どちらかが時計に触れて操作すると足場が2.9秒間出現する。中継島と対岸で各自の復帰地点を更新する。時計は再操作できる。 | 二つ目の時限足場の上でジャンプする。 |
| EX 04 交代の合図 | ルナが黄色い床を保持し、アテナが一枚目のシャッターを固定する。今度はアテナが水色の床を保持し、ルナが二枚目を固定する。 | 二枚目の先で、浮き足場に飛び乗る。 |
| EX 05 天窓の彼方 | フクロウのアテナが屋根の端末を操作する。月のルナが下の通気口を開け、元の姿で送電する。二人がそろうと昇降床が天窓まで上がる。 | アテナで屋根の端末から右へジャンプする。 |

`read_state()` には共通の `players`、`platforms`、`devices`、`flags`、`objective` に加えて、`chapter` (`EX`)、`room` (内部ID)、`machinery` (時限足場の残り時間、台車の走行・復帰、昇降床の稼働状態) が入る。ローカル相棒と観戦は、操作入力と同じ軸移動、ジャンプ、装置操作、変身を出力する。

## 検証

```powershell
$godot = 'C:/Godot_v4.7-stable_win64.exe/Godot_v4.7-stable_win64_console.exe'
& $godot --headless --path . --fixed-fps 60 --script tests/extra_rooms.gd -- --verify
& $godot --headless --path . --fixed-fps 60 --script tests/extra_recovery.gd -- --verify
```

`extra_rooms.gd` は各面を2人キーボード操作、ルナ操作＋自動アテナ、アテナ操作＋自動ルナ、観戦でプレイし、必要な装置イベント、転落0回でのクリア、リセットを確認する。`extra_recovery.gd` は台車の帰還と再乗車、時限足場から中継島への復帰、台車と屋根の記憶回収を確認する。

画面を記録するには、ウィンドウ付きで `--mode=watch --capture` をユーザー引数に渡す。各面の装置が動いている場面を Windows の一時フォルダに `rabidora-ex-01.png`〜`rabidora-ex-05.png` として保存する。
