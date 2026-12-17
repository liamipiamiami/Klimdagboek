import SwiftUI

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

    var body: some View {
        VStack(spacing: 10) {
            Spacer()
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
                    .frame(minHeight: 46)
                }
                .buttonStyle(.plain)
                .modifier(GlasVorm(tint: balk.timer == "Start sessie" ? nil : Color.red))
                .transition(.scale.combined(with: .opacity))
            }
            if !balk.knoppen.isEmpty {
                HStack(spacing: 0) {
                    ForEach(balk.knoppen) { knop in
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            balk.tik(knop.id)
                        } label: {
                            VStack(spacing: 3) {
                                Image(systemName: knop.icoon).font(.system(size: 21, weight: .semibold))
                                Text(knop.label).font(.system(size: 11, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                            }
                            .foregroundStyle(knop.actief ? Color.white : Color.white.opacity(0.65))
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(knop.actief ? Color.white.opacity(0.16) : Color.clear, in: Capsule())
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(5)
                .modifier(GlasVorm(tint: nil))
                .padding(.horizontal, 16)
            }
        }
        .padding(.bottom, 4)
        .animation(.spring(duration: 0.3), value: balk.timer.isEmpty)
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
                Color.black.opacity(0.35)
                    .ignoresSafeArea()
                    .onTapGesture { balk.tik("p:sluit") }
                kaart(popup)
                    .padding(.horizontal, 16)
                    .padding(.bottom, popup.onder ? 112 : 0)
                    .padding(.top, popup.onder ? 0 : 64)
                    .transition(.move(edge: popup.onder ? .bottom : .top).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.35), value: balk.popup)
    }

    private func kaart(_ popup: NativePopup) -> some View {
        VStack(spacing: 10) {
            if !popup.titel.isEmpty {
                Text(popup.titel)
                    .font(.headline)
                    .foregroundStyle(Color.white.opacity(0.85))
                    .padding(.bottom, 2)
            }
            ForEach(popup.items) { rij in
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    balk.tik("p:\(rij.id)")
                } label: {
                    HStack(spacing: 10) {
                        if !rij.icoon.isEmpty { Image(systemName: rij.icoon) }
                        Text(rij.label)
                        Spacer(minLength: 8)
                        if !rij.sub.isEmpty { Text(rij.sub).foregroundStyle(Color.white.opacity(0.65)) }
                        if rij.klaar { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.green) }
                    }
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(rij.gevaar ? Color.red : Color.white)
                    .padding(.horizontal, 18)
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    .background(rij.klaar ? Color.green.opacity(0.3) : Color.white.opacity(0.08), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .frame(maxWidth: popup.onder ? .infinity : 260)
        .modifier(GlasKaart())
    }
}

struct GlasKaart: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            content.glassEffect(.regular, in: RoundedRectangle(cornerRadius: 30))
        } else {
            content.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 30))
        }
        #else
        content.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 30))
        #endif
    }
}
