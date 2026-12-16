import Foundation

enum Config {
    /// Het adres dat bij het bouwen is ingesteld (GitHub-variabele SERVER_URL); leeg als je het in de app invult.
    static var standaardAdres: String {
        let waarde = (Bundle.main.object(forInfoDictionaryKey: "ServerURL") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return waarde.contains("$(") ? "" : waarde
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
