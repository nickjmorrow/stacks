// Where sync and save problems are written, so `log show --predicate 'subsystem == "<bundle id>"'` can say why something
// didn't save or sync. Messages carry ids and kinds of error only: never titles, notes, highlights or server text.

import Foundation
import os

public enum Log {
    static let subsystem = Bundle.main.bundleIdentifier ?? "com.nicholai.stacks"
    public static let sync = Logger(subsystem: subsystem, category: "sync")
    public static let store = Logger(subsystem: subsystem, category: "store")

    /// What kind of error this is, without its message (a server's message can quote a title or a note).
    public static func kind(_ error: any Error) -> String {
        switch error {
        case APIError.offline: return "offline"
        case APIError.server(let status, _): return "server \(status)"
        case APIError.decoding: return "unreadable response"
        default:
            let ns = error as NSError
            return "\(type(of: error)) \(ns.domain) \(ns.code)"
        }
    }
}
