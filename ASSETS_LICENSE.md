# 素材の利用条件

ラビドラ / Labyrinth of Pandora の**コード**は [MIT ライセンス](LICENSE) です。下の**素材**は MIT ライセンスの対象に含まれません。権利は PROJECT PANDORA (Ukitako) が留保します。

## 対象の素材

- ルナ、アテナ、つぎはぎムーン、白フクロウ、ATLAS のデザインと名前
- 画像: `art/`、`scripts/puzzles/crew/` の PNG、`docs/images/`、`docs/concepts/`
- 音: `audio/`、`tools/sound/textures/`
- ゲーム内の物語、台詞、問題文と、ロゴ、タイトル画像、PV

## できること

- ゲームを無料で遊ぶこと。
- 実況、配信、プレイ動画、切り抜き、レビュー、画面写真の掲載。個人・法人を問わず、動画サイトや配信サイトの収益化機能も使えます。事前の連絡は不要です。
- ゲームを改造して遊ぶこと。コードも素材も書き換えられます。改造したゲームの実況や動画も歓迎します。
- GitHub でフォークして、改造した内容を公開すること。非公式の改造だと分かるように書き、元のリポジトリへのリンクを残してください。Pull Request も歓迎します。

動画や記事には、ゲーム名と [配布ページ](https://github.com/ukitako1030/Rabidora/releases) へのリンクを載せてもらえると助かります。

## 許可なくできないこと

- ゲームの ZIP（改造したものを含む）や素材の再配布、販売。紹介するときは配布ページへのリンクを、改造の公開には GitHub のフォークを使ってください。
- 素材をゲームから取り出して、別のゲーム、商品、動画の BGM などに使うこと。
- 素材を AI の学習データに使うこと。
- 公式の作品や提携と誤解される使い方。

コードを使って別のゲームを作る場合は、上の素材を自分のものに差し替えてください。ほかの使い方の相談は X の [@PRJPandora](https://x.com/PRJPandora) へどうぞ。

## 制作に使ったもの

| 対象 | 制作方法 | 記録 |
| --- | --- | --- |
| 画像 | 画像生成 AI で制作し、ゲーム用に編集 | [ゲーム素材](docs/game-art.md)、[変身スプライト](docs/mascots.md) |
| BGM 15曲 | ローカルの Stable Audio 3 で生成した原音を編集 | [サウンド](docs/sound.md) |
| 効果音 26種類 | Python での合成と、Stable Audio で生成した音の重ね合わせ | [サウンド](docs/sound.md) |
| エンジン | [Godot Engine](https://godotengine.org/)（MIT）。構成部品の表示は配布 ZIP の `THIRD-PARTY.txt` | |

BGM と効果音の原音には [Stability AI Community License](https://stability.ai/license) の条件が適用されます。生成物を基盤モデルの開発や改良に使うことはできません。

---

**English summary.** The source code is MIT licensed. Characters, art, music, sound effects, story text, logo and trailer are © PROJECT PANDORA (Ukitako), all rights reserved. Playing, streaming, let's plays, clips and reviews are welcome, including platform monetization. You may mod the game, assets included, and share your changes as a clearly unofficial GitHub fork that links back here. Do not redistribute the game ZIP (modified or not), sell it, use the assets as AI training data, or reuse the assets outside the game without permission.
