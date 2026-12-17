import Foundation
import Security

enum Kluis {
    static func bewaar(_ waarde: String) {
        let data = Data(waarde.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: "token",
            kSecAttrService as String: "klimdagboek",
        ]
        SecItemDelete(query as CFDictionary)
        var toevoegen = query
        toevoegen[kSecValueData as String] = data
        SecItemAdd(toevoegen as CFDictionary, nil)
    }

    static func lees() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: "token",
            kSecAttrService as String: "klimdagboek",
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func wis() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: "token",
            kSecAttrService as String: "klimdagboek",
        ]
        SecItemDelete(query as CFDictionary)
    }
}

enum Adres {
    static func url(van tekst: String) -> URL? {
        var ruw = tekst.trimmingCharacters(in: .whitespacesAndNewlines)
        if ruw.isEmpty { return nil }
        if !ruw.contains("://") { ruw = "https://" + ruw }
        guard let url = URL(string: ruw), let host = url.host, !host.isEmpty,
              url.scheme == "http" || url.scheme == "https" else { return nil }
        return url
    }
}
