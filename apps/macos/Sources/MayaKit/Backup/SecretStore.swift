import Foundation
import Security

/// Where the Google sign-in and the owner's key are kept.
public protocol SecretStore: Sendable {
    func read(_ name: String) throws -> Data?
    func write(_ name: String, _ value: Data?) throws
}

/// This Mac's login keychain. Nothing here is synced or written to a file.
public struct KeychainStore: SecretStore {
    public struct Failure: Error { public let status: OSStatus }

    public init() {}

    private func query(_ name: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "Maya backup", kSecAttrAccount: name]
    }

    public func read(_ name: String) throws -> Data? {
        var found: CFTypeRef?
        let status = SecItemCopyMatching(query(name).merging([kSecReturnData: true]) { $1 } as CFDictionary, &found)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw Failure(status: status) }
        return found as? Data
    }

    public func write(_ name: String, _ value: Data?) throws {
        guard let value else {
            let status = SecItemDelete(query(name) as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure(status: status) }
            return
        }
        var status = SecItemUpdate(query(name) as CFDictionary, [kSecValueData: value] as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query(name).merging([kSecValueData: value]) { $1 } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw Failure(status: status) }
    }
}
