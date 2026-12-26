import ActivityKit
import Foundation

/// Wat de Live Activity laat zien. Wordt door de app én de widget-extensie gebruikt.
struct TimerAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var titel: String
        var ondertitel: String
        /// "sessie", "set", "rust" of "klaar"
        var fase: String
        /// "op" telt omhoog vanaf `start`, "af" telt omlaag tot `einde`, "geen" toont geen klok
        var modus: String
        var start: Date
        var einde: Date
        var gepauzeerd: Bool
        /// Bij pauze: de tijd die nog (af) of al (op) gelopen is
        var seconden: Int
        var hartslag: Int? = nil
        /// Sessie: de keuzes om te loggen, welke pagina daarvan zichtbaar is en sinds wanneer er niet gelogd is
        var keuzes: [Keuze]? = nil
        var pagina: Int? = nil
        /// Na een tik op de plus: toon alle keuzes om te loggen
        var kiezen: Bool? = nil
        var sinds: Date? = nil
        /// Sessie: gemiddelde hartslag per stukje van de sessie voor de grafiek (0 = geen meting)
        var verloop: [Int]? = nil
    }

    public struct Keuze: Codable, Hashable {
        var sleutel: String
        var naam: String
        var minuten: Int
    }

    /// "sessie" of "workout"
    var kind: String
}
