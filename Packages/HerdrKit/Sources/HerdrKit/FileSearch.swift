public enum FileSearch {
    // Prints {"results": [[relative path, is_dir, size, snippet]], "partial"}: names (folders too) or text lines
    // containing argv[2], case-insensitively, under argv[1]. Stops at 200 results or 8 seconds.
    public static let script = """
    \(SafeGit.environment)
    import json, stat, time
    root, q, mode = sys.argv[1], sys.argv[2].lower(), sys.argv[3]

    def paths():
        # In a git work tree, what git lists (tracked and untracked, minus .gitignore), with their folders.
        try:
            r = subprocess.run(["git", "-C", root, "ls-files", "-co", "--exclude-standard", "-z"], capture_output=True, env=safe_env(root), timeout=10)
        except (OSError, subprocess.SubprocessError):
            r = None
        if r is not None and r.returncode == 0:
            seen = set()
            for p in sorted(os.fsdecode(x) for x in r.stdout.split(b"\\0") if x):
                parts = p.split("/")
                for i in range(1, len(parts)):
                    d = "/".join(parts[:i])
                    if d not in seen:
                        seen.add(d)
                        yield d, True
                yield p, False
            return
        # shortcut: outside git, prunes a fixed list of heavy folders; read ignore files if results get noisy.
        skip = {".git", "node_modules", ".venv", "__pycache__", ".build", "DerivedData", ".direnv"}
        for d, dirs, files in os.walk(root):
            dirs[:] = sorted(x for x in dirs if x not in skip)
            rel = os.path.relpath(d, root)
            for n, isdir in [(x, True) for x in dirs] + [(x, False) for x in sorted(files)]:
                yield (n if rel == "." else os.path.join(rel, n)), isdir

    out, start, partial = [], time.monotonic(), False
    for p, isdir in paths():
        if time.monotonic() - start > 8:
            partial = True
            break
        if isdir and mode != "names":
            continue
        try:
            p.encode("utf-8")
            full = os.path.join(root, p)
            if mode == "names":
                if q not in os.path.basename(p).lower():
                    continue
                out.append([p, isdir, 0 if isdir else os.lstat(full).st_size, None])
            else:
                # lstat and O_NOFOLLOW: a link could point outside the folder or at an ignored file.
                st = os.lstat(full)
                if not stat.S_ISREG(st.st_mode) or st.st_size > 1 << 20:
                    continue
                with os.fdopen(os.open(full, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK), "rb") as f:
                    data = f.read()
                if b"\\0" in data[:8192]:
                    continue
                line = next((l for l in data.decode("utf-8", "replace").splitlines() if q in l.lower()), None)
                if line is None:
                    continue
                out.append([p, False, st.st_size, line.strip()[:200]])
        except (OSError, UnicodeEncodeError):
            continue
        if len(out) >= 200:
            partial = True
            break
    print(json.dumps({"results": out, "partial": partial}))
    """
}
