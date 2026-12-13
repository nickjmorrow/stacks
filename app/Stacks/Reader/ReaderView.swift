// The reading screen: opens the book where the reader was last (on any device), offers a jump to the furthest
// point, saves the position on every page turn, times the session, and adds highlights and notes.

import ReadiumNavigator
import ReadiumShared
import ReadiumStreamer
import SharedUI
import StacksKit
import SwiftUI
import UIKit

struct ReaderScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var sizeClass
    let book: LibraryBook
    /// Open here instead of the last position (a highlight tapped in the book's list).
    var startAt: StacksKit.JSONValue?

    @State private var controller: (any BookReader)?
    @State private var publication: Publication?
    /// Where the reader is now, so switching between scrolling and pages keeps the spot.
    @State private var here: ReadiumShared.Locator?
    @State private var failure: String?
    @State private var chrome = true
    @State private var settings = ReaderSettings()
    @State private var showSettings = false
    @State private var showContents = false
    @State private var contents: [ReadiumShared.Link] = []
    @State private var progression = 0.0
    @State private var offer: Position?
    @State private var tracker: SessionTracker?
    @State private var askedMarkRead = false
    @State private var markRead = false
    @State private var tappedAnnotation: Annotation?
    /// The book's last position number, for "Mark as read?".
    @State private var lastPosition: Int?
    /// The navigator reports where it opened; that isn't a move, and saving it would stamp a stale spot as the newest.
    @State private var skipNextLocation = false
    /// When this device last really moved in the book (ms), or the position it opened from.
    @State private var movedAt: Int64 = 0
    /// Every page of the book (Readium's positions), for the scrubber and the chapter map.
    @State private var positions: [ReadiumShared.Locator] = []
    @State private var map: BookMap?
    /// While the scrubber is dragged: where it would land, 0...1.
    @State private var scrubbing: Double?
    /// The way back after a jump (scrub, search, contents, another device's spot).
    @State private var jumps = JumpHistory<ReadiumShared.Locator>()
    /// Counts jumps, so the offer shown over the page fades only for the jump that showed it.
    @State private var jumpCount = 0
    /// The back offer also shows while the controls are hidden, for a while after a jump.
    @State private var offerOverPage = false
    @State private var showSearch = false
    @State private var showPeople = false
    @State private var people: BookPeople?
    @State private var searchQuery = ""
    @State private var searchResults: [ReadiumShared.Locator] = []
    @State private var offCenter = false
    /// Set by a jump until the reader reports where it landed: a jump that stays on the page offers no way back.
    @State private var jumpLanding = false
    /// How tall the bottom bar is now, so the back offer sits above it however large the text.
    @State private var bottomBarHeight: CGFloat = 0
    @Environment(\.dynamicTypeSize) private var typeSize

    private var page: Int? { here?.locations.position }

    private var look: ReaderLook { settings.look(dark: scheme == .dark) }
    private var chromeMotion: Animation { Motion.resolved(Motion.standard, reduceMotion: reduceMotion) }

    var body: some View {
        ZStack {
            Color.clear.screenSurface().ignoresSafeArea()
            if let controller {
                // While the controls show, the page slides down clear of the top bar (it starts a margin below the
                // status bar, which is less than the bar's height), so a chapter heading or a page's first line
                // is never cut by the bar. Nothing re-wraps: the page only moves.
                ReaderHost(controller: controller).ignoresSafeArea().id(ObjectIdentifier(controller))
                    .offset(y: chrome ? Space.xxl : 0)
            } else if let failure {
                EmptyState("Couldn't open this book", systemImage: "exclamationmark.triangle", message: failure)
            } else {
                ProgressView()
            }
            if chrome {
                chromeOverlay.transition(.opacity)
            } else if controller != nil {
                pageFooter.transition(.opacity)
            }
            floatingControls
            if let offer { offerBanner(offer) }
        }
        // The reader's own theme and appearance, whatever the app's. The preference reaches this cover only (its
        // status bar and materials); the library behind it stays Night.
        .environment(\.sharedTheme, look.theme)
        .environment(\.colorScheme, look.scheme)
        .preferredColorScheme(look.scheme)
        .statusBarHidden(!chrome)
        .task { await open() }
        .task { await syncWhileReading() }
        .onDisappear { finish() }
        .onChange(of: phase) { _, now in
            switch now {
            case .background: pause()
            case .active:
                if tracker == nil, controller != nil { tracker = SessionTracker(bookId: book.bookId, device: model.device, start: progression, at: Date()) }
                Task { await catchUpWithOtherDevices() }
            default: break
            }
        }
        .onChange(of: settings) { old, s in
            s.save(model.store)
            if let publication, usesContinuousScroll(publication, old) != usesContinuousScroll(publication, s) {
                showBook(at: here)
            } else {
                controller?.apply(settings: s, dark: scheme == .dark)
            }
        }
        .sheet(isPresented: $showSettings) { ReaderSettingsView(settings: $settings, isPDF: book.format == .pdf).sharedTheme(.stacks) }
        .sheet(isPresented: $showContents) { contentsList.sharedTheme(.stacks) }
        .sheet(isPresented: $showSearch) {
            if let publication {
                BookSearchView(publication: publication, map: map, pageOf: pageOf, query: $searchQuery, results: $searchResults) { hit in
                    jump { await $0.go(to: hit) }
                    controller?.showSearchHit(hit)
                }
                .sharedTheme(.stacks)
            }
        }
        .sheet(isPresented: $showPeople) {
            BookPeopleView(bookId: book.bookId, progression: progression, last: $people)
                .environment(model)
                .sharedTheme(.stacks)
        }
        .alert("Mark as read?", isPresented: $markRead) {
            Button("Mark as read") { model.setStatus(book, .done) }
            Button("Not yet", role: .cancel) {}
        } message: {
            Text("You've reached the end of \(book.name).")
        }
        .confirmationDialog("Highlight", isPresented: Binding(get: { tappedAnnotation != nil }, set: { if !$0 { tappedAnnotation = nil } }),
                            presenting: tappedAnnotation) { a in
            ForEach(HighlightColor.allCases, id: \.self) { c in
                Button(c.rawValue.capitalized) { update(a) { $0.color = c } }
            }
            Button("Delete", role: .destructive) { update(a) { $0.deletedAt = $0.updatedAt } }
        } message: { a in
            Text(a.note ?? a.text)
        }
    }

    // MARK: - chrome

    private var chromeOverlay: some View {
        VStack(spacing: 0) {
            topBar
            Spacer()
            bottomBar
        }
        .foregroundStyle(ThemeColor.text)
    }

    private var topBar: some View {
        ZStack {
            if sizeClass != .compact, !typeSize.isAccessibilitySize {
                Text(book.name).textRole(.headline).lineLimit(1).padding(.horizontal, 200)
            }
            // The wide bar names where "back" goes; when that no longer fits, it shrinks to the chevron alone.
            ViewThatFits(in: .horizontal) {
                topBarRow(showsLabel: true)
                topBarRow(showsLabel: false)
            }
        }
        .padding(.horizontal, Space.l)
        .padding(.top, Space.xs)
        .padding(.bottom, Space.s)
        // The reader theme's own bar color with a hairline, up through the status bar.
        .background(ThemeColor.bar)
        .overlay(alignment: .bottom) { hairline }
    }

    private var hairline: some View {
        Rectangle().fill(ThemeColor.line).frame(height: 1).accessibilityHidden(true)
    }

    private func topBarRow(showsLabel: Bool) -> some View {
        HStack(spacing: 0) {
            // Names where it goes: the reader is opened from the book's page, and closing it returns there.
            BackPill(title: "Back to book", compact: true, showsLabel: showsLabel,
                     hint: "Closes the reader and shows the book's page") { dismiss() }
            Spacer(minLength: Space.s)
            barButton("magnifyingglass", "Search in book") { showSearch = true }
                .keyboardShortcut("f", modifiers: .command)
            barButton("list.bullet", "Contents") { showContents = true }
            if book.format != .pdf {
                barButton("person.2", "People in this book") { showPeople = true }
            }
            barButton("textformat.size", "Reading settings") { showSettings = true }
        }
    }

    private func barButton(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .textRole(.body, weight: .medium)
                .frame(width: Target.minimum, height: Target.minimum)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var bottomBar: some View {
        // No spacing of its own: the scrubber's 44 pt target already leaves room above and below its line.
        VStack(alignment: .leading, spacing: 0) {
            bottomRow(leading: chapterTitle.map { AnyView(Text($0).textRole(.secondary, weight: .semibold).foregroundStyle(ThemeColor.text)) },
                      trailing: pagesLeft.map { AnyView(Text($0).textRole(.footnote).foregroundStyle(ThemeColor.dim)) })
            BookScrubber(progression: progression, map: positions.isEmpty ? nil : map, dragging: $scrubbing) { scrub(to: $0) }
                .disabled(positions.isEmpty)
            bottomRow(leading: AnyView(Text(pageLabel).textRole(.figureFootnote).foregroundStyle(ThemeColor.dim)),
                      trailing: chapterNumber.map { AnyView(Text("Chapter \($0)").textRole(.figureFootnote).foregroundStyle(ThemeColor.dim)) })
        }
        .padding(.horizontal, Space.l)
        .padding(.top, Space.m)
        .padding(.bottom, Space.xs)
        .bottomBarSurface()
        .overlay(alignment: .top) { hairline }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { bottomBarHeight = $0 }
    }

    /// Two ends of a line side by side, or stacked when the text is too large to share a line.
    private func bottomRow(leading: AnyView?, trailing: AnyView?) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Space.m) {
                if let leading { leading.lineLimit(1) }
                Spacer(minLength: 0)
                if let trailing { trailing.lineLimit(1) }
            }
            VStack(alignment: .leading, spacing: Space.xxs) {
                if let leading { leading }
                if let trailing { trailing }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var pagesLeft: String? {
        page.flatMap { map?.pagesLeftInChapter(at: $0) }.map(BookMap.pagesLeftLabel)
    }

    /// 1-based place of the current chapter in the book's map, when the page is known. Left out when the chapter's
    /// own title already says it ("Chapter 2").
    private var chapterNumber: Int? {
        guard let page, let map, let i = map.chapterIndex(at: page) else { return nil }
        if chapterTitle?.localizedCaseInsensitiveContains("Chapter \(i + 1)") == true { return nil }
        return i + 1
    }

    private var chapterTitle: String? {
        guard let page, let map, let i = map.chapterIndex(at: page), !map.chapters[i].title.isEmpty else { return nil }
        return map.chapters[i].title
    }

    /// "Page 45 of 230 · 20%", or just the percentage when the book has no page list.
    private var pageLabel: String {
        let percent = "\(Int((progression * 100).rounded()))%"
        guard let page, let map, map.pageCount > 0 else { return percent }
        return "Page \(page) of \(map.pageCount) · \(percent)"
    }

    /// With the controls hidden: the chapter and the pages left in it, quietly under the page.
    private var pageFooter: some View {
        VStack {
            Spacer()
            ChapterLine(map: map, page: page)
                .textRole(.caption)
                .foregroundStyle(ThemeColor.dim)
                .padding(.horizontal, Space.l)
                .padding(.vertical, Space.xs)
                .frame(maxWidth: .infinity)
                .screenSurface()
                .accessibilityHidden(true)
        }
    }

    /// The way back after a jump, and "Center" when the page is panned sideways.
    private var floatingControls: some View {
        VStack(spacing: Space.s) {
            Spacer()
            if offCenter {
                UndoToast("Center page", systemImage: "arrow.left.and.right") { controller?.recenter() }
                    .enters(from: .bottom)
            }
            if let o = jumps.offer, chrome || offerOverPage {
                UndoToast(JumpHistory.label(o), systemImage: o.isBack ? "arrow.uturn.backward" : "arrow.uturn.forward",
                          action: takeJumpOffer) {
                    withAnimation(chromeMotion) { jumps.dismiss() }
                }
                .enters(from: .bottom)
            }
        }
        .padding(.bottom, chrome ? bottomBarHeight + Space.s : Space.xl)
        .animate(Motion.standard, value: jumps.offer)
        .animate(Motion.standard, value: offCenter)
    }

    private func offerBanner(_ p: Position) -> some View {
        VStack {
            Spacer()
            HStack {
                Text("Pick up where you were on \(p.device.split(separator: "-").first.map(String.init) ?? "another device"): \(Int((p.progression * 100).rounded()))%?")
                    .textRole(.secondary)
                Spacer()
                Button("Jump") {
                    if let l = try? ReadiumShared.Locator(jsonString: p.locator.jsonString()) { jump { await $0.go(to: l) } }
                    offer = nil
                }
                .buttonStyle(.primary(compact: true))
                Button { offer = nil } label: { Image(systemName: "xmark") }.accessibilityLabel("Dismiss")
            }
            .padding(Space.l)
            .background(ThemeColor.raised, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .foregroundStyle(ThemeColor.text)
            .padding(Space.l)
            // Above the bottom bar when the controls show, so it never covers the chapter line.
            .padding(.bottom, chrome ? bottomBarHeight : Target.minimum)
        }
    }

    private var contentsList: some View {
        ContentsView(contents: contents, entries: Self.chapterEntries(toc: contents, positions: positions), map: map, page: page) { link in
            showContents = false
            jump { await $0.go(to: link) }
        }
    }

    // MARK: - opening and recording

    private func open() async {
        settings = ReaderSettings.load(model.store)
        guard let url = model.localFile(book), let fileURL = FileURL(url: url) else {
            failure = "The file isn't on this device yet."
            return
        }
        let http = DefaultHTTPClient()
        let retriever = AssetRetriever(httpClient: http)
        let opener = PublicationOpener(parser: DefaultPublicationParser(httpClient: http, assetRetriever: retriever, pdfFactory: DefaultPDFDocumentFactory()))
        let asset: Asset
        switch await retriever.retrieve(url: fileURL) {
        case .success(let a): asset = a
        case .failure(let e): failure = "\(e)"; return
        }
        let publication: Publication
        switch await opener.open(asset: asset, allowUserInteraction: false) {
        case .success(let p): publication = p
        case .failure(let e): failure = "\(e)"; return
        }
        if case .success(let toc) = await publication.tableOfContents() { contents = toc }
        if case .success(let all) = await publication.positions() {
            lastPosition = all.count
            positions = all
        }
        map = Self.chapterMap(toc: contents, positions: positions)
        var (start, furthest) = PositionPolicy.open(all: model.positions(book))
        var initial = start.flatMap { try? ReadiumShared.Locator(jsonString: $0.locator.jsonString()) }
        if let startAt, let l = try? ReadiumShared.Locator(jsonString: startAt.jsonString()) {
            initial = l
            furthest = nil
            start = nil
        }
        self.publication = publication
        here = initial
        movedAt = start?.updatedAt ?? 0
        showBook(at: initial)
        if controller != nil {
            progression = start?.progression ?? initial?.locations.totalProgression ?? 0
            offer = furthest
            tracker = SessionTracker(bookId: book.bookId, device: model.device, start: progression, at: Date())
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { withAnimation(chromeMotion) { chrome = false } }
        } else {
            return
        }
        // Opened from what this device knew; another device may have read on since its last sync.
        if startAt == nil { await catchUpWithOtherDevices() }
    }

    /// Shows the book at `locator` in the reader the settings call for (Stacks' scroll view or Readium's).
    private func showBook(at locator: ReadiumShared.Locator?) {
        guard let publication else { return }
        release(controller)
        do {
            let c = try makeBookReader(publication: publication, initialLocation: locator, settings: settings, dark: scheme == .dark)
            c.onLocation = { locator in record(locator) }
            c.onTap = { withAnimation(chromeMotion) { chrome.toggle() } }
            c.onAnnotate = { locator, text, kind, note in annotate(locator, text: text, kind: kind, note: note) }
            c.onAnnotationTapped = { id in tappedAnnotation = try? model.store.annotation(id: id) }
            c.onOffCenter = { off in offCenter = off }
            skipNextLocation = true
            controller = c
            c.show(annotations: model.annotations(book))
        } catch {
            failure = "\(error)"
        }
    }

    /// The controller's closures hold this view's state; let both go.
    private func release(_ c: (any BookReader)?) {
        c?.onLocation = nil
        c?.onTap = nil
        c?.onAnnotate = nil
        c?.onAnnotationTapped = nil
        c?.onOffCenter = nil
    }

    // MARK: - jumps (each can be taken back)

    /// Moves somewhere else in the book, remembering where the reader was so "Back to page N" can return.
    private func jump(_ go: @escaping (any BookReader) async -> Void) {
        guard let controller else { return }
        if let here { jumps.jumped(from: here, page: page) }
        controller.showSearchHit(nil)
        showOfferOverPage()
        jumpLanding = true
        Task { await go(controller) }
    }

    private func takeJumpOffer() {
        guard let o = jumps.offer, let controller else { return }
        if let here { jumps.took(from: here, page: page) } else { jumps.dismiss() }
        showOfferOverPage()
        Task { await controller.go(to: o.spot) }
    }

    /// The offer stays with the controls until dismissed or replaced; over the page it shows for two minutes.
    private func showOfferOverPage() {
        jumpCount += 1
        let n = jumpCount
        offerOverPage = true
        Task {
            try? await Task.sleep(for: .seconds(120))
            if jumpCount == n { withAnimation(chromeMotion) { offerOverPage = false } }
        }
    }

    /// The page a locator is on; search matches carry only their file (and maybe how far into it).
    private func pageOf(_ l: ReadiumShared.Locator) -> Int? {
        if let p = l.locations.position { return p }
        let key = l.href.normalized.removingFragment().string
        let same = positions.filter { $0.href.normalized.removingFragment().string == key }
        guard let first = same.first else { return nil }
        guard let into = l.locations.progression else { return first.locations.position }
        return (same.last { ($0.locations.progression ?? 0) <= into } ?? first).locations.position
    }

    private func scrub(to fraction: Double) {
        guard let map, !positions.isEmpty else { return }
        let target = positions[map.page(at: fraction) - 1]
        guard target.locations.position != page else { return }
        jump { await $0.go(to: target) }
    }

    /// The table of contents as pages: each entry starts on the first page of its file, or on its PDF page.
    static func chapterMap(toc: [ReadiumShared.Link], positions: [ReadiumShared.Locator]) -> BookMap {
        BookMap(chapters: chapterEntries(toc: toc, positions: positions).map(\.chapter), pageCount: positions.count)
    }

    /// Each table-of-contents entry that could be placed on a page, with its link, in contents order (the same
    /// order as the map's chapters).
    static func chapterEntries(toc: [ReadiumShared.Link], positions: [ReadiumShared.Locator]) -> [ContentsEntry] {
        var firstPage: [String: Int] = [:]
        for (i, p) in positions.enumerated() {
            let key = p.href.normalized.removingFragment().string
            if firstPage[key] == nil { firstPage[key] = p.locations.position ?? i + 1 }
        }
        var entries: [ContentsEntry] = []
        func walk(_ links: [ReadiumShared.Link], depth: Int) {
            for link in links {
                let url = link.url()
                var start: Int?
                if let f = url.fragment, f.hasPrefix("page=") { start = Int(f.dropFirst(5)) }
                if start == nil { start = firstPage[url.normalized.removingFragment().string] }
                if let start { entries.append(.init(link: link, chapter: .init(title: link.title ?? "", depth: depth, start: start))) }
                walk(link.children, depth: depth + 1)
            }
        }
        walk(toc, depth: 0)
        return entries
    }

    /// Syncs, then offers to jump if another device has read on since this one last moved.
    private func catchUpWithOtherDevices() async {
        guard controller != nil else { return }
        await model.sync()
        guard let latest = PositionPolicy.open(all: model.positions(book)).start,
              latest.device != model.device, latest.updatedAt > movedAt,
              abs(latest.progression - progression) >= 0.001 else { return }
        offer = latest
    }

    private func record(_ locator: ReadiumShared.Locator) {
        let p = locator.locations.totalProgression ?? progression
        progression = p
        here = locator
        if jumpLanding {
            jumpLanding = false
            if let o = jumps.offer, o.page != nil, o.page == locator.locations.position { jumps.dismiss() }
        }
        if skipNextLocation {
            skipNextLocation = false
            return
        }
        guard let json = try? locator.jsonString(), let parsed = StacksKit.JSONValue.parse(json) else { return }
        let value = LocatorFit.fit(parsed)
        let now = Date()
        movedAt = Int64(now.timeIntervalSince1970 * 1000)
        // Saved on every page turn: a failure is logged, not shown (the next turn saves the position again).
        do {
            try model.store.putPosition(Position(bookId: book.bookId, device: model.device, locator: value, progression: p,
                                                 updatedAt: Int64(now.timeIntervalSince1970 * 1000)), dirty: true)
            if let s = tracker?.turn(to: p, at: now) { try model.store.putSession(s, dirty: true) }
        } catch {
            AppLog.store.logger.error("position not saved, book \(book.bookId, privacy: .public): \(AppLog.kind(error), privacy: .public)")
        }
        let atEnd = (locator.locations.position.map { lastPosition != nil && $0 >= lastPosition! } ?? false) || p >= 0.995
        if atEnd && !askedMarkRead && book.status != .done {
            askedMarkRead = true
            markRead = true
        }
    }

    private func annotate(_ locator: ReadiumShared.Locator, text: String, kind: AnnotationKind, note: String?) {
        guard let json = try? locator.jsonString(), let parsed = StacksKit.JSONValue.parse(json) else { return }
        let value = LocatorFit.fit(parsed)
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let a = Annotation(annotationId: UUID().uuidString.lowercased(), bookId: book.bookId, kind: kind, color: .yellow, locator: value,
                           text: text, note: note, createdAt: now, updatedAt: now, deletedAt: nil, device: model.device, source: .stacks)
        save(a)
    }

    private func update(_ a: Annotation, _ change: (inout Annotation) -> Void) {
        var next = a
        change(&next)
        next.updatedAt = max(Int64(Date().timeIntervalSince1970 * 1000), a.updatedAt + 1)
        if next.deletedAt != nil { next.deletedAt = next.updatedAt }
        save(next)
    }

    /// A highlight or note he made: shown only once stored; otherwise he is told, with a way to try again.
    private func save(_ a: Annotation) {
        do {
            try model.store.putAnnotation(a, dirty: true)
        } catch {
            model.couldNotSave(a.kind == .note ? "This note" : "This highlight", error) { save(a) }
            return
        }
        refreshAnnotations()
    }

    private func refreshAnnotations() {
        model.revision += 1
        controller?.show(annotations: model.annotations(book))
        Task { await model.sync() }
    }

    /// A reading session that ended: logged if it can't be stored (it only feeds the habit and the reading log).
    private func endSession(_ s: Session) {
        do { try model.store.putSession(s, dirty: true) } catch {
            AppLog.store.logger.error("reading session not saved, book \(book.bookId, privacy: .public): \(AppLog.kind(error), privacy: .public)")
        }
    }

    private func syncWhileReading() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(15))
            if Task.isCancelled { break }
            await model.sync()
        }
    }

    /// Leaving the app: end the session and send the position now, so another device opens here.
    private func pause() {
        if var t = tracker, let s = t.end(at: Date()) { endSession(s) }
        tracker = nil
        let task = UIApplication.shared.beginBackgroundTask(withName: "stacks-sync")
        Task {
            await model.sync(closing: book.bookId)
            UIApplication.shared.endBackgroundTask(task)
        }
    }

    private func finish() {
        if var t = tracker, let s = t.end(at: Date()) { endSession(s) }
        tracker = nil
        release(controller)
        controller = nil
        let id = book.bookId
        Task { await model.sync(closing: id) }
    }
}

/// Puts the UIKit reader in SwiftUI.
struct ReaderHost: UIViewControllerRepresentable {
    let controller: UIViewController
    func makeUIViewController(context _: Context) -> UIViewController { controller }
    func updateUIViewController(_: UIViewController, context _: Context) {}
}
