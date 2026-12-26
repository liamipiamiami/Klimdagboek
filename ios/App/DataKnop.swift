import SwiftUI
import UIKit

/// Vierkante glazen knop rechtsonder. Een tik rekt hem uit tot een tekstvak met toetsenbord; Enter verstuurt.
final class DataStand: ObservableObject {
    static let shared = DataStand()
    @Published var aan = false
    @Published var melding: String?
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
        ZStack(alignment: .bottomTrailing) {
            if open {
                Color.black.opacity(0.001).onTapGesture { sluit() }
            }
            VStack(alignment: .trailing, spacing: 8) {
                if let melding = stand.melding {
                    Text(melding)
                        .font(.footnote)
                        .foregroundStyle(.white)
                        .padding(12)
                        .modifier(GlasKaart(radius: 16))
                }
                // verborgen als de site zelf het toetsenbord gebruikt
                if stand.aan && (open || !toetsenbord) { knop }
            }
            .padding(.trailing, 14)
            .padding(.bottom, open ? 10 : Maat.balkHoogte + Maat.balkOnder + 10)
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
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(open ? "Sluiten" : "Data invoeren")
        }
        .frame(maxWidth: open ? .infinity : 56)
        .frame(height: 56)
        .modifier(GlasKaart(radius: 18))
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
