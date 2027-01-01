import SwiftUI

struct RootView: View {
    @AppStorage("serverAdres") private var opgeslagen = ""
    @State private var bewerken = false
    @State private var fout: String?
    @State private var versie = 0

    @ObservedObject private var data = DataStand.shared

    private var donker: Bool { data.donker || bewerken }
    private var achtergrond: Color { donker ? .black : Color(red: 211 / 255, green: 218 / 255, blue: 198 / 255) }

    private var invoer: String {
        opgeslagen.isEmpty ? Config.standaardAdres : opgeslagen
    }

    var body: some View {
        ZStack {
            achtergrond.ignoresSafeArea()
            if let adres = Config.url(from: invoer), !bewerken {
                WebView(url: adres, fout: $fout)
                    .id(versie)
                    .ignoresSafeArea()
                GlasPopup()
                GlasBalk()
                    .ignoresSafeArea(.keyboard)
                DataKnop()
                if let tekst = fout {
                    FoutScherm(
                        tekst: tekst,
                        opnieuw: {
                            fout = nil
                            versie += 1
                        },
                        wijzig: {
                            fout = nil
                            bewerken = true
                        }
                    )
                }
            } else {
                AdresScherm(start: invoer) { nieuw in
                    opgeslagen = nieuw
                    bewerken = false
                    fout = nil
                    versie += 1
                }
            }
        }
        .preferredColorScheme(donker ? .dark : .light)
    }
}

struct AdresScherm: View {
    @State private var tekst: String
    let opslaan: (String) -> Void

    init(start: String, opslaan: @escaping (String) -> Void) {
        _tekst = State(initialValue: start)
        self.opslaan = opslaan
    }

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "figure.climbing")
                .font(.system(size: 54))
                .foregroundStyle(Color.white)
            Text("Klimdagboek")
                .font(.largeTitle.bold())
                .foregroundStyle(Color.white)
            Text("Vul het adres van je website in.")
                .foregroundStyle(Color.white.opacity(0.7))
            TextField("klimdagboek.example.nl", text: $tekst)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .padding(14)
                .modifier(GlasVeld())
                .foregroundStyle(Color.white)
            Button("Verbinden") {
                opslaan(tekst.trimmingCharacters(in: .whitespacesAndNewlines))
            }
            .modifier(GlasKnop())
            .disabled(Config.url(from: tekst) == nil)
        }
        .padding(28)
    }
}

struct FoutScherm: View {
    let tekst: String
    let opnieuw: () -> Void
    let wijzig: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.88).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "wifi.exclamationmark")
                    .font(.system(size: 44))
                    .foregroundStyle(Color.white)
                Text("De website laadt niet")
                    .font(.title2.bold())
                    .foregroundStyle(Color.white)
                Text(tekst)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.white.opacity(0.7))
                Button("Opnieuw proberen", action: opnieuw)
                    .modifier(GlasKnop())
                Button("Adres wijzigen", action: wijzig)
                    .foregroundStyle(Color.white.opacity(0.8))
            }
            .padding(28)
        }
    }
}

// Liquid Glass (iOS 26) voor de eigen schermen van de app. Zonder iOS 26, of als de app met een oudere Xcode
// wordt gebouwd, valt alles terug op de gewone stijl. De website zelf heeft zijn glas in static/glas.css.
struct GlasKnop: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            content.buttonStyle(.glassProminent)
        } else {
            content.buttonStyle(.borderedProminent)
        }
        #else
        content.buttonStyle(.borderedProminent)
        #endif
    }
}

struct GlasVeld: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            content.padding(2).glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16))
        } else {
            content.background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
        }
        #else
        content.background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
        #endif
    }
}
