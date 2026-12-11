import SharedLog
import Testing
@testable import StacksKit

/// What the log says about an API error: its kind and status, never the server's message.
@Suite struct LogKindTests {
    @Test func apiErrorsKeepTheirStatusButNotTheirMessage() {
        #expect(AppLog.kind(APIError.server(status: 503, message: "A Made-Up Title is busy")) == "server 503")
        #expect(AppLog.kind(APIError.offline) == "offline")
        #expect(AppLog.kind(APIError.decoding("raw body text")) == "unreadable response")
    }
}
