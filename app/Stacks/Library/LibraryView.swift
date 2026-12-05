// The library: Reading Now, filters, and the table. The open book is pushed over it.

import SharedUI
import StacksKit
import SwiftUI

struct LibraryView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// Covers (the wall) or List (the table, for tidying). The phone always shows the list.
    @AppStorage("libraryLayout") private var layout = Layout.covers

    enum Layout: String { case covers, list }

    private var showsWall: Bool { sizeClass != .compact && layout == .covers }

    var body: some View {
        // The table gets the whole window; the open book is pushed over it (not a sheet: the reader is a
        // full-screen cover and crashed when presented from inside a sheet).
        NavigationStack {
            chrome
                .navigationDestination(item: Binding(
                    get: { model.book(model.selected) },
                    set: { if $0 == nil { model.selected = nil } })) { book in
                    // A new identity per book: a widget tap while another book is open closes that reader first.
                    BookView(book: book).id(book.bookId)
                }
        }
        .screenSurface()
    }

    private var chrome: some View {
        content
            .navigationTitle("Stacks")
            .modifier(DebouncedSearch())
            .toolbar {
                if sizeClass != .compact {
                    ToolbarItem(placement: .primaryAction) {
                        Picker("View", selection: $layout) {
                            Label("Covers", systemImage: "square.grid.3x3").tag(Layout.covers)
                            Label("List", systemImage: "list.bullet").tag(Layout.list)
                        }
                        .pickerStyle(.segmented)
                        .labelStyle(.iconOnly)
                    }
                }
                #if !targetEnvironment(macCatalyst)
                ToolbarItem(placement: .secondaryAction) {
                    Button("Settings", systemImage: "gearshape") { model.showingSettings = true }
                }
                #endif
            }
            .refreshable { await model.sync() }
            .screenSurface()
            .toolbarBackground(ThemeColor.background, for: .navigationBar)
            .sheet(isPresented: Bindable(model).showingSettings) { SettingsView().environment(model) }
    }

    @ViewBuilder private var content: some View {
        @Bindable var model = model
        if model.library == nil {
            EmptyState(model.offline ? "Can't reach the server" : "Loading your books", systemImage: "books.vertical",
                       message: model.offline ? "Stacks needs Tailscale on to reach \(model.serverURL) the first time." : nil)
        } else if model.books.isEmpty {
            EmptyState("No books yet", systemImage: "books.vertical",
                       message: "Your books appear here once they've been added on the server.")
        } else {
            VStack(spacing: 0) {
                header
                if showsWall { CoverWall() } else { BookTable() }
            }
        }
    }

    @ViewBuilder private var header: some View {
        if showsWall {
            VStack(alignment: .leading, spacing: Space.m) {
                SyncLine().padding(.horizontal, Space.m)
                FilterBar()
            }
            .padding(.top, Space.xs)
            .padding(.bottom, Space.s)
        } else {
            listHeader
        }
    }

    private var listHeader: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            SyncLine()
            if !model.filter.isActive && !model.readingNow.isEmpty {
                SectionLabel("Reading now").padding(.horizontal, Space.l)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Space.m) {
                        ForEach(model.readingNow) { book in
                            Button { model.selected = book.bookId } label: {
                                CoverView(book: book, url: model.coverURL(book), width: 84)
                            }
                            .buttonStyle(.pressable)
                            .accessibilityLabel(book.name)
                        }
                    }
                    .padding(.horizontal, Space.l)
                }
            }
            FilterBar()
            Text("\(model.shown.count) books").textRole(.figureSmall).foregroundStyle(ThemeColor.dim).padding(.horizontal, Space.l)
        }
        .padding(.vertical, Space.s)
    }
}

/// "Offline · synced 2 h ago", downloads in progress, or a sync problem.
struct SyncLine: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let parts: [String] = [
            model.offline ? "Offline" : nil,
            model.offline || model.syncError != nil ? model.lastSynced.map { "synced \(DisplayFormat.ago($0))" } : nil,
            model.syncError.map { "Sync problem: \($0)" },
            model.notice,
            model.downloadProgress.map { "Downloading \($0.done) of \($0.total)" },
        ].compactMap { $0 }
        if !parts.isEmpty {
            Label(DisplayFormat.summary(parts), systemImage: model.syncError == nil ? "arrow.triangle.2.circlepath" : "exclamationmark.triangle")
                .textRole(.caption)
                .foregroundStyle(model.syncError == nil ? ThemeColor.dim : ThemeColor.danger)
                .padding(.horizontal, Space.l)
        }
    }
}

/// The search field. What's typed lives here, not in LibraryView, so a keystroke redraws only the field; the
/// filter (and the table) update once typing pauses. The field follows the filter only when it is cleared elsewhere.
private struct DebouncedSearch: ViewModifier {
    @Environment(AppModel.self) private var model
    @State private var typed = ""
    @State private var pending: Task<Void, Never>?

    func body(content: Content) -> some View {
        content
            .searchable(text: $typed, prompt: "Title, author, tag, who recommended it")
            .onChange(of: typed) { _, text in
                pending?.cancel()
                pending = Task {
                    try? await Task.sleep(for: .milliseconds(250))
                    guard !Task.isCancelled else { return }
                    model.filter.search = text
                    pending = nil
                }
            }
            .onChange(of: model.filter.search) { _, text in
                if text.isEmpty && pending == nil && !typed.isEmpty { typed = "" }
            }
    }
}
