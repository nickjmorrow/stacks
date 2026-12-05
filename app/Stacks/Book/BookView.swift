// One book: its looked-up facts, what the reader thinks of it (every change saves at once), its highlights
// and notes, and the Read button.

import SharedUI
import StacksKit
import SwiftUI

struct BookView: View {
    @Environment(AppModel.self) private var model
    let book: LibraryBook
    @State private var reading = false
    @State private var rec = ""
    @State private var editingTags = false
    /// Set when a highlight in the list is tapped: the reader opens there.
    @State private var startAt: StacksKit.JSONValue?
    /// The reader opens out of the cover and closes back into it.
    @Namespace private var readerZoom

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                HStack(alignment: .top, spacing: Space.l) {
                    CoverView(book: book, url: model.coverURL(book), width: 120)
                        .matchedTransitionSource(id: book.bookId, in: readerZoom)
                    VStack(alignment: .leading, spacing: Space.s) {
                        Text(book.name)
                            .titleFace(.title2)
                            .foregroundStyle(ThemeColor.text)
                        Text(byline(book)).textRole(.body).foregroundStyle(ThemeColor.dim)
                        if let genre = book.genre, !genre.isEmpty {
                            Text(genre.joined(separator: ", ")).textRole(.secondary).foregroundStyle(ThemeColor.dim)
                        }
                        if let progress = book.progress { Text(progress).textRole(.figureSecondary).foregroundStyle(ThemeColor.dim) }
                    }
                }
                if let summary = book.summary {
                    Text(summary).titleFace(.body, bold: false).foregroundStyle(ThemeColor.text)
                }

                readButton

                Picker("Status", selection: Binding(get: { book.status }, set: { model.setStatus(book, $0) })) {
                    ForEach(BookStatus.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)

                HStack(spacing: Space.s) {
                    ForEach(1...5, id: \.self) { i in
                        Button {
                            model.setRating(book, book.rating == i ? nil : i)
                        } label: {
                            Image(systemName: i <= (book.rating ?? 0) ? "star.fill" : "star")
                                .font(.title2)
                                .foregroundStyle(i <= (book.rating ?? 0) ? ThemeColor.accent : ThemeColor.faint)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(i) stars")
                    }
                    if let finished = book.finished {
                        Spacer()
                        Text("Finished \(finished)").textRole(.secondary).foregroundStyle(ThemeColor.dim)
                    }
                }

                tagsSection

                LabeledContent("Recommended by") {
                    TextField("Who told you about it", text: $rec)
                        .multilineTextAlignment(.trailing)
                        .onSubmit { model.setRec(book, rec) }
                }
                .foregroundStyle(ThemeColor.dim)

                AnnotationsList(book: book) { a in
                    guard model.localFile(book) != nil else { return }
                    startAt = a.locator
                    reading = true
                }

                if book.pendingEdit {
                    Label("Waiting to reach Grimoire", systemImage: "clock").textRole(.caption).foregroundStyle(ThemeColor.dim)
                }
            }
            .padding(Space.l)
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
        // On the Mac the window's title bar stays above the reader, and its back arrow went straight to the
        // library; while reading, the reader's own "Back to book" is the way out.
        .toolbar(reading ? .hidden : .automatic, for: .navigationBar)
        // Presented content gets the model passed in: on Mac the reader's cover didn't inherit it and crashed.
        .fullScreenCover(isPresented: $reading) { ReaderScreen(book: book, startAt: startAt)
                .environment(model)
                .navigationTransition(.zoom(sourceID: book.bookId, in: readerZoom))
        }
        .sheet(isPresented: $editingTags) { TagPicker(book: book).environment(model).sharedTheme(.stacks) }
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
        if local == nil && model.couldNotDownload(book) {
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
            Label(local == nil ? "Downloading…" : "Read", systemImage: "book")
        }
        .buttonStyle(.primary)
        .disabled(local == nil)
    }

    private var tagsSection: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack {
                SectionLabel("Tags")
                Spacer()
                Button("Edit") { editingTags = true }.textRole(.secondary)
            }
            if book.tags.isEmpty {
                Text("None").textRole(.body).foregroundStyle(ThemeColor.dim)
            } else {
                ForEach(book.tags, id: \.self) { tag in
                    HStack {
                        Text(model.groupOf(tag: tag)).textRole(.caption).foregroundStyle(ThemeColor.dim).frame(width: 64, alignment: .leading)
                        Text(tag).textRole(.body).foregroundStyle(ThemeColor.text)
                    }
                }
            }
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
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        model.setTags(book, picked.sorted())
                        dismiss()
                    }
                }
            }
            .onAppear { picked = Set(book.tags) }
        }
    }
}
