import PhotosUI
import SwiftUI

struct InstellingenScherm: View {
    @Environment(AppStaat.self) private var staat
    @Environment(\.dismiss) private var dismiss
    @AppStorage("accent") private var accent = "paars"
    @AppStorage("agenda") private var agenda = "vuur"
    @State private var keuze: PhotosPickerItem?
    @State private var melding: String?
    @State private var faseNamen: [String: String] = [:]
    @State private var uitloggenVragen = false

    private let accenten: [(String, String, Color)] = [
        ("paars", "Paars", Color(red: 0.545, green: 0.361, blue: 0.965)),
        ("blauw", "Blauw", Color(red: 0.184, green: 0.482, blue: 1)),
        ("oranje", "Oranje", Color(red: 0.910, green: 0.455, blue: 0.247)),
        ("groen", "Groen", Color(red: 0.125, green: 0.651, blue: 0.416)),
    ]

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("Instellingen").font(.system(size: 24, weight: .bold))
                HStack {
                    Button("‹ Agenda") { dismiss() }.buttonStyle(.glass)
                    Spacer()
                }
            }
            .padding(16)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    kop("Profielfoto")
                    HStack(spacing: 14) {
                        Group {
                            if let foto = staat.avatar {
                                Image(uiImage: foto).resizable().scaledToFill()
                            } else {
                                Image(systemName: "person.crop.circle.fill").font(.system(size: 54)).foregroundStyle(KlimTint.muted)
                            }
                        }
                        .frame(width: 76, height: 76).clipShape(Circle())
                        PhotosPicker(selection: $keuze, matching: .images) { Text("Kies foto") }
                            .buttonStyle(.glass)
                        if staat.avatar != nil {
                            Button("Wissen", role: .destructive) { Task { await staat.api?.wisAvatar(); await staat.verversIk() } }
                                .buttonStyle(.glass)
                        }
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading).modifier(KlimKaart())

                    kop("Kleur")
                    HStack(spacing: 12) {
                        ForEach(accenten, id: \.0) { id, naam, kleur in
                            Button { accent = id } label: {
                                VStack(spacing: 6) {
                                    Circle().fill(kleur).frame(width: 40, height: 40)
                                        .overlay(Circle().strokeBorder(Color.white, lineWidth: accent == id ? 3 : 0))
                                    Text(naam).font(.footnote).foregroundStyle(accent == id ? KlimTint.tekst : KlimTint.muted)
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(14).modifier(KlimKaart())

                    kop("Agenda")
                    HStack(spacing: 12) {
                        ForEach([("vuur", "Geel-rood"), ("paars", "Paars")], id: \.0) { id, naam in
                            Button { agenda = id } label: {
                                Text(naam).font(.system(size: 18, weight: .semibold))
                                    .foregroundStyle(agenda == id ? Color.white : KlimTint.muted)
                                    .frame(maxWidth: .infinity, minHeight: 46)
                                    .background { if agenda == id { Capsule().fill(KlimTint.accent) } }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(4).background(Color.white.opacity(0.05), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.13), lineWidth: 1))

                    kop("Account")
                    Text(staat.ik?.naam ?? "").font(.system(size: 18)).foregroundStyle(KlimTint.muted)

                    kop("Namen van de fases")
                    ForEach(staat.ik?.fasen ?? []) { fase in
                        HStack {
                            Circle().fill(KlimTint.fase(fase.id)).frame(width: 12, height: 12)
                            TextField(fase.naam, text: Binding(
                                get: { faseNamen[fase.id] ?? fase.naam },
                                set: { faseNamen[fase.id] = $0 }
                            ))
                        }
                        .padding(.horizontal, 14)
                        .frame(minHeight: 48)
                        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    Button("Namen bewaren") { Task { await bewaarNamen() } }
                        .buttonStyle(.glass)

                    if let melding { Text(melding).font(.footnote).foregroundStyle(.red) }

                    kop("Uitloggen")
                    Button("Uitloggen", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                        uitloggenVragen = true
                    }
                    .buttonStyle(.glass)
                }
                .padding(16)
            }
        }
        .background(KlimAchtergrond())
        .confirmationDialog("Uitloggen?", isPresented: $uitloggenVragen, titleVisibility: .visible) {
            Button("Uitloggen", role: .destructive) { Task { await staat.uitloggen() } }
            Button("Annuleer", role: .cancel) {}
        }
        .onChange(of: keuze) { _, item in
            guard let item else { return }
            Task { await upload(item) }
        }
    }

    private func kop(_ tekst: String) -> some View {
        Text(tekst).font(.system(size: 20, weight: .bold)).padding(.horizontal, 4)
    }

    private func upload(_ item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self), let beeld = UIImage(data: data) else {
            melding = "Die foto kon niet gelezen worden."
            return
        }
        let zijde: CGFloat = 512
        let schaal = max(zijde / beeld.size.width, zijde / beeld.size.height, 0.01)
        let formaat = CGSize(width: beeld.size.width * schaal, height: beeld.size.height * schaal)
        let klein = UIGraphicsImageRenderer(size: formaat).image { _ in beeld.draw(in: CGRect(origin: .zero, size: formaat)) }
        guard let jpeg = klein.jpegData(compressionQuality: 0.9) else { return }
        do {
            try await staat.api?.zetAvatar(jpeg)
            melding = nil
            await staat.verversIk()
        } catch { melding = error.localizedDescription }
    }

    private func bewaarNamen() async {
        var namen: [String: String] = [:]
        for fase in staat.ik?.fasen ?? [] {
            namen[fase.id] = faseNamen[fase.id] ?? fase.naam
        }
        do {
            try await staat.api?.faseNamen(namen)
            await staat.verversIk()
            melding = "Namen bewaard."
        } catch { melding = error.localizedDescription }
    }
}
