// Where the reader is in a book, in pages: which chapter, how far through it, how many pages are left in it.
// A page is one of Readium's positions (about a screenful of text in an EPUB, a page in a PDF), the same on
// every device, so "page 40" means the same spot on the iPhone and the Mac.

import Foundation

public struct BookMap: Equatable, Sendable {
    public struct Chapter: Equatable, Sendable {
        public let title: String
        /// How deep it sits in the table of contents (0: top level).
        public let depth: Int
        /// The page it starts on (1-based).
        public let start: Int
        public init(title: String, depth: Int, start: Int) {
            self.title = title
            self.depth = depth
            self.start = start
        }
    }

    /// In table-of-contents order.
    public let chapters: [Chapter]
    public let pageCount: Int

    public init(chapters: [Chapter], pageCount: Int) {
        self.chapters = chapters
        self.pageCount = max(pageCount, 0)
    }

    /// The chapter `page` is in: the last one starting on or before it. Nil before the first chapter starts.
    public func chapterIndex(at page: Int) -> Int? {
        var found: Int?
        for (i, c) in chapters.enumerated() where c.start <= page {
            if let f = found, chapters[f].start > c.start { continue }
            found = i
        }
        return found
    }

    /// The page after the chapter's last one: where the next chapter starts, or past the book's end.
    public func end(ofChapter index: Int) -> Int {
        let start = chapters[index].start
        let next = chapters.map(\.start).filter { $0 > start }.min()
        return next ?? pageCount + 1
    }

    /// Pages left in the chapter after this one (0 on its last page).
    public func pagesLeftInChapter(at page: Int) -> Int? {
        guard let i = chapterIndex(at: page) else { return nil }
        return max(0, end(ofChapter: i) - 1 - page)
    }

    /// How far through its chapter `page` is, 0...1.
    public func chapterProgress(at page: Int) -> Double? {
        guard let i = chapterIndex(at: page) else { return nil }
        let length = end(ofChapter: i) - chapters[i].start
        guard length > 1 else { return 1 }
        return min(1, max(0, Double(page - chapters[i].start + 1) / Double(length)))
    }

    /// The page for a spot `fraction` of the way through the book (the scrubber), 1...pageCount.
    public func page(at fraction: Double) -> Int {
        guard pageCount > 0 else { return 1 }
        return min(pageCount, max(1, Int((fraction * Double(pageCount)).rounded(.down)) + 1))
    }

    /// "12 pages left in chapter", "Last page of chapter".
    public static func pagesLeftLabel(_ n: Int) -> String {
        switch n {
        case 0: "Last page in chapter"
        case 1: "1 page left in chapter"
        default: "\(n) pages left in chapter"
        }
    }
}

/// Jumps the reader can take back: a scrub, a search result, a contents entry or a link. Each one remembers where
/// the reader was, so "Back to page 12" returns there, and then offers the way forward again.
public struct JumpHistory<Spot: Equatable & Sendable>: Equatable, Sendable {
    public struct Offer: Equatable, Sendable {
        public let spot: Spot
        public let page: Int?
        /// True: going back to where the reader was before a jump. False: returning to where the jump landed.
        public let isBack: Bool
    }

    public private(set) var offer: Offer?

    public init() {}

    /// The reader jumped away from `from` (on page `page`).
    public mutating func jumped(from: Spot, page: Int?) {
        offer = Offer(spot: from, page: page, isBack: true)
    }

    /// The offer was taken from `here`: the reader goes to its spot, and the offer turns round to lead back to `here`.
    public mutating func took(from here: Spot, page: Int?) {
        guard let o = offer else { return }
        offer = Offer(spot: here, page: page, isBack: !o.isBack)
    }

    public mutating func dismiss() { offer = nil }

    /// "Back to page 12", "Return to page 240".
    public static func label(_ offer: Offer) -> String {
        let page = offer.page.map { "page \($0)" } ?? (offer.isBack ? "where you were" : "where you jumped")
        return (offer.isBack ? "Back to " : "Return to ") + page
    }
}
