import Foundation

#if canImport(ActivityKit)
import ActivityKit

/// Wat het toegangsscherm laat zien zolang een sessie loopt.
struct SessieAttributen: ActivityAttributes {
    struct Regel: Codable, Hashable, Identifiable {
        var id: String
        var naam: String
        var minuten: Int
    }

    struct ContentState: Codable, Hashable {
        var regels: [Regel]
    }

    var gestart: Date
}
#endif
