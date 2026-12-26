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

/// De regel met minuten per onderdeel ("Warm-up 20 min · Comp 15 min") als nette rijtjes van twee, zodat alles leesbaar blijft.
private struct OnderdeelRegels: View {
    let tekst: String
    var maxRijen = 3

    private var delen: [String] {
        tekst.components(separatedBy: " · ").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    var body: some View {
        let d = delen
        let zichtbaar = Array(d.suffix(maxRijen * 2))  // de nieuwste onderdelen
        VStack(alignment: .leading, spacing: 3) {
            ForEach(Array(stride(from: 0, to: zichtbaar.count, by: 2)), id: \.self) { i in
                HStack(spacing: 10) {
                    cel(zichtbaar[i])
                    if i + 1 < zichtbaar.count { cel(zichtbaar[i + 1]) } else { Spacer(minLength: 0) }
                }
            }
        }
    }

    private func cel(_ t: String) -> some View {
        Text(t)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(.white.opacity(0.85))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct Hart: View {
    let bpm: Int?

    var body: some View {
        if let bpm {
            Label("\(bpm)", systemImage: "heart.fill")
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundStyle(Color(red: 1, green: 0.42, blue: 0.5))
                .monospacedDigit()
                .fixedSize()
        }
    }
}

/// Zes vakken: tik wat je net deed. Bij meer keuzes bladert "Meer" verder.
@available(iOS 17.0, *)
private struct LogKnoppen: View {
    let keuzes: [TimerAttributes.Keuze]
    let pagina: Int

    private var zichtbaar: [TimerAttributes.Keuze] {
        if keuzes.count <= 6 { return keuzes }
        let start = (pagina % ((keuzes.count + 4) / 5)) * 5
        return Array(keuzes[start..<min(start + 5, keuzes.count)]) + [.init(sleutel: "_meer", naam: "Meer…", minuten: 0)]
    }

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
            ForEach(zichtbaar, id: \.sleutel) { keuze in
                Button(intent: LogOnderdeelIntent(sleutel: keuze.sleutel)) {
                    Text(keuze.minuten > 0 ? "\(keuze.naam) \(keuze.minuten)′" : keuze.naam)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .background(keuze.minuten > 0 ? Color.green.opacity(0.35) : Color.white.opacity(0.14),
                                    in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct VergrendeldScherm: View {
    let state: TimerAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // bovenste rij: icoon en titel links, klok rechts; de klok krimpt liever dan dat hij afbreekt (0:00:00 past op een iPhone 13 mini)
            HStack(spacing: 8) {
                Image(systemName: Look.icoon(state.fase))
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Look.kleur(state.fase))
                Text(state.titel)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Hart(bpm: state.hartslag)
                KlokTekst(state: state)
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
                    .foregroundStyle(Look.kleur(state.fase))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .multilineTextAlignment(.trailing)
            }
            if #available(iOS 17.0, *), state.fase == "sessie", let keuzes = state.keuzes, !keuzes.isEmpty {
                LogKnoppen(keuzes: keuzes, pagina: state.pagina ?? 0)
            } else if state.fase == "sessie" {
                if state.ondertitel.contains(" min") {
                    OnderdeelRegels(tekst: state.ondertitel)
                } else {
                    Text(state.ondertitel)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1)
                }
            } else {
                Text(state.ondertitel)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(2)
            }
            if state.modus == "af" && !state.gepauzeerd {
                ProgressView(timerInterval: state.start...max(state.start.addingTimeInterval(1), state.einde),
                             countsDown: state.fase == "rust")
                    .tint(Look.kleur(state.fase))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .activityBackgroundTint(Color.black.opacity(0.75))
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
                        .font(.system(size: 24, weight: .semibold, design: .rounded))
                        .foregroundStyle(Look.kleur(context.state.fase))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(minWidth: 84, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.center) {
                    HStack(spacing: 8) {
                        Text(context.state.titel).font(.headline).lineLimit(1)
                        Hart(bpm: context.state.hartslag)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if #available(iOS 17.0, *), context.state.fase == "sessie", let keuzes = context.state.keuzes, !keuzes.isEmpty {
                        LogKnoppen(keuzes: keuzes, pagina: context.state.pagina ?? 0)
                    } else if context.state.fase == "sessie" && context.state.ondertitel.contains(" min") {
                        OnderdeelRegels(tekst: context.state.ondertitel, maxRijen: 2)
                    } else {
                        Text(context.state.ondertitel)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            } compactLeading: {
                Image(systemName: Look.icoon(context.state.fase))
                    .foregroundStyle(Look.kleur(context.state.fase))
            } compactTrailing: {
                KlokTekst(state: context.state)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Look.kleur(context.state.fase))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(width: 56)
            } minimal: {
                Image(systemName: Look.icoon(context.state.fase))
                    .foregroundStyle(Look.kleur(context.state.fase))
            }
            .keylineTint(Look.kleur(context.state.fase))
        }
    }
}
