import Foundation
import PfadiCore

/// Copying and moving: the operations that can lose somebody a folder.
enum TransferSuites {
    static func run() {
        refusals()
        planning()
        naming()
        running()
    }

    private static func refusals() {
        Harness.suite("transfer: a folder cannot go inside itself") {
            try withSandbox(["outer"], directories: ["outer"]) { root in
                let outer = root.appendingPathComponent("outer")
                let inner = outer.appendingPathComponent("inner")
                try FileManager.default.createDirectory(
                    at: inner, withIntermediateDirectories: true)

                Harness.expectEqual(
                    Transfer.check(moving: [outer], into: outer, kind: .copy),
                    .intoItself(outer.standardizedFileURL),
                    "into itself")

                // Copying a folder into its own descendant walks forever;
                // moving one detaches the branch you are standing on.
                Harness.expectEqual(
                    Transfer.check(moving: [outer], into: inner, kind: .move),
                    .intoOwnDescendant(outer.standardizedFileURL),
                    "into something inside it")
            }
        }

        Harness.suite("transfer: prefix matching is not enough") {
            // /a/bc is not inside /a/b, however much the strings suggest it.
            Harness.expect(
                !Transfer.isAncestor(
                    URL(fileURLWithPath: "/a/b"), of: URL(fileURLWithPath: "/a/bc")),
                "a longer sibling is not a child")
            Harness.expect(
                Transfer.isAncestor(
                    URL(fileURLWithPath: "/a/b"), of: URL(fileURLWithPath: "/a/b/c")),
                "but a real child is")
            Harness.expect(
                !Transfer.isAncestor(
                    URL(fileURLWithPath: "/a/b"), of: URL(fileURLWithPath: "/a/b")),
                "and a folder is not its own ancestor")
        }

        Harness.suite("transfer: the other refusals") {
            try withSandbox(["file.txt"]) { root in
                let file = root.appendingPathComponent("file.txt")
                Harness.expectEqual(
                    Transfer.check(moving: [file], into: root, kind: .move),
                    .sameFolder(file.standardizedFileURL),
                    "moving something to where it already is")
                Harness.expect(
                    Transfer.check(moving: [file], into: root, kind: .copy) == nil,
                    "but copying it there is a duplicate, which is fine")
                Harness.expectEqual(
                    Transfer.check(
                        moving: [root.appendingPathComponent("gone.txt")], into: root, kind: .copy),
                    .missing(root.appendingPathComponent("gone.txt").standardizedFileURL),
                    "and something that is not there any more")
            }
        }
    }

    private static func planning() {
        Harness.suite("transfer: a tree is flattened, hidden files included") {
            try withSandbox(["tree", "target"], directories: ["tree", "target"]) { root in
                let tree = root.appendingPathComponent("tree")
                try Data("hello".utf8).write(to: tree.appendingPathComponent("a.txt"))
                // A copy that quietly leaves out .git is not a copy.
                try Data("x".utf8).write(to: tree.appendingPathComponent(".hidden"))
                let sub = tree.appendingPathComponent("sub")
                try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
                try Data("worldly".utf8).write(to: sub.appendingPathComponent("b.txt"))

                let plan = Transfer.plan(
                    [tree], into: root.appendingPathComponent("target"), kind: .copy)

                Harness.expectEqual(plan.items.count, 5, "two folders, three files")
                Harness.expect(
                    plan.items.contains { $0.source.lastPathComponent == ".hidden" },
                    "the dotfile is in there")
                Harness.expectEqual(plan.totalBytes, 13, "5 + 1 + 7 bytes")
                Harness.expect(plan.conflicts.isEmpty, "and nothing is in the way")
            }
        }

        Harness.suite("transfer: collisions are found before anything happens") {
            try withSandbox(["a.txt", "target"], directories: ["target"]) { root in
                let target = root.appendingPathComponent("target")
                try Data("old".utf8).write(to: target.appendingPathComponent("a.txt"))

                let plan = Transfer.plan(
                    [root.appendingPathComponent("a.txt")], into: target, kind: .copy)
                Harness.expectEqual(plan.conflicts.count, 1, "one collision")
                Harness.expectEqual(
                    plan.conflicts.first?.lastPathComponent, "a.txt", "and it is named")
            }
        }
    }

    private static func naming() {
        Harness.suite("transfer: keep-both names the way Finder does") {
            try withSandbox(["report.pdf", "notes"]) { root in
                let report = root.appendingPathComponent("report.pdf")
                Harness.expectEqual(
                    Transfer.keepBothName(for: report, in: root), "report copy.pdf",
                    "the extension stays at the end")

                try Data("x".utf8).write(to: root.appendingPathComponent("report copy.pdf"))
                Harness.expectEqual(
                    Transfer.keepBothName(for: report, in: root), "report copy 2.pdf",
                    "and then it counts")

                Harness.expectEqual(
                    Transfer.keepBothName(for: root.appendingPathComponent("notes"), in: root),
                    "notes copy", "something with no extension keeps none")
            }
        }
    }

    private static func running() {
        Harness.suite("transfer: a copy really copies, and leaves the original") {
            try withSandbox(["source", "target"], directories: ["source", "target"]) { root in
                let source = root.appendingPathComponent("source")
                let target = root.appendingPathComponent("target")
                try Data("contents".utf8).write(to: source.appendingPathComponent("file.txt"))

                let plan = Transfer.plan([source], into: target, kind: .copy)
                let outcome = runSynchronously(plan)

                Harness.expect(!outcome.cancelled, "it finished")
                Harness.expect(outcome.failed.isEmpty, "with nothing failing")

                let copied = target.appendingPathComponent("source/file.txt")
                Harness.expectEqual(
                    try? String(contentsOf: copied, encoding: .utf8), "contents",
                    "the bytes arrived")
                Harness.expect(
                    FileManager.default.fileExists(
                        atPath: source.appendingPathComponent("file.txt").path),
                    "and the original is still there")
            }
        }

        Harness.suite("transfer: a move takes the original with it") {
            try withSandbox(["source", "target"], directories: ["source", "target"]) { root in
                let source = root.appendingPathComponent("source")
                let target = root.appendingPathComponent("target")
                try Data("moving".utf8).write(to: source.appendingPathComponent("file.txt"))

                let outcome = runSynchronously(Transfer.plan([source], into: target, kind: .move))
                Harness.expect(outcome.failed.isEmpty, "nothing failed")
                Harness.expect(
                    FileManager.default.fileExists(
                        atPath: target.appendingPathComponent("source/file.txt").path),
                    "it is at the destination")
                Harness.expect(
                    !FileManager.default.fileExists(
                        atPath: source.appendingPathComponent("file.txt").path),
                    "and gone from where it was")
            }
        }

        Harness.suite("transfer: moving a folder takes the folder, not just its files") {
            try withSandbox(["source", "target"], directories: ["source", "target"]) { root in
                let source = root.appendingPathComponent("source")
                let target = root.appendingPathComponent("target")
                let nested = source.appendingPathComponent("deep")
                try FileManager.default.createDirectory(
                    at: nested, withIntermediateDirectories: true)
                try Data("x".utf8).write(to: nested.appendingPathComponent("file.txt"))

                let outcome = runSynchronously(Transfer.plan([source], into: target, kind: .move))
                Harness.expect(outcome.failed.isEmpty, "nothing failed")

                Harness.expect(
                    FileManager.default.fileExists(
                        atPath: target.appendingPathComponent("source/deep/file.txt").path),
                    "the file arrived")
                // The bug: files were moved out one at a time and the folders
                // they came from were left behind, empty.
                Harness.expect(
                    !FileManager.default.fileExists(atPath: nested.path),
                    "the folder it came from went with it")
                Harness.expect(
                    !FileManager.default.fileExists(atPath: source.path),
                    "and so did the one above that")
                Harness.expectEqual(
                    outcome.emptiedSources.count, 2, "both are reported, so undo can put them back")
            }
        }

        Harness.suite("transfer: a move can be undone") {
            try withSandbox(["source", "target"], directories: ["source", "target"]) { root in
                let source = root.appendingPathComponent("source")
                let target = root.appendingPathComponent("target")
                try Data("precious".utf8).write(to: source.appendingPathComponent("file.txt"))

                let outcome = runSynchronously(Transfer.plan([source], into: target, kind: .move))

                // Undoing a move used to trash everything first and then try to
                // move it back out of the trash, which always failed.
                for folder in outcome.emptiedSources.reversed() {
                    try? FileManager.default.createDirectory(
                        at: folder, withIntermediateDirectories: true)
                }
                for move in outcome.moved {
                    try? FileManager.default.moveItem(at: move.to, to: move.from)
                }

                Harness.expectEqual(
                    try? String(
                        contentsOf: source.appendingPathComponent("file.txt"), encoding: .utf8),
                    "precious",
                    "the file is back where it started, not in the trash")
            }
        }

        Harness.suite("transfer: replacing trashes rather than destroys") {
            try withSandbox(["a.txt", "target"], directories: ["target"]) { root in
                let target = root.appendingPathComponent("target")
                let existing = target.appendingPathComponent("a.txt")
                try Data("old".utf8).write(to: existing)
                try Data("new".utf8).write(to: root.appendingPathComponent("a.txt"))

                let plan = Transfer.plan(
                    [root.appendingPathComponent("a.txt")], into: target, kind: .copy)
                let outcome = runSynchronously(
                    plan, resolutions: [existing: .replace])

                Harness.expectEqual(
                    try? String(contentsOf: existing, encoding: .utf8), "new",
                    "the new one is in place")
                Harness.expectEqual(
                    outcome.displaced.count, 1, "and the old one was displaced, not deleted")

                if let displaced = outcome.displaced.first {
                    Harness.expectEqual(
                        try? String(contentsOf: displaced.inTrash, encoding: .utf8), "old",
                        "it is intact in the trash, which is what makes this undoable")
                    try? FileManager.default.removeItem(at: displaced.inTrash)
                }
            }
        }

        Harness.suite("transfer: replacing on a volume with no trash still replaces") {
            try withSandbox(["a.txt", "target"], directories: ["target"]) { root in
                let target = root.appendingPathComponent("target")
                let existing = target.appendingPathComponent("a.txt")
                try Data("old".utf8).write(to: existing)
                try Data("new".utf8).write(to: root.appendingPathComponent("a.txt"))

                let plan = Transfer.plan(
                    [root.appendingPathComponent("a.txt")], into: target, kind: .copy)
                // The bug: with nowhere to put the old one, the old one stayed,
                // and copyfile then refused the destination that exists. Replace
                // on a share copied nothing and said "File exists".
                let outcome = runSynchronously(
                    plan, resolutions: [existing: .replace],
                    fileManager: TrashlessFileManager())

                Harness.expect(outcome.failed.isEmpty, "nothing failed")
                Harness.expectEqual(
                    try? String(contentsOf: existing, encoding: .utf8), "new",
                    "the new one is in place")
                Harness.expect(outcome.displaced.isEmpty, "nothing could be displaced")
                Harness.expectEqual(
                    outcome.replacedForGood, [existing],
                    "so it is reported as replaced for good, which is what happened")
            }
        }

        Harness.suite("transfer: a trash that refuses does not cost the old file") {
            try withSandbox(["a.txt", "target"], directories: ["target"]) { root in
                let target = root.appendingPathComponent("target")
                let existing = target.appendingPathComponent("a.txt")
                try Data("old".utf8).write(to: existing)
                try Data("new".utf8).write(to: root.appendingPathComponent("a.txt"))

                let plan = Transfer.plan(
                    [root.appendingPathComponent("a.txt")], into: target, kind: .copy)
                // There is a trash here and it refused this one item, which is
                // not the same thing as a volume with none. Removing the old file
                // anyway would destroy what somebody was replacing, for a reason
                // that may be gone a second later.
                let outcome = runSynchronously(
                    plan, resolutions: [existing: .replace],
                    fileManager: TrashRefusingFileManager())

                Harness.expectEqual(outcome.failed.count, 1, "the item is reported as failed")
                Harness.expect(
                    outcome.failed.first?.1.contains("would not take it") == true,
                    "with the reason the trash gave, got \(outcome.failed.first?.1 ?? "nothing")")
                Harness.expect(
                    outcome.replacedForGood.isEmpty, "nothing was replaced for good")
                Harness.expectEqual(
                    try? String(contentsOf: existing, encoding: .utf8), "old",
                    "and the old one is still there, untouched")
            }
        }

        Harness.suite("transfer: a folder that could not be replaced is not merged into") {
            try withSandbox(["tree", "target"], directories: ["tree", "target"]) { root in
                let tree = root.appendingPathComponent("tree")
                try Data("new".utf8).write(to: tree.appendingPathComponent("a.txt"))
                let target = root.appendingPathComponent("target")
                let existing = target.appendingPathComponent("tree")
                try FileManager.default.createDirectory(
                    at: existing, withIntermediateDirectories: true)
                try Data("old".utf8).write(to: existing.appendingPathComponent("b.txt"))

                let plan = Transfer.plan([tree], into: target, kind: .copy)
                // Keyed by the conflict the plan found, which is how the window
                // asks: a URL for a folder that exists carries a trailing slash
                // and one written out by hand does not, and the two are not the
                // same key.
                guard let collision = plan.conflicts.first else {
                    Harness.expect(false, "the folder already there is a collision")
                    return
                }
                // Replace was answered once, for the folder. With the folder
                // still there, copying the files inside it anyway would leave a
                // folder holding both lots, which is neither answer anybody gave.
                let outcome = runSynchronously(
                    plan, resolutions: [collision: .replace],
                    fileManager: TrashRefusingFileManager())

                Harness.expect(
                    !FileManager.default.fileExists(
                        atPath: existing.appendingPathComponent("a.txt").path),
                    "nothing from the source went into the folder that stayed")
                Harness.expect(
                    FileManager.default.fileExists(
                        atPath: existing.appendingPathComponent("b.txt").path),
                    "and what was in it is untouched")
                Harness.expectEqual(outcome.skipped, 1, "the file underneath it is skipped")
            }
        }

        Harness.suite("transfer: a folder is not cleared to make room for what is inside it") {
            try withSandbox(["foo"], directories: ["foo"]) { root in
                let outer = root.appendingPathComponent("foo")
                let inner = outer.appendingPathComponent("foo")
                try FileManager.default.createDirectory(
                    at: inner, withIntermediateDirectories: true)
                try Data("inner".utf8).write(to: inner.appendingPathComponent("a.txt"))
                try Data("outer".utf8).write(to: outer.appendingPathComponent("b.txt"))

                // foo/foo moved up one level lands on foo, the folder it is in.
                let plan = Transfer.plan([inner], into: root, kind: .move)
                guard let collision = plan.conflicts.first else {
                    Harness.expect(false, "the folder it is in is in the way")
                    return
                }
                // The bug: Replace cleared the outer folder first, and what was
                // to be moved went with it. Where there is no trash that was the
                // whole folder, for good, with nothing left to move.
                let outcome = runSynchronously(
                    plan, resolutions: [collision: .replace],
                    fileManager: TrashlessFileManager())

                Harness.expectEqual(
                    try? String(
                        contentsOf: inner.appendingPathComponent("a.txt"), encoding: .utf8),
                    "inner", "what was to be moved is still where it was")
                Harness.expectEqual(
                    try? String(
                        contentsOf: outer.appendingPathComponent("b.txt"), encoding: .utf8),
                    "outer", "and so is the rest of the folder it is in")
                Harness.expect(outcome.replacedForGood.isEmpty, "nothing was removed for good")
                Harness.expectEqual(outcome.failed.count, 1, "it is reported once, for the folder")
                Harness.expect(
                    outcome.failed.first?.1.contains("cannot replace the folder it is in") == true,
                    "with the reason, got \(outcome.failed.first?.1 ?? "nothing")")
                Harness.expectEqual(outcome.skipped, 1, "and the file inside is skipped with it")
            }
        }

        Harness.suite("transfer: nor when a link hides that it is the same folder") {
            try withSandbox(["real"], directories: ["real"]) { root in
                let real = root.appendingPathComponent("real")
                let inner = real.appendingPathComponent("foo/foo")
                try FileManager.default.createDirectory(
                    at: inner, withIntermediateDirectories: true)
                try Data("inner".utf8).write(to: inner.appendingPathComponent("a.txt"))
                // The same folder under a second name, which is what a symbolic
                // link gives it. The two paths no longer say that one is inside
                // the other.
                let link = root.appendingPathComponent("link")
                try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)

                let plan = Transfer.plan(
                    [link.appendingPathComponent("foo/foo")], into: real, kind: .copy)
                guard let collision = plan.conflicts.first else {
                    Harness.expect(false, "the folder it is in is in the way")
                    return
                }
                let outcome = runSynchronously(
                    plan, resolutions: [collision: .replace],
                    fileManager: TrashlessFileManager())

                Harness.expectEqual(
                    try? String(
                        contentsOf: inner.appendingPathComponent("a.txt"), encoding: .utf8),
                    "inner", "what was to be copied is still there")
                Harness.expect(outcome.replacedForGood.isEmpty, "nothing was removed for good")
                Harness.expectEqual(outcome.failed.count, 1, "and the refusal is reported")
            }
        }

        Harness.suite("transfer: nor when the link leads to a folder further inside it") {
            try withSandbox(["data", "home"], directories: ["data", "home"]) { root in
                let data = root.appendingPathComponent("data")
                let inner = data.appendingPathComponent("foo/sub/foo")
                try FileManager.default.createDirectory(
                    at: inner, withIntermediateDirectories: true)
                try Data("inner".utf8).write(to: inner.appendingPathComponent("a.txt"))
                // A shortcut to a folder inside data/foo. Seen through it, nothing
                // in the path of the source says that data/foo lies above it: the
                // folders the path names are the shortcut and what is above that.
                let shortcut = root.appendingPathComponent("home/shortcut")
                try FileManager.default.createSymbolicLink(
                    at: shortcut, withDestinationURL: data.appendingPathComponent("foo/sub"))

                let plan = Transfer.plan(
                    [shortcut.appendingPathComponent("foo")], into: data, kind: .copy)
                guard let collision = plan.conflicts.first else {
                    Harness.expect(false, "the folder it is in is in the way")
                    return
                }
                let outcome = runSynchronously(
                    plan, resolutions: [collision: .replace],
                    fileManager: TrashlessFileManager())

                Harness.expectEqual(
                    try? String(
                        contentsOf: inner.appendingPathComponent("a.txt"), encoding: .utf8),
                    "inner", "what was to be copied is still there")
                Harness.expect(outcome.replacedForGood.isEmpty, "nothing was removed for good")
                Harness.expectEqual(outcome.failed.count, 1, "and the refusal is reported")
            }
        }

        Harness.suite("transfer: a file is the same file by any other path") {
            try withSandbox(["real"], directories: ["real"]) { root in
                let real = root.appendingPathComponent("real")
                let file = real.appendingPathComponent("only.txt")
                try Data("only".utf8).write(to: file)
                let link = root.appendingPathComponent("link")
                try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)

                // Pasted from the link into the folder itself: the file is in
                // its own way, and the two paths do not say so.
                let plan = Transfer.plan(
                    [link.appendingPathComponent("only.txt")], into: real, kind: .copy)
                guard let collision = plan.conflicts.first else {
                    Harness.expect(false, "the file is in its own way")
                    return
                }
                // The bug: the paths differ, so Replace removed the file to make
                // room for itself and then had nothing to copy.
                let outcome = runSynchronously(
                    plan, resolutions: [collision: .replace],
                    fileManager: TrashlessFileManager())

                Harness.expect(outcome.failed.isEmpty, "nothing failed, got \(outcome.failed)")
                Harness.expect(outcome.replacedForGood.isEmpty, "nothing was removed for good")
                Harness.expectEqual(
                    try? String(contentsOf: file, encoding: .utf8), "only",
                    "the file is still there")
                Harness.expectEqual(
                    try? String(
                        contentsOf: real.appendingPathComponent("only copy.txt"), encoding: .utf8),
                    "only", "with a copy next to it, as for any file pasted where it is")
            }
        }

        Harness.suite("transfer: replacing a file with itself keeps both instead") {
            try withSandbox(["only.txt"]) { root in
                let file = root.appendingPathComponent("only.txt")
                let plan = Transfer.plan([file], into: root, kind: .copy)
                // Duplicating into the same folder collides with the original.
                // Replace would trash the source and then copy from the trash.
                let outcome = runSynchronously(plan, resolutions: [file: .replace])

                Harness.expect(outcome.failed.isEmpty, "it did not fail")
                Harness.expect(
                    FileManager.default.fileExists(atPath: file.path),
                    "the original is still there")
                Harness.expect(
                    FileManager.default.fileExists(
                        atPath: root.appendingPathComponent("only copy.txt").path),
                    "and there is a copy next to it")
            }
        }

        Harness.suite("transfer: keeping both of a folder keeps what is inside it together") {
            try withSandbox(["tree", "target"], directories: ["tree", "target"]) { root in
                let tree = root.appendingPathComponent("tree")
                let sub = tree.appendingPathComponent("sub")
                try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
                try Data("new".utf8).write(to: tree.appendingPathComponent("a.txt"))
                try Data("deep".utf8).write(to: sub.appendingPathComponent("b.txt"))
                let target = root.appendingPathComponent("target")
                let existing = target.appendingPathComponent("tree")
                try FileManager.default.createDirectory(
                    at: existing, withIntermediateDirectories: true)
                try Data("old".utf8).write(to: existing.appendingPathComponent("a.txt"))

                let plan = Transfer.plan([tree], into: target, kind: .copy)
                guard let collision = plan.conflicts.first else {
                    Harness.expect(false, "the folder already there is a collision")
                    return
                }
                // The bug: Keep Both renamed the folder and nothing under it.
                // An empty "tree copy" appeared, and the files were copied into
                // the folder that was already there, the ones that fitted.
                let outcome = runSynchronously(plan, resolutions: [collision: .keepBoth])

                Harness.expect(outcome.failed.isEmpty, "nothing failed, got \(outcome.failed)")
                let kept = target.appendingPathComponent("tree copy")
                Harness.expectEqual(
                    try? String(contentsOf: kept.appendingPathComponent("a.txt"), encoding: .utf8),
                    "new", "the file is in the folder with the new name")
                Harness.expectEqual(
                    try? String(
                        contentsOf: kept.appendingPathComponent("sub/b.txt"), encoding: .utf8),
                    "deep", "and so is the one further down")
                Harness.expectEqual(
                    try? String(
                        contentsOf: existing.appendingPathComponent("a.txt"), encoding: .utf8),
                    "old", "the folder that was there still holds what it held")
                Harness.expectEqual(
                    (try? FileManager.default.contentsOfDirectory(atPath: existing.path)) ?? [],
                    ["a.txt"], "and nothing was put into it")
            }
        }

        Harness.suite("transfer: a folder duplicated where it is takes its contents along") {
            try withSandbox(["tree"], directories: ["tree"]) { root in
                let tree = root.appendingPathComponent("tree")
                let sub = tree.appendingPathComponent("sub")
                try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
                try Data("mine".utf8).write(to: sub.appendingPathComponent("b.txt"))

                let plan = Transfer.plan([tree], into: root, kind: .copy)
                guard let collision = plan.conflicts.first else {
                    Harness.expect(false, "a folder pasted where it is collides with itself")
                    return
                }
                // Replace, which a folder colliding with itself turns into Keep
                // Both. That was done for the folder alone: the copy came out
                // empty and every file inside failed with "File exists", having
                // been copied onto itself.
                let outcome = runSynchronously(plan, resolutions: [collision: .replace])

                Harness.expect(outcome.failed.isEmpty, "nothing failed, got \(outcome.failed)")
                Harness.expectEqual(
                    try? String(
                        contentsOf: root.appendingPathComponent("tree copy/sub/b.txt"),
                        encoding: .utf8),
                    "mine", "the duplicate holds the file")
                Harness.expectEqual(
                    try? String(contentsOf: sub.appendingPathComponent("b.txt"), encoding: .utf8),
                    "mine", "and the original still does")
                Harness.expectEqual(
                    outcome.created.map(\.lastPathComponent), ["tree copy", "sub", "b.txt"],
                    "what was made is the duplicate and nothing of the original")
                Harness.expect(
                    !outcome.created.contains { $0.path == sub.path },
                    "the original folder inside is not listed as something undo may take")
            }
        }

        Harness.suite("transfer: a folder moved next to its namesake arrives whole") {
            try withSandbox(["tree", "target"], directories: ["tree", "target"]) { root in
                let tree = root.appendingPathComponent("tree")
                try Data("new".utf8).write(to: tree.appendingPathComponent("a.txt"))
                try Data("more".utf8).write(to: tree.appendingPathComponent("c.txt"))
                let target = root.appendingPathComponent("target")
                let existing = target.appendingPathComponent("tree")
                try FileManager.default.createDirectory(
                    at: existing, withIntermediateDirectories: true)
                try Data("old".utf8).write(to: existing.appendingPathComponent("a.txt"))

                let plan = Transfer.plan([tree], into: target, kind: .move)
                guard let collision = plan.conflicts.first else {
                    Harness.expect(false, "the folder already there is a collision")
                    return
                }
                // A move is where this cost something: the file with a new name
                // was moved into the folder that was already there, the one with
                // a name in use stayed behind, and so did the folder it was in.
                let outcome = runSynchronously(plan, resolutions: [collision: .keepBoth])

                Harness.expect(outcome.failed.isEmpty, "nothing failed, got \(outcome.failed)")
                let kept = target.appendingPathComponent("tree copy")
                Harness.expectEqual(
                    try? String(contentsOf: kept.appendingPathComponent("a.txt"), encoding: .utf8),
                    "new", "the file with a name in use arrived under the new folder")
                Harness.expectEqual(
                    try? String(contentsOf: kept.appendingPathComponent("c.txt"), encoding: .utf8),
                    "more", "and so did the other one")
                Harness.expectEqual(
                    (try? FileManager.default.contentsOfDirectory(atPath: existing.path)) ?? [],
                    ["a.txt"], "nothing was moved into the folder that was there")
                Harness.expect(
                    !FileManager.default.fileExists(atPath: tree.path),
                    "and the folder it all came from is gone, as a move means")
            }
        }

        Harness.suite("transfer: skipping a folder skips what is inside it") {
            try withSandbox(["source", "target"], directories: ["source", "target"]) { root in
                let source = root.appendingPathComponent("source")
                let target = root.appendingPathComponent("target")
                try Data("x".utf8).write(to: source.appendingPathComponent("inside.txt"))
                try FileManager.default.createDirectory(
                    at: target.appendingPathComponent("source"), withIntermediateDirectories: true)

                let plan = Transfer.plan([source], into: target, kind: .copy)
                let outcome = runSynchronously(
                    plan, resolutions: [target.appendingPathComponent("source"): .skip])

                // Half a folder is worse than none of it.
                Harness.expect(
                    !FileManager.default.fileExists(
                        atPath: target.appendingPathComponent("source/inside.txt").path),
                    "the contents were skipped with the folder")
                Harness.expectEqual(outcome.skipped, 2, "both the folder and its file")
            }
        }

        Harness.suite("transfer: a moved folder that would not go is reported, not swallowed") {
            try withSandbox(["source", "target"], directories: ["source", "target"]) { root in
                let source = root.appendingPathComponent("source")
                let target = root.appendingPathComponent("target")
                try Data("x".utf8).write(to: source.appendingPathComponent("inside.txt"))

                // A move recreates folders and moves the files out of them, so
                // the empty folder is removed at the end. That removal used to be
                // a `try?`: the folder stayed, nothing said so, and it looked
                // like a move that had half worked.
                let plan = Transfer.plan([source], into: target, kind: .move)
                let outcome = runSynchronously(plan, fileManager: RemovalRefusingFileManager())

                Harness.expect(
                    FileManager.default.fileExists(
                        atPath: target.appendingPathComponent("source/inside.txt").path),
                    "the file arrived")
                Harness.expect(
                    outcome.emptiedSources.isEmpty,
                    "the folder it came out of is not claimed as tidied away")
                Harness.expect(
                    outcome.failed.contains { $0.0.lastPathComponent == "source" },
                    "and the folder that stayed behind is named, got \(outcome.failed)")
            }
        }

        Harness.suite("transfer: a folder that was already there is not one the copy made") {
            try withSandbox(["tree", "target"], directories: ["tree", "target"]) { root in
                let manager = FileManager.default
                let coming = root.appendingPathComponent("tree/sub")
                let there = root.appendingPathComponent("target/tree/sub")
                for folder in [coming, there] {
                    try manager.createDirectory(at: folder, withIntermediateDirectories: true)
                }
                try Data("new".utf8).write(to: coming.appendingPathComponent("b.txt"))
                try Data("old".utf8).write(to: there.appendingPathComponent("kept.txt"))

                // Making a folder that exists is not an error, so the folders a
                // copy merely found were listed as created beside the ones it
                // made. Undo takes back whatever is on that list.
                let plan = Transfer.plan(
                    [root.appendingPathComponent("tree")],
                    into: root.appendingPathComponent("target"), kind: .copy)
                let outcome = runSynchronously(plan)

                Harness.expect(outcome.failed.isEmpty, "the copy itself went through")
                Harness.expectEqual(
                    outcome.created.map(\.lastPathComponent), ["b.txt"],
                    "only the file is listed as made, not the folders it went into")

                // What undo does with that list where there is no trash to
                // soften it: on a share, or in a folder a cloud provider syncs.
                for url in outcome.created.reversed() {
                    _ = try? FileOperations.discard(url, fileManager: TrashlessFileManager())
                }
                Harness.expect(
                    !manager.fileExists(atPath: there.appendingPathComponent("b.txt").path),
                    "undo takes back the file that was copied")
                Harness.expectEqual(
                    try? String(
                        contentsOf: there.appendingPathComponent("kept.txt"), encoding: .utf8),
                    "old",
                    "and leaves the folder that was there, with what was in it")
            }
        }

        Harness.suite("transfer: a move into folders that were there still clears its source") {
            try withSandbox(["tree", "target"], directories: ["tree", "target"]) { root in
                let manager = FileManager.default
                let coming = root.appendingPathComponent("tree/sub")
                let there = root.appendingPathComponent("target/tree/sub")
                for folder in [coming, there] {
                    try manager.createDirectory(at: folder, withIntermediateDirectories: true)
                }
                try Data("new".utf8).write(to: coming.appendingPathComponent("b.txt"))
                try Data("old".utf8).write(to: there.appendingPathComponent("kept.txt"))

                let plan = Transfer.plan(
                    [root.appendingPathComponent("tree")],
                    into: root.appendingPathComponent("target"), kind: .move)
                let outcome = runSynchronously(plan)

                Harness.expect(outcome.failed.isEmpty, "nothing failed")
                Harness.expectEqual(
                    outcome.created.map(\.lastPathComponent), ["b.txt"],
                    "the folders it found are not listed as made here either")
                Harness.expectEqual(
                    outcome.emptiedSources.count, 2,
                    "the two it emptied are gone and reported, so undo can put them back")
                Harness.expect(
                    !manager.fileExists(atPath: root.appendingPathComponent("tree").path),
                    "and the folder that was moved is no longer where it was")
            }
        }
    }

    /// The runner is asynchronous by design. The tests are not.
    private static func runSynchronously(
        _ plan: Transfer.Plan,
        resolutions: [URL: Transfer.Resolution] = [:],
        fileManager: FileManager = .default
    ) -> TransferRunner.Outcome {
        let runner = TransferRunner()
        let done = DispatchSemaphore(value: 0)

        let box = OutcomeBox()
        runner.run(plan, resolutions: resolutions, fileManager: fileManager) { _ in
        } completion: { outcome in
            box.value = outcome
            done.signal()
        }

        // The runner reports on the main queue, so the main queue has to keep
        // turning while we wait for it. Blocking on the semaphore alone would
        // deadlock: the thing being waited for needs this thread to run.
        while box.value == nil {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        _ = done.wait(timeout: .now())
        return box.value!
    }
}

/// Somewhere for the completion handler to leave its answer that does not
/// involve mutating a captured var across a queue boundary.
private final class OutcomeBox: @unchecked Sendable {
    var value: TransferRunner.Outcome?
}

extension TransferSuites {
    /// The parts of a refusal a person actually reads.
    static func runMessages() {
        Harness.suite("transfer: a refusal says which file and why") {
            let folder = URL(fileURLWithPath: "/tmp/project")
            // Each one names the item, because "that is not allowed" about an
            // unnamed file in a selection of twenty is not an explanation.
            Harness.expectEqual(
                Transfer.Refusal.intoItself(folder).message,
                "project cannot be put inside itself", "into itself")
            Harness.expectEqual(
                Transfer.Refusal.intoOwnDescendant(folder).message,
                "project cannot be moved into a folder inside it", "into its own descendant")
            Harness.expectEqual(
                Transfer.Refusal.sameFolder(folder).message,
                "that is already where it is", "into where it already is")
            Harness.expectEqual(
                Transfer.Refusal.missing(folder).message,
                "project is no longer there", "and one that has since gone")
        }

        Harness.suite("transfer: an empty plan says so") {
            try withSandbox([]) { root in
                // What the controller checks before starting a progress bar
                // for nothing.
                let plan = Transfer.plan([], into: root, kind: .copy)
                Harness.expect(plan.isEmpty, "nothing to copy is an empty plan")

                try Data("x".utf8).write(to: root.appendingPathComponent("one.txt"))
                Harness.expect(
                    !Transfer.plan(
                        [root.appendingPathComponent("one.txt")], into: root, kind: .copy
                    ).isEmpty,
                    "and one file is not")
            }
        }
    }
}

extension TransferSuites {
    /// ⌘Z after a copy or a move, above all when not everything can go back.
    static func runUndo() {
        undoingAMove()
        undoingACopy()
    }

    private static func undoingAMove() {
        Harness.suite("undo: a move stays where it is when its source has gone") {
            try withSandbox(["stick", "share"], directories: ["stick", "share"]) { root in
                let manager = FileManager.default
                let stick = root.appendingPathComponent("stick")
                let photos = stick.appendingPathComponent("photos")
                try manager.createDirectory(
                    at: photos.appendingPathComponent("none yet"),
                    withIntermediateDirectories: true)
                try Data("one".utf8).write(to: photos.appendingPathComponent("1.jpg"))
                try Data("two".utf8).write(to: photos.appendingPathComponent("2.jpg"))
                let share = root.appendingPathComponent("share")

                let outcome = runSynchronously(Transfer.plan([photos], into: share, kind: .move))
                Harness.expect(outcome.failed.isEmpty, "the move itself went through")

                // The stick is pulled out: nothing is there any more, and nothing
                // can be made there. A file in its place says both.
                try manager.removeItem(at: stick)
                manager.createFile(atPath: stick.path, contents: nil)

                // The bug: no photo went back, nobody looked, and the folder they
                // were still in was removed. On a share that is for good.
                let left = TransferUndo.run(
                    outcome, kind: .move, fileManager: TrashlessFileManager())

                let there = share.appendingPathComponent("photos")
                Harness.expectEqual(
                    text(there.appendingPathComponent("1.jpg")), "one",
                    "the first photo is still on the share")
                Harness.expectEqual(
                    text(there.appendingPathComponent("2.jpg")), "two", "and so is the second")
                Harness.expect(
                    manager.fileExists(atPath: there.appendingPathComponent("none yet").path),
                    "and the empty folder beside them, which is nowhere else now")
                Harness.expectEqual(
                    Set(left.map(\.url.lastPathComponent)),
                    ["1.jpg", "2.jpg", "none yet", "photos"], "undo hands back all that stayed")
                let said = TransferUndo.message(for: left, after: .move)
                Harness.expect(
                    said.hasPrefix("could not put back 4 items: "), "to be said, got \(said)")
            }
        }

        Harness.suite("undo: a file whose name is in use again stays where it is") {
            try withSandbox(["from", "to", "trash"], directories: ["from", "to", "trash"]) { root in
                let manager = FileManager.default
                let album = root.appendingPathComponent("from/album")
                try manager.createDirectory(at: album, withIntermediateDirectories: true)
                try Data("mine".utf8).write(to: album.appendingPathComponent("a.txt"))
                try Data("mine too".utf8).write(to: album.appendingPathComponent("b.txt"))
                let to = root.appendingPathComponent("to")

                let outcome = runSynchronously(Transfer.plan([album], into: to, kind: .move))
                Harness.expect(outcome.failed.isEmpty, "the move itself went through")

                try manager.createDirectory(at: album, withIntermediateDirectories: true)
                try Data("newer".utf8).write(to: album.appendingPathComponent("a.txt"))

                // With a trash this time. The only copy went there without a word,
                // which is better than gone and still not what undo was asked for.
                let trash = root.appendingPathComponent("trash")
                let left = TransferUndo.run(
                    outcome, kind: .move, fileManager: OwnTrashFileManager(trash: trash))

                Harness.expectEqual(
                    text(to.appendingPathComponent("album/a.txt")), "mine",
                    "the file that could not go back is where the move had put it")
                Harness.expectEqual(
                    text(album.appendingPathComponent("a.txt")), "newer",
                    "the one that has its name now is untouched")
                Harness.expectEqual(
                    text(album.appendingPathComponent("b.txt")), "mine too",
                    "and the one beside it, which could go back, did")
                Harness.expectEqual(names(in: trash), [], "nothing went to the trash")
                let said = TransferUndo.message(for: left, after: .move)
                Harness.expect(
                    said.hasPrefix("could not put back a.txt, album: "),
                    "and it says which ones stayed, got \(said)")
            }
        }

        Harness.suite("undo: a move that can go back goes back whole") {
            try withSandbox(["from", "to"], directories: ["from", "to"]) { root in
                let manager = FileManager.default
                let tree = root.appendingPathComponent("from/tree")
                for folder in ["sub/deep", "nothing in it"] {
                    try manager.createDirectory(
                        at: tree.appendingPathComponent(folder), withIntermediateDirectories: true)
                }
                try Data("a".utf8).write(to: tree.appendingPathComponent("a.txt"))
                try Data("b".utf8).write(to: tree.appendingPathComponent("sub/deep/b.txt"))
                let to = root.appendingPathComponent("to")

                let outcome = runSynchronously(Transfer.plan([tree], into: to, kind: .move))
                Harness.expect(outcome.failed.isEmpty, "the move itself went through")
                let left = TransferUndo.run(
                    outcome, kind: .move, fileManager: TrashlessFileManager())

                Harness.expectEqual(
                    text(tree.appendingPathComponent("a.txt")), "a", "the file is back")
                Harness.expectEqual(
                    text(tree.appendingPathComponent("sub/deep/b.txt")), "b",
                    "and so is the one further down")
                Harness.expect(
                    manager.fileExists(atPath: tree.appendingPathComponent("nothing in it").path),
                    "and the folder that was empty")
                Harness.expectEqual(names(in: to), [], "nothing is left where it had gone")
                Harness.expect(left.isEmpty, "and there is nothing to say, got \(left)")
            }
        }
    }

    private static func undoingACopy() {
        Harness.suite("undo: a copied folder stays when something was put into it since") {
            try withSandbox(["tree", "target"], directories: ["tree", "target"]) { root in
                let tree = root.appendingPathComponent("tree")
                try FileManager.default.createDirectory(
                    at: tree.appendingPathComponent("sub"), withIntermediateDirectories: true)
                try Data("a".utf8).write(to: tree.appendingPathComponent("a.txt"))
                try Data("b".utf8).write(to: tree.appendingPathComponent("sub/b.txt"))
                let target = root.appendingPathComponent("target")

                let outcome = runSynchronously(Transfer.plan([tree], into: target, kind: .copy))
                Harness.expect(outcome.failed.isEmpty, "the copy itself went through")
                let there = target.appendingPathComponent("tree/sub")
                try Data("theirs".utf8).write(to: there.appendingPathComponent("since.txt"))

                // The bug: the folder was taken back with whatever was in it by
                // then, for good where there is no trash.
                let left = TransferUndo.run(
                    outcome, kind: .copy, fileManager: TrashlessFileManager())

                Harness.expectEqual(
                    text(there.appendingPathComponent("since.txt")), "theirs",
                    "what somebody put there since is still there")
                Harness.expectEqual(names(in: there), ["since.txt"], "without the copy beside it")
                Harness.expectEqual(
                    names(in: target.appendingPathComponent("tree")), ["sub"],
                    "and without the one further up")
                Harness.expectEqual(
                    text(tree.appendingPathComponent("a.txt")), "a", "the original is untouched")
                Harness.expectEqual(
                    TransferUndo.message(for: left, after: .copy),
                    "could not take away sub, tree: there is still something in it",
                    "and it says which folders stayed and why")
            }
        }

        Harness.suite("undo: two folders that were copied into one are both taken back") {
            try withSandbox(["one", "two", "to"], directories: ["one", "two", "to"]) { root in
                let first = root.appendingPathComponent("one/tree")
                let second = root.appendingPathComponent("two/tree")
                for folder in [first, second.appendingPathComponent("sub")] {
                    try FileManager.default.createDirectory(
                        at: folder, withIntermediateDirectories: true)
                }
                try Data("x".utf8).write(to: first.appendingPathComponent("x.txt"))
                try Data("y".utf8).write(to: second.appendingPathComponent("sub/y.txt"))
                let to = root.appendingPathComponent("to")

                // The second folder finds the first one already there. Walking
                // the list backwards would come to it with the file of the first
                // still inside, and report a folder that goes a moment later.
                let outcome = runSynchronously(
                    Transfer.plan([first, second], into: to, kind: .copy))
                Harness.expectEqual(names(in: to), ["tree"], "both went into one folder")
                let left = TransferUndo.run(
                    outcome, kind: .copy, fileManager: TrashlessFileManager())

                Harness.expectEqual(names(in: to), [], "nothing is left of either")
                Harness.expect(left.isEmpty, "and nothing is reported, got \(left)")
            }
        }

        Harness.suite("undo: a copy that has gone already is nothing to report") {
            try withSandbox(["a.txt", "b.txt", "target"], directories: ["target"]) { root in
                let target = root.appendingPathComponent("target")
                let files = ["a.txt", "b.txt"].map { root.appendingPathComponent($0) }
                let outcome = runSynchronously(Transfer.plan(files, into: target, kind: .copy))
                Harness.expectEqual(names(in: target), ["a.txt", "b.txt"], "both arrived")

                // Deleted by hand before anybody pressed ⌘Z.
                try FileManager.default.removeItem(at: target.appendingPathComponent("a.txt"))
                let left = TransferUndo.run(
                    outcome, kind: .copy, fileManager: TrashlessFileManager())

                Harness.expectEqual(names(in: target), [], "the other one is taken back")
                Harness.expect(left.isEmpty, "and nothing is said about the first, got \(left)")
            }
        }

        Harness.suite("undo: what a copy replaced comes back") {
            try withSandbox(
                ["a.txt", "target", "trash"], directories: ["target", "trash"]
            ) { root in
                let target = root.appendingPathComponent("target")
                let existing = target.appendingPathComponent("a.txt")
                try Data("old".utf8).write(to: existing)
                let manager = OwnTrashFileManager(trash: root.appendingPathComponent("trash"))

                let plan = Transfer.plan(
                    [root.appendingPathComponent("a.txt")], into: target, kind: .copy)
                let outcome = runSynchronously(
                    plan, resolutions: [existing: .replace], fileManager: manager)
                Harness.expectEqual(text(existing), "x", "the new one is in place")

                let left = TransferUndo.run(outcome, kind: .copy, fileManager: manager)
                Harness.expectEqual(text(existing), "old", "and undo puts the old one back")
                Harness.expect(left.isEmpty, "with nothing left to say, got \(left)")
            }
        }
    }

    /// What a file says, or nil when there is none.
    private static func text(_ url: URL) -> String? {
        try? String(contentsOf: url, encoding: .utf8)
    }

    /// What is in a folder, in an order that does not depend on the disk.
    private static func names(in folder: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
    }
}

/// A FileManager whose trash is a folder of the check's own.
///
/// What undo throws away can be looked at that way, and running the checks puts
/// nothing into the trash of whoever runs them.
private final class OwnTrashFileManager: FileManager {
    private let trash: URL

    init(trash: URL) {
        self.trash = trash
        super.init()
    }

    override func url(
        for directory: FileManager.SearchPathDirectory,
        in domain: FileManager.SearchPathDomainMask,
        appropriateFor url: URL?,
        create shouldCreate: Bool
    ) throws -> URL {
        guard directory != .trashDirectory else { return trash }
        return try super.url(
            for: directory, in: domain, appropriateFor: url, create: shouldCreate)
    }

    override func trashItem(
        at url: URL,
        resultingItemURL outResultingURL: AutoreleasingUnsafeMutablePointer<NSURL?>?
    ) throws {
        // Two files of one name can be thrown away one after the other, and a
        // trash takes both.
        let landed = trash.appendingPathComponent("\(UUID().uuidString) \(url.lastPathComponent)")
        try moveItem(at: url, to: landed)
        outResultingURL?.pointee = landed as NSURL
    }
}
