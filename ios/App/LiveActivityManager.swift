import ActivityKit
import AVFoundation
import Foundation

/// Start, werkt bij en stopt de Live Activities op basis van berichten van de website.
/// Berichtvorm: { kind: "sessie" | "workout", action: "sync" | "end", titel, ondertitel, fase, modus,
///                start, einde (ms sinds 1970), gepauzeerd, seconden }
final class LiveActivityManager {
    static let shared = LiveActivityManager()

    private var activities: [String: Activity<TimerAttributes>] = [:]

    func handle(_ body: [String: Any]) {
        guard let kind = body["kind"] as? String, kind == "sessie" || kind == "workout" else { return }
        let actie = body["action"] as? String ?? "sync"
        if actie == "end" {
            beeindig(kind)
        } else {
            synchroniseer(kind, body)
        }
    }

    private func status(_ b: [String: Any]) -> TimerAttributes.ContentState {
        func datum(_ sleutel: String) -> Date {
            let ms = (b[sleutel] as? NSNumber)?.doubleValue ?? Date().timeIntervalSince1970 * 1000
            return Date(timeIntervalSince1970: ms / 1000)
        }
        return TimerAttributes.ContentState(
            titel: b["titel"] as? String ?? "",
            ondertitel: b["ondertitel"] as? String ?? "",
            fase: b["fase"] as? String ?? "set",
            modus: b["modus"] as? String ?? "geen",
            start: datum("start"),
            einde: datum("einde"),
            gepauzeerd: (b["gepauzeerd"] as? NSNumber)?.boolValue ?? false,
            seconden: (b["seconden"] as? NSNumber)?.intValue ?? 0
        )
    }

    /// De lopende activity van deze soort, ook na een herstart van de app.
    private func huidige(_ kind: String) -> Activity<TimerAttributes>? {
        if let bekend = activities[kind], bekend.activityState == .active {
            return bekend
        }
        let gevonden = Activity<TimerAttributes>.activities.first {
            $0.attributes.kind == kind && $0.activityState == .active
        }
        activities[kind] = gevonden
        return gevonden
    }

    private func synchroniseer(_ kind: String, _ body: [String: Any]) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let inhoud = ActivityContent(state: status(body), staleDate: nil)
        if let activity = huidige(kind) {
            Task { await activity.update(inhoud) }
        } else {
            do {
                activities[kind] = try Activity.request(
                    attributes: TimerAttributes(kind: kind), content: inhoud, pushType: nil)
            } catch {
                NSLog("Live Activity starten mislukt: \(error.localizedDescription)")
            }
        }
        if kind == "workout" { audio(aan: true) }
    }

    private func beeindig(_ kind: String) {
        if let activity = huidige(kind) {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
        activities[kind] = nil
        if kind == "workout" { audio(aan: false) }
    }

    /// Een workout moet ook doorlopen als de telefoon op slot zit: de site speelt dan een stil geluid,
    /// en daarvoor moet de audiosessie actief zijn.
    private func audio(aan: Bool) {
        let sessie = AVAudioSession.sharedInstance()
        do {
            if aan {
                try sessie.setCategory(.playback, mode: .default, options: [.mixWithOthers])
                try sessie.setActive(true)
            } else {
                try sessie.setActive(false, options: .notifyOthersOnDeactivation)
            }
        } catch {
            NSLog("Audiosessie aanpassen mislukt: \(error.localizedDescription)")
        }
    }
}
