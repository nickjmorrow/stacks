// The reading screen's controls: the scrubber that moves through the book and the chapter line shown while the
// controls are hidden.

import ReadiumShared
import SharedUI
import StacksKit
import SwiftUI

/// The book's progress as a bar you can drag (or click) to move through the book: SharedUI's Scrubber, with the
/// page and chapter you'll land on in its preview.
struct BookScrubber: View {
    /// Where the reader is, 0...1.
    let progression: Double
    let map: BookMap?
    /// While dragging: where the finger is, 0...1.
    @Binding var dragging: Double?
    let onCommit: (Double) -> Void

    var body: some View {
        Scrubber(value: progression, accessibilityLabel: "Position in book", step: step, dragging: $dragging,
                 valueText: valueText, onCommit: onCommit) { f in
            ScrubberPreview(title: chapter(at: f), detail: valueText(f))
        }
    }

    /// Ten pages a VoiceOver swipe.
    private var step: Double {
        guard let map, map.pageCount > 0 else { return 0.05 }
        return min(1, 10 / Double(map.pageCount))
    }

    private func valueText(_ f: Double) -> String {
        guard let map, map.pageCount > 0 else { return "\(Int((f * 100).rounded()))%" }
        return "Page \(map.page(at: f)) of \(map.pageCount)"
    }

    private func chapter(at f: Double) -> String? {
        guard let map, let i = map.chapterIndex(at: map.page(at: f)) else { return nil }
        let title = map.chapters[i].title
        return title.isEmpty ? nil : title
    }
}

/// The chapter and how much of it is left, for the bar and for the quiet line under the page.
struct ChapterLine: View {
    let map: BookMap?
    let page: Int?

    var body: some View {
        if let line = Self.text(map: map, page: page) {
            Text(line).lineLimit(1)
        }
    }

    static func text(map: BookMap?, page: Int?) -> String? {
        guard let map, let page, let i = map.chapterIndex(at: page) else { return nil }
        let left = map.pagesLeftInChapter(at: page).map(BookMap.pagesLeftLabel)
        let title = map.chapters[i].title
        return [title.isEmpty ? nil : title, left].compactMap { $0 }.joined(separator: " · ")
    }
}
