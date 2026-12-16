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
    var tik: (String) -> Void = { _ in }

    func zet(_ lijst: [[String: Any]]) {
        let nieuw = lijst.compactMap { d -> NativeKnop? in
            guard let id = d["id"] as? String, let icoon = d["icoon"] as? String else { return nil }
            return NativeKnop(id: id, icoon: icoon, label: d["label"] as? String ?? "", actief: d["actief"] as? Bool ?? false)
        }
        DispatchQueue.main.async {
            if nieuw != self.knoppen { self.knoppen = nieuw }
        }
    }
}

struct GlasBalk: View {
    @ObservedObject private var balk = NativeBalk.shared

    var body: some View {
        VStack {
            Spacer()
            if !balk.knoppen.isEmpty {
                GlasGroep {
                    HStack(spacing: 14) {
                        ForEach(balk.knoppen) { knop in
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                balk.tik(knop.id)
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: knop.icoon)
                                    if !knop.label.isEmpty {
                                        Text(knop.label).monospacedDigit()
                                    }
                                }
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(Color.white)
                                .padding(.horizontal, knop.label.isEmpty ? 0 : 24)
                                .frame(minWidth: 58, minHeight: 58)
                            }
                            .buttonStyle(.plain)
                            .modifier(GlasVorm(tint: knop.actief ? Color.red : nil))
                        }
                    }
                }
                .padding(.bottom, 6)
            }
        }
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
