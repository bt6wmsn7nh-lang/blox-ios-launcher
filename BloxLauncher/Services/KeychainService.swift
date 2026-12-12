// Blox Launcher for iOS — Keychain storage for the refresh token.
//
// The iOS equivalent of the PC launcher's blox-token.json in
// userData (auth.js saveRefreshToken/loadRefreshToken/
// clearRefreshToken), but stronger: the iOS Keychain encrypts the
// value at rest and it never touches the filesystem as a file.
// The record is the refresh token plus the non-secret profile facts
// SSO needs. The password is never in it. The token is never
// logged. Sign-out deletes it — otherwise Play after sign-out
// would silently re-sign-in as the old account.
import Foundation
import Security

enum KeychainService {
    private static let service = "com.blox.launcher"
    private static let account = "firebase-refresh-token"

    /// Save (or replace) the refresh-token record.
    @discardableResult
    static func saveRefreshToken(_ record: RefreshTokenRecord) -> Bool {
        guard let data = try? JSONEncoder().encode(record) else { return false }
        // Delete first so a re-save replaces cleanly (SecItemAdd
        // fails with errSecDuplicateItem when the item exists).
        deleteRefreshToken()
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            // Usable after first unlock: SSO at Play must work
            // without the phone being unlocked at that moment, and
            // the value is useless without the device anyway.
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
        ]
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    /// Load the refresh-token record, or nil when there is none
    /// (e.g. a session saved before SSO) or it is unreadable.
    static func loadRefreshToken() -> RefreshTokenRecord? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let record = try? JSONDecoder().decode(RefreshTokenRecord.self, from: data),
              record.isValid else {
            return nil
        }
        return record
    }

    /// Delete the refresh-token record (sign-out, or a revoked
    /// token). Succeeds silently when there is nothing to delete.
    static func deleteRefreshToken() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}
