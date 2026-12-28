import Foundation

/// Runs on the box with python3 (read-only). Finds the Codex rollout a terminal's
/// processes have open, then prints it from a byte offset in the same JSON lines as
/// `TranscriptScript`, so `ChatModel` folds both the same way.
///
/// The rollout is found from the open files of the terminal's process tree (lsof, or
/// /proc on Linux), not guessed from the folder: Codex opens it only after the first
/// message, and a Codex attached to a shared app-server has none open itself.
/// Guardian (auto-review) rollouts are skipped by their `thread_source`.
///
/// argv and output: as `TranscriptScript`. Entries come from the rollout's
/// `item_completed` events (UserMessage, AgentMessage, CommandExecution, FileChange as one
/// tool per changed path, other items as generic tools) and `task_complete` (turn duration).
public enum CodexTranscriptScript {
    public static let source = #"""
\#(TranscriptScript.processFiles)
def meta(path):
    try:
        with open(path, 'rb') as f: d = json.loads(f.readline())
        return (d.get('payload') or {}) if d.get('type') == 'session_meta' else {}
    except Exception:
        return {}

rollouts = set(p for _, p in open_paths(tree(pid) if pid else []) if re.search(r'/sessions/.+/rollout-[^/]+\.jsonl$', p))
# A nested `codex exec` run by the agent writes its own user rollout; it is not this conversation.
rollouts = [p for p in rollouts if meta(p).get('thread_source', 'user') == 'user' and meta(p).get('source') != 'exec']

def by_title():
    # A Codex on the shared app-server holds no rollout itself; its terminal title is
    # "<thread name> | <folder>", and the state DB maps that name and the cwd to the rollout.
    # shortcut: two threads with the same name in the same folder are told apart only by
    # recency; upgrade when Codex exposes the thread id to the terminal.
    try: ctx = json.loads(sys.argv[2])
    except Exception: return []
    if not isinstance(ctx, dict): return []
    title = re.sub(r'^[⠀-⣿\s]+', '', str(ctx.get('title') or ''))
    name = title.rsplit(' | ', 1)[0].strip()
    cwd = str(ctx.get('cwd') or '')
    if not name or not cwd: return []
    import sqlite3, glob
    best = None
    for db in glob.glob(home + '/.codex*/state_*.sqlite'):
        try:
            con = sqlite3.connect('file:%s?mode=ro' % db, uri=True)
            for rp, at in con.execute("select rollout_path, updated_at_ms from threads where name = ? and cwd = ? and coalesce(thread_source, 'user') = 'user' and coalesce(archived, 0) = 0", (name, cwd)):
                if rp and os.path.exists(rp) and (best is None or (at or 0) > best[1]): best = (rp, at or 0)
            con.close()
        except Exception:
            pass
    return [best[0]] if best else []

if not rollouts: rollouts = by_title()
if not rollouts:
    print(json.dumps({'k': 'head', 'session': '', 'why': 'no-session'})); sys.exit(0)
path = max(rollouts, key=lambda f: os.path.getmtime(f))
sid = meta(path).get('id') or os.path.basename(path)[-41:-6]
\#(TranscriptScript.window)
def shell(cmd):
    if isinstance(cmd, list):
        return cmd[2] if len(cmd) >= 3 and cmd[1] in ('-lc', '-c') else ' '.join(str(a) for a in cmd)
    return str(cmd or '')
def summary(i):
    for k in ('path', 'file_path', 'query', 'url', 'server', 'tool', 'name'):
        if i.get(k): return short(i[k]) if 'path' in k else str(i[k]).split('\n')[0]
    return ''

\#(TranscriptScript.records)
    if not raw or (b'"item_completed"' not in raw and b'"task_complete"' not in raw and b'"turn_context"' not in raw and b'"token_count"' not in raw): continue
    try: d = json.loads(raw)
    except Exception: continue
    p = d.get('payload') or {}; ts = d.get('timestamp') or ''
    if d.get('type') == 'turn_context':
        keep(model=p.get('model'), effort=p.get('effort')); continue
    if d.get('type') != 'event_msg': continue
    if p.get('type') == 'token_count':
        info = p.get('info') or {}
        keep(used=(info.get('last_token_usage') or {}).get('total_tokens'), window=info.get('model_context_window'))
        continue
    if p.get('type') == 'task_complete':
        emit(k='dur', ms=int(p.get('duration_ms') or 0), ts=ts); continue
    if p.get('type') != 'item_completed': continue
    i = p.get('item') or {}; kind = i.get('type') or ''
    if kind == 'UserMessage':
        # Text sent with hc send arrives wrapped as <hc from="t7">…</hc>; show what was said.
        s = re.sub(r'^<hc from="[^"]*">(.*)</hc>$', r'\1', texts(i.get('content')).strip(), flags=re.S).strip()
        if s: emit(k='user', t=cut(s, 8000), ts=ts)
    elif kind == 'AgentMessage':
        s = texts(i.get('content')).strip()
        if s: emit(k='text', t=s, ts=ts)
    elif kind == 'CommandExecution':
        cmd = shell(i.get('command'))
        emit(k='tool', id=i.get('id') or '', name='Shell', sum=cut(cmd.split('\n')[0], 200), detail=cut(cmd, 1500), ts=ts)
        code = i.get('exit_code')
        emit(k='result', id=i.get('id') or '', err=code not in (0, None), out=cut(i.get('aggregated_output'), 2000))
    elif kind in ('Reasoning', 'Plan', 'ContextCompaction'):
        if kind == 'ContextCompaction': emit(k='compact', ts=ts)
    elif kind == 'FileChange' and isinstance(i.get('changes'), dict) and i['changes']:
        for path, c in i['changes'].items():
            emit(k='tool', id='%s:%s' % (i.get('id') or '', path), name=kind, sum=cut(short(path), 200), detail=cut(c.get('unified_diff') if isinstance(c, dict) else c, 1200), ts=ts)
    elif kind:
        rest = {k: v for k, v in i.items() if k not in ('type', 'id')}
        emit(k='tool', id=i.get('id') or '', name=kind, sum=cut(summary(i), 200), detail=cut(json.dumps(rest, ensure_ascii=False, indent=1), 1200), ts=ts)

\#(TranscriptScript.output)
"""#
}
