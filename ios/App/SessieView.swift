import SwiftUI

struct SessieScherm: View {
    @Environment(AppStaat.self) private var staat
    @Environment(\.dismiss) private var dismiss
    var datum: String
    var nieuw: Bool = false
    var blokkenVanSessie: [String: Int]
    var concept: Int?
    var naOpslaan: () -> Void

    @State private var bundel: DagBundel?
    @State private var gekozenId: Int?
    @State private var stap = 1
    @State private var type = "Boulderen"
    @State private var start = ""
    @State private var eind = ""
    @State private var notities = ""
    @State private var pijn = ""
    @State private var gewicht = ""
    @State private var cafeine = ""
    @State private var etenVoor = ""
    @State private var etenNa = ""
    @State private var supplementen = ""
    @State private var slaapVan = ""
    @State private var slaapTot = ""
    @State private var gevoel = 0.0
    @State private var plezier = 0.0
    @State private var minuten: [String: Int] = [:]
    @State private var fout: String?
    @State private var bezig = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Onderdeel", selection: $stap) {
                    Text("Sessie").tag(1)
                    Text("Conditie").tag(2)
                    Text("Gevoel").tag(3)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 8)

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if stap == 1 { sessie }
                        if stap == 2 { conditie }
                        if stap == 3 { gevoelBlok }
                        if let fout {
                            Text(fout).foregroundStyle(.red).font(.footnote)
                        }
                    }
                    .padding(16)
                }
                GlassEffectContainer(spacing: 12) {
                    HStack(spacing: 12) {
                        if stap > 1 {
                            Button("Terug") { stap -= 1 }
                                .buttonStyle(.glass)
                        }
                        Button(stap == 3 ? "Bewaar sessie" : "Volgende") {
                            if stap < 3 { stap += 1 } else { Task { await bewaar() } }
                        }
                        .buttonStyle(.glassProminent)
                        .disabled(bezig)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
            .background(KlimAchtergrond())
            .navigationTitle(gekozenId == nil ? "Nieuwe sessie" : "Sessie")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("‹ Agenda") { dismiss() }.buttonStyle(.glass)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Bewaar") { Task { await bewaar() } }.buttonStyle(.glassProminent).disabled(bezig)
                }
                if gekozenId != nil {
                    ToolbarItem(placement: .bottomBar) {
                        Button("Verwijder", role: .destructive) { Task { await verwijder() } }
                            .buttonStyle(.glass)
                    }
                }
            }
        }
        .task { await laad() }
        .presentationDetents([.large])
    }

    private var sessie: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let trainingen = bundel?.trainingen.filter({ $0.concept != 1 }), !trainingen.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(trainingen) { t in
                            Button(t.type) { vul(t) }
                                .buttonStyle(.glass)
                                .tint(gekozenId == t.id ? KlimTint.accent : nil)
                        }
                        Button("Nieuw") { leeg() }.buttonStyle(.glass)
                    }
                }
            }
            veld("Type") {
                Picker("Type", selection: $type) {
                    ForEach(staat.ik?.types ?? ["Boulderen"], id: \.self, content: Text.init)
                }
                .pickerStyle(.menu)
            }
            veld("Start") { TextField("18:00", text: $start).multilineTextAlignment(.trailing) }
            veld("Einde") { TextField("20:00", text: $eind).multilineTextAlignment(.trailing) }
            if let blokken = staat.ik?.blokken {
                Text("Urenverdeling").font(.headline).padding(.top, 6)
                ForEach(blokken) { blok in
                    VStack(alignment: .leading) {
                        HStack {
                            Text(blok.naam)
                            Spacer()
                            Text("\(minuten[blok.id] ?? 0) min").foregroundStyle(KlimTint.muted).monospacedDigit()
                        }
                        Slider(value: Binding(
                            get: { Double(minuten[blok.id] ?? 0) },
                            set: { minuten[blok.id] = Int($0) }
                        ), in: 0...180, step: 5)
                    }
                }
            }
            if let climbs = bundel?.boardsesh, !climbs.isEmpty {
                Text("Boardsesh").font(.headline)
                ForEach(climbs) { b in
                    HStack {
                        Text(b.graad ?? "?").bold()
                        Text(b.naam ?? "").foregroundStyle(KlimTint.muted)
                        Spacer()
                        Text(b.status ?? "").font(.caption)
                    }
                }
            }
        }
    }

    private var conditie: some View {
        VStack(spacing: 12) {
            veld("Slapen van") { TextField("23:00", text: $slaapVan).multilineTextAlignment(.trailing) }
            veld("Wakker") { TextField("07:00", text: $slaapTot).multilineTextAlignment(.trailing) }
            tekst("Cafeïne", $cafeine)
            tekst("Gegeten ervoor", $etenVoor)
            tekst("Gegeten erna", $etenNa)
            tekst("Supplementen", $supplementen)
            veld("Pijn") { TextField("geen", text: $pijn).multilineTextAlignment(.trailing) }
            veld("Gewicht") { TextField("kg", text: $gewicht).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
        }
    }

    private var gevoelBlok: some View {
        VStack(alignment: .leading, spacing: 16) {
            sterren("Hoe sterk voelde je je?", waarde: $gevoel)
            sterren("Hoe leuk was de sessie?", waarde: $plezier)
            Text("Notities").font(.headline)
            TextField("Beschrijf je sessie", text: $notities, axis: .vertical)
                .lineLimit(4...8)
                .padding(12)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private func veld<Inhoud: View>(_ titel: String, @ViewBuilder inhoud: () -> Inhoud) -> some View {
        HStack {
            Text(titel)
            Spacer()
            inhoud()
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 48)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func tekst(_ titel: String, _ tekst: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(titel).font(.subheadline).foregroundStyle(KlimTint.muted)
            TextField(titel, text: tekst, axis: .vertical)
                .lineLimit(2...4)
        }
        .padding(12)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func sterren(_ titel: String, waarde: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(titel)
            HStack {
                ForEach([1.0, 2.0, 3.0, 4.0, 5.0], id: \.self) { n in
                    Button {
                        waarde.wrappedValue = waarde.wrappedValue == n ? n - 0.5 : n
                    } label: {
                        Image(systemName: waarde.wrappedValue >= n ? "star.fill" : (waarde.wrappedValue >= n - 0.5 ? "star.leadinghalf.filled" : "star"))
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.glass)
                }
            }
        }
    }

    private func laad() async {
        guard let api = staat.api else { return }
        do {
            let dag = try await api.dag(datum)
            bundel = dag
            if !nieuw, let laatste = dag.trainingen.last(where: { $0.concept != 1 }) {
                vul(laatste)
            } else {
                leeg()
            }
            if minuten.isEmpty {
                for (key, value) in blokkenVanSessie where value > 0 { minuten[key] = value }
            }
            if start.isEmpty, let begin = staat.sessieStart {
                let f = DateFormatter()
                f.dateFormat = "HH:mm"
                start = f.string(from: begin)
                eind = f.string(from: Date())
            }
        } catch {
            fout = error.localizedDescription
        }
    }

    private func vul(_ t: Training) {
        gekozenId = t.concept == 1 ? nil : t.id
        type = t.type
        start = t.start_tijd ?? start
        eind = t.eind_tijd ?? eind
        notities = t.notities ?? ""
        pijn = t.pijn ?? ""
        gewicht = t.gewicht.map { String($0) } ?? ""
        cafeine = t.cafeine ?? ""
        etenVoor = t.eten_voor ?? ""
        etenNa = t.eten_na ?? ""
        supplementen = t.supplementen ?? ""
        slaapVan = t.slaap_van ?? ""
        slaapTot = t.slaap_tot ?? ""
        gevoel = t.gevoel ?? 0
        plezier = t.plezier ?? 0
        minuten = Dictionary(uniqueKeysWithValues: (t.blokken ?? [:]).map { ($0.key, $0.value.min ?? 0) })
    }

    private func leeg() {
        gekozenId = nil
        type = staat.ik?.types.first ?? "Boulderen"
        notities = ""
        pijn = ""
        gewicht = ""
        gevoel = 0
        plezier = 0
    }

    private func bodyJSON(conceptId: Int?) -> [String: Any] {
        var blokken: [String: Any] = [:]
        for (key, value) in minuten where value > 0 {
            blokken[key] = ["min": value]
        }
        var body: [String: Any] = [
            "datum": datum, "type": type, "start_tijd": start, "eind_tijd": eind,
            "notities": notities, "pijn": pijn, "cafeine": cafeine,
            "eten_voor": etenVoor, "eten_na": etenNa, "supplementen": supplementen,
            "slaap_van": slaapVan, "slaap_tot": slaapTot, "blokken": blokken,
        ]
        if gevoel > 0 { body["gevoel"] = gevoel }
        if plezier > 0 { body["plezier"] = plezier }
        if !gewicht.isEmpty { body["gewicht"] = gewicht.replacingOccurrences(of: ",", with: ".") }
        if let conceptId { body["concept"] = conceptId }
        return body
    }

    private func bewaar() async {
        guard let api = staat.api else { return }
        bezig = true
        defer { bezig = false }
        let conceptId = (gekozenId == nil) ? concept : nil
        do {
            _ = try await api.bewaar(bodyJSON(conceptId: conceptId), id: gekozenId)
            if conceptId != nil { naOpslaan() }
            dismiss()
        } catch {
            fout = error.localizedDescription
        }
    }

    private func verwijder() async {
        guard let api = staat.api, let id = gekozenId else { return }
        do {
            try await api.verwijder(id)
            dismiss()
        } catch {
            fout = error.localizedDescription
        }
    }
}
