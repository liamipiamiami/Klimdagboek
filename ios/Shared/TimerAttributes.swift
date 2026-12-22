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
    }

    /// "sessie" of "workout"
    var kind: String
}
