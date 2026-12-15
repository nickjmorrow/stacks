// Hands the home-screen widget what it shows: the habit summary and the covers of the books being read,
// written into the app-group container. The widget never talks to the server.

import Foundation
import SharedUI
import StacksKit
import UIKit
import WidgetKit

@MainActor
enum WidgetBridge {
    /// Covers are saved this wide (points); the widget draws them at most about 60 points wide.
    private static let coverWidth: CGFloat = 200

    /// Covers that couldn't be fetched ("bookId|url"): not tried again until the app restarts.
    private static var failedCovers: Set<String> = []

    /// `fetchCovers` is false when the server couldn't be reached (and for goal changes): the summary still updates from
    /// what's on the device, and no sync waits on a download.
    /// The last recaps read from the server, kept so an offline refresh still shows them.
    private static var recaps: [String: String] = [:]

    /// `recap` reads a book's stored "Just read" text from the server (only when it can be reached); a failure keeps
    /// the one already shown.
    static func refresh(store: LocalStore, books: [LibraryBook], goalMinutes: Int, fetchCovers: Bool,
                        coverRequest: (LibraryBook) -> URLRequest?, recap: (String) async throws -> String?) async {
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id) else { return }
        let now = Date()
        let shown = Array(LibraryFilter.readingInApp(books).prefix(WidgetSummary.bookCount))

        for book in shown {
            let file = WidgetFiles.coverURL(bookId: book.bookId, in: container)
            guard fetchCovers, !FileManager.default.fileExists(atPath: file.path), var request = coverRequest(book) else { continue }
            request.timeoutInterval = 10
            let key = "\(book.bookId)|\(request.url?.absoluteString ?? "")"
            guard !failedCovers.contains(key) else { continue }
            guard let data = try? await URLSession.shared.data(for: request).0,
                  let jpeg = downscaled(data) else {
                failedCovers.insert(key)
                continue
            }
            // The widget's covers are a cache: one that can't be written is drawn as a placeholder and fetched again next sync.
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            do { try jpeg.write(to: file, options: .atomic) } catch {
                AppLog.store.logger.error("widget cover not saved, book \(book.bookId, privacy: .public): \(AppLog.kind(error), privacy: .public)")
            }
        }
        let ids = Set(shown.map(\.bookId))
        if fetchCovers {
            for book in shown {
                do { recaps[book.bookId] = try await recap(book.bookId) } catch {
                    AppLog.sync.logger.error("widget recap not read, book \(book.bookId, privacy: .public): \(AppLog.kind(error), privacy: .public)")
                }
            }
        }
        recaps = recaps.filter { ids.contains($0.key) }
        WidgetFiles.removeCovers(except: ids, in: container)
        let withFile = ids.filter { FileManager.default.fileExists(atPath: WidgetFiles.coverURL(bookId: $0, in: container).path) }

        let since = Int64(now.addingTimeInterval(-401 * 86_400).timeIntervalSince1970 * 1000)
        let sessions = (try? store.sessions(endedAfter: since)) ?? []
        let summary = WidgetSummary.make(sessions: sessions, books: books, goalMinutes: goalMinutes, coverFiles: withFile,
                                         recaps: recaps, places: places(shown, store: store), now: now, calendar: .current)
        do { try WidgetFiles.write(summary, in: container) } catch {
            AppLog.store.logger.error("widget summary not saved: \(AppLog.kind(error), privacy: .public)")
        }
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Each shown book's latest saved position (any device), for where the reader left off.
    private static func places(_ books: [LibraryBook], store: LocalStore) -> [String: WidgetPlace] {
        var out: [String: WidgetPlace] = [:]
        for book in books {
            if let p = (try? store.positions(bookId: book.bookId))?.first { out[book.bookId] = WidgetPlace(p) }
        }
        return out
    }

    private static func downscaled(_ data: Data) -> Data? {
        guard let image = UIImage(data: data), image.size.width > 0 else { return nil }
        let scale = min(coverWidth / image.size.width, 1)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.8) { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
