public enum OmpTranscriptScript {
    static let agents = #"""
\#(TranscriptScript.processFiles)

opened = list(dict.fromkeys((owner, os.path.realpath(path)) for owner, path in open_paths(tree(pid) if pid else [])))

def foreground(owner):
    return '+' in subprocess.run(['ps', '-p', str(owner), '-o', 'stat='], capture_output=True, text=True).stdout

def agents():
    root = os.path.realpath(os.path.join(home, '.omp'))
    found = []
    for owner, db in opened:
        match = re.fullmatch(re.escape(root) + r'/(?:profiles/([^/]+)/)?agent/agent\.db', db)
        if match: found.append((owner, os.path.dirname(db), match.group(1)))
    return [agent for agent in found if foreground(agent[0])] or found
"""#

    public static let source = #"""
\#(agents)
import time

def session():
    for owner, agent, _ in agents():
        try:
            info = subprocess.check_output(['ps', '-p', str(owner), '-o', 'tty=,lstart='],
                                           env=dict(os.environ, LC_ALL='C'), text=True)
            tty, started = info.split(None, 1)
            if tty.startswith('?'): continue
            marker = os.path.join(agent, 'terminal-sessions', tty.replace('/', '-'))
            with open(marker) as f:
                written = os.fstat(f.fileno()).st_mtime
                f.readline()
                path = f.readline().strip()
            if not path.endswith('.jsonl'): continue
            if (written < time.mktime(time.strptime(started.strip()))
                    and (owner, os.path.realpath(path)) not in opened): continue
            with open(path, 'rb') as f:
                for _ in range(2):
                    header = json.loads(f.readline())
                    if isinstance(header, dict) and header.get('type') == 'session' and header.get('id'):
                        return path, header['id']
        except (OSError, ValueError, subprocess.CalledProcessError):
            continue
    return None, None

path, sid = session()
if not sid:
    print(json.dumps({'k': 'head', 'session': '', 'why': 'no-session'})); sys.exit(0)

\#(TranscriptScript.window)
\#(TranscriptScript.records)
    if not raw: continue
    try: d = json.loads(raw)
    except ValueError: continue
    if not isinstance(d, dict): continue
    kind = d.get('type')
    ts = d.get('timestamp')
    if kind == 'model_change': keep(model=d.get('model'))
    elif kind == 'thinking_level_change': keep(effort=d.get('thinkingLevel'))
    elif kind == 'compaction':
        emit(k='compact', ts=ts)
        keep(used=d.get('tokensAfter'))
    elif kind == 'custom_message' and d.get('customType') == 'skill-prompt':
        details = d.get('details')
        prompt = details.get('prompt') if isinstance(details, dict) else None
        if isinstance(prompt, str) and prompt: emit(k='user', t=cut(prompt, 8000), ts=ts)
    elif kind == 'message':
        m = d.get('message')
        if not isinstance(m, dict): continue
        role, content = m.get('role'), m.get('content') or []
        if role == 'user':
            text = re.sub(r'^<hc from="[^"]*">(.*)</hc>$', r'\1', texts(content).strip(), flags=re.S).strip()
            if text: emit(k='user', t=cut(text, 8000), ts=ts)
        elif role == 'assistant':
            keep(model=m.get('model'), used=(m.get('usage') or {}).get('totalTokens'))
            if isinstance(content, str): content = [{'type':'text', 'text':content}]
            for block in content:
                if not isinstance(block, dict): continue
                if block.get('type') == 'text' and block.get('text'):
                    emit(k='text', t=block['text'], ts=ts)
                elif block.get('type') == 'toolCall':
                    args = block.get('arguments') or {}
                    summary = args.get('command') or args.get('path') or block.get('intent')
                    emit(k='tool', id=block.get('id'), name=block.get('name'), sum=cut(summary, 200),
                         detail=cut(json.dumps(args, ensure_ascii=False, indent=1), 1500), ts=ts)
        elif role == 'toolResult':
            emit(k='result', id=m.get('toolCallId'), err=bool(m.get('isError')), out=cut(texts(content), 2000))

\#(TranscriptScript.output)
"""#
}
