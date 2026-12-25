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
    public static func run(
        _ outcome: TransferRunner.Outcome,
        kind: Transfer.Kind,
        fileManager: FileManager = .default
    ) -> [Leftover] {
        switch kind {
        case .copy:
            // Backwards: the deepest thing was created last, and a folder
            // cannot go to the trash while its contents are still there.
            // `discard` rather than `trash`, because a copy onto a share
            // has nowhere to put the copies back into and undo there has to
            // mean something.
            for url in outcome.created.reversed() {
                _ = try? FileOperations.discard(url, fileManager: fileManager)
            }

        case .move:
            // Order matters and used to be wrong. Trashing the
            // destinations first and then moving them back out of the
            // trash fails every time, which turned undoing a move into
            // trashing everything that was moved.
            //
            // Put the folders back first, so there is somewhere to move
            // into; then the files; then take away the folders that were
            // made at the far end.
            for folder in outcome.emptiedSources.reversed() {
                try? fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
            }
            for move in outcome.moved.reversed() {
                try? fileManager.moveItem(at: move.to, to: move.from)
            }
            for url in outcome.created.reversed()
            where (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                _ = try? FileOperations.discard(url, fileManager: fileManager)
            }
        }

        for displaced in outcome.displaced {
            try? fileManager.moveItem(at: displaced.inTrash, to: displaced.original)
        }
        return []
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
}
