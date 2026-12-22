import Foundation

enum Config {
    /// De iPhone-app opent standaard direct de productiewebsite.
    /// SERVER_URL mag dit adres tijdens een build bewust overschrijven.
    static var standaardAdres: String {
        let waarde = (Bundle.main.object(forInfoDictionaryKey: "ServerURL") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if waarde.isEmpty || waarde.contains("$(") {
            return "https://klimdagboek.nblocks.nl"
        }
        return waarde
    }

    /// Maakt van wat je typt een adres; zonder http(s):// wordt het https://.
    static func url(from invoer: String) -> URL? {
        var tekst = invoer.trimmingCharacters(in: .whitespacesAndNewlines)
        if tekst.isEmpty { return nil }
        if !tekst.contains("://") { tekst = "https://" + tekst }
        guard let url = URL(string: tekst), let host = url.host, !host.isEmpty else { return nil }
        guard url.scheme == "http" || url.scheme == "https" else { return nil }
        return url
    }
}
