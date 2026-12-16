import SwiftUI

struct RootView: View {
    @AppStorage("serverAdres") private var opgeslagen = ""
    @State private var bewerken = false
    @State private var fout: String?
    @State private var versie = 0

    private let achtergrond = Color(red: 8 / 255, green: 7 / 255, blue: 11 / 255)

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
                .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                .foregroundStyle(Color.white)
            Button("Verbinden") {
                opslaan(tekst.trimmingCharacters(in: .whitespacesAndNewlines))
            }
            .buttonStyle(.borderedProminent)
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
                    .buttonStyle(.borderedProminent)
                Button("Adres wijzigen", action: wijzig)
                    .foregroundStyle(Color.white.opacity(0.8))
            }
            .padding(28)
        }
    }
}
