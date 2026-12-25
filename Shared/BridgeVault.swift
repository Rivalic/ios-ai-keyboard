import Foundation
import Security

/// Each executable stores its own non-migrating item. No shared access group,
/// synchronized item, UserDefaults fallback or clipboard polling.
enum BridgeVault {
    enum Failure: Error { case unavailable }
    private static var match: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "ai-keyboard") + ".gemini-bridge.v1",
         kSecAttrAccount as String: "writing",
         kSecAttrSynchronizable as String: false]
    }
    static func read() -> BridgeConfiguration? {
        var q = match
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess,
              let d = result as? Data, d.count <= 1024 else { return nil }
        return try? JSONDecoder().decode(BridgeConfiguration.self, from: d)
    }
    static func save(_ config: BridgeConfiguration) throws {
        let values: [String: Any] = [
            kSecValueData as String: try JSONEncoder().encode(config),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        let status = SecItemUpdate(match as CFDictionary, values as CFDictionary)
        if status == errSecSuccess { return }
        guard status == errSecItemNotFound else { throw Failure.unavailable }
        let q = match.merging(values) { _, rhs in rhs }
        guard SecItemAdd(q as CFDictionary, nil) == errSecSuccess else { throw Failure.unavailable }
    }
    static func remove() throws {
        let result = SecItemDelete(match as CFDictionary)
        guard result == errSecSuccess || result == errSecItemNotFound else { throw Failure.unavailable }
    }
}
