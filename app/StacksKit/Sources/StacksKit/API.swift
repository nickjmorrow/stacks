// The Stacks server's API (src/server/app.ts). The app talks to nothing else.

import Foundation
import SharedLog

public enum APIError: Error, Equatable, Sendable {
    /// No network, or the server can't be reached.
    case offline
    case server(status: Int, message: String)
    case decoding(String)
}

public protocol StacksAPI: Sendable {
    func library() async throws -> LibraryResponse
    /// nil when the server saved the edit but couldn't read the page back (Grimoire busy).
    func patch(bookId: String, _ patch: BookPatch) async throws -> LibraryBook?
    func sync(_ req: SyncRequest) async throws -> SyncResponse
    /// Every device's reading sessions that started at or after `from` (ms since epoch): the reading log.
    func sessions(from: Int64) async throws -> [Session]
    /// Uploads a book file; returns its bookId.
    func upload(file: URL, name: String) async throws -> String
    func fileURL(bookId: String) -> URL
    func coverURL(path: String) -> URL
    /// The people in a book as of `upTo` (0...1 through the book), written only from the text before that point.
    func people(bookId: String, upTo: Double) async throws -> BookPeople
    /// The "Just read" recap of the book's latest reading session, nil when there is none. `write` asks the server to
    /// write it first if it isn't current (after closing a book); otherwise only the stored one is read.
    func recap(bookId: String, write: Bool) async throws -> String?
    /// A GET for one of the server's URLs (a cover, a book file) carrying this device's key.
    func authorized(_ url: URL) -> URLRequest
}

public extension StacksAPI {
    func authorized(_ url: URL) -> URLRequest { URLRequest(url: url) }

    func people(bookId _: String, upTo _: Double) async throws -> BookPeople {
        throw APIError.server(status: 501, message: "Not available")
    }

    func recap(bookId _: String, write _: Bool) async throws -> String? { nil }
}

/// GET /api/books/:id/people: who's who so far, with nothing from past the reader's position.
public struct BookPeople: Codable, Equatable, Sendable {
    public struct Person: Codable, Equatable, Sendable, Identifiable {
        public var name: String
        public var role: String
        public var summary: String
        public var id: String { name }

        public init(name: String, role: String, summary: String) {
            self.name = name
            self.role = role
            self.summary = summary
        }
    }

    public var people: [Person]
    /// The position the list actually covers (the server rounds down to steps of 5%).
    public var upTo: Double

    public init(people: [Person], upTo: Double) {
        self.people = people
        self.upTo = upTo
    }
}

private struct ServerError: Decodable { var error: String }

public struct HTTPStacksAPI: StacksAPI {
    public let baseURL: URL
    let session: URLSession
    /// This device's key (DeviceKey), sent as `Authorization: Bearer` on every request; nil sends none.
    let deviceKey: String?

    public init(baseURL: URL, deviceKey: String? = nil, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.deviceKey = deviceKey
        self.session = session
    }

    public func authorized(_ url: URL) -> URLRequest {
        var req = URLRequest(url: url)
        if let deviceKey { req.setValue("Bearer \(deviceKey)", forHTTPHeaderField: "Authorization") }
        return req
    }

    public func library() async throws -> LibraryResponse {
        // `paper=1`: this app shows books with no file (a server answers older apps without them).
        try await send(request("GET", "/api/library?paper=1"))
    }

    public func patch(bookId: String, _ patch: BookPatch) async throws -> LibraryBook? {
        struct Answer: Decodable { var book: LibraryBook? }
        var req = request("PATCH", "/api/books/\(escape(bookId))")
        req.httpBody = try JSONEncoder().encode(patch)
        return (try await send(req) as Answer).book
    }

    public func sync(_ body: SyncRequest) async throws -> SyncResponse {
        var req = request("POST", "/api/sync")
        req.httpBody = try JSONEncoder().encode(body)
        return try await send(req)
    }

    public func sessions(from: Int64) async throws -> [Session] {
        struct Answer: Decodable { var sessions: [Session] }
        return (try await send(request("GET", "/api/sessions?from=\(from)")) as Answer).sessions
    }

    public func upload(file: URL, name: String) async throws -> String {
        struct Answer: Decodable { var bookId: String }
        var req = request("POST", "/api/books")
        req.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        req.setValue(name.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(.init(charactersIn: "-._~"))), forHTTPHeaderField: "X-Filename")
        req.timeoutInterval = 600
        let (data, res) = try await call { try await session.upload(for: req, fromFile: file) }
        return (try decode(data, res) as Answer).bookId
    }

    public func people(bookId: String, upTo: Double) async throws -> BookPeople {
        var req = request("GET", "/api/books/\(escape(bookId))/people?upTo=\(String(format: "%.4f", min(1, max(0, upTo))))")
        // Writing a fresh list reads a stretch of the book and can take a while.
        req.timeoutInterval = 180
        return try await send(req)
    }

    public func recap(bookId: String, write: Bool) async throws -> String? {
        struct Recap: Decodable { var text: String }
        struct Answer: Decodable { var recap: Recap? }
        var req = request(write ? "POST" : "GET", "/api/books/\(escape(bookId))/recap")
        // Writing one reads the passage and asks Claude: a few seconds, sometimes more.
        if write { req.timeoutInterval = 60 }
        return (try await send(req) as Answer).recap?.text
    }

    public func fileURL(bookId: String) -> URL {
        baseURL.appendingPathComponent("api/books/\(bookId)/file")
    }

    public func coverURL(path: String) -> URL {
        URL(string: path, relativeTo: baseURL)?.absoluteURL ?? baseURL
    }

    // MARK: - plumbing

    private func escape(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? s
    }

    private func request(_ method: String, _ path: String) -> URLRequest {
        var req = authorized(URL(string: path, relativeTo: baseURL)!.absoluteURL)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.timeoutInterval = 30
        return req
    }

    private func send<T: Decodable>(_ req: URLRequest) async throws -> T {
        let (data, res) = try await call { try await session.data(for: req) }
        return try decode(data, res)
    }

    private func call(_ fn: () async throws -> (Data, URLResponse)) async throws -> (Data, URLResponse) {
        do {
            return try await fn()
        } catch let e as URLError {
            throw e.code == .cancelled ? e : APIError.offline
        }
    }

    private func decode<T: Decodable>(_ data: Data, _ res: URLResponse) throws -> T {
        let status = (res as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let message = (try? JSONDecoder().decode(ServerError.self, from: data).error) ?? String(decoding: data, as: UTF8.self)
            throw APIError.server(status: status, message: message)
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw APIError.decoding(String(describing: error))
        }
    }
}

/// The log names an API error by kind, keeping the status ("server 503") but never the server's message.
extension APIError: LogKind {
    public var logKind: String {
        switch self {
        case .offline: "offline"
        case .server(let status, _): "server \(status)"
        case .decoding: "unreadable response"
        }
    }
}
