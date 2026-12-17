import SwiftUI

/// Maten die gelijk zijn aan de website: de profielknop (.account in style.css) staat 8 pt onder de veilige rand en is 44 pt hoog.
enum Maat {
    static let knopTop: CGFloat = 8
    static let knopHoogte: CGFloat = 44
    static let balkHoogte: CGFloat = 64
    static let balkOnder: CGFloat = 4
}

struct NativeKnop: Identifiable, Equatable {
    let id: String
    let icoon: String
    let label: String
    let actief: Bool
}

/// Knoppen die de website doorgeeft (Workouts, sessie, +). Ze worden native getekend, als Liquid Glass.
final class NativeBalk: ObservableObject {
    static let shared = NativeBalk()
    @Published var knoppen: [NativeKnop] = []
    @Published var popup: NativePopup?
    @Published var timer = ""
    @Published var balkAan = false
    var tik: (String) -> Void = { _ in }

    func zetPopup(_ d: [String: Any]?) {
        var nieuw: NativePopup?
        if let d {
            let items = (d["items"] as? [[String: Any]] ?? []).enumerated().map { i, r in
                NativePopupRij(id: i, label: r["label"] as? String ?? "", sub: r["sub"] as? String ?? "",
                               icoon: r["icoon"] as? String ?? "", klaar: r["klaar"] as? Bool ?? false,
                               gevaar: r["gevaar"] as? Bool ?? false)
            }
            nieuw = NativePopup(onder: (d["plaats"] as? String) != "boven", titel: d["titel"] as? String ?? "", items: items)
        }
        DispatchQueue.main.async {
            if nieuw != self.popup { self.popup = nieuw }
        }
    }

    func zet(_ lijst: [[String: Any]], timer: String) {
        let nieuw = lijst.compactMap { d -> NativeKnop? in
            guard let id = d["id"] as? String, let icoon = d["icoon"] as? String else { return nil }
            return NativeKnop(id: id, icoon: icoon, label: d["label"] as? String ?? "", actief: d["actief"] as? Bool ?? false)
        }
        DispatchQueue.main.async {
            if nieuw != self.knoppen { self.knoppen = nieuw }
            if timer != self.timer { self.timer = timer }
        }
    }
}

struct GlasBalk: View {
    @ObservedObject private var balk = NativeBalk.shared
    @State private var aanraking: Int?

    private var markeer: Int? {
        aanraking ?? balk.knoppen.firstIndex(where: { $0.actief })
    }

    var body: some View {
        ZStack {
            // de start/timer-knop staat bovenaan, alleen op de agenda
            VStack {
                if !balk.timer.isEmpty {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        balk.tik("sessie")
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: balk.timer == "Start sessie" ? "play.fill" : "timer")
                            Text(balk.timer).monospacedDigit()
                        }
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 22)
                        .frame(height: Maat.knopHoogte)
                    }
                    .buttonStyle(.plain)
                    .modifier(GlasVorm(tint: balk.timer == "Start sessie" ? nil : Color.red))
                    .padding(.top, Maat.knopTop)  // dezelfde rij en hoogte als de profielknop rechtsboven
                    .transition(.scale.combined(with: .opacity))
                }
                Spacer()
            }
            VStack {
                Spacer()
                if !balk.knoppen.isEmpty { menubalk }
            }
        }
        .animation(.spring(duration: 0.3), value: balk.timer.isEmpty)
    }

    // één brede glazen balk zoals de iOS 26-tabbalk: icoon met tekst, een donkere markering die meeschuift
    // en bij vegen een vergrotende glazen lens
    private var menubalk: some View {
        let n = max(balk.knoppen.count, 1)
        return GlasGroep {
            GeometryReader { geo in
                let cel = geo.size.width / CGFloat(n)
                ZStack(alignment: .topLeading) {
                    if let m = markeer {
                        Markeer(lens: aanraking != nil)
                            .frame(width: cel, height: geo.size.height)
                            .offset(x: cel * CGFloat(m))
                    }
                    HStack(spacing: 0) {
                        ForEach(Array(balk.knoppen.enumerated()), id: \.element.id) { i, knop in
                            VStack(spacing: 3) {
                                Image(systemName: knop.icoon)
                                    .font(.system(size: 23, weight: .semibold))
                                if !knop.label.isEmpty {
                                    Text(knop.label)
                                        .font(.system(size: 11, weight: .semibold))
                                        .lineLimit(1)
                                }
                            }
                            .foregroundStyle(Color.white.opacity(markeer == i ? 1 : 0.8))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { v in
                            let i = index(v.location.x, geo.size.width)
                            if aanraking != i {
                                UISelectionFeedbackGenerator().selectionChanged()
                                aanraking = i
                            }
                        }
                        .onEnded { v in
                            let i = index(v.location.x, geo.size.width)
                            aanraking = nil
                            if balk.knoppen.indices.contains(i) { balk.tik(balk.knoppen[i].id) }
                        }
                )
            }
            .frame(height: Maat.balkHoogte - 12)
            .padding(6)
            .modifier(GlasVorm(tint: nil))
        }
        .padding(.horizontal, 16)
        .padding(.bottom, Maat.balkOnder)
        .animation(.spring(duration: 0.4, bounce: 0.25), value: markeer)
        .animation(.spring(duration: 0.3, bounce: 0.3), value: aanraking != nil)
    }

    private func index(_ x: CGFloat, _ breedte: CGFloat) -> Int {
        let n = max(balk.knoppen.count, 1)
        return min(max(Int(x / max(breedte, 1) * CGFloat(n)), 0), n - 1)
    }
}

/// De markering van het gekozen tabblad: donker en rustig; tijdens het vegen een grotere, heldere glazen lens.
struct Markeer: View {
    let lens: Bool

    var body: some View {
        ZStack {
            Capsule()
                .fill(Color.black.opacity(0.28))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
                .opacity(lens ? 0 : 1)
            lensGlas
                .opacity(lens ? 1 : 0)
        }
        .scaleEffect(lens ? 1.22 : 1)
    }

    @ViewBuilder
    private var lensGlas: some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            Capsule().fill(Color.clear).glassEffect(.clear, in: Capsule())
        } else {
            Capsule().fill(Color.white.opacity(0.2))
        }
        #else
        Capsule().fill(Color.white.opacity(0.2))
        #endif
    }
}

struct GlasGroep<Inhoud: View>: View {
    @ViewBuilder var inhoud: () -> Inhoud

    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            GlassEffectContainer(spacing: 14) { inhoud() }
        } else {
            inhoud()
        }
        #else
        inhoud()
        #endif
    }
}

struct GlasVorm: ViewModifier {
    let tint: Color?

    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            if let tint {
                content.glassEffect(.regular.tint(tint.opacity(0.7)).interactive(), in: Capsule())
            } else {
                content.glassEffect(.regular.interactive(), in: Capsule())
            }
        } else {
            content.background(.ultraThinMaterial, in: Capsule())
        }
        #else
        content.background(.ultraThinMaterial, in: Capsule())
        #endif
    }
}

struct NativePopupRij: Identifiable, Equatable {
    let id: Int
    let label: String
    let sub: String
    let icoon: String
    let klaar: Bool
    let gevaar: Bool
}

struct NativePopup: Equatable {
    let onder: Bool
    let titel: String
    let items: [NativePopupRij]
}

/// Pop-up van de website (sessiepaneel, profielmenu) als native Liquid Glass.
struct GlasPopup: View {
    @ObservedObject private var balk = NativeBalk.shared

    var body: some View {
        ZStack(alignment: balk.popup?.onder == false ? .topTrailing : .bottom) {
            if let popup = balk.popup {
                Color.black.opacity(0.3)
                    .ignoresSafeArea()
                    .onTapGesture { balk.tik("p:sluit") }
                if popup.onder { blad(popup) } else { menu(popup) }
            }
        }
        .animation(.spring(duration: 0.35, bounce: 0.15), value: balk.popup)
    }

    // profielmenu: klapt open onder de profielknop, rijen met icoon en dunne scheidingslijnen
    private func menu(_ popup: NativePopup) -> some View {
        VStack(spacing: 0) {
            ForEach(popup.items) { rij in
                if rij.id > 0 {
                    Rectangle()
                        .fill(Color.white.opacity(0.14))
                        .frame(height: 0.5)
                        .padding(.horizontal, 16)
                }
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    balk.tik("p:\(rij.id)")
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: rij.icoon.isEmpty ? "circle" : rij.icoon)
                            .font(.system(size: 18, weight: .medium))
                            .frame(width: 26)
                        Text(rij.label)
                            .font(.system(size: 17, weight: .medium))
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(rij.gevaar ? Color.red : Color.white)
                    .padding(.horizontal, 18)
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RijStijl())
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 28))
        .frame(width: 250)
        .modifier(GlasKaart(radius: 28))
        .padding(.trailing, 12)
        .padding(.top, Maat.knopTop + Maat.knopHoogte + 10)
        .transition(.scale(scale: 0.8, anchor: .topTrailing).combined(with: .opacity))
    }

    // sessiepaneel: blad boven de menubalk
    private func blad(_ popup: NativePopup) -> some View {
        VStack(spacing: 10) {
            if !popup.titel.isEmpty {
                Text(popup.titel)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 2)
            }
            ForEach(popup.items) { rij in
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    balk.tik("p:\(rij.id)")
                } label: {
                    HStack(spacing: 10) {
                        Text(rij.label)
                        Spacer(minLength: 8)
                        if !rij.sub.isEmpty { Text(rij.sub).foregroundStyle(Color.white.opacity(0.65)) }
                        if rij.klaar { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.green) }
                    }
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(rij.gevaar ? Color.red : Color.white)
                    .padding(.horizontal, 18)
                    .frame(maxWidth: .infinity, minHeight: 50, alignment: rij.gevaar ? .center : .leading)
                    .background(rij.klaar ? Color.green.opacity(0.3) : Color.white.opacity(0.1), in: Capsule())
                }
                .buttonStyle(RijStijl())
            }
        }
        .padding(16)
        .frame(maxWidth: 560)
        .modifier(GlasKaart(radius: 32))
        .padding(.horizontal, 16)
        .padding(.bottom, Maat.balkHoogte + Maat.balkOnder + 12)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

/// Eigen indrukeffect voor rijen: licht oplichten, geen systeemstijl.
struct RijStijl: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

struct GlasKaart: ViewModifier {
    var radius: CGFloat = 30

    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            content.glassEffect(.regular, in: RoundedRectangle(cornerRadius: radius))
        } else {
            content.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: radius))
        }
        #else
        content.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: radius))
        #endif
    }
}
