import SwiftUI
import WebKit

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
    let uitgeschakeld: Bool
}

struct NativeTopKnop: Identifiable, Equatable {
    let id: String
    let icoon: String
    let label: String
    let gevaar: Bool
}

/// Knoppen die de website doorgeeft (Vandaag, Agenda, Gezondheid). Ze worden native getekend, als Liquid Glass.
final class NativeBalk: ObservableObject {
    static let shared = NativeBalk()
    @Published var knoppen: [NativeKnop] = []
    @Published var top: [NativeTopKnop] = []
    @Published var popup: NativePopup?
    @Published var balkAan = false
    @Published var compact = false
    var tik: (String) -> Void = { _ in }

    func zetCompact(_ aan: Bool) {
        DispatchQueue.main.async {
            if self.compact != aan { self.compact = aan }
        }
    }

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

    func zet(_ lijst: [[String: Any]]) {
        let nieuw = lijst.compactMap { d -> NativeKnop? in
            guard let id = d["id"] as? String, let icoon = d["icoon"] as? String else { return nil }
            return NativeKnop(id: id, icoon: icoon, label: d["label"] as? String ?? "", actief: d["actief"] as? Bool ?? false,
                               uitgeschakeld: d["uitgeschakeld"] as? Bool ?? false)
        }
        DispatchQueue.main.async {
            if nieuw != self.knoppen { self.knoppen = nieuw }
        }
    }

    func zetTop(_ lijst: [[String: Any]]) {
        let nieuw = lijst.compactMap { d -> NativeTopKnop? in
            guard let id = d["id"] as? String, let icoon = d["icoon"] as? String else { return nil }
            return NativeTopKnop(id: id, icoon: icoon, label: d["label"] as? String ?? "", gevaar: d["gevaar"] as? Bool ?? false)
        }
        DispatchQueue.main.async {
            if nieuw != self.top { self.top = nieuw }
        }
    }
}

struct GlasBalk: View {
    @ObservedObject private var balk = NativeBalk.shared
    @ObservedObject private var stand = DataStand.shared

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                if !balk.top.isEmpty { topbalk }
                Spacer().allowsHitTesting(false)
                if !balk.knoppen.isEmpty { menubalk }
            }
        }
    }

    private var topbalk: some View {
        // Zelfde band als .scroll-titel (safe-area + 48): knoppen verticaal gecentreerd met de titel
        HStack(spacing: 12) {
            ForEach(balk.top.filter { $0.icoon == "chevron.left" }) { knop in
                topKnop(knop)
            }
            Spacer(minLength: 0).allowsHitTesting(false)
            ForEach(balk.top.filter { $0.icoon != "chevron.left" }) { knop in
                topKnop(knop)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 48)
    }

    private func topKnop(_ knop: NativeTopKnop) -> some View {
        Button {
            balk.tik(knop.id)
        } label: {
            Image(systemName: knop.icoon)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .modifier(GlasVorm(tint: knop.gevaar ? Color.red : nil))
        .foregroundStyle(knop.gevaar ? Color.red : Color.primary)
        .accessibilityLabel(knop.label)
    }

    // de echte systeem-tabbalk: op iOS 26 geeft die zelf het Liquid Glass, de donkere markering en de lens bij vegen
    private var menubalk: some View {
        SysteemBalk(knoppen: balk.knoppen, compact: false, accent: stand.kleur, tik: balk.tik)
            .frame(height: Maat.balkHoogte)
            .padding(.bottom, Maat.balkOnder)
    }
}

struct GlasVorm: ViewModifier {
    let tint: Color?

    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            if let tint {
                content.glassEffect(.regular.tint(tint.opacity(0.7)), in: Capsule())
            } else {
                content.glassEffect(.regular, in: Capsule())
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
                    .foregroundStyle(rij.gevaar ? Color.red : Color.primary)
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
    }

    // sessiepaneel: blad boven de menubalk
    private func blad(_ popup: NativePopup) -> some View {
        VStack(spacing: 6) {
            if !popup.titel.isEmpty {
                Text(popup.titel)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 0)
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
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(rij.gevaar ? Color.red : Color.primary)
                    .padding(.horizontal, 14)
                    .frame(maxWidth: .infinity, minHeight: 36, alignment: rij.gevaar ? .center : .leading)
                    .background(rij.klaar ? Color.green.opacity(0.3) : Color.white.opacity(0.1), in: Capsule())
                }
                .buttonStyle(RijStijl())
            }
        }
        .padding(12)
        .frame(maxWidth: 420)
        .modifier(GlasKaart(radius: 26))
        .padding(.horizontal, 24)
        // boven de menubalk
        .padding(.bottom, Maat.balkHoogte + Maat.balkOnder + 10)
    }
}

/// Eigen indrukeffect voor rijen: licht oplichten, geen systeemstijl.
struct RijStijl: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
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

struct NativeGlasKnop {
    let id: String
    let label: String
    let frame: CGRect
    let primary: Bool
    let vast: Bool      // staat vast op het scherm in plaats van in de pagina
    let icoon: String?
    let aan: Bool?      // alleen bij een schakelaar
}

/// Glazen knoppen en schakelaars. Wat in de pagina staat zit in de scrollview en scrollt dus zonder vertraging mee.
final class GlasKnoppen {
    private var views: [String: UIControl] = [:]

    func wis() {
        views.values.forEach { $0.removeFromSuperview() }
        views = [:]
    }

    func zet(_ knoppen: [NativeGlasKnop], kleur: Color, in web: WKWebView) {
        let ids = Set(knoppen.map(\.id))
        for (id, view) in views where !ids.contains(id) {
            view.removeFromSuperview()
            views[id] = nil
        }
        for knop in knoppen {
            let ouder: UIView = knop.vast ? web : web.scrollView
            let id = knop.id
            let tik = UIAction { _ in
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                NativeBalk.shared.tik(id)
            }
            if let aan = knop.aan {
                // de systeemschakelaar is op iOS 26 vanzelf Liquid Glass
                let schakel = views[id] as? UISwitch ?? UISwitch()
                if views[id] == nil { schakel.addAction(tik, for: .valueChanged) }
                schakel.onTintColor = UIColor(kleur)
                if schakel.isOn != aan { schakel.setOn(aan, animated: false) }
                schakel.center = CGPoint(x: knop.frame.maxX - schakel.bounds.width / 2, y: knop.frame.midY)
                if views[id] == nil { ouder.addSubview(schakel); views[id] = schakel }
            } else {
                let gevuld = knop.primary || knop.icoon != nil
                var stijl: UIButton.Configuration = gevuld ? .filled() : .gray()
                #if compiler(>=6.2)
                if #available(iOS 26, *) { stijl = gevuld ? .prominentGlass() : .glass() }
                #endif
                if let icoon = knop.icoon {
                    stijl.image = UIImage(systemName: icoon)
                    stijl.cornerStyle = .fixed
                    stijl.background.cornerRadius = 8  // vierkant, zoals de logknop
                    stijl.baseForegroundColor = .white
                } else {
                    stijl.title = knop.label
                    stijl.cornerStyle = .capsule
                    stijl.baseForegroundColor = knop.primary ? .black : .label
                }
                if gevuld { stijl.baseBackgroundColor = UIColor(kleur) }
                let button = views[id] as? UIButton ?? UIButton(type: .system)
                if views[id] == nil { button.addAction(tik, for: .touchUpInside) }
                button.configuration = stijl
                button.frame = knop.frame
                if views[id] == nil { ouder.addSubview(button); views[id] = button }
            }
        }
    }
}
