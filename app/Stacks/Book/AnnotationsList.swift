// Highlights and margin notes on the book page. Ones whose chapter couldn't be found (some imported
// from Apple Books) are marked "not placed".

import SharedUI
import StacksKit
import SwiftUI

struct AnnotationsList: View {
    @Environment(AppModel.self) private var model
    let book: LibraryBook
    /// Opens the reader at a placed highlight.
    var open: (Annotation) -> Void = { _ in }

    var body: some View {
        let items = model.annotations(book)
        VStack(alignment: .leading, spacing: Space.m) {
            SectionLabel("Highlights & notes", count: items.isEmpty ? nil : items.count)
            if items.isEmpty {
                Text(book.format == .pdf ? "Highlights work in EPUBs only for now." : "None yet. Select text while reading to add one.")
                    .textRole(.secondary)
                    .foregroundStyle(ThemeColor.dim)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardSurface()
            }
            ForEach(items) { a in
                Button { open(a) } label: { row(a) }
                    .buttonStyle(.pressable)
                    .disabled(!a.isPlaced)
            }
        }
    }

    /// A card edged in the highlight's colour: the quote in the title face, then the note and page in dim small text.
    private func row(_ a: Annotation) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text(a.text).titleFace(.body, bold: false).foregroundStyle(ThemeColor.text)
                .multilineTextAlignment(.leading)
            if a.note != nil || page(a) != nil {
                HStack(alignment: .firstTextBaseline, spacing: Space.m) {
                    if let note = a.note { Text("Note: \(note)").multilineTextAlignment(.leading) }
                    Spacer(minLength: 0)
                    if let page = page(a) { Text("p. \(page)").fixedSize() }
                }
                .textRole(.caption)
                .foregroundStyle(ThemeColor.dim)
            }
            if !a.isPlaced {
                Text("Not placed in the book (its place didn't come over from Apple Books)")
                    .textRole(.caption).foregroundStyle(ThemeColor.dim).multilineTextAlignment(.leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(.compact, edge: a.color.extra)
        .contentShape(Rectangle())
    }

    /// The page the highlight sits on, when the book's locator carries one.
    private func page(_ a: Annotation) -> Int? {
        a.locator["locations"]?["position"]?.numberValue.map { Int($0) }
    }
}
