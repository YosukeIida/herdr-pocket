import Foundation
import Testing
@testable import HerdrKit

@Suite struct SpaceTreeTests {
    private func space(_ id: String, _ folder: String) -> SpaceRef {
        SpaceRef(id: id, name: id, folder: folder, tabs: [])
    }

    private let main = SpaceTree.Checkout(top: "/x", common: "/x/.git", branch: "main")
    private let a = SpaceTree.Checkout(top: "/a", common: "/x/.git", branch: "a")
    private let b = SpaceTree.Checkout(top: "/b", common: "/x/.git", branch: "b")

    @Test func firstPaneInDocumentOrderNamesAndLocatesTheTerminal() throws {
        let first = PaneRef(id: "p1", terminal: "t1", mod: nil, modProps: .null)
        let second = PaneRef(id: "p2", terminal: "t2", mod: nil, modProps: .null)
        var child = space("child", "/a"), root = space("root", "/x")
        child.tabs = [TabRef(id: "empty", name: "", panes: []),
                      TabRef(id: "split", name: "", panes: [first, second])]
        root.tabs = [TabRef(id: "later", name: "Later", panes: [second])]
        let tree = SpaceTree([child, root])
        let place = try #require(tree.places["t2"])
        #expect(tree.spaces == [child, root])
        #expect(place.space.id == "child")
        #expect(place.tab.id == "split")
        #expect(place.tabName == "2")
        #expect(place.pane == second)

        let one = TerminalRecord(raw: ["address": "t1", "argv": ["bash"]])
        let two = TerminalRecord(raw: ["address": "t2", "argv": ["bash"]])
        #expect(tree.displayName(of: two) == "2")
        #expect(tree.paneName(of: "t2", terminals: ["t1": one, "t2": two]) == "bash 2")
        #expect(tree.paneName(of: "missing", terminals: [:]) == "missing")
    }

    @Test func openingASpaceRestoresItsPaneAndSkipsTabsWithoutTerminals() {
        let mod = PaneRef(id: "mod", terminal: nil, mod: "files", modProps: .null)
        let files = TabRef(id: "files", name: "", panes: [mod])
        let split = TabRef(id: "split", name: "", panes: [
            mod, PaneRef(id: "p1", terminal: "t1", mod: nil, modProps: .null),
            PaneRef(id: "p2", terminal: "t2", mod: nil, modProps: .null),
        ])
        let shell = TabRef(id: "shell", name: "", panes: [PaneRef(id: "p3", terminal: "t3", mod: nil, modProps: .null)])
        var s = space("root", "/x")
        s.tabs = [files]
        #expect(s.lastViewed(tabID: nil, lastPaneByTab: [:]) == nil)
        s.tabs += [split, shell]
        #expect(s.selectedTab("gone") == files)
        #expect(split.firstTerminal == "t1")
        #expect(split.lastViewed(paneID: "gone") == "t1")
        #expect(s.lastViewed(tabID: "files", lastPaneByTab: ["split": "p2"]) == "t2")
        #expect(s.lastViewed(tabID: "shell", lastPaneByTab: ["split": "p2"]) == "t3")
    }

    private func terminals(_ records: [JSONValue]) -> [String: TerminalRecord] {
        Dictionary(uniqueKeysWithValues: records.map { raw in
            let terminal = TerminalRecord(raw: raw)
            return (terminal.address, terminal)
        })
    }

    @Test func childrenFollowTheirListedParentAndKeepTheirOwnStatus() {
        let terminals = terminals([
            ["address": "t1", "state": "live", "status": ["state": "blocked"]],
            ["address": "t2", "state": "live", "status": ["state": "idle"], "parent": "t1", "name": "Read"],
            ["address": "t3", "state": "live", "status": ["state": "working"], "parent": "t1"],
            ["address": "t4", "state": "live", "status": ["state": "working"]],
            ["address": "t5", "state": "live", "status": ["state": "done"]],
            ["address": "t6", "state": "live", "status": ["state": "done"], "parent": "gone"],
        ])
        let tracker = AttentionTracker(agents: ["t5": .init(word: "done", seen: false)])
        let agents = SpaceTree([]).agents(terminals, tracker: tracker, git: [:])
        #expect(agents.sections.map(\.attention) == [.blocked, .working, .done, .idle])
        #expect(agents.sections.map { $0.rows.map(\.address) } == [["t1", "t3", "t2"], ["t4"], ["t5"], ["t6"]])
        let rows = agents.sections.flatMap(\.rows)
        #expect(rows.filter(\.isChild).map(\.address) == ["t3", "t2"])
        #expect(rows.map(\.attention) == [.blocked, .working, .idle, .working, .done, .idle])
        #expect(rows.first { $0.address == "t2" }?.label == "Read")
        #expect(agents.sections.map(\.count) == [1, 2, 1, 2])
        #expect(agents.count == 6)
        #expect(agents.blocked == 1)
        #expect(tracker.blockedRootCount(in: terminals) == 1)
    }

    @Test func grandchildrenPrecedeTheirParentsNextSibling() {
        let records = terminals([
            ["address": "a", "state": "live", "status": ["state": "blocked"]],
            ["address": "b", "state": "live", "status": ["state": "working"], "parent": "a"],
            ["address": "c", "state": "live", "status": ["state": "working"], "parent": "a"],
            ["address": "d", "state": "live", "status": ["state": "idle"], "parent": "b"],
        ])
        let agents = SpaceTree([]).agents(records, tracker: .init(), git: [:])
        #expect(agents.sections.map(\.attention) == [.blocked, .working, .idle])
        #expect(agents.sections.map(\.count) == [1, 2, 1])
        #expect(agents.sections.first?.rows.map(\.address) == ["a", "b", "d", "c"])
        #expect(agents.sections.first?.rows.map(\.isChild) == [false, true, true, true])
        #expect(agents.blocked == 1)
    }

    @Test func urgentDescendantsStartTheirOwnRows() {
        let records = terminals([
            ["address": "a", "state": "live", "status": ["state": "idle"]],
            ["address": "b", "state": "live", "status": ["state": "working"], "parent": "a"],
            ["address": "c", "state": "live", "status": ["state": "blocked"], "parent": "b", "name": "Review"],
            ["address": "d", "state": "live", "status": ["state": "blocked"], "parent": "c"],
        ])
        let agents = SpaceTree([]).agents(records, tracker: .init(), git: [:])
        #expect(agents.sections.map { $0.rows.map(\.address) } == [["c", "d"], ["b"], ["a"]])
        #expect(agents.sections.flatMap(\.rows).map(\.isChild) == [false, true, false, false])
        #expect(agents.sections.first?.rows.first?.label == "Sub-agent: Review")
        #expect(agents.blocked == 2)
    }

    @Test func parentCyclesListEachAgentOnce() {
        let records = terminals([
            ["address": "a", "state": "live", "status": ["state": "working"], "parent": "b"],
            ["address": "b", "state": "live", "status": ["state": "working"], "parent": "a"],
            ["address": "c", "state": "live", "status": ["state": "working"], "parent": "c"],
        ])
        let agents = SpaceTree([]).agents(records, tracker: .init(), git: [:])
        #expect(agents.sections.flatMap(\.rows).map(\.address) == ["a", "b", "c"])
    }

    @Test func recentAgentsFirstThenNaturalAddressOrder() {
        let terminals = terminals(["t10", "t2", "t3", "t4"].map {
            ["address": .string($0), "state": "live", "status": ["state": "working"], "status_ms": 1000]
        })
        let tracker = AttentionTracker(agents: ["t3": .init(word: "working", since: 2000), "t4": .init()])
        let agents = SpaceTree([]).agents(terminals, tracker: tracker, git: [:])
        let rows = agents.sections.flatMap(\.rows)
        #expect(rows.map(\.address) == ["t3", "t2", "t10", "t4"])
        #expect(rows.map { $0.since?.timeIntervalSince1970 } == [2, 1, 1, 1])
        #expect(agents.sections.map(\.attention) == [.working, .idle])
        #expect(rows.last?.attention == Attention.none)
    }

    @Test func panesOverrideLabelsAndOnlyLiveRootsOutsideTabsGetRows() {
        var root = space("root", "/x")
        let panes = ["t1", "t3"].map { PaneRef(id: $0, terminal: $0, mod: nil, modProps: .null) }
        root.tabs = [TabRef(id: "tab", name: "Build", panes: panes)]
        let tree = SpaceTree([root, space("other", "/a")])
        let terminals = terminals([
            ["address": "t1", "state": "live", "status": ["state": "working"], "labels": ["herdr.space": "other"]],
            ["address": "t2", "state": "live", "status": ["state": "error"], "labels": ["herdr.space": "other", "herdr.tab": "tab"]],
            ["address": "t3", "state": "live"],
            ["address": "t4", "state": "live", "parent": "t1", "status": ["state": "blocked"], "labels": ["herdr.space": "root"]],
            ["address": "t5", "state": "dead", "status": ["state": "blocked"]],
            ["address": "t6", "state": "live", "parent": "gone"],
            ["address": "t10", "state": "live"],
        ])
        let tracker = AttentionTracker()
        let agents = tree.agents(terminals, tracker: tracker, git: [:])
        #expect(agents.count == 3)
        #expect(agents.bySpace == ["root": 2, "other": 1])
        #expect(agents.sections.flatMap(\.rows).map(\.address) == ["t2", "t4", "t1"])
        #expect(agents.tabless.mapValues { $0.map(\.address) } == ["other": ["t2"], nil: ["t10"]])
        #expect(tracker.display(root.tabs[0], terminals: terminals) == .working)
        #expect(tracker.display(root, terminals: terminals) == .working)
        #expect(tracker.blockedRootCount(in: terminals) == 1)
    }

    @Test func labelBeatsCheckoutAndStaleLabelUsesFirstMatchingTop() {
        let tree = SpaceTree([space("main", "/x"), space("first", "/a/src"), space("second", "/a")])
        let records = terminals([
            ["address": "t1", "state": "live", "cwd": "/a", "labels": ["herdr.space": "main"], "status": ["state": "working"]],
            ["address": "t2", "state": "live", "cwd": "/a", "labels": ["herdr.space": "gone"], "status": ["state": "idle"]],
            ["address": "t10", "state": "live", "cwd": "/a/src"],
        ])
        let agents = tree.agents(records, tracker: .init(), git: ["/x": main, "/a": a, "/a/src": a])
        #expect(agents.tabless.mapValues { $0.map(\.address) } == ["main": ["t1"], "first": ["t2", "t10"]])
        #expect(agents.bySpace == ["main": 1, "first": 1])
    }

    @Test func sameRepoPrefersMainThenFirstLinkedSpace() {
        let linked = [space("second", "/b"), space("first", "/a")]
        let records = terminals([["address": "t1", "state": "live", "cwd": "/c", "status": ["state": "working"]]])
        let git = ["/x": main, "/a": a, "/b": b, "/c": SpaceTree.Checkout(top: "/c", common: main.common, branch: "c")]
        let withMain = SpaceTree(linked + [space("root", "/x")]).agents(records, tracker: .init(), git: git)
        #expect(withMain.tabless["root"]?.first?.address == "t1")
        #expect(withMain.bySpace == ["root": 1])
        let withoutMain = SpaceTree(linked).agents(records, tracker: .init(), git: git)
        #expect(withoutMain.tabless["second"]?.first?.address == "t1")
        #expect(withoutMain.bySpace == ["second": 1])
    }

    @Test func outsideGitRequiresExactNonemptyPlace() {
        var root = space("root", "/original")
        root.tabs = [TabRef(id: "tab", name: "", panes: [PaneRef(id: "p", terminal: "t1", mod: nil, modProps: .null)])]
        let tree = SpaceTree([root, space("empty", "")])
        let records = terminals([
            ["address": "t1", "state": "live", "cwd": "/now"],
            ["address": "t2", "state": "live", "cwd": "/now"],
            ["address": "t3", "state": "live", "cwd": "/now/sub"],
            ["address": "t4", "state": "live", "cwd": "/original"],
            ["address": "t5", "state": "live", "cwd": "/x"],
            ["address": "t10", "state": "live"],
        ])
        let agents = tree.agents(records, tracker: .init(), git: ["/x": main])
        #expect(agents.tabless.mapValues { $0.map(\.address) } == ["root": ["t2"], nil: ["t3", "t4", "t5", "t10"]])
    }

    @Test func firstMainGetsAllChildrenInDocumentOrder() {
        let x = space("first", "/x"), y = space("second", "/x"), other = space("other", "/other")
        let one = space("one", "/a"), two = space("two", "/b")
        let spaces = [one, other, x, y, two]
        #expect(SpaceTree.ordered(spaces, terminals: [:], git: [:]) == spaces.map { .space($0, worktree: nil) })
        let rows = SpaceTree.ordered(spaces, terminals: [:], git: ["/x": main, "/a": a, "/b": b])
        #expect(rows == [.space(other, worktree: nil), .space(x, worktree: nil), .space(one, worktree: a),
                         .space(two, worktree: b), .space(y, worktree: nil)])
    }

    @Test func missingMainGetsHeadingAtFirstChildEvenForOneWorktree() {
        let other = space("other", "/other"), one = space("one", "/a"), two = space("two", "/b")
        let bare = SpaceTree.Checkout(top: "/c", common: "/bare/x.git", branch: "c")
        let three = space("three", "/c")
        let rows = SpaceTree.ordered([other, one, three, two], terminals: [:], git: ["/a": a, "/b": b, "/c": bare])
        #expect(rows == [.space(other, worktree: nil), .heading(a), .space(one, worktree: a),
                         .space(two, worktree: b), .heading(bare), .space(three, worktree: bare)])
        #expect(a.name == "x")
        #expect(bare.name == "x")
        #expect(SpaceTree.Checkout(top: "/a", common: "/project/.bare", branch: "a").name == "project")
    }

    @Test func preselectionFollowsDisplayedSpacesAndSkipsHeadings() {
        let child = space("child", "/a"), root = space("root", "/x")
        let spaces = [child, root]
        let rows = SpaceTree.ordered(spaces, terminals: [:], git: ["/a": a, "/x": main])
        #expect(SpaceTree.initialSpaceID(in: rows, preferred: nil) == "root")
        #expect(SpaceTree.initialSpaceID(in: rows, preferred: "child") == "child")
        #expect(SpaceTree.initialSpaceID(in: rows, preferred: "gone") == "root")
        let orphan = SpaceTree.ordered([child], terminals: [:], git: ["/a": a])
        #expect(SpaceTree.initialSpaceID(in: orphan, preferred: nil) == "child")
        let flat = SpaceTree.ordered(spaces, terminals: [:], git: [:])
        #expect(SpaceTree.initialSpaceID(in: flat, preferred: nil) == "child")
        #expect(SpaceTree.initialSpaceID(in: [], preferred: "child") == nil)
    }

    @Test func firstLiveCwdOverridesFolder() {
        var s = space("one", "/x")
        let panes = ["empty", "dead", "live", "later"].map {
            PaneRef(id: $0, terminal: $0, mod: nil, modProps: .null, rect: .whole)
        }
        s.tabs = [TabRef(id: "tab", name: "", panes: panes)]
        #expect(SpaceTree.place(s, terminals: [:]) == "/x")
        let terminals = ["empty": TerminalRecord(raw: ["state": "live", "cwd": ""]),
                         "dead": TerminalRecord(raw: ["state": "dead", "cwd": "/x"]),
                         "live": TerminalRecord(raw: ["state": "live", "cwd": "/x", "foreground": ["cwd": "/a"]]),
                         "later": TerminalRecord(raw: ["state": "live", "cwd": "/b"])]
        #expect(SpaceTree.place(s, terminals: terminals) == "/a")
        s.name = ""
        #expect(Names.spaceName(s, terminals: terminals, home: "/home") == "x")
    }

    @Test func subtitlesOmitRepeatedBranchesAndKeepCountsOnHome() {
        var s = space("Charts", "/projects/charts")
        func subtitle(_ worktree: SpaceTree.Checkout?, agents: Int? = nil) -> String {
            Names.spaceSubtitle(s, name: s.name, worktree: worktree, home: "/projects", agents: agents)
        }
        #expect(subtitle(nil) == "~/charts")
        #expect(subtitle(a) == "a")
        #expect(subtitle(a, agents: 0) == "a · No tabs")
        s.name = "a"
        #expect(subtitle(a) == "")
        s.tabs = [TabRef(id: "tab", name: "", panes: [])]
        #expect(subtitle(a, agents: 1) == "1 tab · 1 agent")
        #expect(subtitle(nil, agents: 2) == "~/charts · 1 tab · 2 agents")

        let empty = space("", "")
        let name = Names.spaceName(empty, terminals: [:], home: "/projects")
        #expect(name == "~")
        #expect(Names.spaceSubtitle(empty, name: name, worktree: nil, home: "/projects", agents: nil) == "")
    }

    @Test func invalidResultDoesNotHideOtherPlaces() {
        let data = Data("""
        {"bad":{}}
        {"/a":{"top":"/a","common":"/x/.git","branch":"a"}}
        {"/b":
        """.utf8)
        #expect(SpaceTree.parse(data) == ["/a": a])
    }

    #if os(macOS)
    @Test func batchReadsLinkedAndDetachedCheckoutsAlongsideMissingAndNonRepoPaths() throws {
        let dir = try FileUploadTests.folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = String(decoding: try FileUploadTests.run(["pwd", "-P"], in: dir).out.dropLast(), as: UTF8.self)
        let root = path + "/café test\nrepo", child = path + "/tree\n"
        func git(_ args: String...) throws {
            let result = try FileUploadTests.run(["git", "-c", "user.name=t", "-c", "user.email=t@example.com",
                                                  "-c", "commit.gpgsign=false"] + args, in: dir)
            try #require(result.code == 0)
        }
        try git("init", "-q", "-b", "main", root)
        try git("-C", root, "commit", "--allow-empty", "-m", "initial")
        try git("-C", root, "worktree", "add", "-b", "topic/one", child)
        try git("-C", root, "checkout", "--detach")
        let result = try FileUploadTests.run(["python3", "-c", SpaceTree.script, dir.path, dir.path + "/missing", child, root], in: dir)
        #expect(result.code == 0)
        let gitInfo = SpaceTree.parse(result.out)
        #expect(gitInfo == [root: .init(top: root, common: root + "/.git", branch: "(detached)"),
                            child: .init(top: child, common: root + "/.git", branch: "topic/one")])
    }
    #endif
}
