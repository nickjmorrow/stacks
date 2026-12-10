import Foundation
import GRDB
import Testing
@testable import StacksKit

/// An edit is shown only once it is stored and queued; a store that can't take it leaves nothing half-done.
@Suite struct LibraryEditTests {
    let path = FileManager.default.temporaryDirectory.appendingPathComponent("stacks-\(UUID()).sqlite").path

    func library() throws -> LibraryResponse {
        try JSONDecoder().decode(LibraryResponse.self, from: try fixture("library.json"))
    }

    /// Breaks one table behind the store's back, as a full disk or a damaged file would.
    func breakTable(_ table: String) throws {
        try DatabaseQueue(path: path).write { try $0.execute(sql: "DROP TABLE \(table)") }
    }

    @Test func aStoredEditIsSavedQueuedAndReturned() throws {
        let store = try LocalStore(path: path)
        let lib = try library()
        try store.saveLibrary(lib)
        let id = lib.books[0].bookId
        let next = try #require(try LibraryEdits.record(BookPatch(rating: .set(4)), bookId: id, in: lib, store: store))
        #expect(next.books[0].rating == 4)
        #expect(next.books[0].pendingEdit)
        #expect(try store.library() == next)
        #expect(try store.pendingEdits().map(\.bookId) == [id])
    }

    @Test func aBookNotInTheLibraryChangesNothing() throws {
        let store = try LocalStore(path: path)
        let lib = try library()
        #expect(try LibraryEdits.record(BookPatch(rating: .set(4)), bookId: "missing", in: lib, store: store) == nil)
        #expect(try store.pendingEdits().isEmpty)
    }

    @Test func whenTheQueueCantBeWrittenTheEditFailsAndTheLibraryIsUntouched() throws {
        let store = try LocalStore(path: path)
        let lib = try library()
        try store.saveLibrary(lib)
        try breakTable("edits")
        #expect(throws: (any Error).self) {
            try LibraryEdits.record(BookPatch(rating: .set(4)), bookId: lib.books[0].bookId, in: lib, store: store)
        }
        #expect(try store.library() == lib)
    }

    @Test func whenTheLibraryCantBeWrittenTheEditFailsAndNothingIsQueued() throws {
        let store = try LocalStore(path: path)
        let lib = try library()
        try breakTable("library")
        #expect(throws: (any Error).self) {
            try LibraryEdits.record(BookPatch(rating: .set(4)), bookId: lib.books[0].bookId, in: lib, store: store)
        }
        #expect(try store.pendingEdits().isEmpty)
    }
}
