import SwiftUI

struct WorkoutScherm: View {
    @Environment(AppStaat.self) private var staat
    @Environment(\.dismiss) private var dismiss
    @State private var tab = 2
    @State private var lijst: WorkoutLijst?
    @State private var routines: RoutineBundel?
    @State private var zoek = ""
    @State private var actief: WerkStart?
    @State private var fout: String?
    @State private var catalogus = false
    @State private var bewerkRoutine: Routine?
    @State private var bewerkOefening: Oefening?
    @State private var wegRoutine: Routine?
    @State private var wegOefening: Oefening?

    private var nogNietBinnen: [Routine] {
        (routines?.catalogus ?? []).filter { $0.gedownload != true }
    }

    var body: some View {
        VStack(spacing: 14) {
            if catalogus {
                kop("Routines toevoegen") { catalogus = false }
            } else if tab == 1 {
                kop("Oefeningen toevoegen") { tab = 0 }
            } else {
                Text("Workouts")
                    .font(.system(size: 26, weight: .bold))
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                webSegment
            }

            if tab == 1 && !catalogus {
                TextField("Zoeken", text: $zoek)
                    .padding(12)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .padding(.horizontal, 16)
                    .onSubmit { Task { await laad() } }
            }
            if let fout { Text(fout).foregroundStyle(.red).font(.footnote).padding(.horizontal) }

            ScrollView {
                VStack(spacing: 12) {
                    if catalogus {
                        if nogNietBinnen.isEmpty {
                            Text("Je hebt alle routines al.").foregroundStyle(KlimTint.muted).padding(.top, 20)
                        }
                        ForEach(nogNietBinnen) { r in catalogusKaart(r) }
                    } else if tab == 2 {
                        if (routines?.mijn ?? []).isEmpty {
                            Text("Je hebt nog geen routines.").foregroundStyle(KlimTint.muted).padding(.top, 12)
                        }
                        ForEach(routines?.mijn ?? []) { r in routineKaart(r) }
                        Button("Routines toevoegen") { catalogus = true }
                            .font(.system(size: 17)).foregroundStyle(KlimTint.muted)
                            .underline().padding(.top, 14)
                    } else if tab == 0 {
                        if zichtbaar.isEmpty {
                            Text("Je hebt nog geen oefeningen.").foregroundStyle(KlimTint.muted).padding(.top, 12)
                        }
                        ForEach(zichtbaar) { oef in oefeningKaart(oef, vanMij: true) }
                        Button("Oefeningen toevoegen") { tab = 1 }
                            .font(.system(size: 17)).foregroundStyle(KlimTint.muted).underline().padding(.top, 14)
                    } else {
                        ForEach(zichtbaar) { oef in oefeningKaart(oef, vanMij: false) }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
        }
        .background(KlimAchtergrond())
        .task { await laad() }
        .onChange(of: tab) { _, _ in Task { await laad() } }
        .fullScreenCover(item: $actief) { werk in
            TimerScherm(titel: werk.titel, items: werk.items, routine: werk.routine)
        }
        .sheet(item: $bewerkRoutine) { routine in
            RoutineEditor(routine: routine) { await laad() }
        }
        .sheet(item: $bewerkOefening) { oef in
            OefeningEditor(oefening: oef) { await laad() }
        }
        .alert("Verwijderen uit mijn routines?", isPresented: Binding(get: { wegRoutine != nil }, set: { if !$0 { wegRoutine = nil } }), presenting: wegRoutine) { r in
            Button("Verwijderen", role: .destructive) { Task { await weg(r) } }
            Button("Annuleer", role: .cancel) {}
        } message: { r in
            Text("\(r.naam) verdwijnt uit je lijst. Je aanpassingen gaan verloren.")
        }
        .alert("Verwijderen uit mijn oefeningen?", isPresented: Binding(get: { wegOefening != nil }, set: { if !$0 { wegOefening = nil } }), presenting: wegOefening) { oef in
            Button("Verwijderen", role: .destructive) { Task { await zetSter(oef, aan: false) } }
            Button("Annuleer", role: .cancel) {}
        } message: { oef in
            Text("Je aanpassingen aan \(oef.naam) gaan verloren.")
        }
    }

    private func kop(_ titel: String, klaar: @escaping () -> Void) -> some View {
        HStack {
            Text(titel).font(.system(size: 22, weight: .bold))
            Spacer()
            Button("Klaar", action: klaar).buttonStyle(.glass)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
    }

    /// Eén kleur, niet de paars-naar-accent verloop.
    private var webSegment: some View {
        HStack(spacing: 0) {
            ForEach([("Routines", 2), ("Oefeningen", 0)], id: \.1) { naam, waarde in
                let aan = (waarde == 2) ? tab == 2 : tab != 2
                Button { tab = waarde } label: {
                    Text(naam)
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(aan ? Color.white : KlimTint.muted)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background { if aan { Capsule().fill(KlimTint.accent) } }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Color.white.opacity(0.05), in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.13), lineWidth: 1))
        .padding(.horizontal, 16)
    }

    private func routineKaart(_ r: Routine) -> some View {
        let aantal = r.oefeningen.filter { $0.pauze != true }.count
        return HStack(spacing: 8) {
            Button { start(r) } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(r.naam).font(.system(size: 20, weight: .bold)).multilineTextAlignment(.leading)
                    Text("\(aantal) oefeningen").font(.system(size: 16)).foregroundStyle(KlimTint.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Menu {
                Button("Aanpassen", systemImage: "slider.horizontal.3") { bewerkRoutine = r }
                Button("Verwijderen uit mijn routines", systemImage: "trash", role: .destructive) { wegRoutine = r }
            } label: {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(KlimTint.tekst)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(KlimKaart())
    }

    private func catalogusKaart(_ r: Routine) -> some View {
        let aantal = r.oefeningen.filter { $0.pauze != true }.count
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(r.naam).font(.system(size: 20, weight: .bold)).multilineTextAlignment(.leading)
                Text("\(aantal) oefeningen").font(.system(size: 16)).foregroundStyle(KlimTint.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { Task { await download(r) } } label: {
                Image(systemName: "arrow.down.circle")
                    .font(.system(size: 26, weight: .semibold))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .foregroundStyle(KlimTint.accent)
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .padding(.vertical, 12)
        .modifier(KlimKaart())
    }

    private func start(_ r: Routine) {
        let items = WerkItem.items(van: r)
        if items.isEmpty {
            fout = "Deze routine heeft nog geen oefeningen."
            return
        }
        fout = nil
        actief = WerkStart(titel: r.naam, items: items, routine: r.naam)
    }

    private func oefeningKaart(_ oef: Oefening, vanMij: Bool) -> some View {
        HStack(spacing: 12) {
            if vanMij {
                Button { start(oef) } label: {
                    oefeningTekst(oef)
                }
                .buttonStyle(.plain)
                Menu {
                    Button("Aanpassen", systemImage: "slider.horizontal.3") { bewerkOefening = oef }
                    Button("Verwijderen uit mijn oefeningen", systemImage: "trash", role: .destructive) { wegOefening = oef }
                } label: {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(KlimTint.tekst)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
            } else {
                oefeningTekst(oef)
                Button { Task { await zetSter(oef, aan: oef.bewaard != true) } } label: {
                    Image(systemName: oef.bewaard == true ? "star.fill" : "star")
                        .font(.system(size: 22))
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .foregroundStyle(oef.bewaard == true ? KlimTint.accent : KlimTint.muted)
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(KlimKaart())
    }

    private func oefeningTekst(_ oef: Oefening) -> some View {
        HStack(spacing: 14) {
            foto(oef.fotos?.first)
            VStack(alignment: .leading, spacing: 4) {
                Text(oef.naam).font(.system(size: 20, weight: .bold)).multilineTextAlignment(.leading)
                Text(oef.info ?? "").font(.system(size: 16)).foregroundStyle(KlimTint.muted).multilineTextAlignment(.leading)
            }
            Spacer(minLength: 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func start(_ oef: Oefening) {
        fout = nil
        actief = WerkStart(titel: oef.naam, items: [WerkItem(oefening: oef)], routine: nil)
    }

    private var zichtbaar: [Oefening] {
        let items = lijst?.items ?? []
        if tab == 0 { return items.filter { $0.bewaard == true } }
        return items
    }

    private func foto(_ url: String?) -> some View {
        AsyncImage(url: url.flatMap(URL.init(string:))) { phase in
            switch phase {
            case .success(let image): image.resizable().scaledToFill()
            default:
                Image(systemName: "figure.climbing").foregroundStyle(KlimTint.muted)
            }
        }
        .frame(width: 110, height: 84)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func laad() async {
        guard let api = staat.api else { return }
        do {
            lijst = try await api.workouts(spier: tab == 0 ? "bewaard" : "", q: zoek, pagina: 1)
            routines = try await api.routines()
            fout = nil
        } catch {
            fout = error.localizedDescription
        }
    }

    private func zetSter(_ oef: Oefening, aan: Bool) async {
        guard let api = staat.api else { return }
        try? await api.bewaarOefening(naam: oef.naam, aan: aan)
        await laad()
    }

    private func download(_ r: Routine) async {
        try? await staat.api?.downloadRoutine(r.id)
        await laad()
    }

    private func weg(_ r: Routine) async {
        try? await staat.api?.verwijderRoutine(r.id)
        await laad()
    }
}

struct RoutineEditor: View {
    @Environment(AppStaat.self) private var staat
    @Environment(\.dismiss) private var dismiss
    var routine: Routine
    var naOpslaan: () async -> Void

    @State private var naam: String
    @State private var rijen: [RoutineRij]
    @State private var fout: String?
    @State private var bezig = false

    init(routine: Routine, naOpslaan: @escaping () async -> Void) {
        self.routine = routine
        self.naOpslaan = naOpslaan
        _naam = State(initialValue: routine.naam)
        _rijen = State(initialValue: RoutineRij.van(routine))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    TextField("Naam van de routine", text: $naam)
                        .padding(12)
                        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    ForEach($rijen) { $rij in
                        VStack(alignment: .leading, spacing: 8) {
                            TextField("Oefening", text: $rij.naam)
                                .font(.system(size: 18, weight: .semibold))
                            Picker("Soort", selection: $rij.modus) {
                                Text("Reps").tag("reps")
                                Text("Tijd").tag("tijd")
                            }
                            .pickerStyle(.segmented)
                            Stepper("Sets: \(rij.sets)", value: $rij.sets, in: 1...20)
                            Stepper("\(rij.modus == "tijd" ? "Seconden" : "Reps"): \(rij.doel)", value: $rij.doel, in: 1...7200)
                            Stepper("Rust: \(rij.rust) sec", value: $rij.rust, in: 0...900)
                            TextField("kg", text: $rij.kg)
                            Stepper("Pauze erna: \(rij.pauzeNa) sec", value: $rij.pauzeNa, in: 0...900)
                        }
                        .padding(14)
                        .modifier(KlimKaart(radius: 18))
                    }
                    if let fout { Text(fout).foregroundStyle(.red).font(.footnote) }
                }
                .padding(16)
            }
            .background(KlimAchtergrond())
            .navigationTitle("Aanpassen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Sluit") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(bezig ? "…" : "Bewaar") { Task { await bewaar() } }.disabled(bezig)
                }
            }
        }
    }

    private func bewaar() async {
        let titel = naam.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !titel.isEmpty else { fout = "Geef de routine een naam."; return }
        let gevuld = rijen.filter { !$0.naam.trimmingCharacters(in: .whitespaces).isEmpty }
        guard !gevuld.isEmpty else { fout = "De routine heeft nog geen oefeningen."; return }
        var oefeningen: [[String: Any]] = []
        for rij in gevuld {
            var stuk: [String: Any] = [
                "naam": rij.naam.trimmingCharacters(in: .whitespaces),
                "basis": rij.basis,
                "modus": rij.modus,
                "sets": rij.sets,
                "doel": rij.doel,
                "rust": rij.rust,
            ]
            let kg = rij.kg.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
            if !kg.isEmpty, let getal = Double(kg) { stuk["kg"] = getal }
            oefeningen.append(stuk)
            if rij.pauzeNa > 0 { oefeningen.append(["pauze": true, "doel": rij.pauzeNa]) }
        }
        guard let api = staat.api else { fout = "Geen verbinding met de server."; return }
        bezig = true
        defer { bezig = false }
        do {
            try await api.routineOpslaan(id: routine.id, naam: titel, oefeningen: oefeningen)
            await naOpslaan()
            dismiss()
        } catch {
            fout = error.localizedDescription
        }
    }
}

struct RoutineRij: Identifiable {
    var id = UUID()
    var naam: String
    var basis: String
    var modus: String
    var sets: Int
    var doel: Int
    var rust: Int
    var kg: String
    var pauzeNa: Int

    static func van(_ routine: Routine) -> [RoutineRij] {
        var uit: [RoutineRij] = []
        for stap in routine.oefeningen {
            if stap.pauze == true {
                if !uit.isEmpty { uit[uit.count - 1].pauzeNa = stap.doel ?? 0 }
            } else {
                uit.append(RoutineRij(
                    naam: stap.naam ?? "",
                    basis: stap.basis ?? stap.naam ?? "",
                    modus: stap.modus ?? "reps",
                    sets: max(1, stap.sets ?? 1),
                    doel: max(1, stap.doel ?? 1),
                    rust: max(0, stap.rust ?? 0),
                    kg: stap.kg.map { String($0) } ?? "",
                    pauzeNa: 0
                ))
            }
        }
        return uit
    }
}

struct OefeningEditor: View {
    @Environment(AppStaat.self) private var staat
    @Environment(\.dismiss) private var dismiss
    var oefening: Oefening
    var naOpslaan: () async -> Void

    @State private var naam: String
    @State private var modus: String
    @State private var sets: Int
    @State private var doel: Int
    @State private var rust: Int
    @State private var kg: String
    @State private var fout: String?
    @State private var bezig = false

    init(oefening: Oefening, naOpslaan: @escaping () async -> Void) {
        self.oefening = oefening
        self.naOpslaan = naOpslaan
        let plan = oefening.plan
        _naam = State(initialValue: oefening.naam)
        _modus = State(initialValue: plan.modus)
        _sets = State(initialValue: max(1, plan.sets))
        _doel = State(initialValue: max(1, plan.doel))
        _rust = State(initialValue: max(0, plan.rust))
        _kg = State(initialValue: plan.kg.map { String($0) } ?? "")
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                TextField("Naam", text: $naam)
                    .padding(12)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                Picker("Soort", selection: $modus) {
                    Text("Reps").tag("reps")
                    Text("Tijd").tag("tijd")
                }
                .pickerStyle(.segmented)
                Stepper("Sets: \(sets)", value: $sets, in: 1...20)
                Stepper("\(modus == "tijd" ? "Seconden" : "Reps"): \(doel)", value: $doel, in: 1...7200)
                Stepper("Rust: \(rust) sec", value: $rust, in: 0...900)
                TextField("kg", text: $kg)
                    .padding(12)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                if let fout { Text(fout).foregroundStyle(.red).font(.footnote) }
                Spacer()
            }
            .padding(16)
            .background(KlimAchtergrond())
            .navigationTitle("Aanpassen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Sluit") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(bezig ? "…" : "Bewaar") { Task { await bewaar() } }.disabled(bezig)
                }
            }
        }
    }

    private func bewaar() async {
        let titel = naam.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !titel.isEmpty else { fout = "Geef de oefening een naam."; return }
        guard let api = staat.api else { fout = "Geen verbinding met de server."; return }
        bezig = true
        defer { bezig = false }
        let kgTekst = kg.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        do {
            try await api.pasOefeningAan([
                "oud": oefening.naam,
                "naam": titel,
                "modus": modus,
                "sets": String(sets),
                "doel": String(doel),
                "rust": String(rust),
                "kg": kgTekst,
            ])
            await naOpslaan()
            dismiss()
        } catch {
            fout = error.localizedDescription
        }
    }
}

/// Wat de timer gaat afwerken: één oefening of een hele routine.
struct WerkStart: Identifiable {
    let id = UUID()
    var titel: String
    var items: [WerkItem]
    var routine: String?
}

/// Eén onderdeel van een workout: een oefening of een stap uit een routine.
struct WerkItem {
    var naam: String
    var fotos: [String]
    var modus: String
    var sets: Int
    var doel: Int
    var rust: Int
    var kg: Double?
    var perSet: [SetPlan]?
    var pauzeNa: Int?
    var spier: String?

    init(oefening: Oefening) {
        let p = oefening.plan
        naam = oefening.naam
        fotos = oefening.fotos ?? []
        modus = p.modus
        sets = max(1, p.sets)
        doel = max(1, p.doel)
        rust = max(0, p.rust)
        kg = p.kg
        perSet = p.perSet
        pauzeNa = nil
        spier = oefening.spier
    }

    init(stap: RoutineStap) {
        naam = stap.naam ?? "Oefening"
        fotos = stap.fotos ?? []
        modus = stap.modus ?? "reps"
        sets = max(1, stap.sets ?? 1)
        doel = max(1, stap.doel ?? 1)
        rust = max(0, stap.rust ?? 0)
        kg = stap.kg
        perSet = nil
        pauzeNa = nil
        spier = nil
    }

    /// Zoals op de website: een pauze hoort bij de oefening ervoor en vervangt de rust na de laatste set.
    static func items(van routine: Routine) -> [WerkItem] {
        var uit: [WerkItem] = []
        for stap in routine.oefeningen {
            if stap.pauze == true {
                if !uit.isEmpty { uit[uit.count - 1].pauzeNa = stap.doel }
            } else {
                uit.append(WerkItem(stap: stap))
            }
        }
        return uit
    }
}

struct TimerScherm: View {
    @Environment(AppStaat.self) private var staat
    @Environment(\.dismiss) private var dismiss
    var titel: String
    var items: [WerkItem]
    var routine: String? = nil

    @State private var pos = 0
    @State private var setIndex = 0
    @State private var resterend = 0
    @State private var rust = false
    @State private var pauze = false
    @State private var klaar = false
    @State private var gedaan: [[String: Any]] = []
    @State private var live = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
    @State private var start = Date()
    @State private var tik: Task<Void, Never>?

    private var item: WerkItem { items[min(pos, items.count - 1)] }
    private var totaal: Int { max(1, item.sets) }
    private var tijdModus: Bool { item.modus == "tijd" }
    private var laatsteSet: Bool { pos + 1 >= items.count && setIndex + 1 >= totaal }

    var body: some View {
        Group {
            if klaar { eindscherm } else { spelScherm }
        }
        .background(KlimAchtergrond())
        .onAppear {
            resterend = doelVan(setIndex)
            loop()
        }
        .onDisappear { tik?.cancel() }
    }

    private var eindscherm: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "checkmark.circle.fill").font(.system(size: 72)).foregroundStyle(Color.green)
            Text(routine == nil ? "Workout klaar" : "Routine klaar").font(.system(size: 36, weight: .bold))
            Text("\(titel) · \(gedaan.count) \(gedaan.count == 1 ? "set" : "sets")")
                .font(.system(size: 20)).foregroundStyle(KlimTint.muted)
                .multilineTextAlignment(.center)
            Spacer()
            Button { Task { await afronden() } } label: {
                Text("Klaar").font(.system(size: 20, weight: .semibold)).frame(maxWidth: .infinity, minHeight: 54)
            }
            .buttonStyle(.glassProminent)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var spelScherm: some View {
        VStack(spacing: 14) {
            HStack {
                Button { tik?.cancel(); dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 17, weight: .semibold)).frame(width: 40, height: 40)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                Spacer()
                if !gedaan.isEmpty {
                    Button("Afronden") { Task { await afronden() } }.buttonStyle(.glass)
                }
            }
            Text(item.naam)
                .font(.system(size: 40, weight: .bold)).multilineTextAlignment(.center).minimumScaleFactor(0.6)
            Text(label)
                .font(.system(size: 22, weight: .bold)).tracking(2).foregroundStyle(Color(red: 0.72, green: 0.61, blue: 1))
                .multilineTextAlignment(.center)
            if let url = item.fotos.first.flatMap(URL.init(string:)) {
                AsyncImage(url: url) { fase in
                    if let beeld = fase.image { beeld.resizable().scaledToFit() } else { Color.white.opacity(0.06) }
                }
                .frame(maxHeight: 210)
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            }
            Text(tekst).font(.system(size: 84, weight: .light)).monospacedDigit()
            Text(rust ? "rust" : (tijdModus ? "bezig" : "herhalingen")).font(.system(size: 22)).foregroundStyle(KlimTint.muted)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08))
                    Capsule().fill(rust ? Color(red: 0.90, green: 0.28, blue: 0.30) : Color(red: 0.60, green: 0.58, blue: 0.66))
                        .frame(width: max(30, geo.size.width * voortgang))
                }
            }
            .frame(height: 30)
            HStack(spacing: 14) {
                ForEach(0..<totaal, id: \.self) { i in
                    Circle().fill(i == setIndex ? Color(red: 0.72, green: 0.61, blue: 1) : Color.white.opacity(0.14)).frame(width: 15, height: 15)
                }
            }
            Spacer()
            GlassEffectContainer(spacing: 16) {
                HStack(spacing: 0) {
                    Button { terug() } label: { Image(systemName: "backward.fill").font(.system(size: 26)).frame(maxWidth: .infinity, minHeight: 64) }
                        .buttonStyle(.plain)
                    Button { pauze.toggle() } label: {
                        Image(systemName: pauze ? "play.fill" : "pause.fill").font(.system(size: 28)).frame(width: 150, height: 64)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.tint(Color.white.opacity(0.12)).interactive(), in: Capsule())
                    Button { vooruit() } label: { Image(systemName: "forward.fill").font(.system(size: 26)).frame(maxWidth: .infinity, minHeight: 64) }
                        .buttonStyle(.plain)
                }
                .padding(6)
                .glassEffect(.regular, in: Capsule())
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var label: String {
        var delen = [rust ? "RUST" : "SET \(min(setIndex + 1, totaal))/\(totaal)"]
        if items.count > 1 { delen.append("OEFENING \(pos + 1)/\(items.count)") }
        return delen.joined(separator: " · ")
    }

    private var voortgang: Double {
        let totaalSec = rust ? rustNa(setIndex) : (tijdModus ? doelVan(setIndex) : 0)
        if totaalSec > 0 { return min(1, max(0, 1 - Double(resterend) / Double(totaalSec))) }
        return min(1, Double(setIndex) / Double(totaal))
    }

    private var tekst: String {
        if !tijdModus && !rust { return "×\(doelVan(setIndex))" }
        return String(format: "%d:%02d", resterend / 60, resterend % 60)
    }

    private func doelVan(_ index: Int) -> Int {
        if let rij = item.perSet, index < rij.count { return rij[index].doel }
        return item.doel
    }

    /// De rust na een set; na de laatste set van een oefening geldt de pauze uit de routine, als die er is.
    private func rustNa(_ index: Int) -> Int {
        let basis: Int
        if let rij = item.perSet, index < rij.count { basis = rij[index].rust } else { basis = item.rust }
        return index + 1 >= totaal ? (item.pauzeNa ?? basis) : basis
    }

    private func kgVan(_ index: Int) -> Double? {
        if let rij = item.perSet, index < rij.count { return rij[index].kg }
        return item.kg
    }

    private func loop() {
        tik?.cancel()
        tik = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                if pauze || klaar || !(tijdModus || rust) { continue }
                if resterend > 0 { resterend -= 1 } else { vooruit() }
            }
        }
    }

    private func noteer() {
        var rij: [String: Any] = ["naam": item.naam, "sets": 1]
        if tijdModus { rij["sec"] = doelVan(setIndex) } else { rij["reps"] = doelVan(setIndex) }
        if let kg = kgVan(setIndex) { rij["kg"] = kg }
        gedaan.append(rij)
    }

    private func eind() {
        klaar = true
        rust = false
        tik?.cancel()
    }

    private func vooruit() {
        if klaar { return }
        if !rust {
            noteer()
            if laatsteSet {
                eind()
                return
            }
            let pauzeSec = rustNa(setIndex)
            if pauzeSec > 0 {
                rust = true
                resterend = pauzeSec
                return
            }
        }
        rust = false
        if setIndex + 1 >= totaal {
            pos += 1
            setIndex = 0
        } else {
            setIndex += 1
        }
        resterend = doelVan(setIndex)
    }

    private func terug() {
        if klaar { return }
        if rust {
            // de rust afbreken: de set opnieuw doen
            if !gedaan.isEmpty { gedaan.removeLast() }
            rust = false
            resterend = doelVan(setIndex)
            return
        }
        if setIndex > 0 {
            setIndex -= 1
            if !gedaan.isEmpty { gedaan.removeLast() }
        } else if pos > 0 {
            pos -= 1
            setIndex = max(0, item.sets - 1)
            if !gedaan.isEmpty { gedaan.removeLast() }
        }
        resterend = doelVan(setIndex)
    }

    private func afronden() async {
        tik?.cancel()
        guard let api = staat.api, !gedaan.isEmpty else { dismiss(); return }
        let vingers = items.contains { $0.spier == "klimmen" || $0.naam.hasPrefix("BM") }
        var body: [String: Any] = [
            "live_id": String(live.prefix(32)),
            "soort": vingers ? "Vingerkracht" : "Kracht",
            "start": Int(start.timeIntervalSince1970),
            "eind": Int(Date().timeIntervalSince1970),
            "sets": gedaan,
        ]
        if let routine { body["routine"] = routine }
        if let id = staat.sessieId { body["concept"] = id }
        try? await api.logWorkout(body)
        dismiss()
    }
}
