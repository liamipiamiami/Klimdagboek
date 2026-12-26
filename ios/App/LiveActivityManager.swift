import ActivityKit
import AVFoundation
import Foundation

/// Start, werkt bij en stopt de Live Activities op basis van berichten van de website.
/// Berichtvorm: { kind: "sessie" | "workout", action: "sync" | "end", titel, ondertitel, fase, modus,
///                start, einde (ms sinds 1970), gepauzeerd, seconden }
final class LiveActivityManager {
    static let shared = LiveActivityManager()

    private var activities: [String: Activity<TimerAttributes>] = [:]

    /// Stuurt de in de Live Activity gelogde onderdelen naar de website (ingesteld door WebView).
    var merk: () -> Void = {}
    static let merkSleutel = "merken"
    private var bpm: Int?
    private var bpmGemeld = Date.distantPast

    func hartslag(_ nieuw: Int?) {
        bpm = nieuw
        // hooguit eens per 5 s: iOS beperkt hoe vaak een Live Activity mag veranderen
        guard nieuw == nil || Date().timeIntervalSince(bpmGemeld) >= 5, let activity = huidige("sessie") else { return }
        bpmGemeld = Date()
        var state = activity.content.state
        state.hartslag = nieuw
        state.verloop = HartslagManager.shared.verloop(vanaf: state.start)
        Task { await activity.update(ActivityContent(state: state, staleDate: nil)) }
    }

    @MainActor
    func log(_ sleutel: String) async {
        guard let activity = huidige("sessie") else { return }
        var state = activity.content.state
        if sleutel == "_plus" {  // keuzes openen of sluiten
            state.kiezen = !(state.kiezen ?? false)
            state.pagina = 0
        } else if sleutel == "_meer" {
            state.pagina = (state.pagina ?? 0) + 1
        } else {
            let nu = Date()
            var wachtrij = UserDefaults.standard.array(forKey: Self.merkSleutel) ?? []
            wachtrij.append([sleutel, Int(nu.timeIntervalSince1970 * 1000)] as [Any])
            UserDefaults.standard.set(wachtrij, forKey: Self.merkSleutel)
            if let i = state.keuzes?.firstIndex(where: { $0.sleutel == sleutel }) {
                state.keuzes?[i].minuten += max(1, Int((nu.timeIntervalSince(state.sinds ?? state.start) / 60).rounded()))
            }
            state.sinds = nu
            state.kiezen = false
        }
        await activity.update(ActivityContent(state: state, staleDate: nil))
        merk()
    }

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
        var state = status(body)
        let bestaand = huidige(kind)
        if kind == "sessie" {
            state.hartslag = bpm
            state.verloop = HartslagManager.shared.verloop(vanaf: state.start)
            state.pagina = bestaand?.content.state.pagina
            state.kiezen = bestaand?.content.state.kiezen
            state.sinds = (body["sinds"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue / 1000) }
            state.keuzes = (body["keuzes"] as? [[String: Any]])?.compactMap { k in
                guard let sleutel = k["sleutel"] as? String, let naam = k["naam"] as? String else { return nil }
                return TimerAttributes.Keuze(sleutel: sleutel, naam: naam, minuten: (k["minuten"] as? NSNumber)?.intValue ?? 0)
            }
        }
        let inhoud = ActivityContent(state: state, staleDate: nil)
        if let activity = bestaand {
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
