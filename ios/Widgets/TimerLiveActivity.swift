import ActivityKit
import SwiftUI
import WidgetKit

private enum Look {
    static func kleur(_ fase: String) -> Color {
        switch fase {
        case "rust": return Color(red: 0.90, green: 0.28, blue: 0.30)
        case "klaar": return .orange
        case "sessie": return Color(red: 0.35, green: 0.75, blue: 0.55)
        default: return Color(red: 0.58, green: 0.42, blue: 1.0)
        }
    }

    static func icoon(_ fase: String) -> String {
        switch fase {
        case "rust": return "pause.circle.fill"
        case "klaar": return "timer"
        case "sessie": return "figure.climbing"
        default: return "dumbbell.fill"
        }
    }
}

/// De klok: iOS laat hem zelf doortellen, de app hoeft niets bij te werken.
private struct KlokTekst: View {
    let state: TimerAttributes.ContentState

    var body: some View {
        Group {
            if state.modus == "geen" {
                Text("–")
            } else if state.gepauzeerd {
                Text(Self.tijd(state.seconden))
            } else if state.modus == "af" {
                Text(timerInterval: state.start...max(state.start, state.einde), countsDown: true, showsHours: false)
            } else {
                Text(state.start, style: .timer)
            }
        }
        .monospacedDigit()
    }

    static func tijd(_ totaal: Int) -> String {
        let s = max(0, totaal)
        if s >= 3600 {
            return String(format: "%d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60)
        }
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

private struct VergrendeldScherm: View {
    let state: TimerAttributes.ContentState

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: Look.icoon(state.fase))
                    .font(.title2)
                    .foregroundStyle(Look.kleur(state.fase))
                    .frame(width: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.titel)
                        .font(.headline)
                        .lineLimit(1)
                    Text(state.ondertitel)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                KlokTekst(state: state)
                    .font(.system(size: 34, weight: .semibold, design: .rounded))
                    .foregroundStyle(Look.kleur(state.fase))
                    .frame(minWidth: 96, alignment: .trailing)
            }
            if state.modus == "af" && !state.gepauzeerd {
                // zoals in de app: de set vult zich, de rust loopt rood terug
                ProgressView(timerInterval: state.start...max(state.start.addingTimeInterval(1), state.einde),
                             countsDown: state.fase == "rust")
                    .tint(Look.kleur(state.fase))
            }
        }
        .padding(16)
        .activityBackgroundTint(Color.black.opacity(0.65))
        .activitySystemActionForegroundColor(.white)
    }
}

struct TimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TimerAttributes.self) { context in
            VergrendeldScherm(state: context.state)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: Look.icoon(context.state.fase))
                        .font(.title2)
                        .foregroundStyle(Look.kleur(context.state.fase))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    KlokTekst(state: context.state)
                        .font(.system(size: 28, weight: .semibold, design: .rounded))
                        .foregroundStyle(Look.kleur(context.state.fase))
                        .frame(minWidth: 84, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.titel)
                        .font(.headline)
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.state.ondertitel)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            } compactLeading: {
                Image(systemName: Look.icoon(context.state.fase))
                    .foregroundStyle(Look.kleur(context.state.fase))
            } compactTrailing: {
                KlokTekst(state: context.state)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Look.kleur(context.state.fase))
                    .frame(width: 50)
            } minimal: {
                Image(systemName: Look.icoon(context.state.fase))
                    .foregroundStyle(Look.kleur(context.state.fase))
            }
            .keylineTint(Look.kleur(context.state.fase))
        }
    }
}
