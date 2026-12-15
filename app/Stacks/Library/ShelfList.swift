// The library on a phone: what's being read as rows with how far along, then the other shelves as grids of covers
// with their titles. Filters and search narrow every shelf; an empty shelf is left out.

import SharedUI
import StacksKit
import SwiftUI

struct ShelfList: View {
    @Environment(AppModel.self) private var model

    /// Shelves in reading order; empty ones are left out.
    private var shelves: [(status: BookStatus, books: [LibraryBook])] {
        let order: [BookStatus] = [.doing, .want, .done, .dropped]
        let byStatus = Dictionary(grouping: model.shown, by: \.status)
        return order.compactMap { s in byStatus[s].map { (s, $0) } }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Space.xl) {
                ForEach(shelves, id: \.status) { shelf in
                    VStack(alignment: .leading, spacing: Space.m) {
                        SectionLabel(shelf.status.bandTitle, count: shelf.books.count)
                        if shelf.status == .doing {
                            RowGroup {
                                ForEach(shelf.books) { ReadingRow(book: $0) }
                            }
                        } else {
                            CoverGrid(books: shelf.books)
                        }
                    }
                }
                if shelves.isEmpty {
                    EmptyState("No books match", systemImage: "magnifyingglass", message: "Try another search, or clear the filters.")
                        .frame(maxWidth: .infinity, minHeight: 300)
                }
            }
            .padding(.horizontal, Space.l)
            .padding(.top, Space.s)
            .padding(.bottom, Space.xxl)
        }
        .scrollContentBackground(.hidden)
    }
}

/// A book being read: a small cover, the title and author, and how far along.
private struct ReadingRow: View {
    @Environment(AppModel.self) private var model
    let book: LibraryBook

    var body: some View {
        Button { model.selected = book.bookId } label: {
            // A book not opened yet reads 0%, so every row shows where it stands.
            let p = model.progress(book) ?? 0
            ListRowFrame {
                HStack(alignment: .center, spacing: Space.m) {
                    CoverView(book: book, url: model.coverURL(book), width: 48)
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text(book.name).textRole(.titleSmall).foregroundStyle(ThemeColor.text)
                            .lineLimit(2).multilineTextAlignment(.leading)
                        HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                            Text(book.author ?? "").textRole(.secondary).foregroundStyle(ThemeColor.dim).lineLimit(1)
                            Spacer(minLength: 0)
                            // A paper copy has no place in the app: it says so instead of a percent.
                            Text(book.paperOnly ? "On paper" : "\(Int((p * 100).rounded()))%")
                                .textRole(.figureFootnote).foregroundStyle(ThemeColor.dim).fixedSize()
                        }
                        if !book.paperOnly { ProgressLine(p, thickness: 3).padding(.top, Space.xxs) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .contextMenu { BookMenu(book: book) }
        .accessibilityElement(children: .combine)
    }
}

/// Covers three to a row with their titles underneath.
private struct CoverGrid: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    let books: [LibraryBook]

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: Space.m, alignment: .top),
                            count: typeSize.isAccessibilitySize ? 2 : 3)
        LazyVGrid(columns: columns, alignment: .leading, spacing: Space.m) {
            ForEach(books) { book in
                Button { model.selected = book.bookId } label: {
                    VStack(alignment: .leading, spacing: Space.s) {
                        CoverView(book: book, url: model.coverURL(book), fill: true)
                        Text(book.name).titleFace(.footnote, bold: false).foregroundStyle(ThemeColor.text)
                            .lineLimit(2).multilineTextAlignment(.leading)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
                .contextMenu { BookMenu(book: book) }
                .accessibilityLabel([book.name, book.author, book.paperOnly ? "paper copy" : nil].compactMap { $0 }.joined(separator: ", "))
            }
        }
    }
}

extension AppModel {
    /// How far into the book, 0 to 1: the most recent position on any device.
    func progress(_ book: LibraryBook) -> Double? {
        positions(book).max { $0.updatedAt < $1.updatedAt }?.progression
    }
}
