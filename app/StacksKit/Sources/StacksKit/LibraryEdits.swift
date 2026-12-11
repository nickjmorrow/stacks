// An edit made on this device (status, rating, recommended by, tags): applied to the library only once it is stored and
// queued for the server, so what shows on screen is always what will sync.

import Foundation
import SharedLog

public enum LibraryEdits {
    /// The library with `patch` applied to the book, after the edit is stored and queued. Throws, storing nothing, when
    /// the store can't take it; nil when the book isn't in the library.
    public static func record(_ patch: BookPatch, bookId: String, in lib: LibraryResponse, store: LocalStore) throws -> LibraryResponse? {
        guard let i = lib.books.firstIndex(where: { $0.bookId == bookId }) else { return nil }
        var next = lib
        SyncEngine.apply(patch, to: &next.books[i])
        do {
            try store.recordEdit(library: next, bookId: bookId, patch: patch)
        } catch {
            AppLog.store.logger.error("edit not saved, book \(bookId, privacy: .public): \(AppLog.kind(error), privacy: .public)")
            throw error
        }
        return next
    }
}
