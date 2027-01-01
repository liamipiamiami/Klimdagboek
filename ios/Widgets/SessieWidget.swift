import AppIntents
import SwiftUI
import WidgetKit

enum WidgetKleur: String, AppEnum {
    case amber, rood, blauw, groen, paars
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Kleur"
    static var caseDisplayRepresentations: [WidgetKleur: DisplayRepresentation] = [.amber: "Amber", .rood: "Rood", .blauw: "Blauw", .groen: "Groen", .paars: "Paars"]
    var kleur: Color { switch self { case .amber: return .orange; case .rood: return .red; case .blauw: return .blue; case .groen: return .green; case .paars: return .purple } }
}
enum WidgetAchtergrond: String, AppEnum {
    case zwart, room, sage
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Achtergrond"
    static var caseDisplayRepresentations: [WidgetAchtergrond: DisplayRepresentation] = [.zwart: "Zwart", .room: "Room", .sage: "Sage"]
    var kleur: Color { switch self { case .zwart: return .black; case .room: return Color(red: 0.97, green: 0.95, blue: 0.89); case .sage: return Color(red: 0.83, green: 0.85, blue: 0.78) } }
}
enum WidgetGrafiek: String, AppEnum {
    case lijn, balken, geen
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Grafiek"
    static var caseDisplayRepresentations: [WidgetGrafiek: DisplayRepresentation] = [.lijn: "Lijn", .balken: "Balken", .geen: "Geen"]
}
enum WidgetLetter: String, AppEnum {
    case rond, strak, mono
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Cijfers"
    static var caseDisplayRepresentations: [WidgetLetter: DisplayRepresentation] = [.rond: "Rond", .strak: "Strak", .mono: "Mono"]
    var design: Font.Design { switch self { case .rond: return .rounded; case .strak: return .default; case .mono: return .monospaced } }
}

struct SessieKeuzes: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Sessie aanpassen"
    @Parameter(title: "Kleur", default: .amber) var kleur: WidgetKleur
    @Parameter(title: "Achtergrond", default: .zwart) var achtergrond: WidgetAchtergrond
    @Parameter(title: "Grafiek", default: .lijn) var grafiek: WidgetGrafiek
    @Parameter(title: "Cijfers", default: .rond) var letter: WidgetLetter
    @Parameter(title: "Tijd tonen", default: true) var tijd: Bool
    @Parameter(title: "Hartslag tonen", default: true) var hart: Bool
    @Parameter(title: "Onderdelen tonen", default: true) var onderdelen: Bool
    @Parameter(title: "Kleur volgt hartslagzone", default: false) var zones: Bool
    @Parameter(title: "Maximale hartslag", default: 190) var maximaal: Int
}

struct SessieMoment: TimelineEntry {
    let date: Date
    let stand: WidgetStand
    let keuzes: SessieKeuzes
}

struct SessieBron: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> SessieMoment { SessieMoment(date: .now, stand: WidgetStand(), keuzes: SessieKeuzes()) }
    func snapshot(for keuzes: SessieKeuzes, in context: Context) async -> SessieMoment { SessieMoment(date: .now, stand: .lees(), keuzes: keuzes) }
    func timeline(for keuzes: SessieKeuzes, in context: Context) async -> Timeline<SessieMoment> {
        Timeline(entries: [await snapshot(for: keuzes, in: context)], policy: .after(.now + 900))
    }
}

struct SessieBeeld: View {
    @Environment(\.widgetFamily) var formaat
    let moment: SessieMoment

    var body: some View {
        let k = moment.keuzes, s = moment.stand
        let zone = Double(s.bpm ?? 0) / Double(max(k.maximaal, 1))
        let accent: Color = !k.zones || s.bpm == nil ? k.kleur.kleur : zone < 0.6 ? .blue : zone < 0.7 ? .green : zone < 0.85 ? .yellow : .red
        let klein = formaat == .systemSmall || formaat == .accessoryRectangular
        VStack(alignment: .leading, spacing: 4) {
            if !WidgetStand.beschikbaar {
                Text("Geen toegang tot appgegevens (App Group)").font(.caption2)
            } else if let start = s.start {
                if k.tijd {
                    Text(start, style: .timer).font(.system(size: klein ? 28 : 40, weight: .bold, design: k.letter.design)).monospacedDigit()
                }
                if k.hart {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Image(systemName: "heart.fill")
                        Text(s.bpm.map(String.init) ?? "–").font(.system(size: 24, weight: .semibold, design: k.letter.design))
                        if let t = s.gemeten { Text(t, style: .time).font(.caption2).opacity(0.6) }
                    }.foregroundStyle(accent)
                }
                if formaat != .accessoryRectangular && k.grafiek != .geen && s.verloop.contains(where: { $0 > 0 }) {
                    grafiek(s.verloop.filter { $0 > 0 }, balken: k.grafiek == .balken, accent: accent).frame(maxHeight: .infinity)
                }
                if !klein && k.onderdelen { Text(s.regel).font(.caption2).lineLimit(2).opacity(0.8) }
            } else {
                Text("Geen sessie").font(.headline)
                Text("Tik om te starten").font(.caption).opacity(0.7)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .foregroundStyle(k.achtergrond == .zwart || formaat == .accessoryRectangular ? Color.white : Color.black)
        .containerBackground(k.achtergrond.kleur, for: .widget)
    }

    private func grafiek(_ w: [Int], balken: Bool, accent: Color) -> some View {
        GeometryReader { g in
            let laag = Double(w.min() ?? 0) - 5, hoog = Double(w.max() ?? 1) + 5
            let stap = g.size.width / CGFloat(max(w.count, 1))
            let pad = Path { p in
                for (i, v) in w.enumerated() {
                    let x = (CGFloat(i) + 0.5) * stap
                    let y = g.size.height * CGFloat(1 - (Double(v) - laag) / (hoog - laag))
                    if balken {
                        p.addRoundedRect(in: CGRect(x: x - stap * 0.35, y: y, width: stap * 0.7, height: g.size.height - y), cornerSize: CGSize(width: 1, height: 1))
                    } else if i == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
                }
            }
            if balken { pad.fill(accent) } else { pad.stroke(accent, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)) }
        }
    }
}

struct SessieWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "sessie", intent: SessieKeuzes.self, provider: SessieBron()) { SessieBeeld(moment: $0) }
            .configurationDisplayName("Sessie en hartslag")
            .description("Timer en hartslag van je sessie. Houd ingedrukt om aan te passen.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}
