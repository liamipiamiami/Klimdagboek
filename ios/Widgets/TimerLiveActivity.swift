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

/// Hartslag sinds de start van de sessie, met hoogste en laagste waarde rechts.
private struct HartGrafiek: View {
    let punten: [Int]
    private let kleur = Color(red: 1, green: 0.42, blue: 0.5)

    var body: some View {
        let gemeten = punten.filter { $0 > 0 }
        if let laag = gemeten.min(), let hoog = gemeten.max() {
            HStack(spacing: 6) {
                GeometryReader { geo in
                    let delen = stukken(geo.size, laag: laag - 5, hoog: hoog + 5)
                    ZStack {
                        ForEach(delen.indices, id: \.self) { i in
                            vlak(delen[i], onder: geo.size.height).fill(kleur.opacity(0.18))
                            lijn(delen[i]).stroke(kleur, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        }
                        if let laatste = delen.last?.last {
                            Circle().fill(kleur).frame(width: 5, height: 5).position(laatste)
                        }
                    }
                }
                VStack(alignment: .trailing) {
                    Text("\(hoog)")
                    Spacer(minLength: 0)
                    Text("\(laag)")
                }
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.55))
                .monospacedDigit()
                .frame(width: 22, alignment: .trailing)
            }
        } else {
            Text("Nog geen hartslag")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.45))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// Aaneengesloten stukken lijn; een gat van meer dan drie vakken breekt de lijn.
    private func stukken(_ maat: CGSize, laag: Int, hoog: Int) -> [[CGPoint]] {
        var delen: [[CGPoint]] = []
        var vorige: Int?
        for (i, bpm) in punten.enumerated() where bpm > 0 {
            let punt = CGPoint(x: maat.width * CGFloat(i) / CGFloat(max(1, punten.count - 1)),
                               y: maat.height * CGFloat(hoog - bpm) / CGFloat(max(1, hoog - laag)))
            if let v = vorige, i - v <= 4 {
                delen[delen.count - 1].append(punt)
            } else {
                delen.append([punt])
            }
            vorige = i
        }
        return delen
    }

    private func lijn(_ punten: [CGPoint]) -> Path {
        Path { p in p.addLines(punten) }
    }

    private func vlak(_ punten: [CGPoint], onder: CGFloat) -> Path {
        Path { p in
            guard let eerste = punten.first, let laatste = punten.last else { return }
            p.move(to: CGPoint(x: eerste.x, y: onder))
            for punt in punten { p.addLine(to: punt) }
            p.addLine(to: CGPoint(x: laatste.x, y: onder))
            p.closeSubpath()
        }
    }
}

/// Tijd per onderdeel: een balk (grijs = nog niet gelogd) met daaronder alleen de gedane onderdelen.
/// Op iOS 17+ opent de plus alle keuzes; bij meer dan vijf bladert "Meer" verder.
private struct Verdeling: View {
    let keuzes: [TimerAttributes.Keuze]
    let pagina: Int
    let kiezen: Bool
    let start: Date

    private static let kleuren: [Color] = [.blue, .orange, .green, .purple, .yellow, .teal, .pink, .mint, .red, .indigo]

    private func kleur(_ sleutel: String) -> Color {
        Self.kleuren[(keuzes.firstIndex { $0.sleutel == sleutel } ?? 0) % Self.kleuren.count]
    }

    private var gedaan: [TimerAttributes.Keuze] { keuzes.filter { $0.minuten > 0 } }

    /// De gedane onderdelen; passen ze niet, dan de vijf langste.
    private var langste: [TimerAttributes.Keuze] {
        let top = Set(gedaan.sorted { $0.minuten > $1.minuten }.prefix(5).map(\.sleutel))
        return gedaan.filter { top.contains($0.sleutel) }
    }

    private var zichtbaar: [TimerAttributes.Keuze] {
        guard #available(iOS 17.0, *) else { return langste }
        if !kiezen { return langste + [.init(sleutel: "_plus", naam: "Loggen", minuten: 0)] }
        let sluit = TimerAttributes.Keuze(sleutel: "_plus", naam: "Sluiten", minuten: 0)
        if keuzes.count <= 5 { return keuzes + [sluit] }
        let begin = (pagina % ((keuzes.count + 3) / 4)) * 4
        return Array(keuzes[begin..<min(begin + 4, keuzes.count)])
            + [.init(sleutel: "_meer", naam: "Meer…", minuten: 0), sluit]
    }

    var body: some View {
        VStack(spacing: 5) {
            balk.frame(height: 5).clipShape(Capsule())
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 3), spacing: 4) {
                ForEach(zichtbaar, id: \.sleutel) { keuze in
                    if #available(iOS 17.0, *) {
                        Button(intent: LogOnderdeelIntent(sleutel: keuze.sleutel)) { vak(keuze) }
                            .buttonStyle(.plain)
                    } else {
                        vak(keuze)
                    }
                }
            }
        }
    }

    private var balk: some View {
        let gelogd = gedaan
        let som = gelogd.reduce(0) { $0 + $1.minuten }
        // de hele sessie tot nu; wat niet gelogd is blijft grijs
        let totaal = CGFloat(max(Double(som), Date().timeIntervalSince(start) / 60, 1))
        return GeometryReader { geo in
            ZStack(alignment: .leading) {
                Color.gray.opacity(0.6)
                HStack(spacing: 0) {
                    ForEach(gelogd, id: \.sleutel) { keuze in
                        kleur(keuze.sleutel).frame(width: geo.size.width * CGFloat(keuze.minuten) / totaal)
                    }
                }
            }
        }
    }

    private func vak(_ keuze: TimerAttributes.Keuze) -> some View {
        let gewoon = !keuze.sleutel.hasPrefix("_")
        let klaar = keuze.minuten > 0
        return HStack(spacing: 4) {
            if gewoon {
                Circle().fill(klaar ? kleur(keuze.sleutel) : Color.gray).frame(width: 7, height: 7)
            } else if keuze.sleutel == "_plus" {
                Image(systemName: kiezen ? "xmark" : "plus")
            }
            if keuze.sleutel != "_plus" {
                Text(keuze.naam).lineLimit(1).minimumScaleFactor(0.7)
            }
            if klaar {
                Text("\(keuze.minuten)′").monospacedDigit().foregroundStyle(kleur(keuze.sleutel)).fixedSize()
            }
        }
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(.white.opacity(gewoon && !klaar ? 0.6 : 1))
        .padding(.horizontal, 5)
        .frame(maxWidth: .infinity, minHeight: 22)
        .background(klaar ? kleur(keuze.sleutel).opacity(0.22) : Color.gray.opacity(0.25),
                    in: RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .accessibilityLabel(keuze.naam)
    }
}

/// De sessie: hartslaggrafiek, daaronder de lopende tijd, daaronder de tijd per onderdeel.
/// Alle maten zijn vast, zodat het binnen de 160 pt van een Live Activity past.
private struct SessieInhoud: View {
    let state: TimerAttributes.ContentState

    var body: some View {
        VStack(spacing: 5) {
            HartGrafiek(punten: state.verloop ?? [])
                .frame(height: 36)
            ZStack {
                HStack {
                    Text(state.titel)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(1)
                    Spacer()
                    Hart(bpm: state.hartslag)
                }
                KlokTekst(state: state)
                    .font(.system(size: 28, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .multilineTextAlignment(.center)
                    .frame(width: 130)
            }
            .frame(height: 30)
            if let keuzes = state.keuzes, !keuzes.isEmpty {
                Verdeling(keuzes: keuzes, pagina: state.pagina ?? 0, kiezen: state.kiezen ?? false, start: state.start)
            }
        }
    }
}

private struct VergrendeldScherm: View {
    let state: TimerAttributes.ContentState

    var body: some View {
        Group {
            if state.fase == "sessie" {
                SessieInhoud(state: state)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
            } else {
                timer
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
            }
        }
        .activityBackgroundTint(Color.black.opacity(0.35))
        .activitySystemActionForegroundColor(.white)
    }

    private var timer: some View {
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
            Text(state.ondertitel)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(2)
            if state.modus == "af" && !state.gepauzeerd {
                ProgressView(timerInterval: state.start...max(state.start.addingTimeInterval(1), state.einde),
                             countsDown: state.fase == "rust")
                    .tint(Look.kleur(state.fase))
            }
        }
    }
}

struct TimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TimerAttributes.self) { context in
            VergrendeldScherm(state: context.state)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    if context.state.fase != "sessie" {
                        Image(systemName: Look.icoon(context.state.fase))
                            .font(.title2)
                            .foregroundStyle(Look.kleur(context.state.fase))
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if context.state.fase != "sessie" {
                        KlokTekst(state: context.state)
                            .font(.system(size: 24, weight: .semibold, design: .rounded))
                            .foregroundStyle(Look.kleur(context.state.fase))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .frame(minWidth: 84, alignment: .trailing)
                    }
                }
                DynamicIslandExpandedRegion(.center) {
                    if context.state.fase != "sessie" {
                        HStack(spacing: 8) {
                            Text(context.state.titel).font(.headline).lineLimit(1)
                            Hart(bpm: context.state.hartslag)
                        }
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if context.state.fase == "sessie" {
                        SessieInhoud(state: context.state)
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
