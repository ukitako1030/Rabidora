# Windows版の配布

受け手は Windows x64 で ZIP を展開して `Rabidora.exe` を起動する。物語、練習、ローカルのふたりプレイと内蔵の相棒はオフラインで遊べる。Godot、Node.js、APIキーの準備は不要。音声の聞き取りと読み上げには Windows の日本語音声機能を使う。

## 書き出し

制作PCには Godot 4.7 標準版のコンソール実行ファイル、同じバージョンのエクスポートテンプレート、.NET Framework 4.7.2 の参照アセンブリを用意する。リポジトリのルートで実行する。Godot の場所が既定と異なる場合は `-Godot <コンソール実行ファイルのパス>` を指定する。

公開用の ZIP は、MCP サーバーと説明書を含めて次のコマンドで作る。クライアントと Node.js は同梱しない。

```powershell
.\tools\windows\package.ps1 -BundleName Windows-v1.15.0 -WithMcp
```

検査が通ると `build/Windows-v1.15.0/` と `build/Rabidora-Windows-v1.15.0.zip` ができ、ZIPの SHA-256 を表示する。同じ名前の出力がある場合は、`Windows-v1.15.0-rc2` のような空いている名前を指定する。試験ログは `build/shipqa-<名前>-*.log` に残る。`-Preview` を付けると自動通しプレイを省略し、パック内容と ZIP の検査だけを行う。公開用では付けない。

| ZIP の中身 | 内容 |
| --- | --- |
| `Rabidora.exe` | ゲーム本体 |
| `遊び方.txt` | 操作、設定、問い合わせ先、削除の方法 |
| `LICENSE.txt`・`素材の利用条件.txt`・`THIRD-PARTY.txt` | コード、素材、Godot と構成部品のライセンス |
| `tools/RabidoraKeys.exe`・`tools/voice/RabidoraVoice.exe` | Windows 資格情報マネージャーへのキー保存と、音声認識の補助 |
| `docs/mcp.md`・`tools/mcp/`・`tools/atlas/session/game.mjs` | Codex・Claude Code を相棒にする MCP サーバー |

制作環境だけで使う連携版は、別の名前で `-IncludeIntegrations` を付ける。ATLAS の互換性と模擬通信の統合テストまで実行するには `-WithAtlas` を使う。ATLAS 本体と音声環境は含まない。連携版は公開しない。

## 検査

- Godot のプリセットには、ゲームが使うシーン、スクリプト、画像、BGM、効果音を個別に登録している。出力後に実行ファイル内のリソースの種類とすべての音声ファイルの読み込みを確認する。
- 書き出した実行ファイルで、練習、物語、EXの内蔵相棒による完走を確認する。ZIPは同梱ファイルを明示して作り、各ファイルのSHA-256を展開元と照合する。
- 公開前に、APIキーのない Windows x64 の利用者環境で、展開からタイトル表示、物語01の開始、セーブ後の再起動、効果音とBGMまで確かめる。非常電源は物語中の出題と物語マップからの練習の両方で開き、再挑戦と先に進む操作も確認する。
- ゲームで使うシーンや素材、スクリプトを追加したときは `export_presets.cfg` の `export_files` に追加する。

## 新しいバージョンを公開する

1. `project.godot` の `config/version`、`export_presets.cfg` の `file_version` と `product_version`、`tools/windows/遊び方.txt` の2行目を同じ番号にする。
2. `CHANGELOG.md` に変更点を書く。
3. [一括検証](../tests/verify.ps1) を通し、上のコマンドで ZIP を作る。
4. ZIP と `SHA256SUMS.txt` を GitHub の下書き Release に添付する。タグは `v1.15.0` の形にする。
5. 公式サイトのゲームページに、バージョン、ZIP の容量、SHA-256 を反映する。

## ライセンス

コードは [MIT](../LICENSE)、素材は [素材の利用条件](../ASSETS_LICENSE.md) に従う。`THIRD-PARTY.txt` は Godot のライセンス本文とエンジン内の第三者コンポーネントの著作権・ライセンスを収録する。配布時もZIPに残す。 [Godotのライセンスガイド](https://docs.godotengine.org/en/stable/about/complying_with_licenses.html)

素材を追加するときは、配布先で必要な利用許諾と表示内容、参照素材の利用範囲、生成に使ったモデルやサービスの条件を確認し、[素材の利用条件](../ASSETS_LICENSE.md) の表に加える。
