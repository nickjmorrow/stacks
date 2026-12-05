// The book's table of contents, laid out to scan: parts as quiet headings, each chapter with the page it starts on
// and how much of it has been read, and the chapter being read marked and scrolled into view.

import ReadiumShared
import SharedUI
import StacksKit
import SwiftUI

/// A contents entry that sits on a page.
struct ContentsEntry {
    let link: ReadiumShared.Link
    let chapter: BookMap.Chapter
}

struct ContentsView: View {
    /// The whole table of contents, for books whose entries can't be placed on pages.
    let contents: [ReadiumShared.Link]
    let entries: [ContentsEntry]
    let map: BookMap?
    let page: Int?
    let onPick: (ReadiumShared.Link) -> Void
    @Environment(\.dismiss) private var dismiss

    private var current: Int? { page.flatMap { map?.chapterIndex(at: $0) } }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    if entries.isEmpty {
                        ForEach(Array(contents.enumerated()), id: \.offset) { _, link in
                            Button(link.title ?? link.href) { onPick(link) }
                                .foregroundStyle(ThemeColor.text)
                        }
                        .listRowBackground(ThemeColor.card.view)
                    } else {
                        ForEach(Array(entries.enumerated()), id: \.offset) { i, entry in
                            if isHeading(i) {
                                heading(entry).id(i)
                            } else {
                                Button { onPick(entry.link) } label: { row(i, entry) }
                                    .buttonStyle(.plain)
                                    .listRowBackground(i == current ? ThemeColor.raised.view : ThemeColor.card.view)
                                    .id(i)
                            }
                        }
                    }
                }
                .listSurface()
                .onAppear { if let current { proxy.scrollTo(current, anchor: .center) } }
            }
            .navigationTitle("Contents")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .principal) { header }
            }
        }
    }

    /// "Page 40 of 212 · 19%" under the title.
    private var header: some View {
        VStack(spacing: 0) {
            Text("Contents").textRole(.headline)
            if let map, let page, map.pageCount > 0 {
                Text("Page \(page) of \(map.pageCount) · \(Int((Double(page) / Double(map.pageCount) * 100).rounded()))%")
                    .textRole(.figureSmall).foregroundStyle(ThemeColor.dim)
            }
        }
    }

    /// A part: a top-level entry whose next entry sits under it. Shown as a heading, still tappable.
    private func isHeading(_ i: Int) -> Bool {
        i + 1 < entries.count && entries[i + 1].chapter.depth > entries[i].chapter.depth && entries[i].chapter.depth == 0
    }

    private func heading(_ entry: ContentsEntry) -> some View {
        Button { onPick(entry.link) } label: {
            Text(entry.chapter.title.uppercased())
                .textRole(.caption, weight: .semibold)
                .tracking(1)
                .foregroundStyle(ThemeColor.dim)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, Space.m)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(Color.clear)
        .accessibilityAddTraits(.isHeader)
    }

    private func row(_ i: Int, _ entry: ContentsEntry) -> some View {
        let reading = i == current
        let read = readFraction(i)
        return VStack(alignment: .leading, spacing: Space.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                Text(entry.chapter.title.isEmpty ? "Untitled" : entry.chapter.title)
                    .textRole(entry.chapter.depth == 0 ? .body : .callout, weight: reading ? .semibold : .regular)
                    .foregroundStyle(reading ? ThemeColor.accent : read >= 1 ? ThemeColor.dim : ThemeColor.text)
                    .lineLimit(2)
                Spacer(minLength: Space.s)
                Text("\(entry.chapter.start)").textRole(.figureSmall).foregroundStyle(ThemeColor.dim)
            }
            if reading, let page, let map {
                HStack(spacing: Space.s) {
                    ProgressLine(fraction: read)
                    Text(map.pagesLeftInChapter(at: page).map(BookMap.pagesLeftLabel) ?? "")
                        .textRole(.figureSmall).foregroundStyle(ThemeColor.dim).fixedSize()
                }
            }
        }
        .padding(.leading, CGFloat(max(0, entry.chapter.depth - (hasParts ? 1 : 0))) * Space.l)
        .padding(.vertical, Space.xxs)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityValue(reading ? "Reading now" : read >= 1 ? "Read" : "")
        .accessibilityHint("Starts on page \(entry.chapter.start)")
    }

    private var hasParts: Bool { entries.indices.contains { isHeading($0) } }

    /// 1 for chapters behind the reader, the share read for the current one, 0 ahead.
    private func readFraction(_ i: Int) -> Double {
        guard let current else { return 0 }
        if i < current { return 1 }
        if i > current { return 0 }
        guard let page, let map else { return 0 }
        return map.chapterProgress(at: page) ?? 0
    }
}

/// A thin read-so-far line.
private struct ProgressLine: View {
    let fraction: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(ThemeColor.line)
                Capsule().fill(ThemeColor.accent).frame(width: geo.size.width * min(1, max(0, fraction)))
            }
        }
        .frame(height: Space.xxs)
        .accessibilityHidden(true)
    }
}
