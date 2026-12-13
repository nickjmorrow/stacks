// The library: filters over the shelves (phone), the cover wall or the table. The open book is pushed over it.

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
    /// The phone draws its own title row and search dock; wider windows keep the navigation bar.
    private var isPhone: Bool { sizeClass == .compact }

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
            .modifier(DebouncedSearch(docked: isPhone))
            .toolbar {
                if !isPhone {
                    // The pill brings its own track; ControlToolbarItem hides the toolbar's glass platter behind it.
                    ControlToolbarItem(placement: .primaryAction) { layoutPicker }
                    #if !targetEnvironment(macCatalyst)
                    ToolbarItem(placement: .secondaryAction) {
                        Button("Settings", systemImage: "gearshape") { model.showingSettings = true }
                    }
                    #endif
                }
            }
            .toolbar(isPhone ? .hidden : .automatic, for: .navigationBar)
            .refreshable { await model.sync() }
            .screenSurface()
            .toolbarBackground(ThemeColor.background, for: .navigationBar)
            .sheet(isPresented: Bindable(model).showingSettings) { SettingsView().showsSaveProblems().environment(model) }
    }

    private var layoutPicker: some View {
        SegmentedPill("View", selection: $layout, options: [.covers, .list]) { $0 == .covers ? "Covers" : "List" }
            .segmentImage(iconOnly: true) { $0 == .covers ? "square.grid.3x3" : "list.bullet" }
            .controlSize(.small)
    }

    private var content: some View {
        VStack(spacing: 0) {
            if isPhone { phoneTitle }
            shelves
        }
    }

    /// The phone's title row: the app's name in the title face and the way into Settings.
    private var phoneTitle: some View {
        HStack(alignment: .center, spacing: Space.m) {
            Text("Stacks").textRole(.display).foregroundStyle(ThemeColor.text)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Button { model.showingSettings = true } label: { Image(systemName: "ellipsis") }
                .buttonStyle(.icon)
                .accessibilityLabel("Settings")
        }
        .padding(.horizontal, Space.l)
        .padding(.top, Space.s)
        .padding(.bottom, Space.xs)
    }

    @ViewBuilder private var shelves: some View {
        if model.library == nil {
            EmptyState(model.offline ? "Can't reach the server" : "Loading your books", systemImage: "books.vertical",
                       message: model.offline ? "Stacks needs Tailscale on to reach \(model.serverURL) the first time." : nil)
                .frame(maxHeight: .infinity)
        } else if model.books.isEmpty {
            EmptyState("No books yet", systemImage: "books.vertical",
                       message: "Your books appear here once they've been added on the server.")
                .frame(maxHeight: .infinity)
        } else {
            VStack(spacing: 0) {
                header
                if showsWall { CoverWall() } else if sizeClass == .compact { ShelfList() } else { BookTable() }
            }
        }
    }

    @ViewBuilder private var header: some View {
        if showsWall {
            VStack(alignment: .leading, spacing: Space.m) {
                SyncLine().padding(.horizontal, Space.m)
                LibraryFilterBar()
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
            // The phone's shelves carry their own counts; the table shows how many match.
            LibraryFilterBar(count: sizeClass == .compact ? nil : "\(model.shown.count) books")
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
    /// On the phone: SharedUI's search field docked on the bottom edge, over the shelves. Elsewhere the system's.
    let docked: Bool
    @State private var typed = ""
    @State private var pending: Task<Void, Never>?

    private static let prompt = "Title, author, tag, who recommended it"

    @ViewBuilder private func field(_ content: Content) -> some View {
        if docked {
            content.safeAreaInset(edge: .bottom, spacing: 0) {
                SearchField(Self.prompt, text: $typed)
                    .padding(.horizontal, Space.l)
                    .padding(.vertical, Space.m)
                    .bottomBarSurface()
            }
        } else {
            content.searchable(text: $typed, prompt: Self.prompt)
        }
    }

    func body(content: Content) -> some View {
        field(content)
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
