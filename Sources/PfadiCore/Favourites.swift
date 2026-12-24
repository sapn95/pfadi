import Foundation

/// The folders in the sidebar.
///
/// Stored as paths rather than bookmarks. A bookmark would survive a rename,
/// which sounds better until you remember that this list is mostly `~/git` and
/// `~/Downloads`: paths people know by heart and would look for by name.
public final class Favourites {
    private let preferences: Preferences
    private let fileManager: FileManager

    public init(preferences: Preferences = Preferences(), fileManager: FileManager = .default) {
        self.preferences = preferences
        self.fileManager = fileManager
    }

    /// What a first launch starts with. Everything here is a folder macOS
    /// makes for you, so it exists on any Mac.
    public static func defaults(home: URL) -> [String] {
        ["Desktop", "Documents", "Downloads"]
            .map { home.appendingPathComponent($0).path }
            .reduce(into: [home.path]) { $0.append($1) }
            // The root, because a file browser that cannot get to / is a
            // browser for one folder tree. Everything outside home lives up
            // there: /etc, /opt, /Volumes, and whatever a share was mounted on.
            + ["/Applications", "/"]
    }

    /// The stored list, seeded on first use.
    public var paths: [String] {
        get {
            preferences.favourites
                ?? Self.defaults(home: fileManager.homeDirectoryForCurrentUser)
        }
        set { preferences.favourites = newValue }
    }

    /// The list as it should be drawn: existing directories only.
    ///
    /// A favourite can be deleted, renamed or unmounted between launches.
    /// Drawing a row that beeps when clicked is worse than not drawing it, and
    /// the entry stays in the stored list in case the volume comes back.
    public var visible: [URL] {
        paths.compactMap { path in
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: path, isDirectory: &isDirectory),
                isDirectory.boolValue
            else { return nil }
            return URL(fileURLWithPath: path, isDirectory: true)
        }
    }

    /// Adds a folder, unless it is already there. Returns whether it was added,
    /// so the caller can say "already in the sidebar" rather than nothing.
    @discardableResult
    public func add(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path
        guard !paths.contains(path) else { return false }
        paths.append(path)
        return true
    }

    @discardableResult
    public func remove(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path
        guard let index = paths.firstIndex(of: path) else { return false }
        paths.remove(at: index)
        return true
    }

    /// Puts `url` at a particular place in the list, moving it if it is
    /// already there. Dragging a favourite that is already a favourite is a
    /// reorder, not a duplicate.
    public func insert(_ url: URL, at index: Int) {
        let path = url.standardizedFileURL.path
        var updated = paths.filter { $0 != path }
        updated.insert(path, at: min(max(index, 0), updated.count))
        paths = updated
    }

    public func contains(_ url: URL) -> Bool {
        paths.contains(url.standardizedFileURL.path)
    }

    /// How many folders to remember. Long enough to cover a working day,
    /// short enough that the sidebar stays a sidebar.
    public static let recentsLimit = 10

    /// Records arriving somewhere, newest first and without repeats.
    public func remember(_ url: URL) {
        let path = url.standardizedFileURL.path
        // Home is where a window opens when nothing else is known, so listing
        // it as somewhere you recently chose to go is noise.
        guard path != fileManager.homeDirectoryForCurrentUser.path else { return }

        var updated = preferences.recents.filter { $0 != path }
        updated.insert(path, at: 0)
        preferences.recents = Array(updated.prefix(Self.recentsLimit))
    }

    /// Recently visited folders that are still there.
    public func recents() -> [URL] {
        preferences.recents.compactMap { path in
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: path, isDirectory: &isDirectory),
                isDirectory.boolValue
            else { return nil }
            return URL(fileURLWithPath: path, isDirectory: true)
        }
    }

    /// Records a share that was connected to, so getting back to it is a
    /// click rather than remembering how it was spelled.
    ///
    /// Without a password that was typed into the address: this list is a
    /// plain preference file.
    public func rememberServer(_ url: URL) {
        let clean = NetworkShare.withoutPassword(url)
        // Not kept at all rather than kept with it, should the cut ever fail.
        guard clean.password == nil else { return }
        let text = clean.absoluteString
        var updated = storedServers().filter { $0 != text }
        updated.insert(text, at: 0)
        preferences.servers = Array(updated.prefix(Self.recentsLimit))
    }

    /// Takes one back out.
    ///
    /// There was no way to. A server typed once with a spelling mistake stayed
    /// in the list for good, and the list is the thing you scroll past every
    /// time you connect.
    @discardableResult
    public func forgetServer(_ url: URL) -> Bool {
        let text = NetworkShare.withoutPassword(url).absoluteString
        let before = storedServers()
        preferences.servers = before.filter { $0 != text }
        return preferences.servers.count != before.count
    }

    public func servers() -> [URL] {
        storedServers().compactMap(URL.init(string:))
    }

    /// The stored list, with no password left in it.
    ///
    /// An earlier version kept an address exactly as it was typed. Such an
    /// entry is read without its password, and the list is written back the
    /// first time that changes anything, so the password leaves the preference
    /// file as well and not only what is shown.
    private func storedServers() -> [String] {
        let kept = preferences.servers
        var clean: [String] = []
        for text in kept {
            var entry = text
            if let url = URL(string: text) {
                let cut = NetworkShare.withoutPassword(url)
                // One that cannot be cut is dropped, not kept with it.
                guard cut.password == nil else { continue }
                entry = cut.absoluteString
            }
            if !clean.contains(entry) { clean.append(entry) }
        }
        if clean != kept { preferences.servers = clean }
        return clean
    }

    /// Cloud folders, discovered rather than configured.
    ///
    /// OneDrive, Dropbox and the rest all live in `~/Library/CloudStorage`,
    /// which is inside a folder macOS hides. Finder puts them in its sidebar
    /// for exactly this reason: without that they are unreachable unless you
    /// already know the path and type it out.
    public func cloudLocations() -> [URL] {
        let root = fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/CloudStorage")
        let contents =
            (try? fileManager.contentsOfDirectory(
                at: root, includingPropertiesForKeys: [.isDirectoryKey],
                options: .skipsHiddenFiles)) ?? []
        return
            contents
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .sorted {
                $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent)
                    == .orderedAscending
            }
    }

    /// Mounted volumes, including whatever was mounted by typing an smb:// at
    /// the path field.
    public func volumes() -> [URL] {
        let keys: [URLResourceKey] = [.volumeIsBrowsableKey, .volumeIsInternalKey]
        let mounted =
            fileManager.mountedVolumeURLs(
                includingResourceValuesForKeys: keys,
                options: [
                    .skipHiddenVolumes
                ]) ?? []
        return mounted.filter { url in
            // The boot volume is already reachable as / and as home, and the
            // local Time Machine snapshots are not somewhere anyone browses.
            url.path != "/" && !url.path.contains("com.apple.TimeMachine")
        }
    }

    /// `OneDrive-SBB` reads as `OneDrive — SBB`, because the folder name is a
    /// filesystem detail and the sidebar is not.
    public static func cloudTitle(for url: URL) -> String {
        let name = url.lastPathComponent
        guard let separator = name.firstIndex(of: "-") else { return name }
        return "\(name[name.startIndex..<separator]) — \(name[name.index(after: separator)...])"
    }

    /// The label for a row. Home gets a name rather than the account's short
    /// username, which is what the last path component would give.
    public static func title(for url: URL, home: URL) -> String {
        let path = url.standardizedFileURL.path
        if path == home.standardizedFileURL.path { return "Home" }
        // lastPathComponent of "/" is "/", which is correct and reads as
        // nothing at all in a list of names.
        if path == "/" { return "Computer" }
        return url.lastPathComponent
    }
}
