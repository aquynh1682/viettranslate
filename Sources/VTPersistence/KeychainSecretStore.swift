import Foundation
import Security
import VTCore

public enum SecretStoreError: Error, Sendable, Equatable {
    case locked
    case denied
    case unexpected(OSStatus)

    init(_ status: OSStatus) {
        switch status {
        case errSecInteractionNotAllowed, errSecNotAvailable: self = .locked
        case errSecAuthFailed, errSecUserCanceled, errSecMissingEntitlement: self = .denied
        default: self = .unexpected(status)
        }
    }
}

public struct KeychainSecretStore: SecretStore {
    private let service: String

    public init(service: String) {
        self.service = service
    }

    private func query(_ profileID: UUID) -> [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: profileID.uuidString,
        ]
    }

    public func read(profileID: UUID) throws -> String? {
        var query = query(profileID)
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw SecretStoreError(status) }
        guard let data = item as? Data, let secret = String(data: data, encoding: .utf8) else {
            throw SecretStoreError.unexpected(errSecDecode)
        }
        return secret
    }

    public func write(_ secret: String, profileID: UUID) throws {
        let data = Data(secret.utf8)
        var status = SecItemUpdate(query(profileID) as CFDictionary, [kSecValueData: data] as CFDictionary)
        if status == errSecItemNotFound {
            var attributes = query(profileID)
            attributes[kSecValueData] = data
            status = SecItemAdd(attributes as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw SecretStoreError(status) }
    }

    public func delete(profileID: UUID) throws {
        let status = SecItemDelete(query(profileID) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw SecretStoreError(status) }
    }
}
