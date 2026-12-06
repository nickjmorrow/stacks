import Foundation
import Testing
@testable import StacksKit

final class MemoryKeyStore: DeviceKeyStore, @unchecked Sendable {
    var key: String?
    var accepts = true
    func read() -> String? { key }
    func write(_ key: String) -> Bool {
        guard accepts else { return false }
        self.key = key
        return true
    }
}

private func tempFile(_ text: String) throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("device-key-\(UUID().uuidString)")
    try text.write(to: url, atomically: true, encoding: .utf8)
    return url
}

@Test func aDroppedKeyMovesIntoTheStoreAndTheFileGoes() throws {
    let store = MemoryKeyStore()
    let file = try tempFile("test-key-1\n")
    #expect(DeviceKey.load(importing: [file], into: store) == "test-key-1")
    #expect(store.key == "test-key-1")
    #expect(!FileManager.default.fileExists(atPath: file.path))
    #expect(DeviceKey.load(importing: [file], into: store) == "test-key-1")
}

@Test func aNewFileReplacesTheStoredKey() throws {
    let store = MemoryKeyStore()
    store.key = "old"
    #expect(DeviceKey.load(importing: [try tempFile("new")], into: store) == "new")
    #expect(store.key == "new")
}

@Test func whenTheStoreRefusesTheFileStays() throws {
    let store = MemoryKeyStore()
    store.accepts = false
    let file = try tempFile("kept")
    #expect(DeviceKey.load(importing: [file], into: store) == "kept")
    #expect(FileManager.default.fileExists(atPath: file.path))
    try FileManager.default.removeItem(at: file)
}

@Test func noFileAndNothingStoredMeansNoKey() {
    let missing = FileManager.default.temporaryDirectory.appendingPathComponent("no-such-\(UUID().uuidString)")
    #expect(DeviceKey.load(importing: [missing], into: MemoryKeyStore()) == nil)
}
