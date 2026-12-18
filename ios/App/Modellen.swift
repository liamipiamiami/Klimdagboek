import Foundation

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
}

struct UurBlok: Decodable {
    var min: Int?
    var info: String?
}

struct Boulder: Decodable, Identifiable {
    var graad: String?
    var naam: String?
    var status: String?
    var pogingen: Int?
    var hoek: Double?
    var opmerking: String?
    var id: String { "\(graad ?? "")-\(naam ?? "")-\(status ?? "")" }
}

struct SetRij: Decodable, Identifiable {
    var naam: String
    var sets: Int?
    var reps: Int?
    var sec: Int?
    var kg: Double?
    var id: String { naam + "-\(sets ?? 0)-\(reps ?? 0)-\(sec ?? 0)" }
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
