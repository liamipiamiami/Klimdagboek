import SwiftUI

struct WorkoutScherm: View {
    @Environment(AppStaat.self) private var staat
    @Environment(\.dismiss) private var dismiss
    @State private var tab = 2
    @State private var lijst: WorkoutLijst?
    @State private var routines: RoutineBundel?
    @State private var zoek = ""
    @State private var spier = ""
    @State private var actief: Oefening?
    @State private var fout: String?

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Text("Workouts").font(.system(size: 26, weight: .bold))
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Text("Agenda ›").font(.system(size: 18, weight: .medium)).padding(.horizontal, 12).frame(height: 40)
                    }
                    .buttonStyle(.glass)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)

            webSegment

            if tab == 1 {
                TextField("Zoeken", text: $zoek)
                    .padding(12)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .padding(.horizontal, 16)
                    .onSubmit { Task { await laad() } }
            }
            if let fout { Text(fout).foregroundStyle(.red).font(.footnote).padding(.horizontal) }

            ScrollView {
                VStack(spacing: 12) {
                    if tab == 2 {
                        ForEach(routines?.mijn ?? []) { r in routineKaart(r, vanMij: true) }
                        if !(routines?.catalogus ?? []).isEmpty {
                            Text("Routines toevoegen")
                                .font(.system(size: 17)).foregroundStyle(KlimTint.muted)
                                .underline().padding(.top, 14)
                            ForEach(routines?.catalogus ?? []) { r in routineKaart(r, vanMij: false) }
                        }
                    } else {
                        ForEach(zichtbaar) { oef in oefeningKaart(oef) }
                        if tab == 0 {
                            Button("Oefeningen toevoegen") { tab = 1 }
                                .font(.system(size: 17)).foregroundStyle(KlimTint.muted).underline().padding(.top, 14)
                        } else {
                            Button("Klaar") { tab = 0 }
                                .font(.system(size: 17)).foregroundStyle(KlimTint.muted).underline().padding(.top, 14)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
        }
        .background(KlimAchtergrond())
        .task { await laad() }
        .onChange(of: tab) { _, _ in Task { await laad() } }
        .fullScreenCover(item: $actief) { oef in
            TimerScherm(oefening: oef, naarAgenda: { actief = nil; dismiss() })
        }
    }

    // Routines | Oefeningen, zoals op de website (tab 0 en 1 zijn "Oefeningen")
    private var webSegment: some View {
        HStack(spacing: 0) {
            ForEach([("Routines", 2), ("Oefeningen", 0)], id: \.1) { naam, waarde in
                let aan = (waarde == 2) ? tab == 2 : tab != 2
                Button { tab = waarde } label: {
                    Text(naam)
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(aan ? Color.white : KlimTint.muted)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background {
                            if aan {
                                Capsule().fill(LinearGradient(colors: [Color(red: 0.62, green: 0.47, blue: 1), KlimTint.accent],
                                                              startPoint: .top, endPoint: .bottom))
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Color.white.opacity(0.05), in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.13), lineWidth: 1))
        .padding(.horizontal, 16)
    }

    private func routineKaart(_ r: Routine, vanMij: Bool) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(r.naam).font(.system(size: 20, weight: .bold))
                Text("\(r.oefeningen.filter { $0.pauze != true }.count) oefeningen")
                    .font(.system(size: 16)).foregroundStyle(KlimTint.muted)
            }
            Spacer(minLength: 8)
            if vanMij {
                Menu {
                    Button("Weg", role: .destructive) { Task { await weg(r) } }
                } label: {
                    Image(systemName: "line.3.horizontal").font(.system(size: 22)).foregroundStyle(KlimTint.muted).frame(width: 44, height: 44)
                }
            } else if r.gedownload == true {
                Text("Binnen").font(.system(size: 16)).foregroundStyle(KlimTint.muted)
            } else {
                Button("Download") { Task { await download(r) } }.buttonStyle(.glass)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(KlimKaart())
    }

    private func oefeningKaart(_ oef: Oefening) -> some View {
        Button { actief = oef } label: {
            HStack(spacing: 14) {
                foto(oef.fotos?.first)
                VStack(alignment: .leading, spacing: 4) {
                    Text(oef.naam).font(.system(size: 20, weight: .bold)).multilineTextAlignment(.leading)
                    Text(oef.info ?? "").font(.system(size: 16)).foregroundStyle(KlimTint.muted).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 8)
                Button { Task { await zetSter(oef) } } label: {
                    Image(systemName: oef.bewaard == true ? "star.fill" : "star").font(.system(size: 20)).frame(width: 40, height: 40)
                }
                .buttonStyle(.plain)
                .foregroundStyle(oef.bewaard == true ? KlimTint.accent : KlimTint.muted)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(KlimKaart())
        }
        .buttonStyle(.plain)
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
    var naarAgenda: () -> Void = {}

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
        Group {
            if klaar { eindscherm } else { spelScherm }
        }
        .background(KlimAchtergrond())
        .onAppear {
            resterend = doelVan(setIndex)
            if tijdModus { loop() }
        }
        .onDisappear { tik?.cancel() }
    }

    private var eindscherm: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "checkmark.circle.fill").font(.system(size: 72)).foregroundStyle(Color.green)
            Text("Workout klaar").font(.system(size: 36, weight: .bold))
            Text("\(oefening.naam) · \(gedaan.count) \(gedaan.count == 1 ? "set" : "sets")")
                .font(.system(size: 20)).foregroundStyle(KlimTint.muted)
            Spacer()
            Button { Task { await afronden(); } } label: {
                Text("Nieuwe workout").font(.system(size: 20, weight: .semibold)).frame(maxWidth: .infinity, minHeight: 54)
            }
            .buttonStyle(.glassProminent)
            Button { Task { await afronden(naarAgenda: true) } } label: {
                Text("Terug naar agenda").font(.system(size: 20, weight: .semibold)).frame(maxWidth: .infinity, minHeight: 54)
            }
            .buttonStyle(.glass)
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
                if klaar || !gedaan.isEmpty {
                    Button(klaar ? "Klaar" : "Afronden") { Task { await afronden() } }.buttonStyle(.glass)
                }
            }
            Text(oefening.naam)
                .font(.system(size: 40, weight: .bold)).multilineTextAlignment(.center).minimumScaleFactor(0.6)
            Text(rust ? "RUST" : "SET \(min(setIndex + 1, totaal))/\(totaal)")
                .font(.system(size: 22, weight: .bold)).tracking(2).foregroundStyle(Color(red: 0.72, green: 0.61, blue: 1))
            if let url = oefening.fotos?.first.flatMap(URL.init(string:)) {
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
                    Capsule().fill(Color(red: 0.60, green: 0.58, blue: 0.66)).frame(width: max(30, geo.size.width * voortgang))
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
                    Button { pauze.toggle(); if !pauze { loop() } } label: {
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

    private var voortgang: Double {
        let totaalSec = rust ? rustVan(setIndex) : (tijdModus ? doelVan(setIndex) : 0)
        if totaalSec > 0 { return min(1, max(0, 1 - Double(resterend) / Double(totaalSec))) }
        return min(1, Double(setIndex) / Double(totaal))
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

    private func afronden(naarAgenda terug: Bool = false) async {
        tik?.cancel()
        defer { if terug { naarAgenda() } }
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
