import SwiftUI
import UIKit

@main
struct KlimdagboekApp: App {
    @State private var staat = AppStaat()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(staat)
                .tint(KlimTint.accent)
                .preferredColorScheme(.dark)
        }
    }
}

enum KlimTint {
    static var accent: Color {
        switch UserDefaults.standard.string(forKey: "accent") {
        case "blauw": return Color(red: 0.184, green: 0.482, blue: 1)
        case "oranje": return Color(red: 0.910, green: 0.455, blue: 0.247)
        case "groen": return Color(red: 0.125, green: 0.651, blue: 0.416)
        default: return Color(red: 0.545, green: 0.361, blue: 0.965)
        }
    }
    static let achtergrond = Color(red: 8 / 255, green: 7 / 255, blue: 11 / 255)
    static let tekst = Color(red: 0.949, green: 0.941, blue: 0.969)
    static let muted = Color(red: 0.604, green: 0.588, blue: 0.659)
    static let kaart = Color.white.opacity(0.08)

    static func hitte(_ level: Int) -> Color {
        if UserDefaults.standard.string(forKey: "agenda") == "paars" {
            let rij: [UInt32] = [0, 0xeadcff, 0xd6bcfa, 0xbf98f7, 0xa874f3, 0x9150ea, 0x7a34d3, 0x5f22ab, 0x431680]
            guard level >= 1, level < rij.count else { return Color.white.opacity(0.08) }
            let h = rij[level]
            return Color(red: Double((h >> 16) & 255) / 255, green: Double((h >> 8) & 255) / 255, blue: Double(h & 255) / 255)
        }
        switch level {
        case 1: return Color(red: 1, green: 0.906, blue: 0.400)
        case 2: return Color(red: 1, green: 0.788, blue: 0.235)
        case 3: return Color(red: 1, green: 0.651, blue: 0.169)
        case 4: return Color(red: 0.984, green: 0.514, blue: 0.125)
        case 5: return Color(red: 0.933, green: 0.353, blue: 0.110)
        case 6: return Color(red: 0.827, green: 0.204, blue: 0.106)
        case 7: return Color(red: 0.663, green: 0.114, blue: 0.114)
        case 8: return Color(red: 0.431, green: 0.059, blue: 0.086)
        default: return Color.white.opacity(0.08)
        }
    }

    static func fase(_ id: String?) -> Color {
        switch id {
        case "basis": return Color(red: 0.302, green: 0.639, blue: 1)
        case "kracht": return Color(red: 0.698, green: 0.486, blue: 1)
        case "volume": return Color(red: 1, green: 0.635, blue: 0.227)
        case "piek": return Color(red: 1, green: 0.365, blue: 0.451)
        case "herstel": return Color(red: 0.310, green: 0.839, blue: 0.541)
        default: return .clear
        }
    }
}

/// Zelfde achtergrond als de website: bijna zwart met een zachte paarse gloed.
struct KlimAchtergrond: View {
    var body: some View {
        ZStack {
            KlimTint.achtergrond
            RadialGradient(colors: [KlimTint.accent.opacity(0.28), .clear], center: .topTrailing, startRadius: 0, endRadius: 440)
            RadialGradient(colors: [KlimTint.accent.opacity(0.16), .clear], center: .leading, startRadius: 0, endRadius: 360)
        }
        .ignoresSafeArea()
    }
}

/// Kaart zoals op de website: afgerond, doorzichtig, met een dunne rand.
struct KlimKaart: ViewModifier {
    var radius: CGFloat = 28
    func body(content: Content) -> some View {
        content
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Color.white.opacity(0.13), lineWidth: 1))
    }
}

@MainActor
@Observable
final class AppStaat {
    var serverTekst = UserDefaults.standard.string(forKey: "server") ?? "https://klimdagboek.nblocks.nl"
    var token: String? = Kluis.lees()
    var ik: Ik?
    var avatar: UIImage?
    var fout: String?
    var bezig = false
    var sessieStart: Date?
    var sessieId: Int?
    var sessieBlokken: [String: Int] = [:]
    var laatstBlok: Date?

    var api: API? {
        guard let url = Adres.url(van: serverTekst) else { return nil }
        return API(basis: url, token: token)
    }

    var ingelogd: Bool { token != nil && Adres.url(van: serverTekst) != nil }

    func verbinden(naam: String, wachtwoord: String) async {
        guard let api else {
            fout = "Vul een geldig serveradres in."
            return
        }
        bezig = true
        fout = nil
        defer { bezig = false }
        do {
            try await api.status()
            let nieuw = try await api.login(naam: naam, wachtwoord: wachtwoord)
            token = nieuw
            Kluis.bewaar(nieuw)
            UserDefaults.standard.set(serverTekst, forKey: "server")
            ik = try await api.ik()
        } catch {
            fout = error.localizedDescription
        }
    }

    func verversIk() async {
        guard let api, token != nil else { return }
        ik = try? await api.ik()
        await laadAvatar()
    }

    func laadAvatar() async {
        guard let api, token != nil, ik?.avatar == true else { avatar = nil; return }
        if let data = try? await api.avatar(), let beeld = UIImage(data: data) { avatar = beeld } else { avatar = nil }
    }

    func uitloggen() async {
        await api?.uitloggen()
        token = nil
        ik = nil
        Kluis.wis()
        sessieStart = nil
        sessieId = nil
    }

    func startSessie() async {
        guard let api else { return }
        let start = Date()
        do {
            let id = try await api.sessie(start: Int(start.timeIntervalSince1970 * 1000), id: nil)
            sessieStart = start
            sessieId = id
            sessieBlokken = [:]
            laatstBlok = start
            SessieLive.start(om: start)
        } catch {
            fout = error.localizedDescription
        }
    }

    func tikSessie() async {
        guard let api, let start = sessieStart, let id = sessieId else { return }
        _ = try? await api.sessie(start: Int(start.timeIntervalSince1970 * 1000), id: id)
    }

    func annuleerSessie() async {
        if let api, let id = sessieId { try? await api.sessieWeg(id) }
        sessieStart = nil
        sessieId = nil
        sessieBlokken = [:]
        SessieLive.stop()
    }

    /// De timer stopt en de Live Activity verdwijnt; de concept-training blijft voor de vragenlijst.
    func pakVoorVragen() -> VragenContext? {
        guard let start = sessieStart else { return nil }
        let ctx = VragenContext(start: start, eind: Date(), blokken: sessieBlokken, concept: sessieId)
        sessieStart = nil
        sessieId = nil
        sessieBlokken = [:]
        laatstBlok = nil
        SessieLive.stop()
        return ctx
    }

    func duwLive() {
        guard sessieStart != nil else { return }
        let namen = Dictionary(uniqueKeysWithValues: (ik?.blokken ?? []).map { ($0.id, $0.naam) })
        SessieLive.werkBij(sessieBlokken, namen: namen)
    }

    func vink(_ key: String) {
        guard let start = sessieStart else { return }
        let nu = Date()
        let vanaf = laatstBlok ?? start
        let minuten = max(1, Int(nu.timeIntervalSince(vanaf) / 60))
        sessieBlokken[key, default: 0] += minuten
        laatstBlok = nu
        duwLive()
    }
}

struct VragenContext: Identifiable {
    let id = UUID()
    var start: Date
    var eind: Date
    var blokken: [String: Int]
    var concept: Int?
}

struct RootView: View {
    @Environment(AppStaat.self) private var staat
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("accent") private var accentKey = "paars"
    @AppStorage("agenda") private var agendaKey = "vuur"

    var body: some View {
        Group {
            if staat.ingelogd {
                AgendaScherm()
            } else {
                LoginScherm()
            }
        }
        .background(KlimAchtergrond())
        .foregroundStyle(KlimTint.tekst)
        .tint(KlimTint.accent)
        .id(accentKey + agendaKey)
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { staat.duwLive() }
        }
    }
}

struct LoginScherm: View {
    @Environment(AppStaat.self) private var staat
    @State private var naam = ""
    @State private var wachtwoord = ""

    var body: some View {
        @Bindable var staat = staat
        VStack(spacing: 18) {
            Image(systemName: "figure.climbing")
                .font(.system(size: 56))
            Text("Klimdagboek")
                .font(.largeTitle.bold())
            Text("De app praat met je server, niet met de website.")
                .font(.subheadline)
                .foregroundStyle(KlimTint.muted)
                .multilineTextAlignment(.center)
            TextField("Server", text: $staat.serverTekst)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .padding(14)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            TextField("Naam", text: $naam)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(14)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            SecureField("Wachtwoord", text: $wachtwoord)
                .padding(14)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            if let fout = staat.fout {
                Text(fout).font(.footnote).foregroundStyle(.red).multilineTextAlignment(.center)
            }
            Button {
                Task { await staat.verbinden(naam: naam, wachtwoord: wachtwoord) }
            } label: {
                Text(staat.bezig ? "Verbinden…" : "Inloggen")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .disabled(staat.bezig || naam.isEmpty || wachtwoord.isEmpty)
        }
        .padding(28)
    }
}
