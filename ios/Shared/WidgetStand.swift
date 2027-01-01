import Foundation
import WidgetKit

/// Stand van de sessie die de app met de widget deelt via een App Group.
struct WidgetStand: Codable {
    var start: Date? = nil
    var regel = ""
    var bpm: Int? = nil
    var gemeten: Date? = nil
    var verloop: [Int] = []

    /// Sideload-programma's hernoemen de groep soms: lees de echte naam uit het profiel.
    static let groep: String = {
        if let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
           let tekst = try? String(contentsOf: url, encoding: .isoLatin1),
           let a = tekst.range(of: "<?xml"), let b = tekst.range(of: "</plist>"),
           let data = String(tekst[a.lowerBound..<b.upperBound]).data(using: .isoLatin1),
           let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
           let rechten = plist["Entitlements"] as? [String: Any],
           let groepen = rechten["com.apple.security.application-groups"] as? [String], let eerste = groepen.first {
            return eerste
        }
        return "group.com.klimdagboek.app"
    }()

    static var beschikbaar: Bool { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groep) != nil }

    static func lees() -> WidgetStand {
        guard let data = UserDefaults(suiteName: groep)?.data(forKey: "stand"),
              let stand = try? JSONDecoder().decode(WidgetStand.self, from: data) else { return WidgetStand() }
        return stand
    }

    private static var herladen = Date.distantPast

    static func bewaar(_ stand: WidgetStand, meteen: Bool) {
        UserDefaults(suiteName: groep)?.set(try? JSONEncoder().encode(stand), forKey: "stand")
        // iOS beperkt verversen op de achtergrond: hartslag hooguit eens per minuut
        if meteen || Date().timeIntervalSince(herladen) > 60 {
            herladen = Date()
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    static func sessie(_ body: [String: Any]) {
        guard body["kind"] as? String == "sessie" else { return }
        if body["action"] as? String == "end" { return bewaar(WidgetStand(), meteen: true) }
        var stand = lees()
        let start = (body["start"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue / 1000) }
        if stand.start != start { stand = WidgetStand(start: start) }
        stand.regel = body["ondertitel"] as? String ?? ""
        bewaar(stand, meteen: true)
    }

    static func hartslag(_ bpm: Int, verloop: [Int]) {
        var stand = lees()
        stand.bpm = bpm
        stand.gemeten = Date()
        stand.verloop = verloop
        bewaar(stand, meteen: false)
    }
}
