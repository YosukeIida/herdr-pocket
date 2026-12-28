public enum OpencodeTranscriptScript {
    public static let source = #"""
import datetime, json, os, pathlib, sqlite3, sys

ctx = json.loads(sys.argv[2])
known, offset = sys.argv[3], int(sys.argv[4])
before = int(sys.argv[5]) if len(sys.argv) > 5 else None
root = os.environ.get('XDG_DATA_HOME') or os.path.expanduser('~/.local/share')
path = pathlib.Path(root, 'opencode', 'opencode.db')

def unavailable(why):
    print(json.dumps(dict(k='head', session='', why=why)))
    sys.exit(0)

def title(s):
    units = s.encode('utf-16-le')
    if len(units) > 80: s = units[:74].decode('utf-16-le', 'replace') + '…'
    return 'OC | ' + s

if not path.is_file() or not ctx['cwd']: unavailable('no-session')
db = sqlite3.connect(path.as_uri() + '?mode=ro', uri=True, timeout=0)
db.execute('BEGIN')
sessions = db.execute('SELECT id,title,revert FROM session_v2 WHERE directory=?', (ctx['cwd'],))
matches = [(sid, revert) for sid, name, revert in sessions if name and title(name) == ctx['title']]
if not matches: unavailable('no-session')
if len(matches) > 1: unavailable('ambiguous')
sid, revert = matches[0]
undo = json.loads(revert).get('messageID') if revert else None
session = sid + ':' + undo if undo else sid
fresh = known != session or offset < 0
stride = 1000000
limit = \#(TranscriptScript.keepEntries)
end = 2**63-1
if undo:
    end = db.execute('SELECT seq FROM session_message WHERE session_id=? AND id=?', (sid, undo)).fetchone()[0]
query = 'SELECT seq,id,type,data,time_created FROM session_message WHERE session_id=? AND seq < ?'
if not fresh and offset:
    seq, part = divmod(offset, stride)
    first = seq if part else seq-1
    fresh = not db.execute('SELECT 1 FROM session_message WHERE session_id=? AND seq BETWEEN ? AND ? AND seq < ?',
                           (sid, first, seq, end)).fetchone()
if fresh:
    upper = min(end, before // stride) if before is not None else end
    rows = db.execute(query + ' ORDER BY seq DESC LIMIT ?', (sid, upper, limit+1)).fetchall()
    start = rows[limit-1][0] * stride if len(rows) > limit else 0
    rows = rows[:limit][::-1]
    offset = start
else:
    start = 0
    rows = db.execute(query + ' AND seq >= ? ORDER BY seq LIMIT ?', (sid, end, offset // stride, limit+1)).fetchall()
last_assistant = db.execute("SELECT max(seq) FROM session_message WHERE session_id=? AND seq < ? AND type='assistant'", (sid, end)).fetchone()[0]
has_parts = db.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='session_part'").fetchone()

out, meta = [], {}
more = len(rows) > limit
def emit(**entry):
    out.append(json.dumps(entry, ensure_ascii=False))

for seq, mid, kind, raw, created in rows[:limit]:
    d = json.loads(raw)
    ts = datetime.datetime.fromtimestamp(created/1000, datetime.timezone.utc).isoformat(timespec='milliseconds')
    if kind == 'user' and d.get('text'):
        emit(k='user', t=d['text'], ts=ts)
    elif kind == 'compaction':
        emit(k='compact')
    elif kind == 'assistant':
        blocks = []
        if has_parts:
            blocks = [json.loads(data) for data, in db.execute(
                'SELECT data FROM session_part WHERE message_id=? ORDER BY ordinal', (mid,))]
        blocks = blocks or d.get('content', [])
        latest = seq == last_assistant
        complete = not latest or d.get('time', {}).get('completed')
        for i in range(offset % stride, len(blocks)):
            b = blocks[i]
            if b['type'] == 'text' and not complete and i == len(blocks)-1: break
            if b['type'] == 'text' and b.get('text'):
                emit(k='text', t=b['text'])
            elif b['type'] == 'tool':
                state = b['state']
                finished = state['status'] in ('completed', 'error')
                if latest and not finished: break
                args = state.get('input') or {}
                summary = args if isinstance(args, str) else args.get('command') or args.get('filePath') or args.get('path') or ''
                emit(k='tool', id=b['id'], name=b['name'], sum=str(summary)[:200], ts=ts,
                     detail=json.dumps(args, ensure_ascii=False, indent=1)[:1500])
                if not finished: continue
                failed = state['status'] == 'error'
                result = state['error']['message'] if failed else '\n'.join(
                    part['text'] for part in state['content'] if part['type'] == 'text')
                emit(k='result', id=b['id'], err=failed, out=result[:2000])
        else:
            i = len(blocks)
        if i < len(blocks) or not complete:
            offset = seq * stride + i
            more = False
            break
        meta['model'] = d['model']['id']
        tokens = d.get('tokens')
        if tokens:
            meta['used'] = sum(tokens.get(k, 0) for k in ('input','output','reasoning')) + sum(tokens.get('cache', {}).values())
    offset = (seq + 1) * stride

db.close()

print(json.dumps(dict(k='head', session=session, fresh=fresh, earlier=before is not None, start=start, next=offset, more=more)))
for line in out: print(line)
if meta and before is None: print(json.dumps(dict(k='meta', **meta)))
"""#
}
