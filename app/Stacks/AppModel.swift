// The app's state: the library (from the local copy, refreshed from the server), filters, sync status,
// downloads, and the edits made here.

import Foundation
import Observation
import SharedUI
import StacksKit
import UIKit

@Observable @MainActor
final class AppModel {
    /// The server address from the build (STACKS_SERVER_URL: the sample server in Debug and simulator builds, the one
    /// in .env in Release builds for a device or the Mac), else a server on this machine. Settings and the
    /// STACKS_SERVER environment variable override it.
    static let defaultServer: String = {
        let injected = Bundle.main.object(forInfoDictionaryKey: "StacksServerURL") as? String ?? ""
        return injected.isEmpty ? "http://localhost:8451" : injected
    }()

    let store: LocalStore
    private let supportDir: URL
    /// This device's key for the server lock (DeviceKey); nil in test builds and against the sample server.
    private let deviceKey: String?
    let device: String
    private(set) var api: StacksAPI
    private(set) var engine: SyncEngine
    private(set) var downloads: DownloadManager

    var library: LibraryResponse? {
        didSet {
            searchText = LibraryFilter.haystacks(library?.books ?? [])
            reshow()
        }
    }
    var filter = LibraryFilter() {
        didSet { reshow() }
    }
    /// The books that pass the filter, kept up to date by `reshow` so views don't refilter on every redraw.
    private(set) var shown: [LibraryBook] = []
    @ObservationIgnored private var searchText: [String: String] = [:]
    var selected: String?
    /// A book the reader should open as soon as its page shows (from a stacks://book link).
    var readRequest: String?
    /// The Settings sheet is open (the toolbar button, or Stacks > Settings on the Mac).
    var showingSettings = false
    var lastSynced: Date?
    var offline = false
    var syncError: String?
    var downloadProgress: (done: Int, total: Int)?
    /// A short message about a file opened with Stacks ("Added Dune…"), cleared after a few seconds.
    var notice: String?
    /// Bumped when highlights, notes or positions change, so views re-read the store.
    var revision = 0
    /// A change this device couldn't save, shown by the screen on top (`showsSaveProblems`) with a way to try again.
    var saveProblem: SaveProblem?
    /// The screens that can show `saveProblem`, the top one last: only that one presents it.
    var saveProblemHosts: [UUID] = []

    /// Minutes of reading that make a day count for the habit (the widget's streak and week).
    var goalMinutes: Int {
        didSet {
            guard !reverting, goalMinutes != oldValue else { return }
            do {
                try store.setGoalMinutes(goalMinutes)
            } catch {
                let wanted = goalMinutes
                revert { $0.goalMinutes = oldValue }
                couldNotSave("The daily goal", error) { [weak self] in self?.goalMinutes = wanted }
                return
            }
            Task { await refreshWidget() }
        }
    }

    var serverURL: String {
        didSet {
            guard !reverting, serverURL != oldValue else { return }
            do {
                try store.setSetting("server", serverURL)
            } catch {
                let wanted = serverURL
                revert { $0.serverURL = oldValue }
                couldNotSave("The server address", error) { [weak self] in self?.serverURL = wanted }
                return
            }
            rebuildClients()
        }
    }

    /// Set while a setting that couldn't be saved is put back, so putting it back isn't saved again.
    @ObservationIgnored private var reverting = false

    private func revert(_ change: (AppModel) -> Void) {
        reverting = true
        change(self)
        reverting = false
    }

    init() {
        let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id)
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        supportDir = dir
        // swiftlint:disable:next force_try
        store = try! LocalStore(path: dir.appendingPathComponent("stacks.sqlite").path)
        let kind = switch UIDevice.current.userInterfaceIdiom {
        case .pad: "iPad"
        case .mac: "Mac"
        default: "iPhone"
        }
        device = (try? store.device(kind: kind)) ?? "\(kind)-0000"
        let server = ProcessInfo.processInfo.environment["STACKS_SERVER"] ?? (try? store.setting("server")) ?? Self.defaultServer
        serverURL = server
        goalMinutes = (try? store.goalMinutes()) ?? ReadingHabit.defaultGoalMinutes
        let key = DeviceKey.load(importing: Self.keyDrops(supportDir: dir), into: KeychainDeviceKeyStore(service: "com.nicholai.stacks"))
        deviceKey = key
        let api = HTTPStacksAPI(baseURL: URL(string: server) ?? URL(string: Self.defaultServer)!, deviceKey: key)
        self.api = api
        engine = SyncEngine(api: api, store: store, device: device)
        downloads = DownloadManager(api: api, store: store)
        #if DEBUG
            // `simctl launch <device> com.nicholai.stacks -breakTable edits` (or annotations): see a change that can't be saved.
            if let table = UserDefaults.standard.string(forKey: "breakTable") { try? store.breakTableForTesting(table) }
        #endif
        library = try? store.library()
        searchText = LibraryFilter.haystacks(books)
        reshow()
    }

    /// Where ops/provision-key.sh leaves a new key: the app's Documents folder on iPhone and iPad (devicectl writes
    /// there); on the Mac, Application Support (the app isn't sandboxed, and writing into another app's group container
    /// from a shell needs a prompt). The shared container is checked too.
    private static func keyDrops(supportDir: URL) -> [URL] {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        var drops = [supportDir.appendingPathComponent(DeviceKey.fileName), documents.appendingPathComponent(DeviceKey.fileName)]
        #if targetEnvironment(macCatalyst)
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            drops.append(appSupport.appendingPathComponent("Stacks", isDirectory: true).appendingPathComponent(DeviceKey.fileName))
        #endif
        return drops
    }

    private func rebuildClients() {
        guard let url = URL(string: serverURL) else { return }
        api = HTTPStacksAPI(baseURL: url, deviceKey: deviceKey)
        engine = SyncEngine(api: api, store: store, device: device)
        downloads = DownloadManager(api: api, store: store)
    }

    // MARK: - library

    var books: [LibraryBook] { library?.books ?? [] }
    var tags: [TagInfo] { library?.tags ?? [] }
    private func reshow() { shown = filter.apply(books, tags: tags, haystacks: searchText) }
    var readingNow: [LibraryBook] { LibraryFilter.readingNow(books) }
    var groups: [LibraryFilter.Group] { LibraryFilter.groups(tags) }

    func open(_ link: DeepLink) {
        switch link {
        case .library: break
        case .book(let id):
            selected = id
            readRequest = id
        }
    }

    func book(_ id: String?) -> LibraryBook? { books.first { $0.bookId == id } }

    func coverURL(_ book: LibraryBook) -> URL? { book.coverUrl.map { api.coverURL(path: $0) } }
    /// The cover's request, carrying this device's key.
    func coverRequest(_ book: LibraryBook) -> URLRequest? { coverURL(book).map { api.authorized($0) } }

    func groupOf(tag: String) -> String { tags.first { $0.title == tag }?.group ?? LibraryFilter.otherGroup }

    // MARK: - sync

    func sync(closing: String? = nil) async {
        let outcome = await engine.syncNow(closing: closing)
        apply(outcome)
        if case .synced = outcome { await refreshWidget(fetchCovers: true) } else { await refreshWidget() }
        revision += 1
        await startDownloads()
        // A book just closed: the server writes the recap of that reading (nothing for a PDF), then the widget shows it.
        // Last, so nothing waits on the call; still inside the sync, so leaving the app's background time covers it.
        if case .synced = outcome, let closing {
            do {
                _ = try await api.recap(bookId: closing, write: true)
                await refreshWidget(fetchCovers: true)
            } catch {
                AppLog.sync.logger.error("recap not written, book \(closing, privacy: .public): \(AppLog.kind(error), privacy: .public)")
            }
        }
    }

    /// A file opened with Stacks (Open With, double-click): copied into the shared container and queued for upload to the server.
    func importFile(_ url: URL) async {
        let ext = url.pathExtension.lowercased()
        guard ext == "epub" || ext == "pdf" else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let uploads = supportDir.appendingPathComponent("Uploads", isDirectory: true)
            try FileManager.default.createDirectory(at: uploads, withIntermediateDirectories: true)
            let dest = uploads.appendingPathComponent("\(UUID().uuidString)-\(url.lastPathComponent)")
            try FileManager.default.copyItem(at: url, to: dest)
            try store.enqueueUpload(path: dest.path, name: url.lastPathComponent)
            say("Adding \(url.deletingPathExtension().lastPathComponent)…")
            await sync()
            say("Added \(url.deletingPathExtension().lastPathComponent)")
        } catch {
            say("Couldn't add this file: \(error.localizedDescription)")
        }
    }

    private func say(_ text: String) {
        notice = text
        Task {
            try? await Task.sleep(for: .seconds(6))
            if notice == text { notice = nil }
        }
    }

    func refreshWidget(fetchCovers: Bool = false) async {
        let api = api
        await WidgetBridge.refresh(store: store, books: books, goalMinutes: goalMinutes, fetchCovers: fetchCovers,
                                   coverRequest: { coverRequest($0) }, recap: { try await api.recap(bookId: $0, write: false) })
    }

    private func apply(_ outcome: SyncOutcome) {
        switch outcome {
        case .synced(let at):
            lastSynced = at
            offline = false
            syncError = nil
        case .offline:
            offline = true
        case .failed(let message):
            syncError = message
        }
        do {
            if let lib = try store.library() { library = lib }
        } catch {
            AppLog.store.logger.error("library not read after sync: \(AppLog.kind(error), privacy: .public)")
        }
    }

    private func startDownloads() async {
        let books = books
        await downloads.run(books: books) { done, total in
            Task { @MainActor in self.downloadProgress = done < total ? (done, total) : nil }
        }
    }

    func localFile(_ book: LibraryBook) -> URL? { downloads.localURL(for: book.bookId) }

    /// Downloading this book failed three times (a wrong file each time, or the book is gone).
    func couldNotDownload(_ book: LibraryBook) -> Bool {
        _ = revision
        guard let sha = book.fileSha256 else { return false }
        return ((try? store.downloadFailures(bookId: book.bookId, sha: sha)) ?? 0) >= DownloadPlanner.maxFailures
    }

    func retryDownload(_ book: LibraryBook) {
        do {
            try store.clearDownloadFailures(bookId: book.bookId)
        } catch {
            couldNotSave("Trying this download again", error) { [weak self] in self?.retryDownload(book) }
            return
        }
        revision += 1
        Task { await sync() }
    }

    // MARK: - edits (stored and queued, then shown, then synced)

    /// Shows the edit once it is stored and queued for the server; if it can't be stored, nothing changes on screen and
    /// `saveProblem` says so, with a way to try again. False when the edit wasn't made.
    @discardableResult
    func edit(_ book: LibraryBook, _ patch: BookPatch) -> Bool {
        guard let lib = library else { return false }
        do {
            guard let next = try LibraryEdits.record(patch, bookId: book.bookId, in: lib, store: store) else { return false }
            library = next
        } catch {
            couldNotSave("This change", error) { [weak self] in self?.edit(book, patch) }
            return false
        }
        Task { await sync() }
        return true
    }

    func setStatus(_ book: LibraryBook, _ status: BookStatus) {
        var patch = BookPatch(status: .set(status))
        if status == .done && book.finished == nil { patch.finished = .set(Self.today()) }
        edit(book, patch)
    }

    func setRating(_ book: LibraryBook, _ rating: Int?) {
        edit(book, BookPatch(rating: rating.map { .set($0) } ?? .clear))
    }

    func setRec(_ book: LibraryBook, _ rec: String) {
        let r = rec.trimmingCharacters(in: .whitespacesAndNewlines)
        edit(book, BookPatch(rec: r.isEmpty ? .clear : .set(r)))
    }

    func setPaper(_ book: LibraryBook, _ paper: Bool) {
        edit(book, BookPatch(paper: paper))
    }

    @discardableResult
    func setTags(_ book: LibraryBook, _ tags: [String]) -> Bool {
        edit(book, BookPatch(tags: tags))
    }

    /// Something couldn't be written to this device's database: logged (kind of error only) and shown to him.
    func couldNotSave(_ what: String, _ error: any Error, retry: (@MainActor () -> Void)? = nil) {
        AppLog.store.logger.error("not saved (\(what, privacy: .public)): \(AppLog.kind(error), privacy: .public)")
        saveProblem = SaveProblem(message: "\(what) couldn't be saved on this device, so nothing changed. Try again in a moment.",
                                  retry: retry)
    }

    static func today() -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    // MARK: - reading data

    func annotations(_ book: LibraryBook) -> [Annotation] {
        _ = revision
        return (try? store.annotations(bookId: book.bookId)) ?? []
    }

    func positions(_ book: LibraryBook) -> [Position] {
        _ = revision
        return (try? store.positions(bookId: book.bookId)) ?? []
    }
}

/// A change that couldn't be saved, and how to try it again.
struct SaveProblem: Identifiable {
    let id = UUID()
    let message: String
    let retry: (@MainActor () -> Void)?
}
