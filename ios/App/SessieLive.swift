import ActivityKit
import Foundation

/// Houdt de Live Activity bij: de timer loopt op het toegangsscherm door, ook als de app dicht is.
enum SessieLive {
    static func start(om start: Date) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        Task {
            for activity in Activity<SessieAttributen>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            _ = try? Activity.request(
                attributes: SessieAttributen(gestart: start),
                content: ActivityContent(state: SessieAttributen.ContentState(regels: []), staleDate: nil),
                pushType: nil
            )
        }
    }

    static func werkBij(_ blokken: [String: Int], namen: [String: String]) {
        let regels = blokken
            .filter { $0.value > 0 }
            .map { SessieAttributen.Regel(id: $0.key, naam: namen[$0.key] ?? $0.key, minuten: $0.value) }
            .sorted { $0.naam < $1.naam }
        let state = SessieAttributen.ContentState(regels: regels)
        Task {
            for activity in Activity<SessieAttributen>.activities {
                await activity.update(ActivityContent(state: state, staleDate: nil))
            }
        }
    }

    static func stop() {
        Task {
            for activity in Activity<SessieAttributen>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}
