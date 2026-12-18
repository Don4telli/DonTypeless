import Foundation
import OSLog
import Security

enum KeychainStore {
    // Keep aligned with CFBundleIdentifier. Never derive from test/host bundle IDs.
    static let canonicalService = "com.donflow.dontypeless"
    static let legacyServices = ["com.donflow.less"]

    static func saveFormattingKey(_ value: String, for provider: FormattingProvider) throws {
        let account = formattingAccount(provider)
        // Recreate rather than update: an item created under a previous code
        // signature keeps that signature in its ACL, which is what makes macOS
        // ask for the login password on every read.
        SecItemDelete(query(service: canonicalService, account: account) as CFDictionary)
        cache[account] = nil
        try save(value, service: canonicalService, account: account)
        cache[account] = value
    }

    /// Cached for the lifetime of the process. Each SecItemCopyMatching against an
    /// item whose ACL does not match the current signature triggers a macOS
    /// password prompt, so reading once per launch avoids prompting per dictation.
    private static var cache: [String: String] = [:]

    static func formattingKey(for provider: FormattingProvider) -> String? {
        let account = formattingAccount(provider)
        if let cached = cache[account] { return cached }
        Logger(subsystem: "com.donflow.dontypeless", category: "keychain")
            .info("reading item (cache miss) account=\(account, privacy: .public)")
        guard let value = read(service: canonicalService, account: account) else { return nil }
        cache[account] = value
        return value
    }

    static func removeFormattingKey(for provider: FormattingProvider) throws {
        cache[formattingAccount(provider)] = nil
        let status = SecItemDelete(query(service: canonicalService, account: formattingAccount(provider)) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw KeychainError.status(status) }
    }

    /// Explicit user action only. Copies legacy value to canonical service.
    /// Original remains untouched for safe rollback and manual cleanup.
    static func importLegacyFormattingKey(for provider: FormattingProvider) throws -> Bool {
        let accounts = [formattingAccount(provider), "api-key"]
        for service in legacyServices {
            for account in accounts {
                if let value = read(service: service, account: account), !value.isEmpty {
                    try save(value, service: canonicalService, account: formattingAccount(provider))
                    return true
                }
            }
        }
        return false
    }

    private static func formattingAccount(_ provider: FormattingProvider) -> String {
        "formatting-api-key.\(provider.rawValue)"
    }

    private static func query(service: String, account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    private static func save(_ value: String, service: String, account: String) throws {
        let baseQuery = query(service: service, account: account)
        let data = Data(value.utf8)
        let updateStatus = SecItemUpdate(baseQuery as CFDictionary,
                                         [kSecValueData as String: data] as CFDictionary)
        if updateStatus == errSecSuccess { return }
        guard updateStatus == errSecItemNotFound else { throw KeychainError.status(updateStatus) }

        var addQuery = baseQuery
        addQuery[kSecValueData as String] = data
        // Without an explicit ACL the item is bound to the exact binary that created
        // it, so every rebuild makes macOS demand the login password again. A trusted
        // application entry is matched by the app's designated requirement instead,
        // which is stable as long as the signing certificate and bundle id do not change.
        if let access = trustedAccess() {
            addQuery[kSecAttrAccess as String] = access
        }
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        guard addStatus == errSecSuccess else { throw KeychainError.status(addStatus) }
    }

    /// Deprecated API, but the only way to pin keychain trust to a code signature
    /// rather than to a single build of the binary.
    private static func trustedAccess() -> SecAccess? {
        var trusted: SecTrustedApplication?
        guard SecTrustedApplicationCreateFromPath(Bundle.main.bundlePath, &trusted) == errSecSuccess,
              let trusted else { return nil }
        var access: SecAccess?
        guard SecAccessCreate("DonTypeless" as CFString, [trusted] as CFArray, &access) == errSecSuccess else {
            return nil
        }
        return access
    }

    private static func read(service: String, account: String) -> String? {
        var lookup = query(service: service, account: account)
        lookup[kSecReturnData as String] = true
        lookup[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(lookup as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    // MARK: - Self test

    /// Writes and reads a throwaway item to prove the ACL survives a rebuild.
    /// Reads use kSecUseAuthenticationUIFail, so a prompt-requiring item fails
    /// outright instead of blocking on a dialog — which makes the result
    /// machine-checkable rather than something a human has to watch for.
    /// Probes the real stored key. Reports status and length only — never the value.
    static func probeStoredKey(for provider: FormattingProvider) -> String {
        var lookup = query(service: canonicalService, account: formattingAccount(provider))
        lookup[kSecReturnData as String] = true
        lookup[kSecMatchLimit as String] = kSecMatchLimitOne
        lookup[kSecUseAuthenticationUI as String] = kSecUseAuthenticationUIFail
        var result: CFTypeRef?
        let status = SecItemCopyMatching(lookup as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            return "REAL KEY: readable without prompting (\((result as? Data)?.count ?? 0) bytes)"
        case errSecInteractionNotAllowed:
            return "REAL KEY: REQUIRES PASSWORD PROMPT"
        case errSecItemNotFound:
            return "REAL KEY: no item stored"
        default:
            return "REAL KEY: OSStatus \(status)"
        }
    }

    static func selfTest(write: Bool, withACL: Bool = true) -> String {
        let account = withACL ? "selftest" : "selftest-noacl"
        if write {
            SecItemDelete(query(service: canonicalService, account: account) as CFDictionary)
            var addQuery = query(service: canonicalService, account: account)
            addQuery[kSecValueData as String] = Data("not-a-real-key".utf8)
            if withACL, let access = trustedAccess() {
                addQuery[kSecAttrAccess as String] = access
            }
            let status = SecItemAdd(addQuery as CFDictionary, nil)
            guard status == errSecSuccess else { return "WRITE FAILED: OSStatus \(status)" }
        }
        var lookup = query(service: canonicalService, account: account)
        lookup[kSecReturnData as String] = true
        lookup[kSecMatchLimit as String] = kSecMatchLimitOne
        lookup[kSecUseAuthenticationUI as String] = kSecUseAuthenticationUIFail
        var result: CFTypeRef?
        let status = SecItemCopyMatching(lookup as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            let bytes = (result as? Data)?.count ?? 0
            return "READ OK without prompting (\(bytes) bytes)"
        case errSecInteractionNotAllowed:
            return "READ NEEDS PASSWORD PROMPT — ACL does not match this build"
        case errSecItemNotFound:
            return "READ: item not found"
        default:
            return "READ failed with OSStatus \(status)"
        }
    }

    static func removeSelfTestItem() {
        SecItemDelete(query(service: canonicalService, account: "selftest") as CFDictionary)
    }

    enum KeychainError: LocalizedError {
        case status(OSStatus)
        var errorDescription: String? { trf("Keychain error (%d)", statusCode) }
        private var statusCode: OSStatus { if case .status(let code) = self { code } else { 0 } }
    }
}
