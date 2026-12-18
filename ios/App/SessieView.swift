import SwiftUI

struct SessieScherm: View {
    @Environment(AppStaat.self) private var staat
    @Environment(\.dismiss) private var dismiss
    var datum: String
    var nieuw: Bool = false
    var bewerkId: Int? = nil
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
    @State private var info: [String: String] = [:]
    @State private var oefeningen = ""
    @State private var boulders: [BoulderInvoer] = []
    @State private var fout: String?
    @State private var bezig = false

    var body: some View {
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
            .navigationTitle(nieuw ? "Nieuwe sessie" : "Sessie")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if nieuw {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Sluit") { dismiss() }
                    }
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
        .task { await laad() }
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
            Text("Boulders").font(.headline).padding(.top, 6)
            if let climbs = bundel?.boardsesh, !climbs.isEmpty {
                ForEach(climbs) { b in
                    BoulderKaart(graad: b.graad ?? "", naam: b.naam ?? "", status: b.status ?? "getopt",
                                 pogingen: b.pogingen, hoek: b.hoek, opmerking: b.opmerking)
                }
                BoulderLegenda()
            }
            ForEach($boulders) { $b in
                HStack(spacing: 8) {
                    TextField("graad", text: $b.graad).frame(width: 64)
                    TextField("naam", text: $b.naam)
                    Picker("Resultaat", selection: $b.status) {
                        Text("Flash").tag("flash")
                        Text("Gedaan").tag("getopt")
                        Text("Poging").tag("poging")
                    }
                    .pickerStyle(.menu)
                    Button { boulders.removeAll { $0.id == b.id } } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(KlimTint.muted)
                }
                .padding(.horizontal, 10)
                .frame(minHeight: 48)
                .background(BoulderKleur.van(b.status).opacity(0.13), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(alignment: .leading) {
                    Capsule().fill(BoulderKleur.van(b.status)).frame(width: 4).padding(.vertical, 8)
                }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            Button {
                boulders.append(BoulderInvoer())
            } label: {
                Label("Boulder toevoegen", systemImage: "plus")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.glass)
            Text("Workouts").font(.headline).padding(.top, 6)
            TextField("Eén oefening per regel", text: $oefeningen, axis: .vertical)
                .lineLimit(2...6)
                .padding(12)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            if let blokken = staat.ik?.blokken, blokken.contains(where: { (minuten[$0.id] ?? 0) > 0 }) {
                Text("Extra bij een blok").font(.headline).padding(.top, 6)
                ForEach(blokken.filter { (minuten[$0.id] ?? 0) > 0 }) { blok in
                    TextField("Extra info over \(blok.naam)", text: Binding(
                        get: { info[blok.id] ?? "" },
                        set: { info[blok.id] = $0 }
                    ), axis: .vertical)
                    .lineLimit(1...3)
                    .padding(12)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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
            if let id = bewerkId, let gekozen = dag.trainingen.first(where: { $0.id == id && $0.concept != 1 }) {
                vul(gekozen)
            } else if nieuw {
                leeg()
                // een sessie die al loopt (bijvoorbeeld gestart op de website): begin- en eindtijd overnemen
                if let id = concept, let draft = dag.trainingen.first(where: { $0.id == id }) {
                    type = draft.type
                    start = draft.start_tijd ?? start
                    eind = draft.eind_tijd ?? eind
                }
            } else if let laatste = dag.trainingen.last(where: { $0.concept != 1 }) {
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
        oefeningen = t.oefeningen ?? ""
        minuten = Dictionary(uniqueKeysWithValues: (t.blokken ?? [:]).map { ($0.key, $0.value.min ?? 0) })
        info = Dictionary(uniqueKeysWithValues: (t.blokken ?? [:]).compactMap { key, value in
            guard let tekst = value.info, !tekst.isEmpty else { return nil }
            return (key, tekst)
        })
        boulders = (t.boulders ?? []).map {
            BoulderInvoer(graad: $0.graad ?? "", naam: $0.naam ?? "", status: $0.status ?? "getopt")
        }
    }

    private func leeg() {
        gekozenId = nil
        type = staat.ik?.types.first ?? "Boulderen"
        notities = ""
        pijn = ""
        gewicht = ""
        oefeningen = ""
        boulders = []
        info = [:]
        gevoel = 0
        plezier = 0
    }

    private func bodyJSON(conceptId: Int?) -> [String: Any] {
        var blokken: [String: Any] = [:]
        for (key, value) in minuten where value > 0 {
            var blok: [String: Any] = ["min": value]
            if let extra = info[key], !extra.isEmpty { blok["info"] = extra }
            blokken[key] = blok
        }
        var body: [String: Any] = [
            "datum": datum, "type": type, "start_tijd": start, "eind_tijd": eind,
            "notities": notities, "pijn": pijn, "cafeine": cafeine,
            "eten_voor": etenVoor, "eten_na": etenNa, "supplementen": supplementen,
            "slaap_van": slaapVan, "slaap_tot": slaapTot, "blokken": blokken,
            "oefeningen": oefeningen,
            "boulders": boulders.filter { !$0.graad.isEmpty || !$0.naam.isEmpty }.map {
                ["graad": $0.graad, "naam": $0.naam, "status": $0.status]
            },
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

private struct BoulderInvoer: Identifiable {
    var id = UUID()
    var graad = ""
    var naam = ""
    var status = "getopt"
}

enum BoulderKleur {
    static func van(_ status: String) -> Color {
        switch status {
        case "flash": return Color(red: 125 / 255, green: 220 / 255, blue: 154 / 255)
        case "getopt": return Color(red: 195 / 255, green: 212 / 255, blue: 92 / 255)
        default: return Color(red: 142 / 255, green: 139 / 255, blue: 153 / 255)
        }
    }

    static func detail(status: String, pogingen: Int?, hoek: Double?, opmerking: String?) -> String {
        var delen: [String] = []
        switch status {
        case "flash": delen.append("flash")
        case "poging": delen.append("poging")
        case "getopt": delen.append("gedaan")
        default: if !status.isEmpty { delen.append(status) }
        }
        if let pogingen, pogingen > 0 { delen.append("\(pogingen)×") }
        if let hoek {
            let rond = abs(hoek - hoek.rounded()) < 0.05
            delen.append("\(rond ? String(Int(hoek.rounded())) : String(format: "%g", hoek))°")
        }
        if let opmerking, !opmerking.isEmpty { delen.append(opmerking) }
        return delen.joined(separator: " · ")
    }
}

struct BoulderKaart: View {
    var graad: String
    var naam: String
    var status: String
    var pogingen: Int? = nil
    var hoek: Double? = nil
    var opmerking: String? = nil

    var body: some View {
        let kleur = BoulderKleur.van(status)
        HStack(alignment: .center, spacing: 10) {
            Text(graad.isEmpty ? "–" : graad)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Color(red: 0.08, green: 0.07, blue: 0.10))
                .multilineTextAlignment(.center)
                .frame(minWidth: 44)
                .padding(.vertical, 4)
                .padding(.horizontal, 6)
                .background(kleur, in: Capsule())
            VStack(alignment: .leading, spacing: 2) {
                if !naam.isEmpty {
                    Text(naam).font(.system(size: 16, weight: .semibold))
                }
                let regel = BoulderKleur.detail(status: status, pogingen: pogingen, hoek: hoek, opmerking: opmerking)
                if !regel.isEmpty {
                    Text(regel).font(.system(size: 13)).foregroundStyle(KlimTint.muted)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .padding(.leading, 12)
        .padding(.trailing, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(kleur.opacity(0.13), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(alignment: .leading) {
            Capsule().fill(kleur).frame(width: 4).padding(.vertical, 10)
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct BoulderLegenda: View {
    var body: some View {
        HStack(spacing: 14) {
            stuk("flash", "flash")
            stuk("getopt", "gedaan")
            stuk("poging", "poging")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func stuk(_ status: String, _ naam: String) -> some View {
        HStack(spacing: 6) {
            Circle().fill(BoulderKleur.van(status)).frame(width: 10, height: 10)
            Text(naam).font(.system(size: 13)).foregroundStyle(KlimTint.muted)
        }
    }
}

/// Sessies van één dag. Tikken opent die sessie om te bewerken, het maakt geen nieuwe.
struct DagLijst: View {
    @Environment(AppStaat.self) private var staat
    @Environment(\.dismiss) private var dismiss
    var datum: String
    @State private var bundel: DagBundel?
    @State private var fout: String?

    private var sessies: [Training] {
        (bundel?.trainingen ?? []).filter { $0.concept != 1 }
    }

    /// Een sessie die op de website (of in de app) is gestart maar nog niet is afgerond.
    private var lopend: [Training] {
        (bundel?.trainingen ?? []).filter { $0.concept == 1 }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(lopend) { t in
                    NavigationLink {
                        SessieScherm(datum: datum, nieuw: true, blokkenVanSessie: [:], concept: t.id, naOpslaan: {})
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(t.type).font(.system(size: 18, weight: .bold))
                                Text("Niet afgerond")
                                    .font(.system(size: 12, weight: .semibold))
                                    .padding(.horizontal, 8).padding(.vertical, 3)
                                    .background(Color.orange.opacity(0.35), in: Capsule())
                                Spacer()
                                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(KlimTint.muted)
                            }
                            Text(tijdVan(t)).font(.system(size: 15)).foregroundStyle(KlimTint.muted)
                            Text("Tik om af te ronden en te bewaren.").font(.system(size: 14)).foregroundStyle(KlimTint.muted)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .modifier(KlimKaart(radius: 18))
                    }
                    .buttonStyle(.plain)
                }
                if bundel != nil, sessies.isEmpty, lopend.isEmpty {
                    Text("Geen sessies op deze dag.")
                        .foregroundStyle(KlimTint.muted)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 28)
                }
                ForEach(sessies) { t in
                    NavigationLink {
                        SessieScherm(datum: datum, bewerkId: t.id, blokkenVanSessie: [:], concept: nil, naOpslaan: {})
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(t.type).font(.system(size: 18, weight: .bold))
                                Spacer()
                                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(KlimTint.muted)
                            }
                            Text(tijdVan(t)).font(.system(size: 15)).foregroundStyle(KlimTint.muted)
                            if let notities = t.notities, !notities.isEmpty {
                                Text(notities).font(.system(size: 15)).foregroundStyle(KlimTint.muted).lineLimit(2)
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .modifier(KlimKaart(radius: 18))
                    }
                    .buttonStyle(.plain)
                }
                if let climbs = bundel?.boardsesh, !climbs.isEmpty {
                    Text("Boulders").font(.headline).padding(.top, 8)
                    ForEach(climbs) { b in
                        BoulderKaart(graad: b.graad ?? "", naam: b.naam ?? "", status: b.status ?? "getopt",
                                     pogingen: b.pogingen, hoek: b.hoek, opmerking: b.opmerking)
                    }
                    BoulderLegenda()
                }
                if let fout {
                    Text(fout).foregroundStyle(.red).font(.footnote)
                }
            }
            .padding(16)
        }
        .background(KlimAchtergrond())
        .navigationTitle(dagTitel(datum))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Sluit") { dismiss() }
            }
        }
        .task { await laad() }
        .onAppear { Task { await laad() } }
    }

    private func laad() async {
        guard let api = staat.api else { return }
        do {
            bundel = try await api.dag(datum)
            fout = nil
        } catch {
            fout = error.localizedDescription
        }
    }

    private func tijdVan(_ t: Training) -> String {
        var delen: [String] = []
        let van = t.start_tijd ?? ""
        let tot = t.eind_tijd ?? ""
        if !van.isEmpty || !tot.isEmpty { delen.append([van, tot].filter { !$0.isEmpty }.joined(separator: " – ")) }
        if let minuten = t.duur_min { delen.append("\(minuten) min") }
        return delen.isEmpty ? t.datum : delen.joined(separator: " · ")
    }

    private func dagTitel(_ iso: String) -> String {
        let inF = DateFormatter()
        inF.calendar = Calendar(identifier: .gregorian)
        inF.timeZone = TimeZone(identifier: "Europe/Amsterdam")
        inF.dateFormat = "yyyy-MM-dd"
        guard let datum = inF.date(from: iso) else { return iso }
        let uit = DateFormatter()
        uit.locale = Locale(identifier: "nl_NL")
        uit.timeZone = inF.timeZone
        uit.setLocalizedDateFormatFromTemplate("EEEEdMMMM")
        return uit.string(from: datum)
    }
}
