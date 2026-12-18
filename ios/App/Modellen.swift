import Foundation

/// Soepel lezen: een veld met een ander type (bijvoorbeeld een getal waar tekst verwacht werd) laat
/// niet meer de hele dag mislukken, het veld wordt dan netjes omgezet of overgeslagen.
extension KeyedDecodingContainer {
    func tekst(_ sleutel: Key) -> String? {
        if let t = try? decodeIfPresent(String.self, forKey: sleutel) { return t }
        if let d = try? decodeIfPresent(Double.self, forKey: sleutel) {
            return d.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(d)) : String(d)
        }
        if let b = try? decodeIfPresent(Bool.self, forKey: sleutel) { return b ? "ja" : "nee" }
        return nil
    }

    func getal(_ sleutel: Key) -> Double? {
        if let d = try? decodeIfPresent(Double.self, forKey: sleutel) { return d }
        if let t = try? decodeIfPresent(String.self, forKey: sleutel) {
            return Double(t.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))
        }
        return nil
    }

    func geheel(_ sleutel: Key) -> Int? {
        if let i = try? decodeIfPresent(Int.self, forKey: sleutel) { return i }
        return getal(sleutel).map { Int($0.rounded()) }
    }
}

/// Een element dat niet te lezen is wordt overgeslagen in plaats van de hele lijst te laten mislukken.
struct Soepel<T: Decodable>: Decodable {
    let waarde: T?
    init(from decoder: Decoder) throws { waarde = try? T(from: decoder) }
}

struct GebruikerKort: Decodable {
    var id: Int
    var naam: String
    var beheerder: Bool
}

struct Ik: Decodable {
    var id: Int
    var naam: String
    var beheerder: Bool
    var types: [String]
    var blokken: [BlokSoort]
    var fasen: [FaseInfo]
    var boardsesh: Bool
    var avatar: Bool?
}

struct BlokSoort: Decodable, Identifiable {
    var id: String
    var naam: String
}

struct FaseInfo: Decodable, Identifiable {
    var id: String
    var naam: String
    var uitleg: String
}

struct Agenda: Decodable {
    var vandaag: String
    var maanden: [Maand]
}

struct Maand: Decodable, Identifiable {
    var id: String
    var naam: String
    var jaar: Int
    var weken: [[DagCel]]
}

struct DagCel: Decodable, Identifiable {
    var datum: String
    var dag: Int
    var level: Int
    var minuten: Int
    var gelogd: Bool
    var fase: String?
    var vandaag: Bool
    var id: String { datum }
}

struct DagBundel: Decodable {
    var datum: String
    var trainingen: [Training]
    var boardsesh: [Boulder]
    var oefengroepen: [OefenGroep]

    enum CodingKeys: String, CodingKey { case datum, trainingen, boardsesh, oefengroepen }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        datum = try c.decode(String.self, forKey: .datum)
        trainingen = ((try? c.decode([Soepel<Training>].self, forKey: .trainingen)) ?? []).compactMap(\.waarde)
        boardsesh = ((try? c.decode([Soepel<Boulder>].self, forKey: .boardsesh)) ?? []).compactMap(\.waarde)
        oefengroepen = ((try? c.decode([Soepel<OefenGroep>].self, forKey: .oefengroepen)) ?? []).compactMap(\.waarde)
    }
}

struct OefenGroep: Decodable, Identifiable {
    var naam: String
    var oefeningen: [String]
    var id: String { naam }
}

struct Training: Decodable, Identifiable {
    var id: Int
    var datum: String
    var type: String
    var duur_min: Int?
    var start_tijd: String?
    var eind_tijd: String?
    var oefeningen: String?
    var gevoel: Double?
    var plezier: Double?
    var slaap_uren: Double?
    var slaap_van: String?
    var slaap_tot: String?
    var pijn: String?
    var notities: String?
    var cafeine: String?
    var eten_voor: String?
    var eten_na: String?
    var supplementen: String?
    var gewicht: Double?
    var blokken: [String: UurBlok]?
    var boulders: [Boulder]?
    var sets: [SetRij]?
    var routine: String?
    var concept: Int?

    enum CodingKeys: String, CodingKey {
        case id, datum, type, duur_min, start_tijd, eind_tijd, oefeningen, gevoel, plezier, slaap_uren, slaap_van, slaap_tot
        case pijn, notities, cafeine, eten_voor, eten_na, supplementen, gewicht, blokken, boulders, sets, routine, concept
    }

    /// Elk veld wordt soepel gelezen, zodat een sessie van de website (of een oudere sessie) altijd te openen is.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        datum = c.tekst(.datum) ?? ""
        type = c.tekst(.type) ?? "Sessie"
        duur_min = c.geheel(.duur_min)
        start_tijd = c.tekst(.start_tijd)
        eind_tijd = c.tekst(.eind_tijd)
        oefeningen = c.tekst(.oefeningen)
        gevoel = c.getal(.gevoel)
        plezier = c.getal(.plezier)
        slaap_uren = c.getal(.slaap_uren)
        slaap_van = c.tekst(.slaap_van)
        slaap_tot = c.tekst(.slaap_tot)
        pijn = c.tekst(.pijn)
        notities = c.tekst(.notities)
        cafeine = c.tekst(.cafeine)
        eten_voor = c.tekst(.eten_voor)
        eten_na = c.tekst(.eten_na)
        supplementen = c.tekst(.supplementen)
        gewicht = c.getal(.gewicht)
        blokken = try? c.decodeIfPresent([String: UurBlok].self, forKey: .blokken)
        boulders = (try? c.decodeIfPresent([Soepel<Boulder>].self, forKey: .boulders))?.compactMap(\.waarde)
        sets = (try? c.decodeIfPresent([Soepel<SetRij>].self, forKey: .sets))?.compactMap(\.waarde)
        routine = c.tekst(.routine)
        concept = c.geheel(.concept)
    }
}

struct UurBlok: Decodable {
    var min: Int?
    var info: String?

    enum CodingKeys: String, CodingKey { case min, info }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        min = c.geheel(.min)
        info = c.tekst(.info)
    }
}

struct Boulder: Decodable, Identifiable {
    var graad: String?
    var naam: String?
    var status: String?
    var pogingen: Int?
    var hoek: Double?
    var opmerking: String?
    var id: String { "\(graad ?? "")-\(naam ?? "")-\(status ?? "")" }

    enum CodingKeys: String, CodingKey { case graad, naam, status, pogingen, hoek, opmerking }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        graad = c.tekst(.graad)
        naam = c.tekst(.naam)
        status = c.tekst(.status)
        pogingen = c.geheel(.pogingen)
        hoek = c.getal(.hoek)
        opmerking = c.tekst(.opmerking)
    }
}

struct SetRij: Decodable, Identifiable {
    var naam: String
    var sets: Int?
    var reps: Int?
    var sec: Int?
    var kg: Double?
    var id: String { naam + "-\(sets ?? 0)-\(reps ?? 0)-\(sec ?? 0)" }

    enum CodingKeys: String, CodingKey { case naam, sets, reps, sec, kg }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        naam = c.tekst(.naam) ?? "Oefening"
        sets = c.geheel(.sets)
        reps = c.geheel(.reps)
        sec = c.geheel(.sec)
        kg = c.getal(.kg)
    }
}

struct WorkoutLijst: Decodable {
    var items: [Oefening]
    var meer: Bool
    var spieren: [BlokSoort]
    var soorten: [String]
}

struct Oefening: Decodable, Identifiable {
    var naam: String
    var info: String?
    var fotos: [String]?
    var uitleg: [String]?
    var modus: String?
    var sets: Int?
    var doel: Int?
    var rust: Int?
    var bewaard: Bool?
    var eigen: EigenPlan?
    var spier: String?
    var id: String { naam }

    var plan: EigenPlan {
        eigen ?? EigenPlan(modus: modus ?? "reps", sets: sets ?? 3, doel: doel ?? (modus == "tijd" ? 10 : 8),
                           rust: rust ?? 90, kg: nil, perSet: nil)
    }
}

struct EigenPlan: Decodable {
    var modus: String
    var sets: Int
    var doel: Int
    var rust: Int
    var kg: Double?
    var perSet: [SetPlan]?
}

struct SetPlan: Decodable {
    var doel: Int
    var rust: Int
    var kg: Double?
}

struct RoutineBundel: Decodable {
    var catalogus: [Routine]
    var mijn: [Routine]
}

struct Routine: Decodable, Identifiable {
    var id: Int
    var naam: String
    var oefeningen: [RoutineStap]
    var gedownload: Bool?
}

struct RoutineStap: Decodable, Identifiable {
    var naam: String?
    var basis: String?
    var modus: String?
    var sets: Int?
    var doel: Int?
    var rust: Int?
    var kg: Double?
    var pauze: Bool?
    var fotos: [String]?
    var id: String { (naam ?? "pauze") + "-\(doel ?? 0)-\(sets ?? 0)" }
}

struct FasePeriode: Decodable, Identifiable {
    var fase: String
    var naam: String
    var van: String
    var tot: String
    var nu: Bool
    var id: String { fase + van }
}

struct FasesAntwoord: Decodable {
    var vandaag: String
    var perioden: [FasePeriode]
}

struct CoachAntwoord: Decodable {
    var antwoord: String
    var acties: [CoachActie]?
}

struct CoachActie: Decodable, Identifiable {
    var tekst: String
    var id: String { tekst }
}

struct Koppelingen: Decodable {
    var heeft_app: Bool
    var verbonden: Bool
    var aantal: Int
    var laatst: String?
    var fout: String?
}

struct FoutBericht: Decodable {
    var fout: String
}

enum KlimFout: LocalizedError {
    case tekst(String)
    var errorDescription: String? {
        if case .tekst(let s) = self { return s }
        return nil
    }
}
