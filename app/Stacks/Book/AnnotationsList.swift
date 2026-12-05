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
            }
            ForEach(items) { a in
                Button { open(a) } label: { row(a) }
                    .buttonStyle(.pressable)
                    .disabled(!a.isPlaced)
            }
        }
    }

    private func row(_ a: Annotation) -> some View {
        HStack(alignment: .top, spacing: Space.m) {
            RoundedRectangle(cornerRadius: Radius.xxs, style: .continuous)
                .fill(a.color.extra)
                .frame(width: Space.xs)
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(a.text).font(.system(.callout, design: .serif)).foregroundStyle(ThemeColor.text)
                if let note = a.note { Text(note).textRole(.callout).foregroundStyle(ThemeColor.dim) }
                if !a.isPlaced { Text("Not placed in the book (its place didn't come over from Apple Books)").textRole(.caption).foregroundStyle(ThemeColor.dim) }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}
