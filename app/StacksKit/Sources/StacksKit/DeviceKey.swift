// This device's key for the server lock. It arrives as a file named `device-key` (put in the app's data folder
// by ops/provision-key.sh when the app is installed), is moved into the Keychain on the next launch, and the file
// is deleted. If the Keychain can't take it, the file stays and is read from there.

import Foundation
import Security

/// Where the key is kept once imported.
public protocol DeviceKeyStore: Sendable {
    func read() -> String?
    /// True when the key is safely stored.
    func write(_ key: String) -> Bool
}

public enum DeviceKey {
    public static let fileName = "device-key"

    /// The key: a new one from any of `files` (which then replaces the stored key and is deleted), else the stored
    /// one, else nil (the sample server and test builds need none).
    public static func load(importing files: [URL], into store: DeviceKeyStore) -> String? {
        for file in files {
            guard let raw = try? String(contentsOf: file, encoding: .utf8) else { continue }
            let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty else { continue }
            // A file that won't delete is imported again next launch, the same key: nothing lost.
            if store.write(key) { try? FileManager.default.removeItem(at: file) }
            return key
        }
        return store.read()
    }
}

/// The Keychain, readable after the device's first unlock (so background syncs still have it), never synced.
public struct KeychainDeviceKeyStore: DeviceKeyStore {
    let service: String
    let account = "device-key"

    public init(service: String) { self.service = service }

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
         kSecAttrAccount as String: account, kSecUseDataProtectionKeychain as String: true]
    }

    public func read() -> String? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public func write(_ key: String) -> Bool {
        SecItemDelete(query as CFDictionary)
        var q = query
        q[kSecValueData as String] = Data(key.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }
}
