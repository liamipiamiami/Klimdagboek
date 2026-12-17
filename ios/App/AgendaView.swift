import SwiftUI

struct AgendaScherm: View {
    @Environment(AppStaat.self) private var staat
    @State private var maanden: [Maand] = []
    @State private var vandaag = ""
    @State private var laden = false
    @State private var gekozen: String?
    @State private var toonPaneel = false
    @State private var bestemming: Bestemming?
    @State private var nieuweSessie = false
    @State private var bezigMeer = false
    @State private var startKlaar = false

    enum Bestemming: Identifiable {
        case workouts, fases, coach, account, instellingen
        var id: String {
            switch self {
            case .workouts: return "workouts"
            case .fases: return "fases"
            case .coach: return "coach"
            case .account: return "account"
            case .instellingen: return "instellingen"
            }
        }
    }

    var body: some View {
        ZStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 22) {
                        ForEach(maanden) { maand in
                            MaandRij(maand: maand) { nieuweSessie = false; gekozen = $0 }
                                .id(maand.id)
                                .onAppear {
                                    if startKlaar, maand.id == maanden.last?.id { Task { await meer(vooruit: true, proxy: nil) } }
                                    if startKlaar, maand.id == maanden.first?.id { Task { await meer(vooruit: false, proxy: proxy) } }
                                }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 70)
                    .padding(.bottom, 120)
                }
                .task {
                    await laad()
                    if let id = maanden.first(where: { $0.weken.flatMap { $0 }.contains(where: \.vandaag) })?.id {
                        proxy.scrollTo(id, anchor: .center)
                    }
                    try? await Task.sleep(for: .milliseconds(600))
                    startKlaar = true
                }
            }

            VStack {
                HStack {
                    Spacer()
                    Menu {
                        Button("Account", systemImage: "person") { bestemming = .account }
                        Button("Fases", systemImage: "circle.hexagongrid") { bestemming = .fases }
                        Button("Instellingen", systemImage: "gearshape") { bestemming = .instellingen }
                        Button("AI-coach", systemImage: "sparkles") { bestemming = .coach }
                        Button("Uitloggen", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                            Task { await staat.uitloggen() }
                        }
                    } label: {
                        if let foto = staat.avatar {
                            Image(uiImage: foto).resizable().scaledToFill()
                                .frame(width: 50, height: 50).clipShape(Circle())
                        } else {
                            Image(systemName: "person.crop.circle.fill")
                                .font(.title2)
                                .frame(width: 50, height: 50)
                        }
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                Spacer()
                balk
            }

            if toonPaneel { paneel }
        }
        .task { await staat.verversIk() }
        .onChange(of: gekozen) { _, nieuw in if nieuw == nil { Task { await laad() } } }
        .onChange(of: bestemming?.id) { _, nieuw in if nieuw == nil { Task { await laad() } } }
        .sheet(isPresented: Binding(get: { gekozen != nil }, set: { if !$0 { gekozen = nil } })) {
            if let gekozen {
                let sessieDag = staat.sessieStart.map { iso($0) }
                SessieScherm(
                    datum: gekozen,
                    nieuw: nieuweSessie,
                    blokkenVanSessie: sessieDag == gekozen ? staat.sessieBlokken : [:],
                    concept: sessieDag == gekozen ? staat.sessieId : nil
                ) {
                    staat.sessieStart = nil
                    staat.sessieId = nil
                    staat.sessieBlokken = [:]
                }
            }
        }
        .sheet(item: $bestemming) { doel in
            switch doel {
            case .workouts: WorkoutScherm()
            case .fases: FasesScherm()
            case .coach: CoachScherm()
            case .account: AccountScherm()
            case .instellingen: InstellingenScherm()
            }
        }
        .alert("Klimdagboek", isPresented: Binding(get: { staat.fout != nil }, set: { if !$0 { staat.fout = nil } })) {
            Button("Oké", role: .cancel) { staat.fout = nil }
        } message: {
            Text(staat.fout ?? "")
        }
    }

    private var balk: some View {
        HStack(spacing: 0) {
            Button { bestemming = .workouts } label: {
                Image(systemName: "dumbbell.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .frame(width: 66, height: 58)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: UnevenRoundedRectangle(bottomTrailingRadius: 29, topTrailingRadius: 29, style: .continuous))

            Spacer(minLength: 8)

            Button {
                if staat.sessieStart == nil {
                    Task { await staat.startSessie() }
                } else {
                    toonPaneel.toggle()
                }
            } label: {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    HStack(spacing: 10) {
                        Image(systemName: staat.sessieStart == nil ? "play.fill" : "timer")
                        Text(timerTekst).monospacedDigit().lineLimit(1).fixedSize()
                    }
                    .font(.system(size: 20, weight: .semibold))
                    .padding(.horizontal, 22)
                    .frame(minWidth: 180, minHeight: 58)
                }
            }
            .buttonStyle(.glassProminent)
            .tint(staat.sessieStart == nil ? KlimTint.accent : .red)

            Spacer(minLength: 8)

            Button { nieuweSessie = true; gekozen = vandaag.isEmpty ? iso(Date()) : vandaag } label: {
                Image(systemName: "plus")
                    .font(.system(size: 26, weight: .medium))
                    .frame(width: 66, height: 58)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: UnevenRoundedRectangle(topLeadingRadius: 29, bottomLeadingRadius: 29, style: .continuous))
        }
        .padding(.bottom, 6)
    }

    private var paneel: some View {
        VStack {
            Spacer()
            VStack(alignment: .leading, spacing: 10) {
                Text(tijdRegel).font(.headline).frame(maxWidth: .infinity)
                if let blokken = staat.ik?.blokken {
                    ForEach(blokken) { blok in
                        Button {
                            staat.vink(blok.id)
                        } label: {
                            HStack {
                                Text(blok.naam)
                                Spacer()
                                if let min = staat.sessieBlokken[blok.id], min > 0 {
                                    Text("\(min) min").foregroundStyle(KlimTint.muted)
                                }
                            }
                            .padding(.horizontal, 14)
                            .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.glass)
                        .tint((staat.sessieBlokken[blok.id] ?? 0) > 0 ? .green : nil)
                    }
                }
                Button("Annuleer sessie", role: .destructive) {
                    Task { await staat.annuleerSessie(); toonPaneel = false }
                }
                .buttonStyle(.glass)
                Button("Sessie stoppen") {
                    let dag = staat.sessieStart.map { iso($0) } ?? vandaag
                    toonPaneel = false
                    nieuweSessie = false
                    gekozen = dag
                }
                .buttonStyle(.glassProminent)
            }
            .padding(16)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .padding(.horizontal, 16)
            .padding(.bottom, 88)
        }
    }

    private var timerTekst: String {
        guard let start = staat.sessieStart else { return "Start sessie" }
        let sec = max(0, Int(Date().timeIntervalSince(start)))
        return String(format: "%d:%02d", sec / 60, sec % 60)
    }

    private var tijdRegel: String {
        guard let start = staat.sessieStart else { return "" }
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return "\(f.string(from: start)) – \(f.string(from: Date()))"
    }

    private func sleutel(_ datum: Date) -> String {
        let cal = Calendar(identifier: .gregorian)
        return String(format: "%04d-%02d", cal.component(.year, from: datum), cal.component(.month, from: datum))
    }

    private func laad() async {
        guard let api = staat.api else { return }
        laden = true
        defer { laden = false }
        let nu = Date()
        let cal = Calendar(identifier: .gregorian)
        let start = cal.date(byAdding: .month, value: -6, to: nu) ?? nu
        do {
            let eerste = try await api.agenda(van: sleutel(start), aantal: 18)
            let vervolg = try await api.agenda(van: sleutel(cal.date(byAdding: .month, value: 12, to: start) ?? nu), aantal: 12)
            vandaag = eerste.vandaag
            var alle = eerste.maanden
            for m in vervolg.maanden where !alle.contains(where: { $0.id == m.id }) { alle.append(m) }
            maanden = alle
        } catch {
            staat.fout = error.localizedDescription
        }
    }

    /// Oneindig scrollen: aan het eind of begin komen er maanden bij.
    private func meer(vooruit: Bool, proxy: ScrollViewProxy?) async {
        guard !bezigMeer, let api = staat.api, let eerste = maanden.first, let laatste = maanden.last else { return }
        bezigMeer = true
        defer { bezigMeer = false }
        let cal = Calendar(identifier: .gregorian)
        func datum(_ id: String) -> Date? {
            let f = DateFormatter(); f.dateFormat = "yyyy-MM"; f.calendar = cal
            return f.date(from: id)
        }
        do {
            if vooruit {
                guard let d = datum(laatste.id).flatMap({ cal.date(byAdding: .month, value: 1, to: $0) }) else { return }
                let nieuw = try await api.agenda(van: sleutel(d), aantal: 12).maanden
                maanden += nieuw.filter { m in !maanden.contains(where: { $0.id == m.id }) }
            } else {
                guard let d = datum(eerste.id).flatMap({ cal.date(byAdding: .month, value: -12, to: $0) }) else { return }
                let nieuw = try await api.agenda(van: sleutel(d), aantal: 12).maanden.filter { m in !maanden.contains(where: { $0.id == m.id }) }
                guard !nieuw.isEmpty else { return }
                maanden = nieuw + maanden
                proxy?.scrollTo(eerste.id, anchor: .top)
            }
        } catch {}
    }

    private func iso(_ date: Date) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = TimeZone(identifier: "Europe/Amsterdam")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }
}

struct MaandRij: View {
    var maand: Maand
    var kies: (String) -> Void

    private static let dekking: [Double] = [0.05, 0.34, 0.40, 0.48, 0.56, 0.64, 0.72, 0.78, 0.84]
    private static let vandaagBlauw = Color(red: 0.498, green: 0.816, blue: 1)
    private let kolommen = Array(repeating: GridItem(.flexible(), spacing: 5), count: 7)

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            LazyVGrid(columns: kolommen, spacing: 5) {
                ForEach(maand.weken.flatMap { $0 }) { dag in cel(dag) }
            }
            .padding(7)
            .modifier(KlimKaart())
            // de maandnaam staat verticaal; als overlay, zodat hij de indeling niet beïnvloedt
            Color.clear
                .frame(width: 24, height: 1)
                .overlay(alignment: .topLeading) {
                    HStack(spacing: 5) {
                        Text(maand.naam.prefix(1).uppercased() + maand.naam.dropFirst())
                            .font(.system(size: 19, weight: .semibold))
                        Text(String(maand.jaar)).font(.system(size: 17)).foregroundStyle(KlimTint.muted)
                    }
                    .fixedSize()
                    .rotationEffect(.degrees(90), anchor: .topLeading)
                    .offset(x: 24, y: 6)
                }
        }
        .frame(maxWidth: .infinity)
    }

    private func cel(_ dag: DagCel) -> some View {
        let level = max(0, min(dag.level, 8))
        let basis = level > 0 ? KlimTint.hitte(level).opacity(Self.dekking[level]) : Color.white.opacity(0.05)
        let faseKleur = KlimTint.fase(dag.fase)
        return Button { kies(dag.datum) } label: {
            Text("\(dag.dag)")
                .font(.system(size: 18, weight: dag.vandaag ? .bold : .regular))
                .foregroundStyle(dag.vandaag ? Self.vandaagBlauw : (level >= 5 ? Color.white : KlimTint.tekst))
                .shadow(color: dag.vandaag ? Self.vandaagBlauw.opacity(0.9) : .clear, radius: 6)
                .frame(maxWidth: .infinity)
                .aspectRatio(1, contentMode: .fit)
                .background(basis, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.09), lineWidth: 1)
                }
                .overlay {
                    if dag.fase != nil || dag.vandaag {
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .strokeBorder(dag.fase != nil ? faseKleur.opacity(dag.vandaag ? 0.95 : 0.6) : Self.vandaagBlauw.opacity(0.8),
                                          lineWidth: dag.vandaag ? 2 : 1.5)
                            .shadow(color: dag.vandaag ? (dag.fase != nil ? faseKleur : Self.vandaagBlauw).opacity(0.7) : .clear, radius: 6)
                    }
                }
        }
        .buttonStyle(.plain)
    }
}
