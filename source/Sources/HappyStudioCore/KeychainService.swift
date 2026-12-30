import Foundation
import Security

/// Stores the Bailian API key in the macOS Keychain. Environment variables are checked first by the app store.
public enum KeychainService {
    public static let account = "bailian"

    public static var service: String {
        if let custom = ProcessInfo.processInfo.environment["HAPPYSTUDIO_KEYCHAIN_SERVICE"]?.trimmingCharacters(in: .whitespacesAndNewlines), !custom.isEmpty {
            return custom
        }
        return "com.happy.studio"
    }

    private static var isRunningUnderXCTest: Bool {
        let env = ProcessInfo.processInfo.environment
        return env["XCTestConfigurationFilePath"] != nil
            || env["XCTestBundlePath"] != nil
            || NSClassFromString("XCTestCase") != nil
    }

    private static var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    public static func save(_ rawKey: String) throws {
        guard !isRunningUnderXCTest else { return }
        let key = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw StudioError.validation("API Key 不能为空。") }
        let data = Data(key.utf8)
        let query = baseQuery
        let updateAttributes: [String: Any] = [kSecValueData as String: data]
        var status = SecItemUpdate(query as CFDictionary, updateAttributes as CFDictionary)
        if status == errSecItemNotFound {
            var addQuery = query
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrLabel as String] = "Happy Studio · 百炼 API Key"
            addQuery[kSecAttrDescription as String] = "HappyShrimp / HappyWan / Qwen API Key"
            status = SecItemAdd(addQuery as CFDictionary, nil)
        }
        guard status == errSecSuccess else {
            throw StudioError.keychain("无法保存到钥匙串：\(message(for: status))")
        }
    }

    public static func read() throws -> String? {
        guard !isRunningUnderXCTest else { return nil }
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = item as? Data else {
            throw StudioError.keychain("无法读取钥匙串：\(message(for: status))")
        }
        let key = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return key.isEmpty ? nil : key
    }

    public static func delete() throws {
        guard !isRunningUnderXCTest else { return }
        let status = SecItemDelete(baseQuery as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw StudioError.keychain("无法清除钥匙串中的 Key：\(message(for: status))")
        }
    }

    public static func hasKey() -> Bool {
        guard !isRunningUnderXCTest else { return false }
        var query = baseQuery
        query[kSecReturnAttributes as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        return status == errSecSuccess
    }

    private static func message(for status: OSStatus) -> String {
        if let cfMessage = SecCopyErrorMessageString(status, nil) {
            return "\(cfMessage as String)（\(status)）"
        }
        return "错误码 \(status)"
    }
}
