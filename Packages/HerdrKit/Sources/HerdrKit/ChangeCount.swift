import Foundation

public struct ChangeCount: Equatable, Sendable {
    public var files: Int, added: Int, removed: Int
    public init(files: Int, added: Int, removed: Int) { self.files = files; self.added = added; self.removed = removed }

    public init?(json: Data) {
        guard let v = try? JSONValue.parse(json), let files = v["files"].int, let added = v["added"].int, let removed = v["removed"].int else { return nil }
        self.init(files: files, added: added, removed: removed)
    }

    // shortcut: lines of untracked files past the first 50 MB are not counted, upgrade if a project keeps more than that untracked
    public static let script = """
    import json, os, subprocess, sys
    probe = os.urandom(16).hex().encode()
    config = [(b"herdr.probe", probe), (b"core.fsmonitor", b"false"), (b"safe.bareRepository", b"explicit")]
    def git(*a):
        env = {**os.environb, b"GIT_NO_LAZY_FETCH": b"1", b"GIT_ALLOW_PROTOCOL": b""}
        env[b"GIT_CONFIG_COUNT"] = b"%d" % len(config)
        for i, (key, value) in enumerate(config):
            env[b"GIT_CONFIG_KEY_%d" % i] = key
            env[b"GIT_CONFIG_VALUE_%d" % i] = value
        return subprocess.run(["git", "--no-optional-locks", "-C", root, *a], capture_output=True, env=env)
    root = sys.argv[1]
    if git("config", "--get", "herdr.probe").stdout.strip() != probe: sys.exit("git is too old")
    top = git("rev-parse", "--show-toplevel")
    files = added = removed = 0
    if top.returncode == 0:
        root = os.fsdecode(top.stdout.rstrip(b"\\n"))
        found = git("config", "--name-only", "-z", "--get-regexp", "^filter[.]")
        if found.returncode not in (0, 1): sys.exit("git failed")
        for key in filter(None, found.stdout.split(b"\\0")):
            config.append((key, b"false" if key.endswith(b".required") else b""))
        spec = ["--", ":/", ":(top,exclude).herdr-pocket"]
        head = git("rev-parse", "--verify", "-q", "HEAD").returncode == 0
        diff = git("diff", "--numstat", "--no-ext-diff", "--no-textconv", "--ignore-submodules=dirty", "-M", "HEAD" if head else "--cached", *spec)
        new = git("ls-files", "--others", "--exclude-standard", "-z", *spec)
        if diff.returncode or new.returncode: sys.exit("git failed")
        for line in diff.stdout.splitlines():
            a, r = line.split(b"\\t")[:2]
            files += 1
            if a != b"-": added += int(a); removed += int(r)
        left = 50_000_000
        for name in filter(None, new.stdout.split(b"\\0")):
            files += 1
            path = os.path.join(os.fsencode(root), name)
            try:
                if os.path.islink(path): added += 1; continue
                size = os.path.getsize(path)
                if not os.path.isfile(path) or size > left: continue
                left -= size
                with open(path, "rb") as f: data = f.read()
            except OSError: continue
            if data and b"\\0" not in data[:8000]: added += data.count(b"\\n") + (not data.endswith(b"\\n"))
    print(json.dumps({"files": files, "added": added, "removed": removed}))
    """
}
