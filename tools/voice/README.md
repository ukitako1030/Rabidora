# ラビドラ 音声入力ヘルパー

Windows の日本語音声認識を使うコンソールプログラム。ネットワーク送信や音声・認識結果の保存はしない。日本語の Windows 音声認識器と .NET Framework が必要。

- 引数なし / `--probe`: 認識器の有無だけ確認し、マイクを開かない。
- `--once`: 既定マイクで最大6秒、1回認識する。ユーザーが明示的にマイクボタンを押した時だけ起動する。
- `--listen`: ハンズフリーの1ターンを最大6秒聞き取る。プレイ中にユーザーが開始したセッションだけで起動し、成功時は `HEARD|認識確度|認識テキスト` を出力する。
- `--wav <path>`: WAV ファイルを入力として認識する。マイクを開かない。

標準出力は UTF-8 BOM なしの1行。成功は `OK|認識テキスト`（確認時は `OK|ja-JP`）、失敗は `ERR|no_recognizer`、`ERR|no_microphone`、`ERR|no_match`、`ERR|timeout`、`ERR|failed`。終了コードは成功 0、失敗 1。

`& .\tools\voice\build.ps1` で `build/Windows/tools/voice/RabidoraVoice.exe` にビルドする。Visual Studio の .NET Framework 4.7.2 参照アセンブリが必要。

音声の設定と、既存ProjectPandora環境を任意でつなぐ `irodori-pandora.mjs` の詳しい使い方は[音声設定ガイド](../../docs/voice.md)を参照。
