import Foundation

/// Praat alleen met /api/v1 op de Klimdagboek-server. Geen website, geen HTML.
@MainActor
final class API {
    var basis: URL
    var token: String?

    init(basis: URL, token: String?) {
        self.basis = basis
        self.token = token
    }

    func status() async throws {
        let _: Status = try await vraag("GET", "status", auth: false)
    }

    func login(naam: String, wachtwoord: String) async throws -> String {
        struct Antwoord: Decodable { var token: String }
        let antwoord: Antwoord = try await vraag("POST", "login", auth: false, body: ["naam": naam, "wachtwoord": wachtwoord])
        token = antwoord.token
        return antwoord.token
    }

    func uitloggen() async {
        _ = try? await vraag("POST", "uitloggen", leeg: true) as Leeg
        token = nil
    }

    func avatar() async throws -> Data {
        var req = URLRequest(url: try url("avatar"))
        if let token { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        let (data, antwoord) = try await URLSession.shared.data(for: req)
        guard (antwoord as? HTTPURLResponse)?.statusCode == 200 else { throw KlimFout.tekst("Geen foto.") }
        return data
    }

    func zetAvatar(_ jpeg: Data) async throws {
        var req = URLRequest(url: try url("avatar"))
        req.httpMethod = "POST"
        req.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
        if let token { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        req.httpBody = jpeg
        let (_, antwoord) = try await URLSession.shared.data(for: req)
        guard (antwoord as? HTTPURLResponse)?.statusCode == 200 else { throw KlimFout.tekst("Foto uploaden mislukte.") }
    }

    func wisAvatar() async {
        _ = try? await vraag("DELETE", "avatar", leeg: true) as Leeg
    }

    private func url(_ pad: String) throws -> URL {
        var root = basis.absoluteString
        if !root.hasSuffix("/") { root += "/" }
        guard let u = URL(string: "api/v1/" + pad, relativeTo: URL(string: root))?.absoluteURL else { throw KlimFout.tekst("Ongeldig adres.") }
        return u
    }

    func ik() async throws -> Ik { try await vraag("GET", "ik") }
    func agenda(van: String, aantal: Int) async throws -> Agenda {
        try await vraag("GET", "agenda?van=\(van)&aantal=\(aantal)")
    }
    func dag(_ datum: String) async throws -> DagBundel { try await vraag("GET", "dag/\(datum)") }

    func sessie(start: Int, id: Int?) async throws -> Int? {
        struct Antwoord: Decodable { var id: Int? }
        var body: [String: Any] = ["start": start]
        if let id { body["id"] = id }
        let antwoord: Antwoord = try await vraag("POST", "sessie", body: body)
        return antwoord.id
    }

    func sessieWeg(_ id: Int) async throws {
        _ = try await vraag("DELETE", "sessie/\(id)", leeg: true) as Leeg
    }

    func bewaar(_ body: [String: Any], id: Int?) async throws -> Training {
        struct Antwoord: Decodable { var training: Training }
        let pad = id == nil ? "training" : "training/\(id!)"
        let antwoord: Antwoord = try await vraag(id == nil ? "POST" : "PUT", pad, body: body)
        return antwoord.training
    }

    func verwijder(_ id: Int) async throws {
        _ = try await vraag("DELETE", "training/\(id)", leeg: true) as Leeg
    }

    func workouts(spier: String, q: String, pagina: Int) async throws -> WorkoutLijst {
        var stuk = URLComponents()
        stuk.queryItems = [
            URLQueryItem(name: "spier", value: spier),
            URLQueryItem(name: "q", value: q),
            URLQueryItem(name: "pagina", value: String(pagina)),
        ]
        return try await vraag("GET", "workouts\(stuk.percentEncodedQuery.map { "?\($0)" } ?? "")")
    }

    func bewaarOefening(naam: String, aan: Bool) async throws {
        _ = try await vraag("POST", "workouts/bewaar", leeg: true, body: ["naam": naam, "aan": aan]) as Leeg
    }

    func pasOefeningAan(_ body: [String: Any]) async throws {
        _ = try await vraag("POST", "workouts/aanpassen", leeg: true, body: body) as Leeg
    }

    func logWorkout(_ body: [String: Any]) async throws {
        _ = try await vraag("POST", "workouts/log", leeg: true, body: body) as Leeg
    }

    func routines() async throws -> RoutineBundel { try await vraag("GET", "routines") }

    func downloadRoutine(_ id: Int) async throws {
        _ = try await vraag("POST", "routines/\(id)/download", leeg: true) as Leeg
    }

    func verwijderRoutine(_ id: Int) async throws {
        _ = try await vraag("DELETE", "routines/mijn/\(id)", leeg: true) as Leeg
    }

    func fases() async throws -> FasesAntwoord { try await vraag("GET", "fases") }

    func zetFase(_ body: [String: Any]) async throws -> FasesAntwoord {
        try await vraag("POST", "fases", body: body)
    }

    func coach(vraag tekst: String, gesprek: [[String: String]]) async throws -> CoachAntwoord {
        try await vraag("POST", "coach", body: ["vraag": tekst, "gesprek": gesprek, "weken": 8])
    }

    func wachtwoord(huidig: String, nieuw: String) async throws -> String {
        struct Antwoord: Decodable { var token: String }
        let antwoord: Antwoord = try await vraag("POST", "wachtwoord", body: [
            "huidig": huidig, "nieuw": nieuw, "nogmaals": nieuw,
        ])
        token = antwoord.token
        return antwoord.token
    }

    func syncBoardsesh() async throws {
        _ = try await vraag("POST", "koppelingen/boardsesh/sync", leeg: true) as Leeg
    }

    func koppelingen() async throws -> Koppelingen { try await vraag("GET", "koppelingen") }

    func exporteer() async throws -> Data {
        try await ruw("GET", "export")
    }

    func faseNamen(_ namen: [String: String]) async throws {
        _ = try await vraag("POST", "fases/namen", leeg: true, body: ["namen": namen]) as Leeg
    }

    func routineOpslaan(id: Int?, naam: String, oefeningen: [[String: Any]]) async throws {
        var body: [String: Any] = ["naam": naam, "oefeningen": oefeningen]
        if let id { body["id"] = id }
        _ = try await vraag("POST", "routines/mijn/opslaan", leeg: true, body: body) as Leeg
    }

    private struct Status: Decodable { var api: Int }
    private struct Leeg: Decodable {}

    private func ruw(_ methode: String, _ pad: String) async throws -> Data {
        var root = basis.absoluteString
        if !root.hasSuffix("/") { root += "/" }
        guard let url = URL(string: "api/v1/" + pad, relativeTo: URL(string: root))?.absoluteURL else {
            throw KlimFout.tekst("Ongeldig adres.")
        }
        var req = URLRequest(url: url)
        req.httpMethod = methode
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        let (data, response) = try await URLSession.shared.data(for: req)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if !(200..<300).contains(code) {
            if let fout = try? JSONDecoder().decode(FoutBericht.self, from: data) {
                throw KlimFout.tekst(fout.fout)
            }
            throw KlimFout.tekst(code == 401 ? "Niet ingelogd." : "De server antwoordde met \(code).")
        }
        return data
    }

    private func vraag<T: Decodable>(_ methode: String, _ pad: String, auth: Bool = true, leeg: Bool = false, body: [String: Any]? = nil) async throws -> T {
        var root = basis.absoluteString
        if !root.hasSuffix("/") { root += "/" }
        guard let url = URL(string: "api/v1/" + pad, relativeTo: URL(string: root))?.absoluteURL else {
            throw KlimFout.tekst("Ongeldig adres.")
        }
        var req = URLRequest(url: url)
        req.httpMethod = methode
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if auth, let token {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await URLSession.shared.data(for: req)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if !(200..<300).contains(code) {
            if let fout = try? JSONDecoder().decode(FoutBericht.self, from: data) {
                throw KlimFout.tekst(fout.fout)
            }
            throw KlimFout.tekst(code == 401 ? "Niet ingelogd." : "De server antwoordde met \(code).")
        }
        if leeg, T.self == Leeg.self, data.isEmpty {
            return Leeg() as! T
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw KlimFout.tekst("Onverwacht antwoord van de server.")
        }
    }
}
