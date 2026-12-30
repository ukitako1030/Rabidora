# 開発と検証

Windows x64、Godot 4.7（標準版、GDScript）。ゲーム本体に追加のライブラリーは必要ありません。

## 起動

Godot 4.7 標準版で [project.godot](../project.godot) を開き、F5 で起動します。下の `godot` は Godot 実行ファイルのパスに置き換えられます。Windows x86_64 の書き出しには同じバージョンのエクスポートテンプレートを使用します。

配布用ZIPの作り方は [Windows版の配布](windows-distribution.md) にあります。

## 自動検証

Windows での一括検証は [verify.ps1](../tests/verify.ps1) です。`-Capture` はネイティブ画面、`-WithAtlas` はATLAS本体と模擬応答を使った隔離テストを含めます。[package.ps1](../tools/windows/package.ps1) で音声認識・キー保存ツールとWindows版をビルドし、自己テスト後にZIPを生成できます。エディターからキー保存を使う場合は先に [build-keys.ps1](../tools/windows/build-keys.ps1) を実行します。配布版は ZIP を丸ごと展開し、`tools/RabidoraKeys.exe` を同梱してください。

`tests/intents.gd` は全室での目標別の入力操作、`tests/partner_turns.gd` は命令の中断、相棒との取り合い、記号の受け渡しを検証します。ローカルモデルの実推論を行う `tests/ollama_tour.gd` は一括検証の対象外です。手順は [v1.4.0 の検証記録](verification-1.4.md) にまとめています。

```powershell
godot --headless --path . --import
godot --headless --path . --fixed-fps 60 --script tests/flow.gd -- --verify --full
godot --headless --path . --fixed-fps 60 --script tests/campaign_inputs.gd -- --verify
godot --headless --path . --fixed-fps 60 --script tests/rooms.gd -- --verify
godot --headless --path . --fixed-fps 60 --script tests/recovery.gd -- --verify
godot --headless --path . --fixed-fps 60 --script tests/forms.gd -- --verify
godot --headless --path . --fixed-fps 60 --script tests/sound.gd -- --verify
godot --headless --path . --fixed-fps 60 --script tests/manual.gd -- --verify
godot --headless --path . --fixed-fps 60 --script tests/stage_run.gd -- --verify
godot --headless --path . --script tests/link_integration.gd
python -B -m unittest discover -s tools/live2d -v
New-Item -ItemType Directory -Path build/Windows -Force
godot --headless --path . --export-release "Windows Desktop" build/Windows/Rabidora.exe
godot --headless --path . --script tests/notices.gd
.\build\Windows\Rabidora.exe --headless --fixed-fps 60 -- --self-test
```

- `-- --watch --clean` でガイドを隠した観戦を開始します。`-- --stage=8` なら直接ステージ08へ移ります。番号11はステージ10の後半、12～16はEX、17～21は通信区域、22はATLASの瞳、23～26は動力炉です。
- `-- --self-test` はセーブデータを読み書きせずに本編・EX・通信区域・動力炉の全26区間を通し、終了コードで結果を返します。テストの `--verify` も通常セーブを使いません。
- [campaign.gd](../scripts/campaign.gd) は進行・記録・会話、[chamber.gd](../scripts/chamber.gd) は各面の装置、[power_hall.gd](../scripts/power_hall.gd) は共通の入力とステージ08を管理します。人間、相棒、外部指示はすべて [partner.gd](../scripts/partner.gd) の物理演算を通ります。
- [record.gd](../tests/record.gd) を Godot の動画記録で実行すると、タイトルからエンディングまでの観戦を再現できます。[record_ex.gd](../tests/record_ex.gd) はEX、[relay_showcase.gd](../tests/relay_showcase.gd) は通信区域の観戦映像用です。映像のタイミングは 30 fps に合わせています。


## 制作資料

- [ゲーム用の背景と装置](game-art.md)、[変身スプライト](mascots.md)、[元の素材](concepts/stage-08/game-art.md) は内蔵の画像生成ツールを使って作成しました。[サウンド制作メモ](sound.md) に楽曲の割り当て、ループ編集、効果音の生成方法をまとめました。
- `package.ps1 -IncludeIntegrations` で作る連携版には [ATLASの通常実況セッション](atlas-session.md) 用の任意ランチャーと、[Live2D向けの状態出力](live2d.md)・[操作用コンソール](../tools/atlas/console.py) を同梱します。ATLAS本体は公開していないため、連携版は制作環境専用です。
- 仕様と制作の記録は [資料の一覧](README.md) から読めます。
