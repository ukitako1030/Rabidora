"""Interactive control and event monitor for Labyrinth of Pandora."""

import argparse
import base64
import getpass
import itertools
import json
import os
import queue
import socket
import subprocess
import threading


class Console:
    def __init__(self, connection, read_aloud):
        self.connection = connection
        self.read_aloud = read_aloud
        self.ids = itertools.count(1)
        self.lock = threading.Lock()
        self.closed = threading.Event()
        self.speech = queue.Queue(maxsize=6)
        self.run = None

    def send(self, op, request_id=None, **fields):
        with self.lock:
            message = {"op": op, "id": request_id or str(next(self.ids)), **fields}
            data = (json.dumps(message, ensure_ascii=False) + "\n").encode()
            if len(data) > 8192:
                raise ValueError("送信するメッセージが長すぎます")
            self.connection.sendall(data)

    def receive(self, stream):
        try:
            for line in stream:
                item = json.loads(line)
                if item.get("event") == "stage_changed" or "state" in item:
                    self.run = item.get("run")
                if item.get("id") != "heartbeat":
                    print(json.dumps(item, ensure_ascii=False), flush=True)
                if self.read_aloud and item.get("event") == "speech":
                    try:
                        self.speech.put_nowait(str(item.get("text", ""))[:240])
                    except queue.Full:
                        pass
        except (OSError, ValueError):
            pass
        self.closed.set()
        print("ゲームとの接続が終了しました。", flush=True)

    def keep_alive(self):
        while not self.closed.wait(10):
            try:
                self.send("ping", "heartbeat")
            except OSError:
                self.closed.set()

    def play_speech(self):
        script = """
            Add-Type -AssemblyName System.Speech
            $speaker = New-Object System.Speech.Synthesis.SpeechSynthesizer
            $voice = $speaker.GetInstalledVoices() |
                Where-Object { $_.Enabled -and $_.VoiceInfo.Culture.Name -eq 'ja-JP' } |
                Select-Object -First 1
            if ($voice) { $speaker.SelectVoice($voice.VoiceInfo.Name) }
            while ($line = [Console]::ReadLine()) {
                $bytes = [Convert]::FromBase64String($line)
                $speaker.Speak([Text.Encoding]::UTF8.GetString($bytes))
            }
        """
        try:
            with subprocess.Popen(
                ["powershell.exe", "-NoProfile", "-NonInteractive", "-Command", script],
                stdin=subprocess.PIPE,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                creationflags=subprocess.CREATE_NO_WINDOW,
            ) as process:
                while not self.closed.is_set():
                    try:
                        text = self.speech.get(timeout=0.25)
                    except queue.Empty:
                        continue
                    if text:
                        process.stdin.write(base64.b64encode(text.encode()) + b"\n")
                        process.stdin.flush()
        except OSError:
            print("Windowsの読み上げを開始できませんでした。", flush=True)


def parse_action(text):
    if text.startswith("{"):
        action = json.loads(text)
        if not isinstance(action, dict):
            raise ValueError("JSON オブジェクトで操作を指定してください")
        return action
    command, *arguments = text.split()
    action = {"cmd": command}
    if command in ("fly_to", "jump_to", "move_to"):
        action["x"] = float(arguments.pop(0))
    if command == "fly_to":
        action["y"] = float(arguments.pop(0))
    if command in ("go_to", "hold_at", "use_device"):
        action["target"] = arguments.pop(0)
    if command == "use_device" and arguments and arguments[0] == "toggle":
        action["mode"] = arguments.pop(0)
    if command == "fly_up" and arguments:
        action["height"] = float(arguments.pop(0))
    if arguments:
        action["seconds"] = float(arguments.pop(0))
    if arguments:
        raise ValueError("操作の引数を確認してください")
    return action


def interactive(client):
    print("state [枠] ／ claim 枠 ／ release 枠 ／ act 枠 コマンド [ID・座標] または JSON")
    print("say 枠 台詞 ／ tell 枠 相棒への伝言 ／ quit")
    while not client.closed.is_set():
        try:
            line = input("> ").strip()
        except (EOFError, KeyboardInterrupt):
            break
        parts = line.split(maxsplit=2)
        if not parts:
            continue
        op = parts[0]
        if op in ("quit", "exit"):
            break
        try:
            if op == "state":
                client.send("state", **({"player": int(parts[1])} if len(parts) > 1 else {}))
            elif op in ("claim", "release"):
                client.send(op, player=int(parts[1]))
            elif op in ("say", "tell"):
                scope = {"run": client.run} if client.run is not None else {}
                client.send("speak", player=int(parts[1]), text=parts[2], to_partner=op == "tell", **scope)
            elif op == "act":
                scope = {"run": client.run} if client.run is not None else {}
                client.send("act", player=int(parts[1]), action=parse_action(parts[2]), **scope)
            else:
                print("コマンドを確認してください。")
        except (ValueError, IndexError):
            print("枠番号・座標・入力内容を確認してください。")
        except OSError:
            break


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=47643)
    parser.add_argument("--player", type=int, choices=(0, 1), action="append", default=[])
    parser.add_argument("--read-aloud", action="store_true", help="Windows標準音声で相棒の台詞を読み上げます")
    options = parser.parse_args()
    if options.read_aloud and os.name != "nt":
        parser.error("--read-aloud はWindowsで使用できます")
    token = getpass.getpass("ゲームの接続トークン: ").strip()
    try:
        with socket.create_connection(("127.0.0.1", options.port), timeout=5) as connection:
            client = Console(connection, options.read_aloud)
            with connection.makefile("r", encoding="utf-8") as stream:
                client.send("hello", "hello", token=token)
                del token
                line = stream.readline()
                answer = json.loads(line) if line else {}
                if not answer.get("ok") or answer.get("protocol") != 1:
                    parser.exit(1, "接続トークンを確認してください。\n")
                connection.settimeout(None)
                client.send("subscribe")
                client.send("state")
                for player in options.player:
                    client.send("claim", player=player)
                threading.Thread(target=client.receive, args=(stream,), daemon=True).start()
                threading.Thread(target=client.keep_alive, daemon=True).start()
                if options.read_aloud:
                    threading.Thread(target=client.play_speech, daemon=True).start()
                try:
                    interactive(client)
                finally:
                    client.closed.set()
                    try:
                        connection.shutdown(socket.SHUT_RDWR)
                    except OSError:
                        pass
    except (OSError, ValueError) as exc:
        parser.exit(1, f"ATLASに接続できません。設定とポートを確認してください（{type(exc).__name__}）。\n")


if __name__ == "__main__":
    main()
