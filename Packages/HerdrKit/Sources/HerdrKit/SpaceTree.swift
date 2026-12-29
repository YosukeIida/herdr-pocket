import Foundation

public enum SpaceTree {
    public struct Checkout: Decodable, Equatable, Sendable {
        public let top: String
        public let common: String
        public let branch: String

        public init(top: String, common: String, branch: String) {
            self.top = top
            self.common = common
            self.branch = branch
        }

        var linked: Bool { common != (top == "/" ? "/.git" : top + "/.git") }

        public var name: String {
            let parts = common.split(separator: "/")
            guard let last = parts.last else { return common }
            if last == ".git" || last == ".bare" { return parts.dropLast().last.map(String.init) ?? "/" }
            return last.hasSuffix(".git") ? String(last.dropLast(4)) : String(last)
        }
    }

    public enum Row: Identifiable, Equatable, Sendable {
        case heading(Checkout)
        case space(SpaceRef, worktree: Checkout?)

        public var id: String {
            switch self {
            case .heading(let repo): "repo:" + repo.common
            case .space(let space, _): "space:" + space.id
            }
        }
    }

    public static func place(_ space: SpaceRef, terminals: [String: TerminalRecord]) -> String {
        for tab in space.tabs {
            for pane in tab.panes {
                if let address = pane.terminal, let t = terminals[address], t.isLive, !t.cwd.isEmpty { return t.cwd }
            }
        }
        return space.folder
    }

    public static func ordered(_ spaces: [SpaceRef], terminals: [String: TerminalRecord], git: [String: Checkout]) -> [Row] {
        var mains = Set<String>()
        var children: [String: [Row]] = [:]
        let checkouts = spaces.map { git[place($0, terminals: terminals)] }
        for (space, checkout) in zip(spaces, checkouts) {
            guard let checkout else { continue }
            if checkout.linked {
                children[checkout.common, default: []].append(.space(space, worktree: checkout))
            } else {
                mains.insert(checkout.common)
            }
        }
        var rows: [Row] = []
        for (space, checkout) in zip(spaces, checkouts) {
            if let checkout, checkout.linked {
                guard !mains.contains(checkout.common), children[checkout.common] != nil else { continue }
                rows.append(.heading(checkout))
            } else {
                rows.append(.space(space, worktree: nil))
            }
            if let checkout, let group = children.removeValue(forKey: checkout.common) {
                rows += group
            }
        }
        return rows
    }

    public static func parse(_ data: Data) -> [String: Checkout] {
        let decoder = JSONDecoder()
        var git: [String: Checkout] = [:]
        for line in data.split(separator: 10) {
            if let entry = try? decoder.decode([String: Checkout].self, from: line) {
                git.merge(entry) { _, new in new }
            }
        }
        return git
    }

    public static let script = """
    \(SafeGit.environment)
    import json, concurrent.futures
    def checkout(path):
        try:
            env = safe_env(path)
            def git(*args, detached=False):
                r = subprocess.run(["git", "-C", path, *args], capture_output=True, env=env, timeout=3)
                if detached and r.returncode == 1: return "(detached)"
                r.check_returncode()
                return r.stdout[:-1].decode()
            top = git("rev-parse", "--path-format=absolute", "--show-toplevel")
            common = git("rev-parse", "--path-format=absolute", "--git-common-dir")
            ref = git("symbolic-ref", "-q", "HEAD", detached=True)
            branch = ref[len("refs/heads/"):] if ref.startswith("refs/heads/") else ref
            return {path: dict(top=top, common=common, branch=branch)}
        except (OSError, ValueError, subprocess.SubprocessError):
            return None
    with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
        jobs = [pool.submit(checkout, path) for path in sys.argv[1:]]
        for job in concurrent.futures.as_completed(jobs):
            result = job.result()
            if result: print(json.dumps(result), flush=True)
    """
}
