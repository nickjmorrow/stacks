// One book: its looked-up facts, what the reader thinks of it (every change saves at once), its highlights
// and notes, and the Read button (a book only on paper says so in its place).

import SharedUI
import StacksKit
import SwiftUI

struct BookView: View {
    @Environment(AppModel.self) private var model
    let book: LibraryBook
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var reading = false
    @State private var rec = ""
    @State private var editingTags = false
    /// Set when a highlight in the list is tapped: the reader opens there.
    @State private var startAt: StacksKit.JSONValue?
    /// The reader opens out of the cover and closes back into it.
    @Namespace private var readerZoom

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.xl) {
                VStack(alignment: .leading, spacing: Space.m) {
                    // Names where back goes, instead of a bar that repeats the book's title (every size, the Mac too).
                    BackPill(title: "Stacks", hint: "Shows your library") { model.selected = nil }
                    header
                }

                VStack(alignment: .leading, spacing: Space.m) {
                    readButton

                    SegmentedPill("Status", selection: Binding(get: { book.status }, set: { model.setStatus(book, $0) }),
                                  options: BookStatus.allCases) { $0.label }
                }

                RowGroup {
                    ListRowFrame { ratingAndTags }
                    if book.hasFile {
                        ToggleRow("I have it on paper", isOn: Binding(get: { book.onPaper }, set: { model.setPaper(book, $0) }))
                    }
                    ListRowFrame {
                        HStack(alignment: .firstTextBaseline, spacing: Space.m) {
                            Text("Recommended by").textRole(.callout).foregroundStyle(ThemeColor.text).fixedSize()
                            TextField("Recommended by", text: $rec,
                                      prompt: Text("Who told you about it").foregroundStyle(ThemeColor.dim))
                                .textRole(.secondary)
                                .foregroundStyle(ThemeColor.text)
                                .multilineTextAlignment(.trailing)
                                .onSubmit { model.setRec(book, rec) }
                        }
                    }
                }

                if book.hasFile {
                    AnnotationsList(book: book) { a in
                        guard model.localFile(book) != nil else { return }
                        startAt = a.locator
                        reading = true
                    }
                }

                if book.pendingEdit {
                    Label("Waiting to reach Grimoire", systemImage: "clock").textRole(.caption).foregroundStyle(ThemeColor.dim)
                }
            }
            .padding(.horizontal, Space.l)
            .padding(.top, Space.xs)
            .padding(.bottom, Space.xxl)
            // On an iPad or the Mac the page keeps a phone-like measure in the middle of the window.
            .frame(maxWidth: Self.measure)
            .frame(maxWidth: .infinity)
        }
        .screenSurface()
        .navigationTitle(book.name)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            rec = book.rec ?? ""
            openRequested()
        }
        .onChange(of: book.bookId) {
            rec = book.rec ?? ""
            openRequested()
        }
        .onChange(of: model.readRequest) { openRequested() }
        // The page draws its own way back (the pill), and the reader its "Back to book": no bar on any size.
        .toolbar(.hidden, for: .navigationBar)
        // Presented content gets the model passed in: on Mac the reader's cover didn't inherit it and crashed.
        .fullScreenCover(isPresented: $reading) { ReaderScreen(book: book, startAt: startAt)
                .showsSaveProblems()
                .environment(model)
                .navigationTransition(.zoom(sourceID: book.bookId, in: readerZoom))
        }
        .sheet(isPresented: $editingTags) { TagPicker(book: book).showsSaveProblems().environment(model).sharedTheme(.stacks) }
    }

    /// A stacks://book link asked for this book: open the reader if the file is here, else just show the page.
    private func openRequested() {
        guard model.readRequest == book.bookId else { return }
        model.readRequest = nil
        guard model.localFile(book) != nil else { return }
        startAt = nil
        // Let a reader that is closing (another book was open) finish leaving before this one presents.
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            reading = true
        }
    }

    @ViewBuilder private var readButton: some View {
        let local = model.localFile(book)
        if book.paperOnly {
            // Not a problem to fix: the book is on his shelf, not in the app.
            Label("Paper copy. There's no file to read here.", systemImage: "book.closed")
                .textRole(.callout)
                .foregroundStyle(ThemeColor.dim)
                .frame(maxWidth: .infinity, minHeight: Target.minimum, alignment: .leading)
        } else if local == nil && model.couldNotDownload(book) {
            HStack {
                Label("Couldn't download", systemImage: "exclamationmark.triangle").foregroundStyle(ThemeColor.warning)
                Spacer()
                Button("Try again") { model.retryDownload(book) }.buttonStyle(.secondary(fills: false))
            }
        } else {
            readButtonCore(local)
        }
    }

    private func readButtonCore(_ local: URL?) -> some View {
        Button {
            startAt = nil
            reading = true
        } label: {
            Label(local == nil ? "Downloading…" : readLabel, systemImage: "book")
        }
        .buttonStyle(.primary)
        .disabled(local == nil)
    }

    /// How far into the book, from the furthest-recent position on any device: 1 to 99, else nil.
    private var percentRead: Int? {
        guard let p = model.positions(book).max(by: { $0.updatedAt < $1.updatedAt })?.progression else { return nil }
        let percent = Int((p * 100).rounded())
        return (1..<100).contains(percent) ? percent : nil
    }

    /// The widest the page's column grows.
    private static let measure: CGFloat = 640

    private var readLabel: String { percentRead.map { "Read · \($0)%" } ?? "Read" }

    /// Cover on the left; title, byline and the one-line summary beside it (stacked at accessibility sizes).
    private var header: some View {
        let cover = CoverView(book: book, url: model.coverURL(book), width: 104)
            .matchedTransitionSource(id: book.bookId, in: readerZoom)
        let text = VStack(alignment: .leading, spacing: Space.xs) {
            Text(book.name)
                .textRole(.title)
                .foregroundStyle(ThemeColor.text)
            Text(byline(book)).textRole(.figureSecondary).foregroundStyle(ThemeColor.dim)
            if let summary = book.summary, !summary.isEmpty {
                Text(summary).textRole(.secondary).foregroundStyle(ThemeColor.dim).padding(.top, Space.s)
            }
        }
        return Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Space.m) { cover; text }
            } else {
                HStack(alignment: .top, spacing: Space.l) { cover; text }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var stars: some View {
        HStack(spacing: Space.xs) {
            ForEach(1...5, id: \.self) { i in
                Button {
                    model.setRating(book, book.rating == i ? nil : i)
                } label: {
                    Image(systemName: i <= (book.rating ?? 0) ? "star.fill" : "star")
                        .font(.title3)
                        .foregroundStyle(i <= (book.rating ?? 0) ? ThemeColor.accent : ThemeColor.faint)
                        .frame(minWidth: Target.minimum - Space.s, minHeight: Target.minimum)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(i) stars")
            }
        }
    }

    /// Stars at the leading edge, the book's tags as soft chips trailing, then when it was finished.
    private var ratingAndTags: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Space.s) { stars; tagChips(alignment: .leading) }
            } else {
                HStack(alignment: .center, spacing: Space.m) {
                    stars
                    tagChips(alignment: .trailing)
                }
            }
            if let finished = book.finished {
                Text("Finished \(finished)").textRole(.caption).foregroundStyle(ThemeColor.dim)
            }
        }
    }

    /// The tags, wrapping, with the way into editing them last.
    private func tagChips(alignment: HorizontalAlignment) -> some View {
        FlowLayout(spacing: Space.s, alignment: alignment) {
            ForEach(book.tags, id: \.self) { tag in
                let group = model.groupOf(tag: tag)
                Chip(tag)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(group.isEmpty ? tag : "\(group): \(tag)")
            }
            Button { editingTags = true } label: {
                Chip(book.tags.isEmpty ? "Add tags" : "Edit", systemImage: book.tags.isEmpty ? "tag" : "pencil", tone: .accent).outlined()
                    .frame(minHeight: Target.minimum)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .accessibilityLabel("Edit tags")
        }
        .frame(maxWidth: .infinity, alignment: alignment == .trailing ? .trailing : .leading)
    }
}

/// Lays its children out in rows that wrap, each row aligned to the leading or trailing edge.
private struct FlowLayout: Layout {
    var spacing: CGFloat
    var alignment: HorizontalAlignment

    private func rows(_ subviews: Subviews, width: CGFloat) -> [[Int]] {
        var rows: [[Int]] = [[]]
        var x: CGFloat = 0
        for (i, sub) in subviews.enumerated() {
            let w = sub.sizeThatFits(.unspecified).width
            if x > 0, x + w > width { rows.append([]); x = 0 }
            rows[rows.count - 1].append(i)
            x += w + spacing
        }
        return rows
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let rows = rows(subviews, width: width)
        var height: CGFloat = 0
        var widest: CGFloat = 0
        for row in rows {
            let sizes = row.map { subviews[$0].sizeThatFits(.unspecified) }
            height += (sizes.map(\.height).max() ?? 0)
            widest = max(widest, sizes.map(\.width).reduce(0, +) + spacing * CGFloat(max(0, row.count - 1)))
        }
        height += spacing * CGFloat(max(0, rows.count - 1))
        return CGSize(width: proposal.width == nil ? widest : min(widest, width), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        var y = bounds.minY
        for row in rows(subviews, width: bounds.width) {
            let sizes = row.map { subviews[$0].sizeThatFits(.unspecified) }
            let rowHeight = sizes.map(\.height).max() ?? 0
            let rowWidth = sizes.map(\.width).reduce(0, +) + spacing * CGFloat(max(0, row.count - 1))
            var x = alignment == .trailing ? bounds.maxX - rowWidth : bounds.minX
            for (k, i) in row.enumerated() {
                subviews[i].place(at: CGPoint(x: x, y: y + (rowHeight - sizes[k].height) / 2), proposal: .unspecified)
                x += sizes[k].width + spacing
            }
            y += rowHeight + spacing
        }
    }
}

/// Pick tags from those in use, or add a new one.
struct TagPicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let book: LibraryBook
    @State private var picked: Set<String> = []
    @State private var newTag = ""
    /// Save failed and "Not saved" offered Try again: close once the tags are stored.
    @State private var retrying = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("New tag", text: $newTag)
                        Button("Add") {
                            let t = newTag.trimmingCharacters(in: .whitespaces)
                            if !t.isEmpty, !t.contains("[["), !t.contains("]]") { picked.insert(t) }
                            newTag = ""
                        }
                    }
                }
                .listRowBackground(ThemeColor.card.view)
                ForEach(model.groups, id: \.name) { group in
                    Section(group.name) {
                        ForEach(group.tags, id: \.self) { tag in
                            Button {
                                if picked.contains(tag) { picked.remove(tag) } else { picked.insert(tag) }
                            } label: {
                                HStack {
                                    Text(tag).foregroundStyle(ThemeColor.text)
                                    Spacer()
                                    if picked.contains(tag) { Image(systemName: "checkmark").foregroundStyle(ThemeColor.accent) }
                                }
                            }
                            .accessibilityAddTraits(picked.contains(tag) ? .isSelected : [])
                        }
                    }
                    .listRowBackground(ThemeColor.card.view)
                }
            }
            .listSurface()
            .navigationTitle("Tags")
            .sheetActions(doneTitle: "Save", onCancel: { dismiss() }, onDone: {
                // Stays open, showing why, when the tags couldn't be saved; a Try again that works closes it.
                if model.setTags(book, picked.sorted()) { dismiss() } else { retrying = true }
            })
            .onChange(of: model.book(book.bookId)?.tags) { _, now in
                if retrying && now == picked.sorted() { dismiss() }
            }
            .onAppear { picked = Set(book.tags) }
        }
    }
}
