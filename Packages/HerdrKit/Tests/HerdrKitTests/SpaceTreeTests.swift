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
