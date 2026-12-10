import Foundation
import Security

enum KeychainError: LocalizedError {
    case unexpectedStatus(OSStatus)
    case encodingError

    var errorDescription: String? {
        switch self {
        case .unexpectedStatus(let status):
            return "Errore Keychain (codice \(status))."
        case .encodingError:
            return "Impossibile codificare le credenziali."
        }
    }
}

final class KeychainService {
    static let shared = KeychainService()

    private let service = "com.classevivasync.credentials"
    private let uidAccount = "classeviva_uid"
    private let passwordAccount = "classeviva_password"
    private let identAccount = "classeviva_ident"

    private init() {}

    func saveCredentials(uid: String, password: String, ident: String?) throws {
        try saveString(uid, account: uidAccount)
        try saveString(password, account: passwordAccount)
        if let ident {
            try saveString(ident, account: identAccount)
        } else {
            deleteItem(account: identAccount)
        }
    }

    func loadCredentials() -> (uid: String, password: String, ident: String?)? {
        guard
            let uid = readString(account: uidAccount),
            let password = readString(account: passwordAccount)
        else {
            return nil
        }
        let ident = readString(account: identAccount)
        return (uid, password, ident)
    }

    func clearCredentials() {
        deleteItem(account: uidAccount)
        deleteItem(account: passwordAccount)
        deleteItem(account: identAccount)
    }

    private func saveString(_ value: String, account: String) throws {
        guard let data = value.data(using: .utf8) else {
            throw KeychainError.encodingError
        }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]

        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var addQuery = query
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw KeychainError.unexpectedStatus(addStatus)
            }
        } else if status != errSecSuccess {
            throw KeychainError.unexpectedStatus(status)
        }
    }

    private func readString(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    private func deleteItem(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}
