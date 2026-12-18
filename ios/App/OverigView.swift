import SwiftUI

struct FasesScherm: View {
    @Environment(AppStaat.self) private var staat
    @Environment(\.dismiss) private var dismiss
    @State private var data: FasesAntwoord?
    @State private var fase = "basis"
    @State private var van = Date()
    @State private var tot = Calendar.current.date(byAdding: .day, value: 27, to: Date()) ?? Date()
    @State private var fout: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let fout { Text(fout).foregroundStyle(.red).font(.footnote) }
                    ForEach(data?.perioden ?? []) { p in
                        HStack {
                            Circle().fill(KlimTint.fase(p.fase)).frame(width: 12, height: 12)
                            VStack(alignment: .leading) {
                                Text(p.naam).font(.headline)
                                Text("\(p.van) – \(p.tot)").font(.caption).foregroundStyle(KlimTint.muted)
                            }
                            Spacer()
                            if p.nu { Text("nu").font(.caption).foregroundStyle(KlimTint.accent) }
                            Button {
                                Task { await weg(p) }
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.glass)
                        }
                        .padding(12)
                        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    Text("Nieuwe fase").font(.headline).padding(.top, 8)
                    Picker("Fase", selection: $fase) {
                        ForEach(staat.ik?.fasen ?? [], id: \.id) { f in
                            Text(f.naam).tag(f.id)
                        }
                    }
                    .pickerStyle(.menu)
                    DatePicker("Van", selection: $van, displayedComponents: .date)
                    DatePicker("Tot", selection: $tot, displayedComponents: .date)
                    Button("Fase zetten") { Task { await nieuw() } }
                        .buttonStyle(.glassProminent)
                }
                .padding(16)
            }
            .background(KlimAchtergrond())
            .navigationTitle("Fases")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("‹ Agenda") { dismiss() }.buttonStyle(.glass)
                }
            }
        }
        .task { await laad() }
    }

    private func iso(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.timeZone = TimeZone(identifier: "Europe/Amsterdam")
        return f.string(from: date)
    }

    private func laad() async {
        data = try? await staat.api?.fases()
    }

    private func nieuw() async {
        do {
            data = try await staat.api?.zetFase(["actie": "nieuw", "van": iso(van), "tot": iso(tot), "fase": fase])
            fout = nil
        } catch { fout = error.localizedDescription }
    }

    private func weg(_ p: FasePeriode) async {
        data = try? await staat.api?.zetFase(["actie": "weg", "van": p.van, "tot": p.tot])
    }
}

struct CoachScherm: View {
    @Environment(AppStaat.self) private var staat
    @Environment(\.dismiss) private var dismiss
    @State private var berichten: [(ik: Bool, tekst: String)] = []
    @State private var vraag = ""
    @State private var bezig = false
    @State private var fout: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        if berichten.isEmpty {
                            Text("Vraag de coach om een schema of een workout. Het antwoord komt van je eigen server.")
                                .foregroundStyle(KlimTint.muted)
                                .padding(.top, 24)
                        }
                        ForEach(Array(berichten.enumerated()), id: \.offset) { _, bericht in
                            Text(bericht.tekst)
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: bericht.ik ? .trailing : .leading)
                                .glassEffect(bericht.ik ? .regular.tint(KlimTint.accent) : .regular,
                                             in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }
                        if let fout { Text(fout).foregroundStyle(.red).font(.footnote) }
                    }
                    .padding(16)
                }
                HStack(spacing: 8) {
                    TextField("Vraag", text: $vraag, axis: .vertical)
                        .lineLimit(1...4)
                        .padding(12)
                        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    Button {
                        Task { await stuur() }
                    } label: {
                        Image(systemName: "arrow.up").frame(width: 44, height: 44)
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(bezig || vraag.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .padding(12)
            }
            .background(KlimAchtergrond())
            .navigationTitle("AI-coach")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("‹ Agenda") { dismiss() }.buttonStyle(.glass)
                }
            }
        }
    }

    private func stuur() async {
        let tekst = vraag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !tekst.isEmpty, let api = staat.api else { return }
        vraag = ""
        berichten.append((true, tekst))
        bezig = true
        defer { bezig = false }
        let geschiedenis = berichten.dropLast().suffix(6).map { ["role": $0.ik ? "user" : "assistant", "content": $0.tekst] }
        do {
            let antwoord = try await api.coach(vraag: tekst, gesprek: geschiedenis)
            var regel = antwoord.antwoord
            if let acties = antwoord.acties, !acties.isEmpty {
                regel += "\n\n" + acties.map(\.tekst).joined(separator: "\n")
            }
            berichten.append((false, regel))
            fout = nil
        } catch {
            fout = error.localizedDescription
        }
    }
}

struct AccountScherm: View {
    @Environment(AppStaat.self) private var staat
    @Environment(\.dismiss) private var dismiss
    @State private var huidig = ""
    @State private var nieuw = ""
    @State private var melding: String?
    @State private var bezig = false
    @State private var koppeling: Koppelingen?
    @State private var exportBestand: URL?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(staat.ik?.naam ?? "").font(.title.bold())
                    HStack {
                        Image(systemName: "link")
                        VStack(alignment: .leading, spacing: 2) {
                            Text(staat.ik?.boardsesh == true ? "Boardsesh gekoppeld" : "Boardsesh niet gekoppeld")
                            if let koppeling {
                                Text("\(koppeling.aantal) beklimmingen\(koppeling.laatst.map { " · \($0)" } ?? "")")
                                    .font(.caption).foregroundStyle(KlimTint.muted)
                            }
                        }
                        Spacer()
                    }
                    .padding(14)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    if staat.ik?.boardsesh == true {
                        Button("Nu synchroniseren") { Task { await sync() } }
                            .buttonStyle(.glass)
                    } else {
                        Text("Koppel Boardsesh eenmalig op de website. Daarna haalt de app de beklimmingen via de server op.")
                            .font(.footnote).foregroundStyle(KlimTint.muted)
                    }
                    Text("Wachtwoord").font(.headline).padding(.top, 8)
                    SecureField("Huidig wachtwoord", text: $huidig)
                        .padding(12)
                        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    SecureField("Nieuw wachtwoord", text: $nieuw)
                        .padding(12)
                        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    Button("Wachtwoord bewaren") { Task { await wachtwoord() } }
                        .buttonStyle(.glassProminent)
                        .disabled(bezig)
                    Button("Dagboek exporteren") { Task { await exporteer() } }
                        .buttonStyle(.glass)
                    if let exportBestand {
                        ShareLink(item: exportBestand) {
                            Label("Deel klimdagboek.json", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(.glassProminent)
                    }
                    if let melding { Text(melding).font(.footnote).foregroundStyle(KlimTint.muted) }
                    Button("Uitloggen", role: .destructive) { Task { await staat.uitloggen() } }
                        .buttonStyle(.glass)
                }
                .padding(16)
            }
            .background(KlimAchtergrond())
            .navigationTitle("Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("‹ Agenda") { dismiss() }.buttonStyle(.glass)
                }
            }
        }
        .task {
            await staat.verversIk()
            koppeling = try? await staat.api?.koppelingen()
        }
    }

    private func sync() async {
        bezig = true
        defer { bezig = false }
        do {
            try await staat.api?.syncBoardsesh()
            melding = "Boardsesh is bijgewerkt."
        } catch { melding = error.localizedDescription }
    }

    private func wachtwoord() async {
        guard let api = staat.api else { return }
        bezig = true
        defer { bezig = false }
        do {
            let token = try await api.wachtwoord(huidig: huidig, nieuw: nieuw)
            staat.token = token
            Kluis.bewaar(token)
            huidig = ""
            nieuw = ""
            melding = "Wachtwoord aangepast."
        } catch { melding = error.localizedDescription }
    }

    private func exporteer() async {
        bezig = true
        defer { bezig = false }
        do {
            guard let data = try await staat.api?.exporteer() else { return }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("klimdagboek.json")
            try data.write(to: url, options: .atomic)
            exportBestand = url
            melding = "Export klaar. Je kunt het bestand delen."
        } catch { melding = error.localizedDescription }
    }
}
