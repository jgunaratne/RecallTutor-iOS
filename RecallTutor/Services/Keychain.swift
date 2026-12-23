import Foundation
import Security

/// Strings kept in the Keychain.
enum Keychain {
    private static let service = "com.junius.RecallTutor"

    enum Account: String {
        case gemini = "gemini-api-key"
        /// No longer used. Only here to be deleted.
        case anthropic = "anthropic-api-key"
        case openai = "openai-api-key"
    }

    private static func query(_ account: Account) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account.rawValue,
        ]
    }

    static func load(_ account: Account) -> String? {
        var query = query(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ string: String, for account: Account) {
        delete(account)
        var attributes = query(account)
        attributes[kSecValueData as String] = Data(string.utf8)
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(attributes as CFDictionary, nil)
    }

    static func delete(_ account: Account) {
        SecItemDelete(query(account) as CFDictionary)
    }
}
