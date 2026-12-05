// Search inside the open book (EPUB or PDF, through Readium's search service): each match with its chapter, page
// and the words around it. Picking one jumps there; the jump can be taken back like any other.

import ReadiumShared
import SharedUI
import StacksKit
import SwiftUI

struct BookSearchView: View {
    let publication: Publication
    let map: BookMap?
    let pageOf: (ReadiumShared.Locator) -> Int?
    /// The last search, kept while the reader is open so reopening search shows it again.
    @Binding var query: String
    @Binding var results: [ReadiumShared.Locator]
    let onPick: (ReadiumShared.Locator) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var searching = false
    @State private var searched = ""
    @State private var task: Task<Void, Never>?
    @FocusState private var fieldFocused: Bool

    /// Enough to scroll through; a word that appears more often than this is better narrowed down.
    private static let limit = 500

    var body: some View {
        NavigationStack {
            List {
                if !results.isEmpty {
                    Section {
                        ForEach(Array(results.enumerated()), id: \.offset) { _, hit in
                            Button {
                                onPick(hit)
                                dismiss()
                            } label: { row(hit) }
                                .buttonStyle(.plain)
                        }
                    } header: {
                        Text(results.count >= Self.limit ? "First \(Self.limit) matches" : results.count == 1 ? "1 match" : "\(results.count) matches")
                            .textRole(.figureSmall)
                    }
                    .listRowBackground(ThemeColor.card.view)
                }
            }
            .listSurface()
            .overlay {
                if searching && results.isEmpty {
                    ProgressView()
                } else if !searched.isEmpty && results.isEmpty && !searching {
                    EmptyState("No matches", systemImage: "magnifyingglass", message: "Nothing in this book matches \u{201C}\(searched)\u{201D}.")
                } else if query.isEmpty && results.isEmpty {
                    EmptyState("Search this book", systemImage: "magnifyingglass", message: "Find a word, a name or a phrase anywhere in the book.")
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Words in this book")
            .searchFocused($fieldFocused)
            .onAppear { if results.isEmpty { fieldFocused = true } }
            .onSubmit(of: .search) { run(query) }
            .onChange(of: query) { _, now in
                task?.cancel()
                let q = now
                task = Task {
                    try? await Task.sleep(for: .milliseconds(450))
                    if !Task.isCancelled { run(q) }
                }
            }
            .navigationTitle("Search")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .onDisappear { task?.cancel() }
        }
    }

    private func row(_ hit: ReadiumShared.Locator) -> some View {
        let page = pageOf(hit)
        let chapter = page.flatMap { map?.chapterIndex(at: $0) }.map { map!.chapters[$0].title } ?? hit.title
        return VStack(alignment: .leading, spacing: Space.xs) {
            HStack {
                Text(chapter ?? "").textRole(.caption).foregroundStyle(ThemeColor.dim).lineLimit(1)
                Spacer()
                if let page { Text("Page \(page)").textRole(.figureSmall).foregroundStyle(ThemeColor.dim) }
            }
            Text(snippet(hit)).textRole(.callout).foregroundStyle(ThemeColor.text).lineLimit(3)
        }
        .padding(.vertical, Space.xs)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// The match in bold, with the words around it.
    private func snippet(_ hit: ReadiumShared.Locator) -> AttributedString {
        let squash = { (s: String?) in (s ?? "").replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression) }
        var before = squash(hit.text.before)
        if before.count > 70 { before = "…" + before.suffix(70).drop { $0 != " " } }
        var after = squash(hit.text.after)
        if after.count > 110 { after = String(after.prefix(110)) + "…" }
        var match = AttributedString(squash(hit.text.highlight))
        match.inlinePresentationIntent = .stronglyEmphasized
        match.foregroundColor = SharedTheme.stacks.color(.accent)
        return AttributedString(before) + match + AttributedString(after)
    }

    private func run(_ raw: String) {
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q != searched || results.isEmpty else { return }
        results = []
        searched = q
        guard q.count >= 2 else {
            searching = false
            return
        }
        searching = true
        // Readium's Publication isn't Sendable; it's only used here, on the main actor.
        nonisolated(unsafe) let publication = publication
        Task {
            defer { if searched == q { searching = false } }
            guard case .success(let iterator) = await publication.search(query: q) else { return }
            var found: [ReadiumShared.Locator] = []
            while found.count < Self.limit, searched == q {
                guard case .success(let page) = await iterator.next(), let page else { break }
                found += page.locators
                if searched == q { results = Array(found.prefix(Self.limit)) }
            }
            iterator.close()
        }
    }
}
