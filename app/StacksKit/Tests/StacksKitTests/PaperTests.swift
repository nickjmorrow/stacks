import Foundation
import Testing
@testable import StacksKit

/// A book only on paper: no format, size or hash.
func paperBook(_ id: String, _ title: String, status: BookStatus = .want) -> LibraryBook {
    var b = book(id, title, status: status)
    b.format = nil
    b.fileSize = nil
    b.fileSha256 = nil
    b.paper = true
    return b
}

@Test func aLibraryWithAPaperOnlyBookDecodes() throws {
    let lib = try JSONDecoder().decode(LibraryResponse.self, from: try fixture("library-paper.json"))
    let paper = try #require(lib.books.first { $0.pageTitle == "The Lantern Keeper" })
    #expect(paper.format == nil)
    #expect(paper.fileSha256 == nil)
    #expect(paper.paperOnly)
    #expect(paper.onPaper)
    let dune = try #require(lib.books.first { $0.bookId == "b1" })
    #expect(dune.hasFile && !dune.onPaper)
}

@Test func aLibraryCachedBeforePaperCopiesStillDecodes() throws {
    // The library as an older server sent it (and as this device cached it): no "paper" key.
    var obj = try #require(try JSONSerialization.jsonObject(with: try fixture("library.json")) as? [String: Any])
    obj["books"] = (obj["books"] as? [[String: Any]])?.map { $0.filter { $0.key != "paper" } }
    let lib = try JSONDecoder().decode(LibraryResponse.self, from: try JSONSerialization.data(withJSONObject: obj))
    #expect(lib.books.first?.paper == nil)
    #expect(lib.books.first?.onPaper == false)
}

@Test func thePaperFilterPicksPaperOnlyOrAnyOnPaper() {
    var both = book("2", "Both")
    both.paper = true
    let books = [book("1", "File only"), both, paperBook("3", "Shelf only")]
    var f = LibraryFilter()
    #expect(f.apply(books, tags: []).count == 3)
    f.copy = .paperOnly
    #expect(f.isActive)
    #expect(f.apply(books, tags: []).map(\.bookId) == ["3"])
    f.copy = .onPaper
    #expect(Set(f.apply(books, tags: []).map(\.bookId)) == ["2", "3"])
    f.clear()
    #expect(f.copy == nil)
}

@Test func theWidgetShowsOnlyBooksReadInTheApp() {
    let books = [paperBook("1", "On the nightstand", status: .doing), book("2", "In the app", status: .doing)]
    #expect(LibraryFilter.readingNow(books).count == 2)
    #expect(LibraryFilter.readingInApp(books).map(\.bookId) == ["2"])
}

@Test func aPaperCopyIsNeverDownloaded() throws {
    let store = try LocalStore(path: nil)
    #expect(try DownloadPlanner.needed(books: [paperBook("1", "Paper")], store: store, fileExists: { _ in false }).isEmpty)
    #expect(try DownloadPlanner.gaveUp(books: [paperBook("1", "Paper")], store: store).isEmpty)
}

@Test func thePaperFlagIsSentAndAppliedLikeAnyEdit() throws {
    let json = String(decoding: try JSONEncoder().encode(BookPatch(paper: true)), as: UTF8.self)
    #expect(json == #"{"paper":true}"#)
    #expect(try JSONDecoder().decode(BookPatch.self, from: Data(json.utf8)).paper == true)
    var b = book("1", "Mine")
    SyncEngine.apply(BookPatch(paper: true), to: &b)
    #expect(b.onPaper && b.pendingEdit)
}
