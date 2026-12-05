import StacksKit
import Testing

struct BookMapTests {
    let map = BookMap(chapters: [
        .init(title: "Cover", depth: 0, start: 1),
        .init(title: "One", depth: 0, start: 3),
        .init(title: "One, part two", depth: 1, start: 8),
        .init(title: "Two", depth: 0, start: 12),
    ], pageCount: 20)

    @Test func findsTheChapterAPageIsIn() {
        #expect(map.chapterIndex(at: 1) == 0)
        #expect(map.chapterIndex(at: 3) == 1)
        #expect(map.chapterIndex(at: 9) == 2)
        #expect(map.chapterIndex(at: 20) == 3)
    }

    @Test func countsPagesLeftInTheChapter() {
        #expect(map.pagesLeftInChapter(at: 3) == 4) // 3...7
        #expect(map.pagesLeftInChapter(at: 7) == 0)
        #expect(map.pagesLeftInChapter(at: 12) == 8) // to the book's end
        #expect(BookMap.pagesLeftLabel(0) == "Last page in chapter")
        #expect(BookMap.pagesLeftLabel(1) == "1 page left in chapter")
    }

    @Test func nothingBeforeTheFirstChapter() {
        let late = BookMap(chapters: [.init(title: "One", depth: 0, start: 5)], pageCount: 10)
        #expect(late.chapterIndex(at: 2) == nil)
        #expect(late.pagesLeftInChapter(at: 2) == nil)
    }

    @Test func chapterProgressAndScrubbing() {
        #expect(map.chapterProgress(at: 7) == 1)
        #expect(map.page(at: 0) == 1)
        #expect(map.page(at: 0.5) == 11)
        #expect(map.page(at: 1) == 20)
    }

    @Test func jumpsCanBeUndoneAndRedone() {
        var h = JumpHistory<Int>()
        h.jumped(from: 40, page: 40)
        #expect(h.offer.map(JumpHistory.label) == "Back to page 40")
        h.took(from: 200, page: 200)
        #expect(h.offer?.spot == 200)
        #expect(h.offer.map(JumpHistory.label) == "Return to page 200")
        h.took(from: 40, page: 40)
        #expect(h.offer.map(JumpHistory.label) == "Back to page 40")
        h.dismiss()
        #expect(h.offer == nil)
    }
}
