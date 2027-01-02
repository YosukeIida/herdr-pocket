public enum AgyTranscriptScript {
    public static let source = #"""
\#(TranscriptScript.processFiles)

root = os.path.realpath(os.path.join(home, '.gemini', 'antigravity-cli'))
presence = os.path.join(root, 'presence')
sessions = set()
for _, file in open_paths(tree(pid) if pid else []):
    if not file.endswith('.lock'): continue
    folder, name = os.path.split(os.path.realpath(file))
    if folder == presence and re.fullmatch(r'[\w-]+\.lock', name):
        sessions.add(name[:-5])
if len(sessions) != 1:
    print(json.dumps({'k': 'head', 'session': '', 'why': 'no-session'})); sys.exit(0)
sid = sessions.pop()
path = os.path.join(root, 'brain', sid, '.system_generated', 'logs', 'transcript_full.jsonl')
if not os.path.isfile(path):
    print(json.dumps({'k': 'head', 'session': sid, 'why': 'no-file'})); sys.exit(0)

names = {'read_file': 'Read', 'run_command': 'Bash', 'edit_file': 'Edit',
         'write_file': 'Write', 'search_web': 'WebSearch'}
\#(TranscriptScript.window)
\#(TranscriptScript.records)
    if not raw: continue
    try: d = json.loads(raw)
    except ValueError: continue
    if not isinstance(d, dict) or not isinstance(d.get('step_index'), int): continue
    kind, step, ts = d.get('type'), d['step_index'], d.get('created_at')
    content = d.get('content') or ''
    if kind == 'USER_INPUT' and d.get('source') == 'USER_EXPLICIT':
        request = re.match(r'\s*<USER_REQUEST>(.*?)</USER_REQUEST>\s*<ADDITIONAL_METADATA>', content, re.S)
        if not request: continue
        text = re.sub(r'^<hc from="[^"]*">(.*)</hc>$', r'\1', request[1].strip(), flags=re.S).strip()
        if text: emit(k='user', t=cut(text, 8000), ts=ts)
    elif kind == 'PLANNER_RESPONSE':
        if d.get('model'):
            level = re.fullmatch(r'(.+)-(low|medium|high|xhigh|max)', d['model'])
            keep(model=level[1] if level else d['model'], effort=level[2] if level else None)
        keep(used=sum(d.get(k) or 0 for k in ('input_tokens', 'cache_read_tokens', 'output_tokens')))
        marker = '<!-- GOAL_COMPLETE -->'
        if content.rstrip().endswith(marker): content = content.rstrip()[:-len(marker)].rstrip()
        if content: emit(k='text', t=content, ts=ts)
        for j, call in enumerate(d.get('tool_calls') or []):
            name, args = call['name'], call.get('args') or {}
            summary = args.get('CommandLine') or short(args.get('Path')) or args.get('query') or args.get('toolSummary')
            emit(k='tool', id=str(step + 1 + j), name=names.get(name, name), sum=cut(summary, 200),
                 detail=cut(json.dumps(args, ensure_ascii=False, indent=1), 1500), ts=ts)
    elif kind == 'GENERIC':
        result = re.sub(r'^(?:(?:Created|Completed) At:[^\n]*(?:\n|$))+', '', content)
        emit(k='result', id=str(step), err=d.get('status') in ('ERROR', 'CANCELED'), out=cut(result.lstrip('\r\n'), 2000))
    elif kind == 'CHECKPOINT':
        emit(k='compact', ts=ts)

\#(TranscriptScript.output)
"""#
}
