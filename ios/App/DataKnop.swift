import SwiftUI
import UIKit

/// Vierkante glazen knop boven de knop Gezondheid in de menubalk, in de themakleur. Een tik rekt hem onderaan uit tot een tekstvak; Enter verstuurt.
final class DataStand: ObservableObject {
    static let shared = DataStand()
    @Published var aan = false
    /// Thema van de website: bepaalt ook statusbalk en glas.
    @Published var donker = true
    /// Na omhoog scrollen: breed met "LOG DATA".
    @Published var breed = false
    @Published var melding: String?
    /// Themakleur van de website; standaard PostHog amber.
    @Published var kleur = Color(red: 205 / 255, green: 132 / 255, blue: 7 / 255)
    var verstuur: (String) -> Void = { _ in }
    /// Op de AI-pagina is de knop breed en opent een tik het invoerveld.
    @Published var coach = false
    @Published var ai = false
    var naarCoach: () -> Void = {}

    func klaar(ok: Bool, tekst: String) {
        UINotificationFeedbackGenerator().notificationOccurred(ok ? .success : .error)
        melding = tekst
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            if self?.melding == tekst { self?.melding = nil }
        }
    }
}

struct DataKnop: View {
    @ObservedObject private var stand = DataStand.shared
    @ObservedObject private var balk = NativeBalk.shared
    @State private var open = false
    @State private var tekst = ""
    @State private var toetsenbord = false
    @FocusState private var focus: Bool

    var body: some View {
        ZStack {
            if open {
                Color.black.opacity(0.001).onTapGesture { sluit() }
            }
            // verborgen als de site zelf het toetsenbord gebruikt
            if stand.aan && (open || !toetsenbord) {
                GeometryReader { geo in
                    knop
                        // dicht: midden boven Gezondheid; open: boven het toetsenbord
                        .frame(width: stand.ai ? min(420, geo.size.width - 48) : nil)
                        .padding(.trailing, stand.ai ? 0 : (open ? 14 : bovenGezondheid(geo.size.width)))
                        .padding(.bottom, open ? 10 : Maat.balkHoogte + Maat.balkOnder + 20)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: stand.ai ? .bottom : .bottomTrailing)
                }
            }
            if let melding = stand.melding {
                Text(melding)
                    .font(.footnote)
                    .foregroundStyle(.white)
                    .padding(12)
                    .modifier(GlasKaart(radius: 12))
                    .padding(.horizontal, 14)
                    .padding(.bottom, Maat.balkHoogte + Maat.balkOnder + 84)  // boven de knop
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in toetsenbord = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in toetsenbord = false }
    }

    /// Ruimte rechts zodat de knop (56 pt) midden boven het laatste tabblad staat.
    private func bovenGezondheid(_ breedte: CGFloat) -> CGFloat {
        var rand: CGFloat = 0
        if #available(iOS 26, *) { rand = 21 }  // de glazen capsule staat los van de schermrand, zie SysteemBalk
        let tabs = CGFloat(max(balk.knoppen.count, 1))
        return max(8, rand + (breedte - 2 * rand) / tabs / 2 - 28)
    }

    private var breed: Bool { (stand.ai || stand.breed) && !open }
    private var knopBreedte: CGFloat { stand.ai ? (open ? 54 : min(420, UIScreen.main.bounds.width - 48)) : (breed ? (stand.coach ? 176 : 150) : 56) }

    private var knop: some View {
        HStack(spacing: 8) {
            if open {
                TextField(stand.ai ? "Stel een vraag aan je AI-coach…" : "Vertel over je sessie…", text: $tekst)
                    .focused($focus)
                    .submitLabel(.send)
                    .onSubmit(verzend)
                    .foregroundStyle(.white)
                    .padding(.leading, 16)
                    .transition(.opacity)
            }
            Button {
                if open { sluit() }
                else if stand.coach {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    stand.naarCoach()
                } else { openen() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: open ? "xmark" : "text.bubble.fill")
                        .font(.system(size: 21, weight: .semibold))
                    if breed {
                        Text(stand.ai ? "VRAAG AI" : stand.coach ? "VRAAG COACH" : "LOG DATA")
                            .font(.system(size: 15, weight: .heavy))
                            .lineLimit(1)
                            .fixedSize()
                            .transition(.opacity)
                    }
                }
                .foregroundStyle(.white)
                .frame(width: knopBreedte, height: 56)
                .clipped()
                .background(stand.kleur.opacity(open ? 1 : 0), in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
            }
            .accessibilityLabel(open ? "Sluiten" : stand.coach ? "Vraag coach" : "Data invoeren")
        }
        .frame(maxWidth: open ? .infinity : knopBreedte)
        .frame(height: 56)
        .modifier(KleurGlas(kleur: open ? nil : stand.kleur))
        .padding(.leading, open ? 14 : 0)
        .animation(Self.veer, value: stand.breed)
    }

    private static let veer = Animation.spring(response: 0.38, dampingFraction: 0.86)

    private func openen() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(Self.veer) { open = true }
        DispatchQueue.main.async { focus = true }
    }

    private func sluit() {
        focus = false
        withAnimation(Self.veer) { open = false }
    }

    private func verzend() {
        let bericht = tekst.trimmingCharacters(in: .whitespacesAndNewlines)
        sluit()
        guard !bericht.isEmpty else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        tekst = ""
        // Alleen de Log Data-aanvraag gebruikt de native voortgangsmelding.
        // De AI-chat toont zijn eigen laadstatus in het gesprek en stuurt geen native data-callback.
        if !stand.ai && !stand.coach { stand.melding = "Verwerken…" }
        stand.verstuur(bericht)
    }
}

/// Bijna vierkant glas; met een kleur krijgt de knop de themakleur.
private struct KleurGlas: ViewModifier {
    let kleur: Color?

    @ViewBuilder
    func body(content: Content) -> some View {
        let vorm = RoundedRectangle(cornerRadius: 8)
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            if let kleur {
                content.glassEffect(.regular.tint(kleur), in: vorm)
            } else {
                content.glassEffect(.regular, in: vorm)
            }
        } else {
            terugval(content, vorm)
        }
        #else
        terugval(content, vorm)
        #endif
    }

    @ViewBuilder
    private func terugval(_ content: Content, _ vorm: RoundedRectangle) -> some View {
        if let kleur {
            content.background(kleur, in: vorm)
        } else {
            content.background(.ultraThinMaterial, in: vorm)
        }
    }
}
