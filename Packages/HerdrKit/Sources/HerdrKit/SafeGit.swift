import Foundation

/// Runs the box's git without the commands a repository's config can name.
public enum SafeGit {
    static let environment = """
    import os, subprocess, sys
    def safe_env(root):
        probe = os.urandom(16).hex().encode()
        config = [(b"herdr.probe", probe), (b"core.fsmonitor", b"false"), (b"safe.bareRepository", b"explicit"), (b"core.hooksPath", b"/dev/null")]
        def env():
            e = {**os.environb, b"GIT_OPTIONAL_LOCKS": b"0", b"GIT_NO_LAZY_FETCH": b"1", b"GIT_ALLOW_PROTOCOL": b""}
            e[b"GIT_CONFIG_COUNT"] = b"%d" % len(config)
            for i, (key, value) in enumerate(config):
                e[b"GIT_CONFIG_KEY_%d" % i] = key
                e[b"GIT_CONFIG_VALUE_%d" % i] = value
            return e
        def read(*a): return subprocess.run(["git", "-C", root, "config", *a], capture_output=True, env=env(), timeout=10)
        if read("--get", "herdr.probe").stdout.strip() != probe: raise OSError("This needs git 2.31 or later on the box.")
        found = read("--name-only", "-z", "--list")
        if found.returncode: raise OSError("The repository's git config could not be read.")
        for key in found.stdout.split(b"\\0"):
            section, _, name = key.partition(b".")
            if b"." not in name: continue
            if section == b"hook": config.append((key.rpartition(b".")[0] + b".enabled", b"false"))
            if section == b"filter": config.append((key, b"false" if key.endswith(b".required") else b""))
        return env()
    """

    static let script = """
    \(environment)
    root = sys.argv[1]
    try:
        os.execvpe("git", ["git", "-C", root, *sys.argv[2:]], safe_env(root))
    except (OSError, subprocess.SubprocessError) as e:
        print(e, file=sys.stderr)
        sys.exit(3)
    """

    static func argv(_ root: String, _ args: [String]) -> [String] { ["python3", "-c", script, root] + args }

    public static func status(in root: String) -> [String] {
        argv(root, ["status", "--porcelain=v1", "-z", "--untracked-files=all", "--ignore-submodules=dirty"])
    }

    /// `base` is what to compare with ("HEAD" or "--cached"), or nil for an untracked file, whose diff exits with 1.
    public static func diff(in root: String, base: String?, paths: [String]) -> [String] {
        argv(root, ["--literal-pathspecs", "--no-pager", "diff", "--no-color", "--no-ext-diff", "--no-textconv",
                    "--ignore-submodules=dirty", "--submodule=short", "-M"]
            + (base.map { [$0, "--"] } ?? ["--no-index", "--", "/dev/null"]) + paths)
    }
}
