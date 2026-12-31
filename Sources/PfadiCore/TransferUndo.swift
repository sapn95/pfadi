import Foundation

/// Takes a finished copy or move back, which is what ⌘Z after one does.
///
/// Here rather than in the window that offers it. This is the half of a
/// transfer that takes things away, so it is the half that can lose somebody a
/// folder, and no check can reach what only a window carries out.
public enum TransferUndo {
    /// Something that is still where the transfer had put it, and why.
    public struct Leftover: Equatable, Sendable {
        public let url: URL
        public let why: String
    }

    /// Takes `outcome` back as far as that goes, and hands back what stayed.
    ///
    /// Not everything can always go back. The stick a move came from has been
    /// pulled out, or the name is in use again. What cannot go back stays where
    /// the transfer had put it, because after a move that is the only one there
    /// is. So a folder the transfer made is taken away only once it is empty.
    /// That spares what somebody has put into it since as well, which was never
    /// undo's to take.
    public static func run(
        _ outcome: TransferRunner.Outcome,
        kind: Transfer.Kind,
        fileManager: FileManager = .default
    ) -> [Leftover] {
        var left: [Leftover] = []

        // Order matters and used to be wrong. Trashing the destinations first
        // and then moving them back out of the trash fails every time, which
        // turned undoing a move into trashing everything that was moved.
        //
        // So the folders go back first, for somewhere to move into; then the
        // files; and only then is anything taken away at the far end.
        var sourceIsBack = true
        for folder in outcome.emptiedSources.reversed() {
            do {
                try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
            } catch {
                sourceIsBack = false
            }
        }
        for move in outcome.moved.reversed() {
            do {
                try fileManager.moveItem(at: move.to, to: move.from)
            } catch {
                left.append(Leftover(url: move.to, why: reason(error)))
            }
        }

        // The files, after a copy only. One that is still here after a move is
        // one that could not go back.
        if kind == .copy {
            for url in outcome.created.reversed() where isFolder(url) == false {
                do {
                    // `discard` rather than `trash`, because a copy onto a share
                    // has nowhere to put the copies back into and undo there has
                    // to mean something.
                    try FileOperations.discard(url, fileManager: fileManager)
                } catch {
                    left.append(Leftover(url: url, why: reason(error)))
                }
            }
        }

        // The folders, deepest first, so that each is asked about once all it
        // held has gone. As a set, because two folders of one name that went
        // into one are on the list twice.
        let folders = Set(outcome.created.filter { isFolder($0) == true })
        for folder in folders.sorted(by: { $0.pathComponents.count > $1.pathComponents.count }) {
            guard sourceIsBack else {
                // The empty ones stay as well then. An empty folder is part of
                // what was moved, and taken away here it would be nowhere.
                left.append(
                    Leftover(url: folder, why: "the folder it came from could not be made again"))
                continue
            }
            do {
                try FileOperations.removeEmptyFolder(folder)
            } catch {
                left.append(Leftover(url: folder, why: reason(error)))
            }
        }

        for displaced in outcome.displaced {
            do {
                try fileManager.moveItem(at: displaced.inTrash, to: displaced.original)
            } catch {
                left.append(Leftover(url: displaced.original, why: reason(error)))
            }
        }
        return left
    }

    /// What to say about an undo that did not go all the way.
    ///
    /// Named when there are few enough to read and counted when there are not,
    /// with the reason either way, like every other refusal in the window.
    public static func message(for left: [Leftover], after kind: Transfer.Kind) -> String {
        let names =
            left.count <= 3
            ? left.map(\.url.lastPathComponent).joined(separator: ", ")
            : "\(left.count) items"
        return "could not \(kind == .copy ? "take away" : "put back") \(names): "
            + FileOperations.summarise(reasons: left.map(\.why))
    }

    /// Whether a folder is at this path, or nil when nothing is there at all.
    ///
    /// The entry itself: a link to a folder is a link, and undo takes the link.
    private static func isFolder(_ url: URL) -> Bool? {
        var info = stat()
        guard lstat(url.path, &info) == 0 else { return nil }
        return (info.st_mode & S_IFMT) == S_IFDIR
    }

    /// The system's reason without the name in front, which is said already.
    private static func reason(_ error: any Error) -> String {
        FileOperations.withoutLeadingName(error.localizedDescription)
    }
}
