# ラビドラ / Labyrinth of Pandora

![橋の上を駆けるルナとアテナ。タイトル画面](docs/images/cover.webp)

ルナとアテナが巨大機械ATLASの中を冒険する、Windows（x64）向けの無料2D協力アクションパズルです（日本語のみ）。放電やハッキング、つぎはぎムーンや白フクロウへの変身を使い分けながら、物語12面（全33区間）・EX 5面・練習25面と全12問の相棒クイズに挑めます。APIキーなし、オフラインのまま遊べます。

**[ダウンロード](https://github.com/ukitako1030/Rabidora/releases/latest)**　｜　[公式ページ](https://proj.pandora.frey-ts.xyz/games/labyrinth-of-pandora/)　｜　[遊び方（詳しい説明）](docs/guide.md)　｜　[物語マップ](docs/journey.md)　｜　[English](#english)

| 変身を使い分ける | 二人で中枢を修復する |
| --- | --- |
| ![ルナは月に変身して配管へ、アテナは白フクロウになって上の足場へ向かう](docs/images/forms.webp) | ![巨大な単眼ATLASの下で、二人の信号をつなぐ](docs/images/boss.webp) |
| **好きな面から始める** | **相棒と謎を解く** |
| ![12面が並ぶ物語マップ](docs/images/story-map.webp) | ![多言語の伝票を読み、相棒が答えを提案する相棒クイズ](docs/images/quiz.webp) |

## 遊びはじめる

1. [Releases](https://github.com/ukitako1030/Rabidora/releases/latest) から `Rabidora-Windows-v….zip` をダウンロードします。
2. ZIP を右クリックして「すべて展開」を選びます。インストールは不要です。
3. 展開したフォルダーの `Rabidora.exe` を開きます。
4. 「物語をはじめる」→「ルナで遊ぶ」を選ぶと、内蔵の相棒がアテナを担当します。

動作確認は Windows 11（x64）で行っています。実行ファイルには電子署名がないため、初回に Windows の警告が出ることがあります。このリポジトリの Releases から入手したことと、同じページにある `SHA256SUMS.txt` の値が一致することを確かめてから起動してください。

```powershell
Get-FileHash .\Rabidora-Windows-v1.15.0.zip -Algorithm SHA256
```

セーブは `%APPDATA%\Labyrinth of Pandora` に保存されます。

## 操作

| 操作 | ルナ | アテナ | ゲームパッド |
| --- | --- | --- | --- |
| 移動 | A・D | ←・→ | 左スティック・方向パッド |
| ジャンプ | W | ↑ | A |
| 装置の操作 | E（送電） | Enter（ハッキング） | X |
| 変身・解除 | Q（つぎはぎムーン） | 右Shift または /（白フクロウ） | Y |

**Esc** 一時停止　**R** 区間をやり直す　**T** 相棒に話しかける　**F1** ヒント　**F2** 観戦と操作の切り替え　**F11** 全画面

## 遊び方を選ぶ

- **ひとりで**　もう一人は内蔵の相棒が担当します。「そこに留まって」「記憶のかけら取って」などの言葉で頼めます。
- **ふたりで**　同じPCでキーボードかゲームパッドを使います。オンラインの協力プレイはありません。
- **観戦する**　二人の自動プレイを眺めます。

## AIを相棒にする（任意）

標準の内容に外部のAIは必要ありません。希望する場合は、ゲーム内の「AI設定」で相棒を変更できます。

- [Ollama・OpenRouter・Gemini](docs/integration.md)
- [Codex・Claude Code（MCP）](docs/mcp.md)

外部のサービスとは、自分で設定したときだけ通信します。盤面と会話が接続先に送られ、利用料がかかる場合があります。APIキーを保存する場合は Windows 資格情報マネージャーを使い、セーブやリプレイには書き込みません。

## ソースから動かす

Godot 4.7（標準版）で [project.godot](project.godot) を開き、F5 で起動します。テストは [開発と検証](docs/development.md)、ZIP の作り方は [Windows版の配布](docs/windows-distribution.md)、ほかの資料は [資料の一覧](docs/README.md) にあります。

不具合は [Issues](https://github.com/ukitako1030/Rabidora/issues) へお知らせください。APIキーや個人情報は書かないでください。

## 実況・配信とライセンス

実況、配信、プレイ動画、切り抜きは、個人・法人を問わず歓迎します。動画サイトの収益化機能も使えます。中身をいじって遊ぶのも歓迎です。改造した内容は、GitHub のフォークで公開できます。

- **コード**　[MIT ライセンス](LICENSE)
- **キャラクター、画像、BGM、効果音、文章**　権利を留保します。ZIP の再配布と、ゲームの外での素材の利用はできません。[素材の利用条件](ASSETS_LICENSE.md)
- **Godot Engine と構成部品**　配布 ZIP の `THIRD-PARTY.txt`

企画・制作は [PROJECT PANDORA](https://proj.pandora.frey-ts.xyz/)（Ukitako）。画像は画像生成AI、BGMの原音は Stable Audio 3 で生成し、ゲーム用に編集しています。X [@PRJPandora](https://x.com/PRJPandora)　YouTube [ぱんどらのおもちゃ箱](https://www.youtube.com/@PandoraOmochabako)

## English

**Labyrinth of Pandora** is a free 2D co-op puzzle platformer for Windows x64, made with Godot 4.7. Luna conducts electricity and turns into a patchwork moon to slip through pipes. Athena hacks terminals and turns into a white owl to fly for three seconds. Play alone with a built-in partner, share one PC with a friend, or watch both of them play. The game is in Japanese only and works offline.

Download the ZIP from [Releases](https://github.com/ukitako1030/Rabidora/releases/latest), extract it, and run `Rabidora.exe`. The executable is unsigned, so check the SHA-256 listed on the release page. Source code is MIT licensed. Art, audio, characters and text are all rights reserved ([details](ASSETS_LICENSE.md)). Streaming and videos are welcome, including monetized ones.
