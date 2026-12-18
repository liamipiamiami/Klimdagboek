import SwiftUI

/// Dezelfde vragen als de website, één per scherm, zodra je een sessie stopt.
struct VragenlijstScherm: View {
    @Environment(AppStaat.self) private var staat
    @Environment(\.dismiss) private var dismiss
    var context: VragenContext

    @State private var stap = 0
    @State private var type = ""
    @State private var minuten: [String: Int] = [:]
    @State private var info: [String: String] = [:]
    @State private var boulders: [VraagBoulder] = []
    @State private var nieuweBoulder = false
    @State private var boulderGraad = ""
    @State private var boulderNaam = ""
    @State private var boulderStatus = "getopt"
    @State private var werk: [VraagWerk] = []
    @State private var routine: String?
    @State private var nieuwWerk = false
    @State private var werkNaam = ""
    @State private var werkModus = "reps"
    @State private var werkSets = 3
    @State private var werkDoel = 8
    @State private var werkKg = ""
    @State private var slaapVan = ""
    @State private var slaapTot = ""
    @State private var cafeine = ""
    @State private var etenVoor = ""
    @State private var etenNa = ""
    @State private var supplementen = ""
    @State private var pijn = ""
    @State private var gewicht = ""
    @State private var gevoel = 0.0
    @State private var plezier = 0.0
    @State private var notities = ""
    @State private var fout: String?
    @State private var bezig = false
    @State private var stoppen = false
    @State private var geladen = false

    private var stappen: [String] {
        ["Wat voor sessie was het?", "Hoe heb je je tijd verdeeld?", "Klopt deze lijst met boulders?",
         "Klopt deze lijst met workouts?", "Hoe heb je afgelopen nacht geslapen?", "Wat at en dronk je rond de sessie?",
         "Heb je ergens pijn?", "Hoeveel weeg je vandaag?", "Hoe sterk voelde je je?", "Hoe leuk was de sessie?",
         "Wil je nog iets noteren?"]
    }

    private var minutenSessie: Int { max(1, Int(context.eind.timeIntervalSince(context.start) / 60)) }
    private var laatste: Bool { stap >= stappen.count - 1 }
    private var blokken: [BlokSoort] { staat.ik?.blokken ?? [] }
    private var types: [String] { staat.ik?.types ?? ["Boulderen", "Lead", "Toprope", "Kracht", "Anders"] }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Stop") { stoppen = true }
                    .font(.system(size: 17, weight: .semibold))
                Spacer()
                Text("\(stap + 1)/\(stappen.count)")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(KlimTint.muted)
                Spacer()
                Color.clear.frame(width: 44, height: 1)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            GeometryReader { geo in
                Capsule().fill(Color.white.opacity(0.08))
                    .overlay(alignment: .leading) {
                        Capsule().fill(KlimTint.accent).frame(width: geo.size.width * CGFloat(stap + 1) / CGFloat(stappen.count))
                    }
            }
            .frame(height: 4)
            .padding(.horizontal, 20)
            .padding(.top, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(stappen[stap])
                        .font(.system(size: 28, weight: .bold))
                    inhoud
                    if let fout {
                        Text(fout).font(.footnote).foregroundStyle(.red)
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 10) {
                Button("Terug") { fout = nil; stap = max(0, stap - 1) }
                    .buttonStyle(.glass)
                    .disabled(stap == 0)
                Button {
                    if laatste { Task { await opslaan() } }
                    else if controle() { fout = nil; stap += 1 }
                } label: {
                    Text(bezig ? "Opslaan…" : (laatste ? "Opslaan" : "Volgende"))
                        .font(.system(size: 17, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.glassProminent)
                .disabled(bezig || !geladen)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
        .background(KlimAchtergrond())
        .interactiveDismissDisabled()
        .task { await laad() }
        .alert("Sessie weggooien?", isPresented: $stoppen) {
            Button("Stoppen", role: .destructive) { Task { await weggooien() } }
            Button("Terug", role: .cancel) {}
        } message: {
            Text("De sessie wordt niet opgeslagen.")
        }
    }

    @ViewBuilder private var inhoud: some View {
        switch stap {
        case 0:
            Text("\(klok(context.start)) – \(klok(context.eind)) · \(minutenSessie) minuten")
                .foregroundStyle(KlimTint.muted)
            ForEach(types, id: \.self) { naam in
                Button { type = naam } label: {
                    HStack {
                        Text(naam).font(.system(size: 18, weight: .semibold))
                        Spacer()
                        if type == naam { Image(systemName: "checkmark").font(.system(size: 16, weight: .bold)) }
                    }
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.glass)
            }
        case 1:
            let som = minuten.values.reduce(0, +)
            Text(som == 0 ? "Nog niets verdeeld" : "\(som) van \(minutenSessie) minuten")
                .foregroundStyle(KlimTint.muted)
            ForEach(blokken) { blok in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(blok.naam).font(.system(size: 17, weight: .semibold))
                        Spacer()
                        Text("\(minuten[blok.id] ?? 0) min").foregroundStyle(KlimTint.muted).monospacedDigit()
                    }
                    Slider(value: Binding(get: { Double(minuten[blok.id] ?? 0) }, set: { minuten[blok.id] = Int($0) }),
                           in: 0...Double(max(minutenSessie, 5)), step: 1)
                    TextField("Extra info over \(blok.naam.lowercased())", text: Binding(
                        get: { info[blok.id] ?? "" }, set: { info[blok.id] = $0 }
                    ), axis: .vertical)
                    .lineLimit(2...4)
                    .padding(12)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
        case 2:
            Text("Wat we voor deze dag gevonden hebben. Mis je er een, voeg hem toe.")
                .foregroundStyle(KlimTint.muted)
            if boulders.isEmpty { Text("Geen boulders gevonden voor deze dag.").foregroundStyle(KlimTint.muted) }
            ForEach(boulders) { b in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(b.graad.isEmpty ? b.naam : b.graad).font(.system(size: 17, weight: .bold))
                        Text([b.naam, statusNaam(b.status)].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.system(size: 14)).foregroundStyle(KlimTint.muted)
                    }
                    Spacer()
                    Button { boulders.removeAll { $0.id == b.id } } label: {
                        Image(systemName: "xmark").frame(width: 36, height: 36)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(KlimTint.muted)
                }
                .padding(12)
                .modifier(KlimKaart(radius: 16))
            }
            if nieuweBoulder {
                veld("Graad", text: $boulderGraad)
                veld("Naam", text: $boulderNaam)
                Picker("Status", selection: $boulderStatus) {
                    Text("Flash").tag("flash")
                    Text("Gedaan").tag("getopt")
                    Text("Poging").tag("poging")
                }
                .pickerStyle(.segmented)
                Button("Toevoegen") {
                    let graad = boulderGraad.trimmingCharacters(in: .whitespaces)
                    let naam = boulderNaam.trimmingCharacters(in: .whitespaces)
                    guard !graad.isEmpty || !naam.isEmpty else { return }
                    boulders.append(VraagBoulder(graad: graad, naam: naam, status: boulderStatus))
                    boulderGraad = ""; boulderNaam = ""; nieuweBoulder = false
                }
                .buttonStyle(.glassProminent)
            } else {
                Button { nieuweBoulder = true } label: {
                    Text("Boulder toevoegen").frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.glass)
            }
        case 3:
            Text("Je workouts uit deze sessie staan er al in. Haal weg wat niet klopt.")
                .foregroundStyle(KlimTint.muted)
            if werk.isEmpty { Text("Nog geen workouts.").foregroundStyle(KlimTint.muted) }
            ForEach(werk) { rij in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(rij.naam).font(.system(size: 17, weight: .bold))
                        Text(rij.omschrijving).font(.system(size: 14)).foregroundStyle(KlimTint.muted)
                    }
                    Spacer()
                    Button { werk.removeAll { $0.id == rij.id } } label: {
                        Image(systemName: "xmark").frame(width: 36, height: 36)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(KlimTint.muted)
                }
                .padding(12)
                .modifier(KlimKaart(radius: 16))
            }
            if nieuwWerk {
                veld("Naam van de oefening", text: $werkNaam)
                Picker("Soort", selection: $werkModus) {
                    Text("Reps").tag("reps")
                    Text("Tijd").tag("tijd")
                }
                .pickerStyle(.segmented)
                Stepper("Sets: \(werkSets)", value: $werkSets, in: 1...20)
                Stepper("\(werkModus == "tijd" ? "Seconden" : "Reps"): \(werkDoel)", value: $werkDoel, in: 1...200)
                veld("kg", text: $werkKg)
                Button("Toevoegen") {
                    let naam = werkNaam.trimmingCharacters(in: .whitespaces)
                    guard !naam.isEmpty else { fout = "Geef de oefening een naam."; return }
                    fout = nil
                    werk.append(VraagWerk(naam: naam, modus: werkModus, sets: werkSets, doel: werkDoel, kg: werkKg))
                    werkNaam = ""; nieuwWerk = false
                }
                .buttonStyle(.glassProminent)
            } else {
                Button { nieuwWerk = true } label: {
                    Text("Workout toevoegen").frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.glass)
            }
        case 4:
            Text("Sla dit over als je het niet weet.").foregroundStyle(KlimTint.muted)
            veld("Gaan slapen", text: $slaapVan, placeholder: "22:30")
            veld("Wakker", text: $slaapTot, placeholder: "07:00")
        case 5:
            veld("Cafeïne", text: $cafeine, lang: true)
            veld("Gegeten ervoor", text: $etenVoor, lang: true)
            veld("Gegeten erna", text: $etenNa, lang: true)
            veld("Andere supplementen", text: $supplementen, lang: true)
        case 6:
            veld("Pijn", text: $pijn, placeholder: "geen")
        case 7:
            veld("Gewicht in kg", text: $gewicht, placeholder: "kg")
        case 8:
            sterren(waarde: $gevoel)
        case 9:
            sterren(waarde: $plezier)
        default:
            TextField("Hoe ging het, wat viel op?", text: $notities, axis: .vertical)
                .lineLimit(6...12)
                .padding(14)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private func sterren(waarde: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ForEach(1...5, id: \.self) { i in
                    let vol = waarde.wrappedValue >= Double(i)
                    let half = !vol && waarde.wrappedValue >= Double(i) - 0.5
                    Button {
                        let doel = Double(i)
                        if waarde.wrappedValue == doel { waarde.wrappedValue = doel - 0.5 }
                        else { waarde.wrappedValue = doel }
                    } label: {
                        Image(systemName: vol ? "star.fill" : (half ? "star.leadinghalf.filled" : "star"))
                            .font(.system(size: 32))
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(KlimTint.accent)
                }
            }
            Text(waarde.wrappedValue > 0 ? sterTekst(waarde.wrappedValue) : "Nog niet gekozen")
                .foregroundStyle(KlimTint.muted)
            if waarde.wrappedValue > 0 {
                Button("Wissen") { waarde.wrappedValue = 0 }.buttonStyle(.plain).foregroundStyle(KlimTint.muted)
            }
        }
    }

    private func veld(_ titel: String, text: Binding<String>, placeholder: String = "", lang: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(titel).font(.system(size: 14, weight: .semibold)).foregroundStyle(KlimTint.muted)
            TextField(placeholder.isEmpty ? titel : placeholder, text: text, axis: lang ? .vertical : .horizontal)
                .lineLimit(lang ? 2...4 : 1...1)
                .padding(12)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private func controle() -> Bool {
        if stap == 4 {
            if !slaapVan.isEmpty && !klokGeldig(slaapVan) { fout = "Gaan slapen is geen tijd (uu:mm)."; return false }
            if !slaapTot.isEmpty && !klokGeldig(slaapTot) { fout = "Wakker is geen tijd (uu:mm)."; return false }
        }
        let kg = gewicht.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        if !kg.isEmpty {
            guard let getal = Double(kg), (20...250).contains(getal) else {
                fout = "Gewicht moet tussen 20 en 250 liggen."
                return false
            }
        }
        return true
    }

    private func laad() async {
        minuten = context.blokken
        if type.isEmpty { type = types.first ?? "Boulderen" }
        guard let api = staat.api else { geladen = true; return }
        if let bundel = try? await api.dag(dag(context.start)) {
            if boulders.isEmpty {
                boulders = bundel.boardsesh.map {
                    VraagBoulder(graad: $0.graad ?? "", naam: $0.naam ?? "", status: $0.status ?? "getopt")
                }
            }
            if let id = context.concept, let training = bundel.trainingen.first(where: { $0.id == id }) {
                routine = training.routine
                if werk.isEmpty {
                    werk = (training.sets ?? []).map {
                        VraagWerk(naam: $0.naam, modus: $0.sec != nil ? "tijd" : "reps",
                                  sets: max(1, $0.sets ?? 1), doel: $0.sec ?? $0.reps ?? 1,
                                  kg: $0.kg.map { String($0) } ?? "")
                    }
                }
            }
        }
        geladen = true
    }

    private func opslaan() async {
        guard controle() else { return }
        guard let api = staat.api else { return }
        bezig = true
        defer { bezig = false }
        var blokkenBody: [String: Any] = [:]
        for blok in blokken {
            let min = minuten[blok.id] ?? 0
            let extra = (info[blok.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if min > 0 || !extra.isEmpty {
                var stuk: [String: Any] = ["min": min]
                if !extra.isEmpty { stuk["info"] = extra }
                blokkenBody[blok.id] = stuk
            }
        }
        var body: [String: Any] = [
            "datum": dag(context.start), "type": type.isEmpty ? (types.first ?? "Boulderen") : type,
            "start_tijd": klok(context.start), "eind_tijd": klok(context.eind),
            "blokken": blokkenBody, "notities": notities, "pijn": pijn,
            "cafeine": cafeine, "eten_voor": etenVoor, "eten_na": etenNa, "supplementen": supplementen,
            "slaap_van": slaapVan, "slaap_tot": slaapTot,
            "boulders": boulders.filter { !$0.graad.isEmpty || !$0.naam.isEmpty }.map {
                ["graad": $0.graad, "naam": $0.naam, "status": $0.status]
            },
        ]
        if gevoel > 0 { body["gevoel"] = gevoel }
        if plezier > 0 { body["plezier"] = plezier }
        if let getal = gewichtGetal() { body["gewicht"] = getal }
        let sets: [[String: Any]] = werk.map { rij in
            var item: [String: Any] = ["naam": rij.naam, "sets": rij.sets]
            if rij.modus == "tijd" { item["sec"] = rij.doel } else { item["reps"] = rij.doel }
            if let kg = Double(rij.kg.replacingOccurrences(of: ",", with: ".")) { item["kg"] = kg }
            return item
        }
        if !sets.isEmpty {
            body["sets"] = sets
            if let routine, !routine.isEmpty { body["routine"] = routine }
        }
        if let concept = context.concept { body["concept"] = concept }
        do {
            _ = try await api.bewaar(body, id: nil)
            dismiss()
        } catch {
            fout = error.localizedDescription
        }
    }

    private func weggooien() async {
        if let api = staat.api, let id = context.concept { try? await api.sessieWeg(id) }
        dismiss()
    }

    private func gewichtGetal() -> Double? {
        let tekst = gewicht.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        if tekst.isEmpty { return nil }
        return Double(tekst)
    }

    private func klokGeldig(_ tekst: String) -> Bool {
        let stuk = tekst.trimmingCharacters(in: .whitespaces)
        guard stuk.count >= 4, let dubbel = stuk.firstIndex(of: ":") else { return false }
        let uur = Int(stuk[..<dubbel]) ?? -1
        let min = Int(stuk[stuk.index(after: dubbel)...].prefix(2)) ?? -1
        return (0...23).contains(uur) && (0...59).contains(min)
    }

    private func statusNaam(_ status: String) -> String {
        switch status {
        case "flash": return "flash"
        case "poging": return "poging"
        default: return "gedaan"
        }
    }

    private func sterTekst(_ waarde: Double) -> String {
        let tekst = waarde == waarde.rounded() ? String(Int(waarde)) : String(waarde)
        return "\(tekst) sterren"
    }

    private func klok(_ datum: Date) -> String { format(datum, "HH:mm") }
    private func dag(_ datum: Date) -> String { format(datum, "yyyy-MM-dd") }

    private func format(_ datum: Date, _ patroon: String) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = TimeZone(identifier: "Europe/Amsterdam")
        f.dateFormat = patroon
        return f.string(from: datum)
    }
}

private struct VraagBoulder: Identifiable {
    var id = UUID()
    var graad: String
    var naam: String
    var status: String
}

private struct VraagWerk: Identifiable {
    var id = UUID()
    var naam: String
    var modus: String
    var sets: Int
    var doel: Int
    var kg: String

    var omschrijving: String {
        let maat = modus == "tijd" ? "\(doel) sec" : "\(doel) reps"
        let gewicht = kg.trimmingCharacters(in: .whitespaces)
        return gewicht.isEmpty ? "\(sets) × \(maat)" : "\(sets) × \(maat) · \(gewicht) kg"
    }
}
