import Foundation
import Security

/// Keeps the signing certificate in this device's Keychain only (no iCloud, no backup to another device).
enum CertificateStore {
    struct Item: Codable { var p12: Data; var password: String }

    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.personal.launcher.ipalab.certificate",
        kSecAttrAccount as String: "signing"
    ]

    static func load() -> Item? {
        var request = query
        request[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return try? PropertyListDecoder().decode(Item.self, from: data)
    }

    static func save(_ item: Item) throws {
        SecItemDelete(query as CFDictionary)
        var request = query
        request[kSecValueData as String] = try PropertyListEncoder().encode(item)
        request[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(request as CFDictionary, nil)
        guard status == errSecSuccess else { throw LabError("Không lưu được chứng chỉ vào Keychain (mã \(status)).") }
    }

    static func remove() { SecItemDelete(query as CFDictionary) }

    /// zsign reads files, so the certificate exists on disk only while `body` runs.
    static func withFile<T>(_ item: Item, _ body: (String) throws -> T) throws -> T {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try item.p12.write(to: url, options: [.atomic, .completeFileProtection])
        defer { try? FileManager.default.removeItem(at: url) }
        return try body(url.path)
    }
}

struct LabError: LocalizedError {
    let errorDescription: String?
    init(_ text: String) { errorDescription = text }
}
