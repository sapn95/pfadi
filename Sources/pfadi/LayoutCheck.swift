import AppKit
import PfadiCore

/// `pfadi --layout-check`: builds the real window off-screen at several sizes,
/// forces a layout pass, and says whether anything ended up somewhere useless.
///
/// This exists because a layout mistake is invisible to everything else. The
/// build is green, the tests pass, the application launches, and the window is
/// sixty points tall with the filter pushed off the edge. Nobody finds that
/// except by looking, and looking is exactly what an automated check cannot do
/// — but it can measure, and every one of those failures was a number being
/// wrong.
enum LayoutCheck {
    private static var failures = 0

    static func run() -> Never {
        // A real window, because a view laid out on its own does not have to
        // agree with what a window will do to it.
        for size in [NSSize(width: 520, height: 320), NSSize(width: 1058, height: 560)] {
            check(at: size)
        }

        appearance()
        shortcuts()
        behaviour()
        print(failures == 0 ? "\nall checks ok" : "\n\(failures) problems")
        exit(failures == 0 ? 0 : 1)
    }

    /// Every key the README promises exists in the menu.
    ///
    /// Two of them did not. ⌘F and ⌘K were in the Keys table, both handlers
    /// were written, and neither had ever been given a menu item — so the
    /// documented key did nothing and the handler was dead code. Nothing
    /// noticed, because nothing compared the two.
    private static func shortcuts() {
        print("\nshortcuts")

        guard let root = MainMenu.build() as NSMenu? else {
            failures += 1
            print("  FAIL there is a main menu")
            return
        }

        // Read out of the README itself, so adding a row there without wiring
        // it is what fails rather than what ships.
        guard let readme = repositoryFile("README.md") else {
            failures += 1
            print("  FAIL README.md is where it should be")
            return
        }

        let promised = documentedKeys(in: readme)
        expect(promised.count >= 12, "the Keys table was found, got \(promised.count) rows")

        let wired = Set(keyEquivalents(in: root))
        for key in promised.sorted() {
            expect(wired.contains(key), "\(key) is in the menu, not only in the README")
        }
    }

    /// A file from the checkout, found relative to this source file.
    ///
    /// The check runs from wherever SwiftPM put the binary, so a path relative
    /// to the working directory would find nothing.
    private static func repositoryFile(_ path: String) -> String? {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // pfadi
            .deletingLastPathComponent()  // Sources
            .deletingLastPathComponent()  // the checkout
        return try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    /// The shortcuts the README's `## Keys` block promises, normalised.
    private static func documentedKeys(in readme: String) -> [String] {
        guard let block = readme.range(of: "## Keys"),
            let fence = readme.range(of: "```text", range: block.upperBound..<readme.endIndex),
            let end = readme.range(of: "```", range: fence.upperBound..<readme.endIndex)
        else { return [] }

        var found: Set<String> = []
        for line in readme[fence.upperBound..<end.lowerBound].split(separator: "\n") {
            guard let token = line.split(separator: " ").first.map(String.init) else { continue }
            // Only the ones that are a modifier plus a key. Bare letters are
            // type-ahead, and words like "click" and "return" are not keys a
            // menu carries.
            guard token.contains("⌘") else { continue }
            // A key, not a gesture. The table also lists ⌘click and ⇧click,
            // which no menu carries and which are described in prose below it.
            let normalised = normalise(token)
            let bare = normalised.drop { "⌃⌥⇧⌘".contains($0) }
            guard bare.count == 1 else { continue }
            found.insert(normalised)
        }
        return Array(found)
    }

    /// Every key equivalent the menu actually carries, in the same spelling.
    private static func keyEquivalents(in menu: NSMenu) -> [String] {
        var found: [String] = []
        for item in menu.items {
            if !item.keyEquivalent.isEmpty {
                var text = ""
                if item.keyEquivalentModifierMask.contains(.control) { text += "⌃" }
                if item.keyEquivalentModifierMask.contains(.option) { text += "⌥" }
                if item.keyEquivalentModifierMask.contains(.shift) { text += "⇧" }
                if item.keyEquivalentModifierMask.contains(.command) { text += "⌘" }
                found.append(normalise(text + item.keyEquivalent))
            }
            if let submenu = item.submenu {
                found += keyEquivalents(in: submenu)
            }
        }
        return found
    }

    /// One spelling for a shortcut.
    ///
    /// The README writes a letter in capitals by the usual macOS convention —
    /// ⌘D is command and D, not command-shift-D — so case carries no meaning
    /// and is folded away. Only a written ⇧ is shift. AppKit stores the arrows
    /// and delete as function-key code points, which are mapped back to the
    /// symbols the README uses.
    private static func normalise(_ token: String) -> String {
        let modifiers = "⌃⌥⇧⌘"
        var flags = Set<Character>()
        var key = ""
        for character in token {
            if modifiers.contains(character) {
                flags.insert(character)
            } else {
                key.append(character)
            }
        }

        let special: [Character: Character] = [
            Character(UnicodeScalar(NSUpArrowFunctionKey)!): "↑",
            Character(UnicodeScalar(NSDownArrowFunctionKey)!): "↓",
            Character(UnicodeScalar(NSLeftArrowFunctionKey)!): "←",
            Character(UnicodeScalar(NSRightArrowFunctionKey)!): "→",
            Character(UnicodeScalar(UInt32(NSBackspaceCharacter))!): "⌫",
        ]
        key = String(key.map { special[$0] ?? $0 })

        let ordered = modifiers.filter { flags.contains($0) }
        return String(ordered) + key.lowercased()
    }

    /// Dark, and dark by default.
    ///
    /// Checked on NSApp rather than on a window: a window can be told to be
    /// dark while every panel and menu around it stays light, which is the
    /// half-done version of this that looks worse than not doing it.
    private static func appearance() {
        print("\nappearance")

        expect(
            Preferences(store: MemoryDefaults()).appearance == .dark,
            "dark for somebody who has never touched it")

        for wanted in Appearance.allCases {
            AppDelegate.applyAppearance(wanted)
            switch wanted {
            case .system:
                expect(NSApp.appearance == nil, "Match System hands the choice back")
            case .dark, .light:
                expect(
                    NSApp.appearance?.name.rawValue == wanted.appearanceName,
                    "\(wanted.title) is applied to the whole application, got "
                        + (NSApp.appearance?.name.rawValue ?? "nothing"))
            }

            // Asked here, while this run set it, rather than after restoring
            // whatever this machine has saved: a check that reads somebody's
            // preference and then asserts a value has stopped checking the
            // code and started checking the machine.
            if wanted == .dark {
                expect(
                    NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua,
                    "and dark really takes effect, got "
                        + NSApp.effectiveAppearance.name.rawValue)
            }
        }

        // Left on dark for the checks below, so the windows they build are the
        // ones somebody who has changed nothing would see.
        AppDelegate.applyAppearance(.dark)
    }

    /// A defaults store in memory, so asking what the default is cannot be
    /// answered by whatever this machine happens to have saved — and so a check
    /// can put a favourite or a server in a sidebar without touching anybody's.
    private final class MemoryDefaults: KeyValueStore {
        private var values: [String: Any] = [:]
        func object(forKey key: String) -> Any? { values[key] }
        func set(_ value: Any?, forKey key: String) { values[key] = value }
    }

    private static func check(at size: NSSize) {
        print("\n\(Int(size.width))x\(Int(size.height))")

        let window = BrowserWindow(
            directory: FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library"))
        window.window.setContentSize(size)
        window.window.layoutIfNeeded()

        let drawn = window.sidebar.drawnRows()
        print("  sidebar: \(drawn.joined(separator: ", "))")
        expect(drawn.contains("Computer"), "the root is in the sidebar")

        let components = window.browser.pathComponents()
        expect(
            components.contains("/"),
            "the path starts at the root, got \(components.joined(separator: " "))")

        let report = window.browser.layoutReport()
        let bounds = report.bounds

        expect(bounds.width >= 300, "the browser is at least 300 wide, got \(Int(bounds.width))")
        expect(bounds.height >= 200, "and at least 200 tall, got \(Int(bounds.height))")

        for (name, frame) in report.frames {
            expect(frame.width > 0 && frame.height > 0, "\(name) has a size")
            // Half a control hanging off the edge is the shape every one of
            // these failures took: present, laid out, and unreachable.
            expect(frame.minX >= -0.5, "\(name) starts inside the view")
            expect(
                frame.maxX <= bounds.width + 0.5,
                "\(name) ends inside the view, \(Int(frame.maxX)) of \(Int(bounds.width))")
            expect(frame.maxY <= bounds.height + 0.5, "\(name) fits vertically")
        }

        if let path = report.frames["path row"], let filter = report.frames["filter"] {
            expect(path.maxX <= filter.minX + 0.5, "the path row stops before the filter")
            expect(filter.width >= 80, "the filter is wide enough to type in")
        }
        if let list = report.frames["list"] {
            expect(list.height >= 150, "the list has room, got \(Int(list.height))")
        }
        expect(
            window.window.contentMinSize.height >= 300,
            "the window cannot be shrunk to a strip")

        // Ambiguity is how the arrow ended up at the far right of the row: it
        // had an upper bound and nothing saying where it actually went, so
        // AppKit picked. A layout that has a choice is a layout that will
        // eventually make the wrong one.
        let ambiguous = ambiguousViews(in: window.window.contentView)
        expect(
            ambiguous.isEmpty,
            ambiguous.isEmpty
                ? "nothing is free to move about"
                : "these have no fixed position: \(ambiguous.joined(separator: ", "))")
    }

    /// What happens when somebody clicks, rather than what is on screen.
    ///
    /// The model was right the whole time the root was unreachable, so reading
    /// the model proved nothing. These go through the same code a click does.
    private static func behaviour() {
        print("\nbehaviour")

        // A folder this check made, rather than whatever happens to be in the
        // home directory of whoever is running it. On another machine, and on
        // a CI runner in particular, the real one holds something else
        // entirely and the counts below would mean nothing.
        guard let start = makeFixture() else {
            failures += 1
            print("  FAIL could not make a folder to check against")
            return
        }
        defer { try? FileManager.default.removeItem(at: start) }

        let window = BrowserWindow(directory: start)
        window.window.setContentSize(NSSize(width: 1058, height: 560))
        window.window.layoutIfNeeded()

        expect(
            window.browser.currentDirectory.path == start.path,
            "it opens where it was told, got \(window.browser.currentDirectory.path)")

        // The one that was broken twice: the leftmost folder in the path.
        settle(until: { window.browser.listedDirectory?.path == start.path })
        expect(window.browser.clickPathComponent("/"), "the root is there to click")
        expect(
            window.browser.currentDirectory.path == "/",
            "clicking it goes to /, got \(window.browser.currentDirectory.path)")

        // And back down again, so this is not passing because everything
        // happens to be "/".
        let home = FileManager.default.homeDirectoryForCurrentUser
        expect(window.clickSidebarRow(home), "Home is in the sidebar and can be clicked")
        settle(seconds: 0.3)
        expect(
            window.browser.currentDirectory.path
                == FileManager.default
                .homeDirectoryForCurrentUser.path,
            "clicking Home goes home, got \(window.browser.currentDirectory.path)")

        // The rest of the window, exercised the same way: through the code a
        // key or a click runs, not around it.
        let browser = window.browser
        browser.navigate(to: start)
        // For this folder's rows, not merely for some. Waiting on "any rows"
        // is satisfied by the ones already there from the folder just left.
        settle(until: { browser.listedDirectory?.path == start.path })
        let all = browser.rowCount
        expect(all == 4, "the folder lists what was put in it, got \(all) of 4")
        expect(
            browser.showsHiddenFiles,
            "dotfiles are shown unless somebody said otherwise")

        browser.setFilter("report")
        settle(seconds: 0.2)
        expect(
            browser.rowCount == 2,
            "the filter finds both reports and nothing else, got \(browser.rowCount)")
        browser.setFilter("")
        settle(seconds: 0.2)
        expect(browser.rowCount == all, "and clearing it puts everything back")

        let above = start.deletingLastPathComponent()
        browser.goToParent(nil)
        settle(until: { browser.listedDirectory?.path == above.path })
        expect(
            browser.currentDirectory.path == above.path,
            "the enclosing folder is up one, got \(browser.currentDirectory.path)")
        browser.goBack(nil)
        expect(
            browser.currentDirectory.path == start.path,
            "back returns to where it was, got \(browser.currentDirectory.path)")
        browser.goForward(nil)
        expect(
            browser.currentDirectory.path == above.path,
            "and forward goes on again, got \(browser.currentDirectory.path)")

        browser.navigate(to: start)
        settle(until: { browser.listedDirectory?.path == start.path })
        let wasFavourite = browser.isFavourite
        browser.toggleFavourite(nil)
        expect(browser.isFavourite != wasFavourite, "⌘D changes whether it is a favourite")
        browser.toggleFavourite(nil)
        expect(browser.isFavourite == wasFavourite, "and ⌘D again puts it back")

        revealing(in: window, fixture: start)
        sizing(in: window, fixture: start)
        selecting(in: window, fixture: start)
        addressBar(in: window, fixture: start)
        longNotice(in: window)
        filterOrdering(in: window, fixture: start)
        unpacking(in: window, fixture: start)
        deletingOutright(in: window, fixture: start)
        deletingWithoutATrash(in: window, fixture: start)
        onAReadOnlyVolume(in: window, fixture: start)
        ejecting(in: window, fixture: start)
        sidebarRowMenus()
    }

    /// Typing a path and pressing return.
    ///
    /// The one thing the whole application is for, and the one thing nothing
    /// checked: `pathFieldCommitted` was private, no check ever reached it, and
    /// a path that went in and did nothing at all was invisible here.
    ///
    /// Every case below is a shape somebody actually types.
    private static func addressBar(in window: BrowserWindow, fixture: URL) {
        let browser = window.browser
        let manager = FileManager.default

        // Under home, because `~` is how people write a path and it cannot be
        // exercised from a folder in /var/folders. Hyphens in the name, because
        // automatic dash substitution in a text field is a real thing and this
        // is where it would land.
        let home = manager.homeDirectoryForCurrentUser
        let root = home.appendingPathComponent(
            "pfadi-check-\(ProcessInfo.processInfo.processIdentifier)")
        let inner = root.appendingPathComponent("sigma-logo-vectors")
        guard (try? manager.createDirectory(at: inner, withIntermediateDirectories: true)) != nil
        else {
            failures += 1
            print("  FAIL could not make a folder under home to type a path to")
            return
        }
        defer { try? manager.removeItem(at: root) }
        manager.createFile(
            atPath: inner.appendingPathComponent("a.svg").path, contents: Data("x".utf8))

        let typed = "~/\(root.lastPathComponent)/\(inner.lastPathComponent)/"

        for (what, text) in [
            ("an absolute path", inner.path),
            ("an absolute path with a trailing slash", inner.path + "/"),
            ("a path written with ~", typed),
        ] {
            browser.navigate(to: fixture)
            settle(until: { browser.listedDirectory?.path == fixture.path })

            expect(browser.typePath(text), "\(what) can be typed into the bar")
            settle(until: { browser.listedDirectory?.path == inner.path })
            expect(
                same(browser.currentDirectory, inner),
                "one return on \(what) goes there, got \(browser.currentDirectory.path)")
        }

        // A relative name, which is the shortest thing anybody types.
        browser.navigate(to: root)
        settle(until: { browser.listedDirectory?.path == root.path })
        browser.typePath(inner.lastPathComponent)
        settle(until: { browser.listedDirectory?.path == inner.path })
        expect(
            same(browser.currentDirectory, inner),
            "a relative name goes there too, got \(browser.currentDirectory.path)")

        // Tab, then return. Tab leaves a suggestion in the field and the first
        // return accepts it, so this is the one case that needs two.
        browser.navigate(to: root)
        settle(until: { browser.listedDirectory?.path == root.path })
        browser.typePath("sigma-log", returns: 0)
        browser.tabInPathField()
        expect(
            browser.typedPath == "sigma-logo-vectors/",
            "tab completes the name, got \(browser.typedPath)")
        browser.typePath(browser.typedPath, returns: 1)
        settle(until: { browser.listedDirectory?.path == inner.path })
        expect(
            same(browser.currentDirectory, inner),
            "and return then goes there, got \(browser.currentDirectory.path)")

        // A path that is not there must not navigate anywhere, must say so, and
        // must leave the text where somebody can fix the letter they got wrong.
        browser.navigate(to: root)
        settle(until: { browser.listedDirectory?.path == root.path })
        browser.typePath("/definitely/not/here")
        settle(seconds: 0.2)
        expect(
            same(browser.currentDirectory, root),
            "a path that is not there stays put, got \(browser.currentDirectory.path)")
        expect(
            browser.statusLine.contains("/definitely/not/here"),
            "and says which path, got \(browser.statusLine)")
        expect(
            browser.typedPath == "/definitely/not/here",
            "and keeps the typo to be fixed, got \(browser.typedPath)")

        // A share typed into the same field. This went through the identical
        // commit and so was broken in the identical way: an address typed into
        // the bar reached `connect` as the folder already on screen, which is
        // not a share, so nothing happened and nothing was said.
        //
        // Checked with a connection already held open, so this proves the text
        // arrived without mounting anything: being refused for the right reason
        // is only possible if `connect` was reached at all.
        browser.beginConnectingForCheck(to: "held.example")
        browser.typePath("smb://filer.example/share")
        expect(
            browser.statusState.text.contains("one connection at a time"),
            "a share typed into the bar reaches the mounter, got \(browser.statusState.text)")
        browser.endConnectingForCheck()
        settle(seconds: 0.3)
    }

    /// What order the list comes back in, and where the folders end up.
    ///
    /// Two complaints, one cause. A folder is opened far more often to see what
    /// has just landed in it than to read it alphabetically, and a block of
    /// folders pinned above the files shows every folder before the newest thing
    /// in it. So newest first is the default, and folders are sorted among the
    /// files under every column, the name one included: one alphabet, rather
    /// than one to read and then another underneath it.
    ///
    /// Everything below holds whichever way the column points, because clicking
    /// a header toggles it and which way it lands depends on what ran before.
    private static func filterOrdering(in window: BrowserWindow, fixture: URL) {
        let browser = window.browser
        let manager = FileManager.default

        expect(
            Preferences(store: MemoryDefaults()).sortOrder == .byNewest,
            "newest first for somebody who has never touched it")

        let folder = fixture.appendingPathComponent("ordering")
        try? manager.removeItem(at: folder)
        try? manager.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: folder) }

        // The folder's name and date both sit in the middle of the files, so
        // "neither first nor last" says it is in the sort rather than above it.
        // A folder named to sort at one end would be at that end either way.
        let middle = folder.appendingPathComponent("report-mid")
        try? manager.createDirectory(at: middle, withIntermediateDirectories: true)
        for name in ["report-1.txt", "report-z.txt", "notes.txt"] {
            manager.createFile(
                atPath: folder.appendingPathComponent(name).path, contents: Data("x".utf8))
        }
        for (name, seconds) in [
            ("notes.txt", 1_000.0), ("report-1.txt", 3_000.0),
            ("report-mid", 2_000.0), ("report-z.txt", 4_000.0),
        ] {
            try? manager.setAttributes(
                [.modificationDate: Date(timeIntervalSince1970: seconds)],
                ofItemAtPath: folder.appendingPathComponent(name).path)
        }

        browser.navigate(to: folder)
        settle(until: { browser.rowIndex(of: "report-mid") != nil }, seconds: 5)
        expect(browser.clickColumnHeader("name"), "sorted by name")
        settle(until: { browser.listedNames.first != "report-mid" }, seconds: 3)
        expect(
            browser.listedNames.first != "report-mid" && browser.listedNames.last != "report-mid",
            "the folder sits in the alphabet rather than on top of it, got "
                + browser.listedNames.joined(separator: " "))

        browser.setFilter("report")
        settle(until: { browser.rowCount == 3 }, seconds: 3)
        expect(browser.rowCount == 3, "the filter finds all three, got \(browser.rowCount)")
        expect(
            browser.listedNames.dropFirst().first == "report-mid",
            "and filtering leaves it there, in the middle, got "
                + browser.listedNames.joined(separator: " "))
        browser.setFilter("")
        settle(until: { browser.rowCount == 4 }, seconds: 3)

        // And under a date, where a block on top would hide the newest row.
        expect(browser.clickColumnHeader("modified"), "sorted by modified")
        settle(until: { browser.listedNames.first != "report-mid" }, seconds: 3)
        expect(
            browser.listedNames.first != "report-mid" && browser.listedNames.last != "report-mid",
            "a date column sorts it among the files too, got "
                + browser.listedNames.joined(separator: " "))

        browser.clickColumnHeader("name")
        settle(seconds: 0.3)
    }

    /// Opening an archive, and ending up in what came out of it.
    ///
    /// Handing a zip to the system opens Archive Utility, which expands it and
    /// tells nobody: the window still showed the folder as it was, and the
    /// result turned up later as a row somewhere down the list. That reads as
    /// opening a zip doing nothing at all.
    private static func unpacking(in window: BrowserWindow, fixture: URL) {
        let browser = window.browser
        let manager = FileManager.default

        let room = fixture.appendingPathComponent("archives")
        try? manager.removeItem(at: room)
        try? manager.createDirectory(at: room, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: room) }

        let source = room.appendingPathComponent("payload")
        try? manager.createDirectory(at: source, withIntermediateDirectories: true)
        for name in ["one.txt", "two.txt"] {
            manager.createFile(
                atPath: source.appendingPathComponent(name).path, contents: Data("x".utf8))
        }
        guard makeZip(of: source, at: room.appendingPathComponent("bundle.zip")) else {
            failures += 1
            print("  FAIL a zip could be made to open")
            return
        }
        try? manager.removeItem(at: source)

        browser.navigate(to: room)
        settle(until: { browser.rowIndex(of: "bundle.zip") != nil }, seconds: 5)
        guard let row = browser.rowIndex(of: "bundle.zip") else {
            failures += 1
            print("  FAIL the archive is listed")
            return
        }
        browser.selectRange(row..<(row + 1))
        expect(
            browser.wouldOffer(#selector(BrowserViewController.unzipSelection(_:))),
            "Unzip is offered for an archive")

        // The same code return and a double click run, rather than the action
        // called directly: opening a zip is how anybody actually asks for this.
        browser.activateSelection()
        let unpacked = room.appendingPathComponent("payload")
        settle(until: { browser.listedDirectory?.path == unpacked.path }, seconds: 20)
        expect(
            same(browser.currentDirectory, unpacked),
            "opening it lands in what came out, got \(browser.currentDirectory.path)")
        expect(
            browser.rowCount == 2,
            "with everything that was in it, got \(browser.rowCount) rows")

        // A folder inside a folder of the same name is the thing everybody
        // complains about when they unzip by hand.
        expect(
            !manager.fileExists(atPath: unpacked.appendingPathComponent("payload").path),
            "and not wrapped in a second folder of its own name")

        // Nothing to unpack, nothing offered.
        browser.navigate(to: room)
        settle(until: { browser.rowIndex(of: "bundle.zip") != nil }, seconds: 5)
        browser.clearSelection()
        expect(
            !browser.wouldOffer(#selector(BrowserViewController.unzipSelection(_:))),
            "and not offered when nothing selected can be unpacked")

        // A file that is not the archive its name claims. The refusal has to
        // arrive as a message rather than as a window that did nothing.
        let broken = room.appendingPathComponent("broken.zip")
        manager.createFile(atPath: broken.path, contents: Data("not a zip".utf8))
        browser.refresh(nil)
        settle(until: { browser.rowIndex(of: "broken.zip") != nil }, seconds: 5)
        guard let brokenRow = browser.rowIndex(of: "broken.zip") else { return }
        browser.selectRange(brokenRow..<(brokenRow + 1))
        browser.activateSelection()
        settle(until: { browser.bannerMessage.contains("could not unpack") }, seconds: 20)
        expect(
            browser.bannerMessage.contains("could not unpack"),
            "an archive that will not open says so, got \(browser.bannerMessage)")
        expect(
            same(browser.currentDirectory, room),
            "and nothing moves, got \(browser.currentDirectory.path)")
        browser.dismissNotice()
    }

    /// A real archive, made by the tool that made every zip on this machine.
    private static func makeZip(of folder: URL, at archive: URL) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-c", "-k", "--keepParent", folder.path, archive.path]
        process.standardError = FileHandle.nullDevice
        try? process.run()
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    /// A message too long for the window it appears in.
    ///
    /// Four files refused on a volume with no trash produce a paragraph, and a
    /// label reports the width of its whole text as the size it wants. A window
    /// is not allowed to be smaller than what its content asks for, so the window
    /// became 4069 points wide and turned into a strip across the screen with the
    /// list crushed into it. Measured rather than eyeballed: the numbers below
    /// are the ones that were wrong.
    private static func longNotice(in window: BrowserWindow) {
        let browser = window.browser
        // The real thing, from the report that found this: Apple's phrasing, one
        // sentence per file, with the file name in front of each.
        let long = (1...4).map {
            "\u{201C}Report_Filer_Migration_TSS_-_AWS_2026.05.08_09_1\($0)_08.958_69753\($0).pdf"
                + "\u{201D} couldn't be moved to the trash because the volume "
                + "\u{201C}Macintosh HD\u{201D} doesn't have one."
        }.joined(separator: "; ")

        window.window.setContentSize(NSSize(width: 1058, height: 560))
        window.window.layoutIfNeeded()
        let before = window.window.frame

        browser.showNotice("could not move 4 items: \(long)")
        window.window.layoutIfNeeded()
        settle(seconds: 0.3)

        let after = window.window.frame
        expect(
            after.width <= before.width + 0.5,
            "a long message leaves the window's width alone, \(Int(before.width)) "
                + "became \(Int(after.width))")
        expect(
            after.height <= before.height + 0.5,
            "and its height, \(Int(before.height)) became \(Int(after.height))")
        expect(
            browser.view.fittingSize.width <= after.width,
            "nothing in the window is asking for more width than it has, "
                + "\(Int(browser.view.fittingSize.width)) of \(Int(after.width))")

        // Still legible, rather than fixed by throwing the message away.
        expect(
            browser.bannerMessage.contains("Macintosh HD"),
            "and the band still says what was wrong")
        let report = browser.layoutReport()
        if let status = report.frames["status"] {
            expect(
                status.maxX <= report.bounds.width + 0.5,
                "the status line stays inside the window, \(Int(status.maxX)) "
                    + "of \(Int(report.bounds.width))")
        }

        browser.dismissNotice()
        settle(seconds: 0.2)
    }

    /// Deleting when there is no trash to delete into.
    ///
    /// The folders OneDrive and iCloud sync have no trash of their own, so ⌘⌫
    /// there is refused by macOS and there is nothing further to try. What
    /// somebody meant was "get rid of it", and getting rid of it locally is what
    /// deletes it on the server too.
    private static func deletingOutright(in window: BrowserWindow, fixture: URL) {
        let browser = window.browser
        let manager = FileManager.default

        let doomed = fixture.appendingPathComponent("delete-me.txt")
        manager.createFile(atPath: doomed.path, contents: Data("x".utf8))
        browser.navigate(to: fixture)
        settle(until: { browser.rowIndex(of: doomed.lastPathComponent) != nil }, seconds: 5)

        browser.deleteOutright([doomed])
        settle(seconds: 0.4)
        expect(!manager.fileExists(atPath: doomed.path), "a file deleted outright is gone")
        expect(
            browser.statusLine.contains("deleted"),
            "and it says so, got \(browser.statusLine)")

        // The gate in front of the irreversible one. ~/Documents refuses to be
        // trashed, and answering that refusal by deleting it for good would be
        // the worst thing this application could do.
        let documents = manager.homeDirectoryForCurrentUser
            .appendingPathComponent("Documents")
        browser.deleteOutright([documents])
        settle(seconds: 0.3)
        expect(
            manager.fileExists(atPath: documents.path),
            "the folders macOS keeps are never deleted outright")
        expect(
            browser.bannerMessage.contains("could not delete"),
            "and it says why rather than failing quietly, got \(browser.bannerMessage)")
        browser.dismissNotice()

        // And the offer itself: a refusal that deleting could answer puts a
        // button in the band, one that macOS will never allow does not.
        let locked = fixture.appendingPathComponent("locked")
        try? manager.createDirectory(at: locked, withIntermediateDirectories: true)
        let inside = locked.appendingPathComponent("stuck.txt")
        manager.createFile(atPath: inside.path, contents: Data("x".utf8))
        // No write permission on the folder, so the file cannot be unlinked from
        // it: the trash is refused for a reason that is not macOS saying no.
        try? manager.setAttributes([.posixPermissions: 0o500], ofItemAtPath: locked.path)
        defer {
            try? manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: locked.path)
            try? manager.removeItem(at: locked)
        }

        browser.navigate(to: locked)
        settle(until: { browser.rowIndex(of: inside.lastPathComponent) != nil }, seconds: 5)
        guard let row = browser.rowIndex(of: inside.lastPathComponent) else {
            failures += 1
            print("  FAIL the file in the locked folder is listed")
            return
        }
        browser.selectRange(row..<(row + 1))
        browser.moveToTrash(nil)
        settle(seconds: 0.5)

        expect(
            manager.fileExists(atPath: inside.path),
            "a file that cannot be unlinked stays where it is")
        // And nothing is offered, because deleting cannot answer this refusal
        // either: unlinking needs the same write permission on the folder that
        // moving it to the trash needed. Offering it anyway asked an
        // irreversible question and then failed at it.
        expect(
            browser.bannerOffer.isEmpty,
            "a refusal deleting cannot answer offers nothing, got \(browser.bannerOffer)")
        // macOS's own sentence, not one of ours: this volume does have a trash,
        // so the refusal came from the attempt and the attempt said why.
        expect(
            browser.bannerMessage.contains("permission"),
            "and says what is in the way, got \(browser.bannerMessage)")
        browser.dismissNotice()

        // The offer itself, where deleting *would* work: the trash refuses for
        // its own reasons and the folder can still be written to. Through the
        // probe, because a real trash that refuses one file while its folder
        // stays writable needs a volume this check cannot mount.
        browser.deleteObstacleProbe = { _ in nil }
        defer { browser.deleteObstacleProbe = { FileOperations.obstacleToDeleting($0) } }
        browser.selectRange(row..<(row + 1))
        browser.moveToTrash(nil)
        settle(seconds: 0.5)
        expect(
            browser.bannerOffer.contains("Delete"),
            "the band offers to delete it instead, got \(browser.bannerOffer)")

        // Taking the offer asks first. Nothing here can be undone, so the button
        // in the band opens the question rather than answering it.
        expect(browser.takeBannerOffer(), "and the offer can be taken")
        settle(until: { window.window.attachedSheet != nil }, seconds: 3)
        expect(
            window.window.attachedSheet != nil,
            "which asks before doing anything that cannot be undone")
        if let sheet = window.window.attachedSheet {
            // Cancel is the first button, which is the one return picks.
            window.window.endSheet(sheet, returnCode: .alertFirstButtonReturn)
            settle(seconds: 0.3)
        }
        expect(
            manager.fileExists(atPath: inside.path),
            "and cancelling leaves the file where it was")

        // And a delete that fails says so rather than reporting nothing: this
        // folder refuses the unlink too, which is the honest outcome to show.
        browser.deleteOutright([inside])
        settle(seconds: 0.4)
        expect(
            browser.bannerMessage.contains("could not delete"),
            "a delete that fails is reported, got \(browser.bannerMessage)")
        browser.dismissNotice()
    }

    /// ⌘⌫ on a volume with no trash, which is every share.
    ///
    /// What it did: attempt the trash, have macOS refuse it, put the refusal
    /// across the window, and offer to delete — so getting rid of a file on a
    /// filer took a keystroke, reading a band and a second decision. The system
    /// answers "is there a trash here" up front, and when the answer is no there
    /// is only one question left to ask.
    ///
    /// Through the probe rather than a mounted share: the behaviour worth
    /// checking is what the window does with the answer, and a check that needs a
    /// filer to hand is a check that never runs.
    private static func deletingWithoutATrash(in window: BrowserWindow, fixture: URL) {
        let browser = window.browser
        let manager = FileManager.default

        let onShare = fixture.appendingPathComponent("on-a-share.txt")
        manager.createFile(atPath: onShare.path, contents: Data("x".utf8))
        browser.navigate(to: fixture)
        settle(until: { browser.rowIndex(of: onShare.lastPathComponent) != nil }, seconds: 5)
        guard let row = browser.rowIndex(of: onShare.lastPathComponent) else {
            failures += 1
            print("  FAIL the file is listed before deleting it")
            return
        }

        browser.trashProbe = { _ in false }
        defer {
            browser.trashProbe = { FileOperations.hasTrash(for: $0) }
            try? manager.removeItem(at: onShare)
        }

        browser.selectRange(row..<(row + 1))
        browser.moveToTrash(nil)
        settle(until: { window.window.attachedSheet != nil }, seconds: 3)
        expect(
            window.window.attachedSheet != nil,
            "⌘⌫ where there is no trash asks straight away instead of failing first")
        expect(
            browser.bannerMessage.isEmpty,
            "and puts no band up about a trash that was never on offer, got "
                + browser.bannerMessage)

        // Cancel is the first button, which is the one return picks.
        if let sheet = window.window.attachedSheet {
            window.window.endSheet(sheet, returnCode: .alertFirstButtonReturn)
            settle(seconds: 0.3)
        }
        expect(
            manager.fileExists(atPath: onShare.path),
            "cancelling the question leaves the file on the share")

        browser.selectRange(row..<(row + 1))
        browser.moveToTrash(nil)
        settle(until: { window.window.attachedSheet != nil }, seconds: 3)
        if let sheet = window.window.attachedSheet {
            window.window.endSheet(sheet, returnCode: .alertSecondButtonReturn)
        }
        settle(until: { !manager.fileExists(atPath: onShare.path) }, seconds: 3)
        expect(
            !manager.fileExists(atPath: onShare.path),
            "and answering Delete really deletes it, which is all delete can mean there")
        expect(
            browser.statusLine.contains("deleted"),
            "and it says so, got \(browser.statusLine)")
    }

    /// A read-only volume, where the question the missing trash leads to has no
    /// good answer either.
    ///
    /// A mounted disk image, and a share mounted for reading, report
    /// `volumeIsReadOnly` and throw the same 3328 for the trash as a filer does.
    /// So the ⌘⌫ written for the filer asked "delete for good?" somewhere it
    /// could not delete at all, and New Folder opened a name field on a volume
    /// that would refuse the folder.
    ///
    /// Through the probes rather than a mounted image: `hdiutil attach` in a
    /// check is a check that does not run on a machine without the disk space.
    private static func onAReadOnlyVolume(in window: BrowserWindow, fixture: URL) {
        let browser = window.browser
        let manager = FileManager.default

        let file = fixture.appendingPathComponent("on-a-read-only-volume.txt")
        manager.createFile(atPath: file.path, contents: Data("x".utf8))
        browser.trashProbe = { _ in false }
        browser.writableProbe = { _ in false }
        browser.deleteObstacleProbe = { _ in .readOnlyVolume }
        defer {
            browser.trashProbe = { FileOperations.hasTrash(for: $0) }
            browser.writableProbe = { FileManager.default.isWritableFile(atPath: $0.path) }
            browser.deleteObstacleProbe = { FileOperations.obstacleToDeleting($0) }
            try? manager.removeItem(at: file)
            browser.navigate(to: fixture)
            settle(until: { browser.listedDirectory?.path == fixture.path }, seconds: 5)
        }

        // Navigated again, because the writability answer is taken once per
        // listing rather than per menu opening: asking a share anything costs a
        // round trip and a menu opens far more often than a folder changes.
        browser.navigate(to: fixture)
        settle(until: { browser.rowIndex(of: file.lastPathComponent) != nil }, seconds: 5)
        guard let row = browser.rowIndex(of: file.lastPathComponent) else {
            failures += 1
            print("  FAIL the file is listed before deleting it")
            return
        }

        for (title, action) in [
            ("New Folder", #selector(BrowserViewController.newFolder(_:))),
            ("New File", #selector(BrowserViewController.newFile(_:))),
            ("Rename", #selector(BrowserViewController.renameSelection(_:))),
            ("Unzip", #selector(BrowserViewController.unzipSelection(_:))),
            ("Move to Trash", #selector(BrowserViewController.moveToTrash(_:))),
            ("Delete Immediately", #selector(BrowserViewController.deleteImmediately(_:))),
        ] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            expect(
                !browser.validateMenuItem(item),
                "\(title) is off where nothing can be written")
        }

        browser.selectRange(row..<(row + 1))
        browser.moveToTrash(nil)
        settle(seconds: 0.4)
        expect(
            window.window.attachedSheet == nil,
            "⌘⌫ on a read-only volume does not offer to delete for good")
        expect(
            browser.bannerMessage.contains("read only"),
            "it says why instead, got \(browser.bannerMessage)")
        expect(
            browser.bannerOffer.isEmpty,
            "and offers nothing it cannot do, got \(browser.bannerOffer)")
        expect(
            manager.fileExists(atPath: file.path), "and the file is still there")
        browser.dismissNotice()

        // The answer belongs to the folder it was taken for. Asked before the
        // new listing has arrived, which is the whole window this is about: on a
        // share it lasts as long as the listing does, and the old answer would
        // have greyed out commands that work where the window is going, or
        // allowed ones that do not work where it came from.
        let elsewhere = fixture.appendingPathComponent("somewhere-writable")
        try? manager.createDirectory(at: elsewhere, withIntermediateDirectories: true)
        browser.writableProbe = { _ in true }
        browser.navigate(to: elsewhere)
        let newFolder = NSMenuItem(
            title: "New Folder", action: #selector(BrowserViewController.newFolder(_:)),
            keyEquivalent: "")
        expect(
            browser.validateMenuItem(newFolder),
            "and going somewhere else drops the answer instead of keeping it")
        settle(until: { browser.listedDirectory?.path == elsewhere.path }, seconds: 5)
        expect(
            browser.validateMenuItem(newFolder),
            "which the listing then confirms")
        try? manager.removeItem(at: elsewhere)
    }

    /// ⌘E, which is off for the volume the machine is running from.
    ///
    /// There was no Eject anywhere in the application, so a share mounted from
    /// the sidebar could only be let go of in Finder or with `umount`.
    private static func ejecting(in window: BrowserWindow, fixture: URL) {
        let browser = window.browser
        browser.navigate(to: fixture)
        settle(until: { browser.listedDirectory?.path == fixture.path })

        // The title is rewritten when the menu opens, so it is read back from
        // the item the validation was given rather than from the menu as built.
        let item = NSMenuItem(
            title: "Eject \u{201C}something else\u{201D}",
            action: #selector(BrowserViewController.ejectVolume(_:)),
            keyEquivalent: "")
        expect(
            !browser.validateMenuItem(item),
            "the volume everything is running from is not offered for ejecting")
        expect(item.title == "Eject", "and the item names no volume, got \(item.title)")

        browser.ejectVolume(nil)
        settle(seconds: 0.3)
        expect(
            browser.statusLine.contains("nothing here to eject"),
            "asking for it anyway says so rather than doing something else, got "
                + browser.statusLine)
    }

    /// The menu on a sidebar row, which is not the same menu on every row.
    ///
    /// One fixed "Remove from Favourites" was the whole of it, so a mounted
    /// filer had no way out and a server typed with a spelling mistake sat under
    /// Servers for good — and beeped when right-clicked, because removing it was
    /// not something that row could do.
    ///
    /// Against a sidebar with settings of its own, so adding a server in order
    /// to check that it can be forgotten again does not touch anybody's list.
    private static func sidebarRowMenus() {
        let favourites = Favourites(preferences: Preferences(store: MemoryDefaults()))
        let sidebar = SidebarViewController(favourites: favourites)
        _ = sidebar.view

        let server = URL(string: "smb://layout-check.example/layout-check-share")!
        favourites.rememberServer(server)
        sidebar.reload()

        let rows = sidebar.drawnRows()
        func menu(of title: String) -> [String] {
            guard let row = sidebar.rowIndex(ofTitle: title) else { return ["[no such row]"] }
            return sidebar.menuTitles(for: row)
        }

        expect(
            menu(of: "Downloads") == ["Remove from Favourites"],
            "a favourite offers to be taken out of the favourites, got "
                + menu(of: "Downloads").joined(separator: ", "))
        expect(
            menu(of: "layout-check-share") == ["Forget This Server"],
            "a remembered server offers to be forgotten, got "
                + menu(of: "layout-check-share").joined(separator: ", "))
        for empty in ["[Favourites]", "AirDrop", "(connect)"] {
            expect(
                menu(of: empty).isEmpty,
                "\(empty) offers nothing, got \(menu(of: empty).joined(separator: ", "))")
        }

        // A volume row offers Eject exactly when that volume can go. Whatever is
        // mounted on the machine running this, including nothing at all: the
        // claim is the agreement between the two, not that a filer is to hand.
        let volumes = favourites.volumes()
        if let locations = rows.firstIndex(of: "[Locations]") {
            for (offset, volume) in volumes.enumerated() {
                // AirDrop sits between the heading and the volumes.
                let row = locations + 2 + offset
                guard rows.indices.contains(row) else { break }
                expect(
                    rows[row] == volume.lastPathComponent,
                    "the volumes are the rows under Locations, got \(rows[row])")
                let offered = sidebar.menuTitles(for: row).contains { $0.hasPrefix("Eject") }
                expect(
                    offered == Volumes.canEject(volume),
                    "\(volume.lastPathComponent) is offered for ejecting when it can be, "
                        + "offered \(offered), can \(Volumes.canEject(volume))")
            }
        } else {
            failures += 1
            print("  FAIL there is a Locations heading in the sidebar")
        }
        print("  note: \(volumes.count) volume(s) mounted to check Eject against")

        // And the two that remove a row really remove it. Through the menu item,
        // because the handlers used to read the table's clicked row, which is
        // -1 for anything but a live right-click.
        guard let serverRow = sidebar.rowIndex(ofTitle: "layout-check-share") else { return }
        expect(
            sidebar.clickMenuItem("Forget This Server", forRow: serverRow),
            "the server's menu item can be picked")
        expect(
            !sidebar.drawnRows().contains("layout-check-share"),
            "and the row goes, got \(sidebar.drawnRows().joined(separator: ", "))")
        expect(favourites.servers().isEmpty, "and it is not remembered any more")

        guard let favouriteRow = sidebar.rowIndex(ofTitle: "Downloads") else { return }
        expect(
            sidebar.clickMenuItem("Remove from Favourites", forRow: favouriteRow),
            "the favourite's menu item can be picked")
        expect(
            !sidebar.drawnRows().contains("Downloads"),
            "and that row goes too, got \(sidebar.drawnRows().joined(separator: ", "))")
    }

    /// More than one row at a time.
    ///
    /// The table refused to hold a second selected row at all, so every action
    /// below was written against one file and quietly stayed that way. These go
    /// through the table's own selection, which is the thing that was wrong.
    private static func selecting(in window: BrowserWindow, fixture: URL) {
        let browser = window.browser
        browser.navigate(to: fixture)
        settle(until: { browser.listedDirectory?.path == fixture.path })

        let all = browser.rowCount
        guard all >= 3 else {
            failures += 1
            print("  FAIL the fixture has enough rows to select several, got \(all)")
            return
        }

        // ⇧↓ from the top: a run of rows.
        browser.selectRange(0..<3)
        expect(
            browser.selectedNames.count == 3,
            "⇧↓ holds three rows, got \(browser.selectedNames.count)")

        // ⌘-click one more, which is the other half of what was missing.
        browser.selectRange(0..<1)
        browser.addToSelection(row: 2)
        expect(
            browser.selectedNames.count == 2,
            "⌘-click adds a row without losing the first, got \(browser.selectedNames.count)")

        browser.selectRange(0..<3)
        expect(
            browser.statusLine.contains("3 of"),
            "the status line counts them, got \(browser.statusLine)")

        // The clipboard, because a selection that cannot be copied is a
        // selection that does nothing.
        browser.copy(nil)
        let copied =
            NSPasteboard.general.readObjects(forClasses: [NSURL.self]) as? [URL] ?? []
        expect(copied.count == 3, "⌘C copies all three, got \(copied.count)")

        // And it survives a reload, which is what the watcher does whenever
        // anything in the folder is written.
        browser.refresh(nil)
        settle(until: { browser.selectedNames.count == 3 })
        expect(
            browser.selectedNames.count == 3,
            "a reload keeps them selected, got \(browser.selectedNames.count)")

        selectingAll(in: window, fixture: fixture)
        knownConnections()
        dropping(in: window, fixture: fixture)
        undoingAMove(in: window, fixture: fixture)
        sorting(in: window, fixture: fixture)
        showingInFinder(in: window, fixture: fixture)
        openingFolders(in: window, fixture: fixture)
        creating(in: window, fixture: fixture)
        sidebarFilter(in: window)
        airDropping(in: window, fixture: fixture)
        connecting(in: window)
        icons(in: window, fixture: fixture)
    }

    /// A file shows the icon of whatever opens it.
    private static func icons(in window: BrowserWindow, fixture: URL) {
        let manager = FileManager.default
        let folder = fixture.appendingPathComponent("iconable")
        try? manager.createDirectory(at: folder, withIntermediateDirectories: true)
        for name in ["page.html", "note.txt"] {
            manager.createFile(
                atPath: folder.appendingPathComponent(name).path, contents: Data("x".utf8))
        }

        let html = folder.appendingPathComponent("page.html")
        let text = folder.appendingPathComponent("note.txt")

        // Against the same resolution the icon uses. The first version of this
        // asked LaunchServices itself, which is a different question — it
        // passed here and failed on a runner where the two disagreed about
        // .txt.
        for file in [html, text] {
            guard let application = FileIcons.openingApplication(for: file) else {
                print("  ..   nothing opens \(file.lastPathComponent) here, skipped")
                continue
            }

            expect(
                sameImage(
                    FileIcons.icon(for: file, isDirectory: false),
                    NSWorkspace.shared.icon(forFile: application.path)),
                "\(file.lastPathComponent) shows \(application.lastPathComponent), which opens it")

            // The substantive claim, and the one that does not depend on which
            // application happens to be installed: it is not the document icon
            // any more.
            expect(
                !sameImage(
                    FileIcons.icon(for: file, isDirectory: false),
                    NSWorkspace.shared.icon(forFile: file.path)),
                "and not the document icon it used to show")
        }

        // And a folder keeps its own, because no application opens a folder
        // and the folder icon carries its colour and its emoji.
        expect(
            sameImage(
                FileIcons.icon(for: folder, isDirectory: true),
                NSWorkspace.shared.icon(forFile: folder.path)),
            "and a folder keeps the one macOS gives it")

        try? manager.removeItem(at: folder)
    }

    /// Connecting to a share says so, and keeps saying so.
    ///
    /// The bug this covers: "connecting…" went through announce(), which
    /// expires after eight seconds so the folder summary can come back. A
    /// mount blocks until the server answers and an unreachable one takes the
    /// whole TCP timeout, so the window went silent for a minute and then
    /// produced an error out of nowhere.
    private static func connecting(in window: BrowserWindow) {
        let browser = window.browser
        let quiet = browser.statusState
        expect(!quiet.busy, "nothing is spinning to begin with")

        browser.beginConnectingForCheck(to: "filer.example")
        let started = browser.statusState
        expect(
            started.text.contains("filer.example"),
            "it names what it is connecting to, got \(started.text)")
        expect(started.busy, "and shows that something is happening")

        // Past the point an announcement would have expired. This is the whole
        // failure: eight seconds of silence, then nothing at all.
        settle(seconds: 9)
        let later = browser.statusState
        expect(
            later.text.contains("filer.example"),
            "and is still saying so nine seconds later, got \(later.text)")
        expect(later.busy, "and still spinning")

        // A second one while the first is going is refused rather than
        // allowed to overwrite it: whichever answered first would stop the
        // spinner for the one still running, which then looks finished.
        browser.connect(to: URL(string: "smb://filer.example/other")!)
        expect(
            browser.statusState.text.contains("one connection at a time"),
            "a second connection is refused while the first is going, got "
                + browser.statusState.text)

        browser.endConnectingForCheck()
        settle(seconds: 0.3)
        expect(!browser.statusState.busy, "and stops when it is over")
    }

    /// AirDrop, in the two places Finder has it.
    ///
    /// Nothing here is sent: sending opens a sheet asking who to, and a check
    /// that opened one would sit there until somebody answered it. What is
    /// checked is that both ways in exist and are offered when they should be.
    private static func airDropping(in window: BrowserWindow, fixture: URL) {
        let sidebar = window.sidebar
        let rows = sidebar.drawnRows()
        expect(
            rows.contains("AirDrop"),
            "AirDrop is in the sidebar, got \(rows.joined(separator: ", "))")
        if let airDrop = rows.firstIndex(of: "AirDrop"),
            let heading = rows.firstIndex(of: "[Locations]")
        {
            expect(airDrop == heading + 1, "at the top of Locations, where Finder keeps it")
        }

        sidebar.filter(by: "airdr")
        expect(
            sidebar.drawnRows().contains("AirDrop"),
            "and the sidebar filter finds it, got \(sidebar.drawnRows().joined(separator: ", "))")
        sidebar.filter(by: "")

        let browser = window.browser
        browser.navigate(to: fixture)
        settle(until: { browser.listedDirectory?.path == fixture.path })
        expect(
            browser.contextMenuTitles.contains("AirDrop"),
            "the right-click menu offers AirDrop, got "
                + browser.contextMenuTitles.joined(separator: ", "))

        browser.clearSelection()
        expect(
            !browser.wouldOffer(#selector(BrowserViewController.airDropSelection(_:))),
            "not with nothing selected")
        guard browser.rowCount > 0 else { return }
        browser.selectRange(0..<1)
        expect(
            browser.wouldOffer(#selector(BrowserViewController.airDropSelection(_:))),
            "and with a file selected it is")

        let inMenu = MainMenu.build().items.compactMap(\.submenu).flatMap(\.items).contains {
            $0.action == #selector(BrowserViewController.airDropSelection(_:))
        }
        expect(inMenu, "and it is in the File menu too")
    }

    /// The sidebar's filter, and that it is the same match as everywhere else.
    private static func sidebarFilter(in window: BrowserWindow) {
        let sidebar = window.sidebar
        let all = sidebar.drawnRows()
        expect(all.contains("Downloads"), "Downloads is in the sidebar to begin with")

        // Letters from the middle, not a prefix and not a run: this is the
        // whole reason the filter is fuzzy rather than `contains`, and thirty
        // favourites is when it matters.
        sidebar.filter(by: "dwn")
        let narrowed = sidebar.drawnRows()
        expect(
            narrowed.contains("Downloads"),
            "dwn finds Downloads, got \(narrowed.joined(separator: ", "))")
        expect(
            narrowed.count < all.count,
            "and leaves out the rest, \(all.count) rows became \(narrowed.count)")
        expect(
            narrowed.contains("(connect)"),
            "Connect to Server stays reachable whatever was typed")

        sidebar.filter(by: "zzzznothing")
        expect(
            sidebar.drawnRows().contains("[No match]"),
            "nothing matching says so, got \(sidebar.drawnRows().joined(separator: ", "))")

        sidebar.filter(by: "")
        expect(
            sidebar.drawnRows() == all,
            "and clearing it puts everything back, \(sidebar.drawnRows().count) of \(all.count)")
    }

    /// The list of known servers in the connect sheet.
    ///
    /// Built directly rather than through the sheet, which is an NSAlert and
    /// runs modal: a check that opened one would sit there until somebody
    /// clicked it. The list is the part that was wrong.
    private static func knownConnections() {
        let servers = [
            "smb://filer97.sbb.ch/projects",
            "smb://sapn@testfiler-prod-sigma.sbb.ch/data",
            "nfs://svm-t-s-a-f-002.sbb.ch/export/home",
            "smb://filer97.sbb.ch/downloads",
        ].compactMap(URL.init(string:))

        let list = KnownConnections(servers: servers)
        expect(list.drawnRows.count == 4, "all four are listed, got \(list.drawnRows.count)")

        // The share, not the whole absoluteString. The popup this replaces
        // showed smb://sapn@testfiler-…/data in a control 360 points wide.
        expect(
            list.drawnRows.contains { $0.contains("projects") },
            "a row names its share, got \(list.drawnRows.joined(separator: " | "))")
        expect(
            list.drawnRows.contains { $0.contains("sapn@") },
            "and carries the user, which picking one used to drop")
        expect(
            !list.drawnRows.contains { $0.contains("smb://") },
            "and does not repeat the scheme that is on the button above it")

        // The same match as every other filter in pfadi.
        list.filter(by: "dwn")
        expect(
            list.drawnRows == ["filer97.sbb.ch  ·  downloads"],
            "dwn finds downloads here too, got \(list.drawnRows.joined(separator: " | "))")

        list.filter(by: "zzzznothing")
        expect(list.drawnRows.isEmpty, "and nothing matching leaves it empty")

        list.filter(by: "")
        expect(list.drawnRows.count == 4, "clearing it puts them back")

        // Choosing one, which is what the popup could only do with a mouse.
        var chosen: URL?
        list.onChoose = { chosen = $0 }
        expect(list.chooseRow(0), "a row can be chosen")
        expect(chosen != nil, "and it reports which, got \(chosen?.absoluteString ?? "nothing")")
    }

    /// ⌘A, which did nothing anywhere because nothing sent it.
    private static func selectingAll(in window: BrowserWindow, fixture: URL) {
        let browser = window.browser
        browser.navigate(to: fixture)
        settle(until: { browser.listedDirectory?.path == fixture.path })
        guard browser.rowCount >= 2 else {
            print("  ..   not enough rows to select all of, skipped")
            return
        }

        browser.clearSelection()
        expect(browser.selectedNames.isEmpty, "nothing selected to begin with")

        expect(browser.selectAllRows(), "the list answers Select All")
        settle(seconds: 0.2)
        expect(
            browser.selectedNames.count == browser.rowCount,
            "and it selects every row, \(browser.selectedNames.count) of \(browser.rowCount)")

        // The menu item itself, because a working responder chain and a menu
        // that sends nothing down it are different things — and the missing
        // menu item was the whole bug.
        let sends = MainMenu.build().items.compactMap(\.submenu).flatMap(\.items).contains {
            $0.action == #selector(NSText.selectAll(_:)) && $0.keyEquivalent == "a"
                && $0.keyEquivalentModifierMask == [.command]
        }
        expect(sends, "and ⌘A in the menu is what sends it")
    }

    /// Making a folder and making a file, from the menu people reach for.
    private static func creating(in window: BrowserWindow, fixture: URL) {
        let browser = window.browser
        let made = fixture.appendingPathComponent("made-here")
        try? FileManager.default.createDirectory(at: made, withIntermediateDirectories: true)

        browser.navigate(to: made)
        settle(until: { browser.listedDirectory?.path == made.path })
        expect(browser.rowCount == 0, "an empty folder to make things in")

        expect(browser.clickContextMenuItem("New Folder"), "New Folder is in the right-click menu")
        settle(until: { browser.rowIndex(of: "untitled folder") != nil }, seconds: 5)
        expect(
            browser.rowIndex(of: "untitled folder") != nil,
            "and makes one, rows are \(browser.listedNames.joined(separator: ", "))")

        expect(browser.clickContextMenuItem("New File"), "New File is there too")
        settle(until: { browser.rowIndex(of: "untitled.txt") != nil }, seconds: 5)
        expect(
            browser.rowIndex(of: "untitled.txt") != nil,
            "and makes one, rows are \(browser.listedNames.joined(separator: ", "))")

        // Twice, because the number goes before the extension and getting that
        // wrong produces "untitled.txt 2", which is a name with a space and a
        // digit inside its extension.
        expect(browser.clickContextMenuItem("New File"), "asked for a second file")
        settle(until: { browser.rowIndex(of: "untitled 2.txt") != nil }, seconds: 5)
        expect(
            browser.rowIndex(of: "untitled 2.txt") != nil,
            "the second is untitled 2.txt, rows are \(browser.listedNames.joined(separator: ", "))")

        try? FileManager.default.removeItem(at: made)
    }

    /// A double click on a folder goes into it.
    ///
    /// There was no check for this at all, which is how it could be broken in
    /// a whole tree without anything noticing. Return runs the same code, so
    /// this covers both.
    private static func openingFolders(in window: BrowserWindow, fixture: URL) {
        let browser = window.browser
        let manager = FileManager.default
        let inside = fixture.appendingPathComponent("openable")
        try? manager.createDirectory(at: inside, withIntermediateDirectories: true)
        manager.createFile(atPath: inside.appendingPathComponent("x.txt").path, contents: Data())

        browser.navigate(to: fixture)
        browser.refresh(nil)
        settle(until: { browser.rowIndex(of: "openable") != nil })

        guard let row = browser.rowIndex(of: "openable") else {
            failures += 1
            print("  FAIL the folder to open is listed")
            return
        }
        // The two things that were actually wrong, asked directly. A synthetic
        // double click cannot be checked here: NSTableView's mouseDown runs a
        // tracking loop waiting for a mouse-up only the window server can
        // deliver, so driving it hangs.
        expect(
            !browser.hasEditableColumn,
            "no column claims to be editable, which is what silences doubleAction")

        // That the table is wired to us at all, which is the part a patch
        // removed and this restores.
        let wiring = browser.doubleClickWiring
        expect(
            wiring.action == #selector(BrowserViewController.openSelection),
            "the table's double-click action is the one that opens things, got "
                + (wiring.action.map(NSStringFromSelector) ?? "none"))
        expect(wiring.target === browser, "and it is sent to this window")
        expect(
            !browser.wouldBeginEditing(row: row),
            "and clicking an already-selected row does not start a rename, "
                + "which is what ate the click")

        browser.selectRange(row..<(row + 1))
        browser.activateSelection()
        settle(until: { browser.listedDirectory?.path == inside.path }, seconds: 5)
        expect(
            same(browser.currentDirectory, inside),
            "a double click on a folder goes into it, got \(browser.currentDirectory.path)")

        // And again with a reload in flight, which is the state the real one
        // was in when it took three tries. The listing is read on a worker, so
        // this cannot promise the reload lands exactly between the two clicks
        // — what it does promise is that one being under way does not stop the
        // click working.
        browser.navigate(to: fixture)
        settle(until: { browser.rowIndex(of: "openable") != nil })
        guard let again = browser.rowIndex(of: "openable") else { return }
        browser.reloadAsWatcherWould()
        browser.selectRange(again..<(again + 1))
        browser.activateSelection()
        settle(until: { browser.listedDirectory?.path == inside.path }, seconds: 5)
        expect(
            same(browser.currentDirectory, inside),
            "and still does with a reload in flight, got " + browser.currentDirectory.path)

        // Two rows picked, then one of them double-clicked: both open, the way
        // it does everywhere else. Forcing the selection down to the row under
        // the pointer would have thrown the other one away.
        browser.navigate(to: fixture)
        settle(until: { browser.rowIndex(of: "openable") != nil })
        if browser.rowCount >= 2 {
            browser.selectRange(0..<2)
            let picked = browser.selectedNames
            browser.activateSelection()
            settle(seconds: 0.4)
            expect(
                browser.selectedNames == picked || browser.listedDirectory?.path != fixture.path,
                "a double click inside a selection keeps it, had \(picked.count)")
        }

        // Nothing may rebuild the table while somebody is clicking in it. A
        // rebuild replaces the cell views, and a cell replaced under the
        // pointer ends the click sequence in progress: in a cloud folder the
        // measurements arrive in a trickle and a double click had to be tried
        // three times before one landed between two of them.
        browser.navigate(to: fixture)
        settle(until: { browser.listedDirectory?.path == fixture.path })
        // By name, so a re-sort by a size that arrives later cannot be mistaken
        // for a rebuild nobody asked for.
        browser.clickColumnHeader("name")
        settle(seconds: 1)
        let quiet = browser.reloadCount

        // What the watcher asks for, which is only that the listing be read
        // again. Deliberately not refresh, which also throws the measured
        // folder sizes away and has every right to redraw.
        browser.reloadAsWatcherWould()
        settle(seconds: 1.5)
        expect(
            browser.reloadCount == quiet,
            "a reload that changes nothing rebuilds nothing, \(quiet) then "
                + "\(browser.reloadCount)")

        // And the measurements landing afterwards must not do it either.
        let afterSizes = browser.reloadCount
        settle(seconds: 2)
        expect(
            browser.reloadCount == afterSizes,
            "nor do the folder sizes arriving, \(afterSizes) then \(browser.reloadCount)")

        // And on a folder somebody names, which is how a tree that behaves
        // differently — a cloud mount, a network share — gets looked at
        // without inventing one that cannot be made on a runner.
        guard let named = ProcessInfo.processInfo.environment["PFADI_CHECK_FOLDER"] else { return }
        let target = URL(fileURLWithPath: named)
        print("  ..   and in \(target.path)")

        browser.navigate(to: target)
        settle(until: { browser.listedDirectory?.path == target.path }, seconds: 15)
        expect(
            browser.rowCount > 0,
            "it lists something, got \(browser.rowCount) rows")

        guard let folder = browser.firstFolderName else {
            // Not a failure. Somebody pointed this at a folder with no folders
            // in it, and reporting that as a defect in pfadi would be noise
            // about the environment rather than about the code.
            print("  ..   no folder inside it to open, skipped")
            return
        }
        guard let namedRow = browser.rowIndex(of: folder) else { return }
        browser.selectRange(namedRow..<(namedRow + 1))
        browser.activateSelection()

        let expected = target.appendingPathComponent(folder)
        settle(until: { browser.listedDirectory?.path == expected.path }, seconds: 15)
        expect(
            same(browser.currentDirectory, expected),
            "opening \(folder) goes into it, got \(browser.currentDirectory.path)")
        expect(
            browser.listedDirectory?.path == expected.path,
            "and it is listed, got \(browser.listedDirectory?.path ?? "nothing")")
    }

    /// Show in Finder has to reach Finder.
    ///
    /// The polite call, `activateFileViewerSelecting`, honours the NSFileViewer
    /// preference. Once `pfadi-default apply` points that at pfadi, the menu
    /// item inside pfadi opened pfadi: a command that does nothing and looks
    /// like a bug.
    ///
    /// Checked by asking who took the request, not by looking for a window.
    /// A window title needs Screen Recording permission, which a CI runner does
    /// not have and a file browser should never ask for — the first version of
    /// this check did look, passed here and failed there.
    private static func showingInFinder(in window: BrowserWindow, fixture: URL) {
        let browser = window.browser
        browser.navigate(to: fixture)
        settle(until: { browser.listedDirectory?.path == fixture.path })

        // Nothing selected, so the target is the folder on screen rather than
        // whichever row the check before this one left highlighted.
        browser.clearSelection()

        let before = pfadiWindowCount()
        var receiver: String?
        var answered = false
        browser.showInFinder { identifier in
            receiver = identifier
            answered = true
        }
        settle(until: { answered }, seconds: 10)

        expect(answered, "the request was answered")
        expect(
            receiver == "com.apple.finder",
            "and Finder took it, got \(receiver ?? "nobody")")

        // The thing that was wrong: another window here, on the same folder,
        // in the application the person is already looking at.
        expect(
            pfadiWindowCount() == before,
            "no second pfadi window, had \(before) and now \(pfadiWindowCount())")
    }

    /// How many windows this application has, asked of the application itself.
    ///
    /// `NSApp.windows` rather than the system window list, which needs a
    /// permission to say anything useful.
    private static func pfadiWindowCount() -> Int {
        NSApp.windows.filter(\.isVisible).count
    }

    /// Clicking a column header, which is the only way anybody sorts anything.
    private static func sorting(in window: BrowserWindow, fixture: URL) {
        let browser = window.browser
        let manager = FileManager.default
        let folder = fixture.appendingPathComponent("sortable")
        try? manager.removeItem(at: folder)
        try? manager.createDirectory(at: folder, withIntermediateDirectories: true)

        // Deliberately in an order where name, size and date all disagree.
        // Named so that name order and size order disagree: with the sizes
        // ascending as zulu, alpha, mike, a check of the name header that
        // expected the size order would pass without the header working.
        for (name, bytes) in [("mike.bin", 64), ("zulu.bin", 40_000), ("alpha.bin", 4_000)] {
            manager.createFile(
                atPath: folder.appendingPathComponent(name).path,
                contents: Data(repeating: 0x61, count: bytes))
        }

        browser.navigate(to: folder)
        settle(until: { browser.listedDirectory?.path == folder.path && browser.rowCount == 3 })
        expect(browser.rowCount == 3, "three files to sort, got \(browser.rowCount)")

        expect(browser.clickColumnHeader("size"), "the size header can be clicked")
        settle(until: { browser.listedNames.first == "mike.bin" }, seconds: 3)
        expect(
            browser.listedNames == ["mike.bin", "alpha.bin", "zulu.bin"],
            "smallest first, got \(browser.listedNames.joined(separator: " "))")

        expect(browser.clickColumnHeader("size"), "and clicked again")
        settle(until: { browser.listedNames.first == "zulu.bin" }, seconds: 3)
        expect(
            browser.listedNames == ["zulu.bin", "alpha.bin", "mike.bin"],
            "largest first, got \(browser.listedNames.joined(separator: " "))")

        expect(browser.clickColumnHeader("name"), "the name header too")
        settle(until: { browser.listedNames.first == "alpha.bin" }, seconds: 3)
        expect(
            browser.listedNames == ["alpha.bin", "mike.bin", "zulu.bin"],
            "by name, which is a different order, got "
                + browser.listedNames.joined(separator: " "))

        expect(browser.clickColumnHeader("modified"), "and the modified header")
        settle(seconds: 0.5)
        expect(
            browser.listedNames.count == 3,
            "which still lists everything, got \(browser.listedNames.count)")

        // Folders have to sort by size too. Before they were measured they had
        // no size at all, so they stayed pinned to the top in name order and
        // sorting by size looked like it did nothing.
        let manager2 = FileManager.default
        for (name, bytes) in [("a-big", 30_000), ("z-small", 100)] {
            let sub = folder.appendingPathComponent(name)
            try? manager2.createDirectory(at: sub, withIntermediateDirectories: true)
            manager2.createFile(
                atPath: sub.appendingPathComponent("payload.bin").path,
                contents: Data(repeating: 0x61, count: bytes))
        }
        browser.refresh(nil)
        settle(until: { browser.rowIndex(of: "z-small") != nil })

        // Among the files, not above them. A block of folders at the top is the
        // one answer a size sort cannot give: 30 KB of folder belongs between
        // the 4 KB file and the 40 KB one, wherever that lands it.
        let bySize = ["mike.bin", "z-small", "alpha.bin", "a-big", "zulu.bin"]
        expect(browser.clickColumnHeader("size"), "sorted by size again")
        settle(until: { browser.listedNames == bySize }, seconds: 8)
        expect(
            browser.listedNames == bySize,
            "the folders sort among the files by what they measured, got "
                + browser.listedNames.joined(separator: " "))

        expect(browser.clickColumnHeader("size"), "and the other way round")
        settle(until: { browser.listedNames == bySize.reversed() }, seconds: 8)
        expect(
            browser.listedNames == bySize.reversed(),
            "and the same order upside down, got " + browser.listedNames.joined(separator: " "))

        // Created is covered by the header-menu check below, which goes
        // through the same gate every other column does.
        headerMenu(in: window)
        pathBarClicks(in: window, fixture: fixture)
        refusedTrash(in: window)
    }

    /// The right-click menu on the column headers, and what it offers.
    private static func headerMenu(in window: BrowserWindow) {
        let browser = window.browser
        let before = browser.visibleColumns
        expect(
            before.contains("name"), "the name column is on, got \(before.joined(separator: " "))")

        // Through the header view's own right-click handling, not by reading
        // the menu property. Those are different questions, and the difference
        // is the whole bug: `menu(for:)` handed the menu back while a
        // two-finger tap on the real headers did nothing, because
        // NSTableHeaderView takes the right button for itself.
        guard let menu = browser.headerMenuForRightClick() else {
            failures += 1
            print("  FAIL a right-click on the column headers opens a menu")
            return
        }
        expect(true, "a right-click on the column headers opens a menu")

        // Everything there is, not only the four it started with.
        let offered = Set(menu.items.compactMap { $0.representedObject as? String })
        for column in ListingColumn.allCases {
            expect(offered.contains(column.rawValue), "\(column.title) is in the menu")
        }

        // On, and off again.
        expect(browser.pickColumnFromHeaderMenu(.permissions), "Permissions can be picked")
        expect(
            browser.visibleColumns.contains("permissions"),
            "and appears, got \(browser.visibleColumns.joined(separator: " "))")
        settle(seconds: 0.6)
        expect(
            browser.cellText(row: 0, column: .permissions).hasPrefix("d")
                || browser.cellText(row: 0, column: .permissions).hasPrefix("-"),
            "with something that reads like a mode, got "
                + browser.cellText(row: 0, column: .permissions))

        expect(browser.pickColumnFromHeaderMenu(.owner), "Owner too")
        settle(seconds: 0.6)
        expect(
            !browser.cellText(row: 0, column: .owner).isEmpty,
            "and it names somebody, got \(browser.cellText(row: 0, column: .owner))")

        expect(browser.pickColumnFromHeaderMenu(.kind), "and Kind")
        settle(seconds: 0.6)
        expect(
            !browser.cellText(row: 0, column: .kind).isEmpty,
            "which the system fills in, got \(browser.cellText(row: 0, column: .kind))")

        for column in [ListingColumn.permissions, .owner, .kind] {
            browser.pickColumnFromHeaderMenu(column)
        }

        // Name has to stay: a list of sizes and dates with nothing saying
        // which file they belong to is not a list.
        browser.pickColumnFromHeaderMenu(.name)
        expect(browser.visibleColumns.contains("name"), "the name column cannot be hidden")
        expect(
            browser.bannerMessage.contains("name column"),
            "and says so where somebody will see it, got \(browser.bannerMessage)")

        expect(
            browser.visibleColumns == before,
            "everything is back as it was, got \(browser.visibleColumns.joined(separator: " "))")
    }

    /// Double-clicking a folder in the path bar.
    ///
    /// It was written to navigate and could never run: the sibling menu opened
    /// on the first click and took the second one with it.
    private static func pathBarClicks(in window: BrowserWindow, fixture: URL) {
        let browser = window.browser
        let parent = fixture.deletingLastPathComponent()

        browser.navigate(to: fixture)
        settle(until: { browser.listedDirectory?.path == fixture.path })

        expect(
            browser.clickPathComponent(parent.path, clicks: 2),
            "the enclosing folder is in the bar")
        expect(
            same(browser.currentDirectory, parent),
            "a double click goes straight there, got \(browser.currentDirectory.path)")
    }

    /// Trashing a selection where the system refuses part of it.
    private static func refusedTrash(in window: BrowserWindow) {
        let browser = window.browser
        let home = FileManager.default.homeDirectoryForCurrentUser

        // A real one, made here, beside one macOS will not give up. Trashing
        // used to stop at the first refusal, so the file that could have gone
        // stayed put and the message was about the whole selection.
        let mine = home.appendingPathComponent(
            "pfadi-check-\(ProcessInfo.processInfo.processIdentifier).txt")
        FileManager.default.createFile(atPath: mine.path, contents: Data("x".utf8))
        defer { try? FileManager.default.removeItem(at: mine) }

        browser.navigate(to: home)
        settle(until: { browser.rowIndex(of: mine.lastPathComponent) != nil }, seconds: 5)

        guard let mineRow = browser.rowIndex(of: mine.lastPathComponent),
            let documentsRow = browser.rowIndex(of: "Documents")
        else {
            failures += 1
            print("  FAIL both the file and Documents are listed in home")
            return
        }

        browser.selectRange(mineRow..<(mineRow + 1))
        browser.addToSelection(row: documentsRow)
        expect(browser.selectedNames.count == 2, "both are selected")

        browser.moveToTrash(nil)
        settle(seconds: 1)

        expect(
            !FileManager.default.fileExists(atPath: mine.path),
            "the one that could go, went")
        expect(
            FileManager.default.fileExists(atPath: home.appendingPathComponent("Documents").path),
            "and Documents is still there")
        expect(
            browser.statusLine.contains("Documents"),
            "the message names what was refused, got \(browser.statusLine)")
        expect(
            browser.statusLine.contains("macOS does not let"),
            "and says why rather than quoting a permission error")

        // The status line is eleven points of grey at the bottom of the
        // window. A refusal reported only there reads, from where anybody is
        // looking, as nothing having happened.
        expect(
            browser.bannerMessage.contains("Documents"),
            "the banner says it too, got \(browser.bannerMessage)")

        // And it goes when you leave, rather than following you into a folder
        // it has nothing to do with.
        browser.navigate(to: FileManager.default.temporaryDirectory)
        settle(seconds: 0.4)
        expect(browser.bannerMessage.isEmpty, "and clears on the way out")
    }

    /// Dropping several files at once, copy and move.
    ///
    /// The drag itself is AppKit's: it asks for one pasteboard writer per
    /// selected row, so a five-row drag really does arrive with five URLs. What
    /// is checked here is everything after that, which is ours.
    private static func dropping(in window: BrowserWindow, fixture: URL) {
        let browser = window.browser
        let manager = FileManager.default
        let source = fixture.appendingPathComponent("from")
        let into = fixture.appendingPathComponent("into")
        try? manager.createDirectory(at: source, withIntermediateDirectories: true)
        try? manager.createDirectory(at: into, withIntermediateDirectories: true)

        let files = ["one.txt", "two.txt", "three.txt"].map {
            source.appendingPathComponent($0)
        }
        for file in files { manager.createFile(atPath: file.path, contents: Data("x".utf8)) }

        browser.navigate(to: fixture)
        // For the row, not for the folder: this window is already showing this
        // folder, so waiting on `listedDirectory` is satisfied at once by the
        // listing taken before these folders were made.
        browser.refresh(nil)
        settle(until: { browser.rowIndex(of: "into") != nil })

        // Dropping on a folder row targets that folder; dropping between rows
        // targets the folder on screen.
        guard let intoRow = browser.rowIndex(of: "into") else {
            failures += 1
            print("  FAIL the destination folder is in the list")
            return
        }
        // Resolved on both sides: the listing's URLs come back through
        // /private/var and the fixture's do not, because /var is a symlink.
        // Comparing the two spellings is a check failing over nothing.
        let onFolder = browser.dropDestination(row: intoRow, operation: .on)
        expect(
            same(onFolder, into),
            "a drop on a folder row goes into that folder, got \(onFolder.path)")
        expect(
            same(browser.dropDestination(row: intoRow, operation: .above), fixture),
            "and a drop between rows goes into the folder on screen")

        expect(
            browser.drop(files, into: into, kind: .copy),
            "three files dropped at once are accepted")
        settle(until: { browser.statusLine.contains("3 items") }, seconds: 10)
        expect(
            browser.statusLine.contains("3 items"),
            "and all three arrive, got \(browser.statusLine)")
        expect(
            (try? manager.contentsOfDirectory(atPath: into.path).count) == 3,
            "which is what is actually on the disk")

        // And a move, because that is the other half of a drag and it is the
        // half that can lose files rather than merely duplicate them.
        let elsewhere = fixture.appendingPathComponent("moved")
        try? manager.createDirectory(at: elsewhere, withIntermediateDirectories: true)
        expect(
            browser.drop(files, into: elsewhere, kind: .move),
            "and three moved at once are accepted too")
        settle(
            until: { (try? manager.contentsOfDirectory(atPath: elsewhere.path).count) == 3 },
            seconds: 10)
        expect(
            (try? manager.contentsOfDirectory(atPath: elsewhere.path).count) == 3,
            "all three arrive")
        expect(
            (try? manager.contentsOfDirectory(atPath: source.path).count) == 0,
            "and none is left behind where they came from")

        // Whether a drop is allowed is asked about where it would land, and the
        // row and the folder on screen come apart in both directions: a writable
        // folder can hold a row nothing may be written into, and /Volumes
        // refuses everything itself while the volumes mounted under it take
        // files.
        let realProbe = browser.writableProbe
        defer { browser.writableProbe = realProbe }
        browser.writableProbe = { $0.lastPathComponent != "into" }
        expect(
            !browser.canWrite(into: into),
            "a folder row nothing may be written into refuses the drop")
        expect(
            browser.canWrite(into: elsewhere),
            "while the writable row beside it still takes one")
        browser.writableProbe = { _ in false }
        expect(
            browser.canWrite(into: browser.currentDirectory),
            "and the folder on screen keeps the answer its own listing gave")
    }

    /// ⌘Z after a move, when a file has nowhere to go back to.
    ///
    /// Through the window's own undo, because that is where it went wrong: the
    /// folder the move had made was thrown away whether or not the files had
    /// gone back, and what had not gone back went with it. After a move that is
    /// the only one there is.
    private static func undoingAMove(in window: BrowserWindow, fixture: URL) {
        let browser = window.browser
        let manager = FileManager.default
        let album = fixture.appendingPathComponent("album")
        let archive = fixture.appendingPathComponent("archive")
        for folder in [album, archive] {
            try? manager.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        defer {
            for folder in [album, archive] { try? manager.removeItem(at: folder) }
        }
        let home = album.appendingPathComponent("photo.txt")
        let arrived = archive.appendingPathComponent("album/photo.txt")
        manager.createFile(atPath: home.path, contents: Data("the only one".utf8))

        browser.navigate(to: fixture)
        settle(until: { browser.listedDirectory?.path == fixture.path })
        expect(
            browser.drop([album], into: archive, kind: .move),
            "a folder dropped as a move is accepted")
        settle(until: { browser.statusLine.contains("moved, 2 items") }, seconds: 10)
        expect(
            manager.fileExists(atPath: arrived.path) && !manager.fileExists(atPath: album.path),
            "and it is over there and no longer here, got \(browser.statusLine)")

        // Somebody uses the name again before anybody thinks of undoing it.
        try? manager.createDirectory(at: album, withIntermediateDirectories: true)
        manager.createFile(atPath: home.path, contents: Data("a newer one".utf8))

        guard let undo = browser.undoManager, undo.canUndo else {
            failures += 1
            print("  FAIL the move can be undone")
            return
        }
        undo.undo()
        settle(seconds: 0.4)
        expect(
            (try? String(contentsOf: arrived, encoding: .utf8)) == "the only one",
            "⌘Z leaves the file it could not put back, and the folder that file is in")
        expect(
            (try? String(contentsOf: home, encoding: .utf8)) == "a newer one",
            "and the one that has the name now is untouched")
        expect(
            browser.bannerMessage.contains("photo.txt"),
            "and the band says which one stayed, got \(browser.bannerMessage)")
        browser.dismissNotice()
    }

    /// What another application's "Reveal in Finder" ends up doing here.
    ///
    /// The path it takes is the same one: a URL arrives, the delegate decides
    /// what it means, and the window is asked to show it. Going through
    /// `AppDelegate.target(for:)` rather than calling `reveal` directly is the
    /// point — the decision is the part that was worth getting wrong.
    private static func revealing(in window: BrowserWindow, fixture: URL) {
        let browser = window.browser
        let file = fixture.appendingPathComponent("notes.txt")

        // From somewhere else entirely, so this is not passing because the
        // folder was already on screen — and deliberately WITHOUT waiting for
        // that listing to arrive. A reveal asked for while a navigation is in
        // flight is the case that was broken: what is drawn and where we are
        // going disagree, and the shortcut in reveal took the first for the
        // second. It passed here and failed on a runner, which is slower.
        browser.navigate(to: FileManager.default.homeDirectoryForCurrentUser)

        guard let target = AppDelegate.target(for: PfadiURL.reveal(file)) else {
            failures += 1
            print("  FAIL a pfadi://reveal URL is understood")
            return
        }
        expect(target == .file(file.standardizedFileURL), "a reveal URL names the file")

        window.go(to: target)
        settle(until: { browser.selectedName == "notes.txt" })
        expect(
            browser.currentDirectory.path == fixture.path,
            "revealing opens the folder holding it, got \(browser.currentDirectory.path)")
        expect(
            browser.selectedName == "notes.txt",
            "and selects the file, got \(browser.selectedName ?? "nothing")")

        // A plain file URL, which is what a drop on the Dock icon sends.
        let dropped = AppDelegate.target(for: fixture.appendingPathComponent("report.txt"))
        expect(dropped != nil, "a dropped file is understood too")
        if let dropped {
            window.go(to: dropped)
            settle(until: { browser.selectedName == "report.txt" })
            expect(browser.selectedName == "report.txt", "and it is the one selected")
        }

        // A folder URL means open, not select. The two are indistinguishable
        // once they are both file URLs, which is why the scheme exists.
        expect(
            AppDelegate.target(for: fixture) == .directory(PathCompletion.directoryURL(fixture)),
            "a folder URL still means open it")
    }

    /// Folder sizes: measured for what is on screen, and nothing blocking.
    private static func sizing(in window: BrowserWindow, fixture: URL) {
        let browser = window.browser
        let manager = FileManager.default
        let sub = fixture.appendingPathComponent("measured")
        try? manager.createDirectory(at: sub, withIntermediateDirectories: true)
        try? Data(repeating: 0x61, count: 8192)
            .write(to: sub.appendingPathComponent("payload.bin"))

        browser.refresh(nil)
        settle(until: { browser.rowCount == 5 })
        expect(browser.rowCount == 5, "the new folder is listed, got \(browser.rowCount)")

        settle(until: { browser.measuredSize(of: "measured") != nil }, seconds: 5)
        guard let measured = browser.measuredSize(of: "measured") else {
            failures += 1
            print("  FAIL the folder on screen gets measured")
            return
        }
        expect(measured.complete, "a small folder is measured completely")
        expect(
            measured.bytes >= 8192,
            "and reports what is in it, got \(measured.bytes) of at least 8192")

        // Left in place: the whole fixture goes at the end of behaviour(), and
        // deleting it here pulled a row out from under the selection check
        // that runs next, which then failed for the wrong reason.
    }

    /// Whether two icons draw the same thing.
    ///
    /// Rendered into identical bitmaps rather than compared as TIFF data. An
    /// NSImage carries many representations, `icon(forFile:)` hands back a
    /// shared instance, and setting `size` on one mutates it for everybody —
    /// so comparing the data compares bookkeeping as much as pixels, and did:
    /// the same pair matched here and differed on a runner.
    private static func sameImage(_ left: NSImage, _ right: NSImage) -> Bool {
        guard let a = pixels(of: left), let b = pixels(of: right) else { return false }
        return a == b
    }

    private static func pixels(of image: NSImage) -> Data? {
        let size = NSSize(width: 32, height: 32)
        guard
            let rep = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return nil }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        // A copy, so the shared instance NSWorkspace handed over is not
        // resized underneath whoever else is drawing it.
        let copy = image.copy() as? NSImage ?? image
        copy.draw(in: NSRect(origin: .zero, size: size))
        NSGraphicsContext.restoreGraphicsState()

        return rep.representation(using: .png, properties: [:])
    }

    /// Whether two URLs are the same place, symlinks and all.
    private static func same(_ left: URL, _ right: URL) -> Bool {
        left.resolvingSymlinksInPath().path == right.resolvingSymlinksInPath().path
    }

    private static func ambiguousViews(in view: NSView?) -> [String] {
        guard let view else { return [] }
        var found: [String] = []
        if view.hasAmbiguousLayout {
            found.append(String(describing: type(of: view)))
        }
        for subview in view.subviews {
            found += ambiguousViews(in: subview)
        }
        return found
    }

    /// A folder with known contents, so the counts below mean something
    /// wherever this runs.
    private static func makeFixture() -> URL? {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("pfadi-check-\(ProcessInfo.processInfo.processIdentifier)")
        let manager = FileManager.default
        try? manager.removeItem(at: root)
        guard (try? manager.createDirectory(at: root, withIntermediateDirectories: true)) != nil
        else { return nil }

        // Two that the filter should find, one it should not, and a dotfile
        // that is only there at all because dotfiles are shown by default.
        for name in ["report.txt", "report-2.txt", "notes.txt", ".hidden"] {
            manager.createFile(
                atPath: root.appendingPathComponent(name).path, contents: Data("x".utf8))
        }
        return URL(fileURLWithPath: root.path, isDirectory: true)
    }

    /// Lets the listing arrive.
    ///
    /// Reading a folder happens on a worker and is applied on the main queue,
    /// which is the whole point: a slow mount must not freeze the window. That
    /// also means nothing arrives unless the main queue is turning, and in a
    /// check there is no run loop doing it.
    private static func settle(until ready: () -> Bool = { false }, seconds: Double = 2) {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            if ready() { return }
        }
    }

    private static func expect(_ condition: Bool, _ what: String) {
        if condition {
            print("  ok   \(what)")
        } else {
            failures += 1
            print("  FAIL \(what)")
        }
    }
}
