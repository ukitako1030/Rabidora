"""Local game state to newline-delimited avatar events; no third-party packages."""
import argparse
import getpass
import json
import socket
import sys
import time

class FormTracker:
    def __init__(self):
        self.run = None
        self.forms = None
        self.seq = 0

    def update(self, run, state):
        players = state.get('players') if isinstance(state, dict) else None
        if not isinstance(players, list) or len(players) < 2 or any(
            not isinstance(p, dict) or not isinstance(p.get('form'), bool) for p in players[:2]
        ):
            if state != {}:
                return []
            events = []
            if self.forms is not None:
                for name, active in zip(('luna', 'athena'), self.forms):
                    if active:
                        events.append(dict(type='form', run_id=run, character=name,
                                           form=False, reason='reset'))
            self.run, self.forms, self.seq = None, None, 0
            return events
        forms = [p['form'] for p in players[:2]]
        initial = self.forms is None or run != self.run
        events = []
        if initial:
            self.seq = 0
        for entry in state.get('events', []):
            if not isinstance(entry, dict) or entry.get('seq', 0) <= self.seq:
                continue
            self.seq = entry['seq']
            i = entry.get('actor')
            kind = entry.get('event')
            if initial or i not in (0, 1) or kind not in ('transform', 'revert', 'respawn'):
                continue
            value = kind == 'transform'
            if self.forms[i] != value:
                self.forms[i] = value
                events.append(dict(type='form', run_id=run, character=('luna', 'athena')[i],
                                   form=value, reason='change'))
        for i, character in enumerate(('luna', 'athena')):
            if initial or forms[i] != self.forms[i]:
                events.append(dict(type='form', run_id=run, character=character, form=forms[i],
                                   reason='sync' if initial else 'change'))
        self.run, self.forms = run, forms
        return events

def send(file, obj):
    file.write((json.dumps(obj, ensure_ascii=False, separators=(',', ':')) + '\n').encode())
    file.flush()

def receive(file):
    line = file.readline(1048577)
    if not line or len(line) > 1048576 or not line.endswith(b'\n'):
        raise ConnectionError('接続が切断されたか応答が大きすぎます')
    return json.loads(line)

def main():
    parser = argparse.ArgumentParser(description='ラビドラの変身状態をJSON Linesで出力')
    parser.add_argument('--port', type=int, default=47643)
    parser.add_argument('--interval', type=float, default=0.5)
    args = parser.parse_args()
    if not (1 <= args.port <= 65535 and 0.25 <= args.interval <= 10):
        parser.error('ポートは1〜65535、間隔は0.25〜10秒を指定してください')
    token = getpass.getpass('ゲーム接続トークン: ')
    tracker = FormTracker()
    with socket.create_connection(('127.0.0.1', args.port), timeout=5) as sock:
        with sock.makefile('rwb') as file:
            send(file, {'op': 'hello', 'token': token, 'id': 'hello'})
            token = None
            reply = receive(file)
            if not reply.get('ok') or reply.get('protocol') != 1:
                raise ConnectionError('認証またはプロトコルの確認に失敗しました')
            while True:
                send(file, {'op': 'state', 'id': 'state'})
                reply = receive(file)
                if not reply.get('ok'):
                    raise ConnectionError('ゲーム状態を取得できませんでした')
                for event in tracker.update(reply.get('run'), reply.get('state')):
                    print(json.dumps(event, ensure_ascii=False), flush=True)
                time.sleep(args.interval)

if __name__ == '__main__':
    try:
        main()
    except KeyboardInterrupt:
        pass
    except (OSError, ValueError, ConnectionError) as exc:
        print(f'中継終了: {exc}', file=sys.stderr)
        sys.exit(1)
