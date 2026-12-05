// The library as a wall of covers, banded by status: current reads first and larger, then dense bands with no
// captions. Hovering a cover lifts it, shows its title and author, and dims the rest of its band.

import SharedUI
import StacksKit
import SwiftUI

struct CoverWall: View {
    @Environment(AppModel.self) private var model
    @State private var hovered: String?

    /// Status bands in reading order; empty ones are left out.
    private var bands: [(status: BookStatus, books: [LibraryBook])] {
        let order: [BookStatus] = [.doing, .want, .done, .dropped]
        let byStatus = Dictionary(grouping: model.shown, by: \.status)
        return order.compactMap { s in byStatus[s].map { (s, $0) } }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
                ForEach(bands, id: \.status) { band in
                    Section {
                        if band.status == .doing {
                            ReadingBand(books: band.books)
                        } else {
                            grid(band.books)
                        }
                        Color.clear.frame(height: 40)
                    } header: {
                        BandHeader(title: band.status.bandTitle, count: band.books.count)
                    }
                }
                if bands.isEmpty {
                    EmptyState("No books match", systemImage: "magnifyingglass", message: "Try another search, or clear the filters.")
                        .frame(maxWidth: .infinity, minHeight: 300)
                }
            }
            .padding(.horizontal, Space.xl)
            .padding(.bottom, Space.xxl)
        }
        .scrollContentBackground(.hidden)
    }

    private func grid(_ books: [LibraryBook]) -> some View {
        let bandIsHovered = books.contains { $0.bookId == hovered }
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 96, maximum: 128), spacing: 14, alignment: .top)],
                         alignment: .leading, spacing: 18) {
            ForEach(books) { book in
                WallCover(book: book, hovered: $hovered, dimmed: bandIsHovered && hovered != book.bookId)
            }
        }
    }
}

/// A band's serif heading and a quiet count, pinned while its band scrolls.
private struct BandHeader: View {
    let title: String
    let count: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.m) {
            Text(title).font(.custom("Literata", size: 22, relativeTo: .title2).weight(.semibold)).foregroundStyle(ThemeColor.text)
                .accessibilityAddTraits(.isHeader)
            Text("\(count)").textRole(.figureSecondary).foregroundStyle(ThemeColor.dim)
            Spacer()
        }
        .padding(.top, Space.l)
        .padding(.bottom, Space.m)
        .background(ThemeColor.background)
    }
}

/// One cover in a dense band. Clicking opens the book's page.
private struct WallCover: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let book: LibraryBook
    @Binding var hovered: String?
    let dimmed: Bool

    private var isHovered: Bool { hovered == book.bookId }

    var body: some View {
        Button { model.selected = book.bookId } label: {
            CoverView(book: book, url: model.coverURL(book), fill: true)
                .overlay(alignment: .bottom) {
                    if isHovered { caption.enters(from: .bottom) }
                }
                .clipShape(RoundedRectangle(cornerRadius: Radius.xs, style: .continuous))
                .shadow(color: ThemeOverlay.shadowColor, radius: isHovered ? 14 : 4, y: isHovered ? 8 : 2)
                .scaleEffect(isHovered && !reduceMotion ? 1.06 : 1)
                .opacity(dimmed ? 0.42 : 1)
                .zIndex(isHovered ? 1 : 0)
        }
        .buttonStyle(.pressable)
        .onHover { inside in
            withAnimation(Motion.resolved(Motion.standard, reduceMotion: reduceMotion)) {
                if inside { hovered = book.bookId } else if hovered == book.bookId { hovered = nil }
            }
        }
        .contextMenu { BookMenu(book: book) }
        .accessibilityLabel([book.name, book.author].compactMap { $0 }.joined(separator: ", "))
    }

    private var caption: some View {
        VStack(alignment: .leading, spacing: Space.xxs) {
            Text(book.name)
                .font(.custom("Literata", size: 13, relativeTo: .footnote).weight(.semibold))
                .foregroundStyle(ThemeColor.text)
                .lineLimit(3)
            if let author = book.author {
                Text(author).textRole(.fine).foregroundStyle(ThemeColor.dim).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Space.s)
        .background(ThemeColor.background.opacity(0.92))
    }
}

/// Current reads, larger, with title, author and how far along they are.
private struct ReadingBand: View {
    @Environment(AppModel.self) private var model
    let books: [LibraryBook]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 300, maximum: 420), spacing: 28, alignment: .top)],
                  alignment: .leading, spacing: 24) {
            ForEach(books) { book in
                Button { model.selected = book.bookId } label: { row(book) }
                    .buttonStyle(.pressable)
                    .contextMenu { BookMenu(book: book) }
            }
        }
    }

    private func row(_ book: LibraryBook) -> some View {
        HStack(alignment: .top, spacing: 18) {
            CoverView(book: book, url: model.coverURL(book), width: 112)
                .shadow(color: ThemeOverlay.shadowColor, radius: 8, y: 4)
            VStack(alignment: .leading, spacing: Space.s) {
                Text(book.name)
                    .font(.custom("Literata", size: 20, relativeTo: .title3).weight(.semibold))
                    .foregroundStyle(ThemeColor.text)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                if let author = book.author {
                    Text(author).textRole(.secondary).foregroundStyle(ThemeColor.dim)
                }
                Spacer(minLength: Space.s)
                if let p = progress(book) {
                    ProgressLine(value: p)
                }
            }
            .padding(.vertical, Space.xs)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: 168)
        .contentShape(Rectangle())
    }

    /// The furthest-recent position on any device, 0 to 1.
    private func progress(_ book: LibraryBook) -> Double? {
        model.positions(book).max { $0.updatedAt < $1.updatedAt }?.progression
    }
}

private struct ProgressLine: View {
    let value: Double

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(ThemeColor.line)
                    Capsule().fill(ThemeColor.accent).frame(width: max(3, g.size.width * value))
                }
            }
            .frame(height: 3)
            Text("\(Int((value * 100).rounded()))% read").textRole(.figureSmall).foregroundStyle(ThemeColor.dim)
        }
        .frame(maxWidth: 220)
        .accessibilityElement(children: .combine)
    }
}

/// Right-click on a cover: open it, or change its status.
struct BookMenu: View {
    @Environment(AppModel.self) private var model
    let book: LibraryBook

    var body: some View {
        Button("Open", systemImage: "book") { model.selected = book.bookId }
        Divider()
        ForEach(BookStatus.allCases, id: \.self) { s in
            Button {
                model.setStatus(book, s)
            } label: {
                if book.status == s { Label(s.bandTitle, systemImage: "checkmark") } else { Text(s.bandTitle) }
            }
        }
    }
}

extension BookStatus {
    /// The band heading on the cover wall.
    var bandTitle: String {
        switch self {
        case .doing: "Reading"
        case .want: "Want to read"
        case .done: "Read"
        case .dropped: "Gave up"
        }
    }
}
