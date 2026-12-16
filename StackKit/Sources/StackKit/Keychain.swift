import Foundation

public protocol SecretStore: Sendable {
    func secret(for id: UUID) throws -> String?
    func setSecret(_ secret: String, for id: UUID) throws
    func deleteSecret(for id: UUID) throws
}

#if canImport(Security)
import Security

public struct KeychainStore: SecretStore {
    private let service: String
    private let accessGroup: String?

    public init(service: String = "com.corbui317.stackanddash", accessGroup: String? = nil) {
        self.service = service
        self.accessGroup = accessGroup
    }

    private func query(_ id: UUID) -> [String: Any] {
        var q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: id.uuidString,
        ]
        if let accessGroup {
            q[kSecAttrAccessGroup as String] = accessGroup
            q[kSecUseDataProtectionKeychain as String] = true
        }
        return q
    }

    public func secret(for id: UUID) throws -> String? {
        var q = query(id)
        q[kSecReturnData as String] = true
        var out: AnyObject?
        let status = SecItemCopyMatching(q as CFDictionary, &out)
        if status == errSecItemNotFound { return nil }
        try check(status)
        return (out as? Data).map { String(decoding: $0, as: UTF8.self) }
    }

    public func setSecret(_ secret: String, for id: UUID) throws {
        let data = [kSecValueData as String: Data(secret.utf8)]
        var status = SecItemUpdate(query(id) as CFDictionary, data as CFDictionary)
        if status == errSecItemNotFound {
            var q = query(id).merging(data) { a, _ in a }
            q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            status = SecItemAdd(q as CFDictionary, nil)
        }
        try check(status)
    }

    public func deleteSecret(for id: UUID) throws {
        let status = SecItemDelete(query(id) as CFDictionary)
        if status != errSecItemNotFound { try check(status) }
    }

    private func check(_ status: OSStatus) throws {
        guard status == errSecSuccess else {
            let message = SecCopyErrorMessageString(status, nil) as String? ?? "code \(status)"
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status), userInfo: [NSLocalizedDescriptionKey: "Keychain: \(message)"])
        }
    }
}
#endif
