import SwiftUI
import UIKit

/// Vierkante glazen knop rechts net boven de menubalk, in de themakleur. Een tik rekt hem onderaan uit tot een tekstvak; Enter verstuurt.
final class DataStand: ObservableObject {
    static let shared = DataStand()
    @Published var aan = false
    @Published var melding: String?
    /// Themakleur van de website (Instellingen → Uiterlijk → Kleur); standaard paars.
    @Published var kleur = Color(red: 139 / 255, green: 92 / 255, blue: 246 / 255)
    var verstuur: (String) -> Void = { _ in }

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
                knop
                    .padding(.trailing, 14)
                    // dicht: net boven de menubalk; open: boven het toetsenbord
                    .padding(.bottom, open ? 10 : Maat.balkHoogte + Maat.balkOnder + 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
            if let melding = stand.melding {
                Text(melding)
                    .font(.footnote)
                    .foregroundStyle(.white)
                    .padding(12)
                    .modifier(GlasKaart(radius: 12))
                    .padding(.horizontal, 14)
                    .padding(.bottom, Maat.balkHoogte + Maat.balkOnder + 72)  // boven de knop
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in toetsenbord = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in toetsenbord = false }
    }

    private var knop: some View {
        HStack(spacing: 8) {
            if open {
                TextField("Vertel over je sessie…", text: $tekst)
                    .focused($focus)
                    .submitLabel(.send)
                    .onSubmit(verzend)
                    .foregroundStyle(.white)
                    .padding(.leading, 16)
            }
            Button {
                if open { sluit() } else { openen() }
            } label: {
                Image(systemName: open ? "xmark" : "message.fill")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 56, height: 56)
                    .background(stand.kleur.opacity(open ? 1 : 0), in: RoundedRectangle(cornerRadius: 8))
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(open ? "Sluiten" : "Data invoeren")
        }
        .frame(maxWidth: open ? .infinity : 56)
        .frame(height: 56)
        .modifier(KleurGlas(kleur: open ? nil : stand.kleur))
        .padding(.leading, open ? 14 : 0)
    }

    private func openen() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        open = true
        DispatchQueue.main.async { focus = true }
    }

    private func sluit() {
        focus = false
        open = false
    }

    private func verzend() {
        let bericht = tekst.trimmingCharacters(in: .whitespacesAndNewlines)
        sluit()
        guard !bericht.isEmpty else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        tekst = ""
        stand.melding = "Verwerken…"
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
