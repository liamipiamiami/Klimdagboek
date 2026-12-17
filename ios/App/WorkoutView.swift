import SwiftUI

struct WorkoutScherm: View {
    @Environment(AppStaat.self) private var staat
    @Environment(\.dismiss) private var dismiss
    @State private var tab = 0
    @State private var lijst: WorkoutLijst?
    @State private var routines: RoutineBundel?
    @State private var zoek = ""
    @State private var spier = ""
    @State private var actief: Oefening?
    @State private var fout: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Picker("Werk", selection: $tab) {
                    Text("Mijn oefeningen").tag(0)
                    Text("Bladeren").tag(1)
                    Text("Routines").tag(2)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)

                if tab != 2 {
                    TextField("Zoeken", text: $zoek)
                        .padding(12)
                        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .padding(.horizontal, 16)
                        .onSubmit { Task { await laad() } }
                }

                if let fout { Text(fout).foregroundStyle(.red).font(.footnote).padding(.horizontal) }

                List {
                    if tab == 2 {
                        Section("Van mij") {
                            ForEach(routines?.mijn ?? []) { r in
                                routineRij(r, vanMij: true)
                            }
                        }
                        Section("Catalogus") {
                            ForEach(routines?.catalogus ?? []) { r in
                                routineRij(r, vanMij: false)
                            }
                        }
                    } else {
                        ForEach(zichtbaar) { oef in
                            Button { actief = oef } label: {
                                HStack(spacing: 12) {
                                    foto(oef.fotos?.first)
                                    VStack(alignment: .leading) {
                                        Text(oef.naam).foregroundStyle(KlimTint.tekst)
                                        Text(oef.info ?? "").font(.caption).foregroundStyle(KlimTint.muted)
                                    }
                                    Spacer()
                                    Button {
                                        Task { await zetSter(oef) }
                                    } label: {
                                        Image(systemName: oef.bewaard == true ? "star.fill" : "star")
                                    }
                                    .buttonStyle(.glass)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .background(KlimTint.achtergrond)
            .navigationTitle("Workouts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Sluit") { dismiss() }.buttonStyle(.glass)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Zoek") { Task { await laad() } }.buttonStyle(.glass)
                }
            }
        }
        .task { await laad() }
        .onChange(of: tab) { _, _ in Task { await laad() } }
        .fullScreenCover(item: $actief) { oef in
            TimerScherm(oefening: oef)
        }
    }

    private var zichtbaar: [Oefening] {
        let items = lijst?.items ?? []
        if tab == 0 { return items.filter { $0.bewaard == true } }
        return items
    }

    private func routineRij(_ r: Routine, vanMij: Bool) -> some View {
        HStack {
            VStack(alignment: .leading) {
                Text(r.naam)
                Text("\(r.oefeningen.filter { $0.pauze != true }.count) oefeningen")
                    .font(.caption).foregroundStyle(KlimTint.muted)
            }
            Spacer()
            if vanMij {
                Button("Weg") { Task { await weg(r) } }.buttonStyle(.glass)
            } else if r.gedownload == true {
                Text("Binnen").font(.caption).foregroundStyle(KlimTint.muted)
            } else {
                Button("Download") { Task { await download(r) } }.buttonStyle(.glass)
            }
        }
    }

    private func foto(_ url: String?) -> some View {
        AsyncImage(url: url.flatMap(URL.init(string:))) { phase in
            switch phase {
            case .success(let image): image.resizable().scaledToFill()
            default:
                Image(systemName: "figure.climbing").foregroundStyle(KlimTint.muted)
            }
        }
        .frame(width: 52, height: 52)
        .background(KlimTint.kaart, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func laad() async {
        guard let api = staat.api else { return }
        do {
            lijst = try await api.workouts(spier: tab == 0 ? "bewaard" : spier, q: zoek, pagina: 1)
            routines = try await api.routines()
            fout = nil
        } catch {
            fout = error.localizedDescription
        }
    }

    private func zetSter(_ oef: Oefening) async {
        guard let api = staat.api else { return }
        try? await api.bewaarOefening(naam: oef.naam, aan: oef.bewaard != true)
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

struct TimerScherm: View {
    @Environment(AppStaat.self) private var staat
    @Environment(\.dismiss) private var dismiss
    var oefening: Oefening

    @State private var setIndex = 0
    @State private var resterend = 0
    @State private var rust = false
    @State private var pauze = false
    @State private var klaar = false
    @State private var gedaan: [[String: Any]] = []
    @State private var live = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
    @State private var start = Date()
    @State private var tik: Task<Void, Never>?

    private var plan: EigenPlan { oefening.plan }
    private var totaal: Int { max(1, plan.sets) }
    private var tijdModus: Bool { (plan.perSet == nil ? plan.modus : plan.modus) == "tijd" || plan.modus == "tijd" }

    var body: some View {
        VStack(spacing: 18) {
            Text(oefening.naam).font(.title2.bold()).multilineTextAlignment(.center)
            Text(rust ? "Rust" : "Set \(min(setIndex + 1, totaal)) / \(totaal)")
                .foregroundStyle(KlimTint.muted)
            Text(tekst).font(.system(size: 72, weight: .semibold, design: .rounded)).monospacedDigit()
            if let uitleg = oefening.uitleg?.first {
                Text(uitleg).font(.footnote).foregroundStyle(KlimTint.muted).multilineTextAlignment(.center).padding(.horizontal)
            }
            Spacer()
            GlassEffectContainer(spacing: 16) {
                HStack(spacing: 16) {
                    Button { terug() } label: {
                        Image(systemName: "backward.fill").frame(width: 56, height: 52)
                    }.buttonStyle(.glass)
                    Button { pauze.toggle(); if !pauze { loop() } } label: {
                        Image(systemName: pauze ? "play.fill" : "pause.fill").frame(width: 72, height: 52)
                    }.buttonStyle(.glassProminent)
                    Button { vooruit() } label: {
                        Image(systemName: "forward.fill").frame(width: 56, height: 52)
                    }.buttonStyle(.glass)
                }
            }
            Button(klaar ? "Klaar" : "Workout afronden") { Task { await afronden() } }
                .buttonStyle(.glass)
            Button("Sluit") { tik?.cancel(); dismiss() }.buttonStyle(.glass)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(KlimTint.achtergrond)
        .onAppear {
            resterend = doelVan(setIndex)
            if tijdModus { loop() }
        }
        .onDisappear { tik?.cancel() }
    }

    private var tekst: String {
        if !tijdModus && !rust { return "×\(doelVan(setIndex))" }
        return String(format: "%d:%02d", resterend / 60, resterend % 60)
    }

    private func doelVan(_ index: Int) -> Int {
        if let rij = plan.perSet, index < rij.count { return rij[index].doel }
        return plan.doel
    }

    private func rustVan(_ index: Int) -> Int {
        if let rij = plan.perSet, index < rij.count { return rij[index].rust }
        return plan.rust
    }

    private func kgVan(_ index: Int) -> Double? {
        if let rij = plan.perSet, index < rij.count { return rij[index].kg }
        return plan.kg
    }

    private func loop() {
        tik?.cancel()
        guard tijdModus || rust else { return }
        tik = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                if pauze || klaar { continue }
                if resterend > 0 { resterend -= 1 } else { vooruit() }
            }
        }
    }

    private func noteer() {
        var rij: [String: Any] = ["naam": oefening.naam, "sets": 1]
        if tijdModus { rij["sec"] = doelVan(setIndex) } else { rij["reps"] = doelVan(setIndex) }
        if let kg = kgVan(setIndex) { rij["kg"] = kg }
        gedaan.append(rij)
    }

    private func vooruit() {
        if klaar { return }
        if !rust {
            noteer()
            let pauzeSec = rustVan(setIndex)
            if setIndex + 1 >= totaal && pauzeSec == 0 {
                klaar = true
                tik?.cancel()
                return
            }
            if pauzeSec > 0 {
                rust = true
                resterend = pauzeSec
                if !tijdModus { loop() }
                return
            }
        }
        rust = false
        setIndex += 1
        if setIndex >= totaal {
            klaar = true
            tik?.cancel()
        } else {
            resterend = doelVan(setIndex)
        }
    }

    private func terug() {
        if rust {
            rust = false
            resterend = doelVan(setIndex)
            return
        }
        if setIndex == 0 { return }
        setIndex -= 1
        if !gedaan.isEmpty { gedaan.removeLast() }
        klaar = false
        resterend = doelVan(setIndex)
    }

    private func afronden() async {
        tik?.cancel()
        guard let api = staat.api, !gedaan.isEmpty else { dismiss(); return }
        let soort = (oefening.spier == "klimmen" || oefening.naam.hasPrefix("BM")) ? "Vingerkracht" : "Kracht"
        var body: [String: Any] = [
            "live_id": String(live.prefix(32)),
            "soort": soort,
            "start": Int(start.timeIntervalSince1970),
            "eind": Int(Date().timeIntervalSince1970),
            "sets": gedaan,
        ]
        if let id = staat.sessieId { body["concept"] = id }
        try? await api.logWorkout(body)
        dismiss()
    }
}
