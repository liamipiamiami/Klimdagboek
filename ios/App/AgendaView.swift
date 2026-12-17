import SwiftUI

struct AgendaScherm: View {
    @Environment(AppStaat.self) private var staat
    @State private var maanden: [Maand] = []
    @State private var vandaag = ""
    @State private var laden = false
    @State private var gekozen: String?
    @State private var toonPaneel = false
    @State private var bestemming: Bestemming?

    enum Bestemming: Identifiable {
        case workouts, fases, coach, account
        var id: String {
            switch self {
            case .workouts: return "workouts"
            case .fases: return "fases"
            case .coach: return "coach"
            case .account: return "account"
            }
        }
    }

    var body: some View {
        ZStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 22) {
                        ForEach(maanden) { maand in
                            MaandRij(maand: maand) { gekozen = $0 }
                                .id(maand.id)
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
                }
            }

            VStack {
                HStack {
                    Spacer()
                    Menu {
                        Button("Account", systemImage: "person") { bestemming = .account }
                        Button("Fases", systemImage: "circle.hexagongrid") { bestemming = .fases }
                        Button("AI-coach", systemImage: "sparkles") { bestemming = .coach }
                        Button("Uitloggen", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                            Task { await staat.uitloggen() }
                        }
                    } label: {
                        Image(systemName: "person.crop.circle.fill")
                            .font(.title2)
                            .frame(width: 50, height: 50)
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

            Button { gekozen = vandaag.isEmpty ? iso(Date()) : vandaag } label: {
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
                    }
                }
                Button("Annuleer sessie", role: .destructive) {
                    Task { await staat.annuleerSessie(); toonPaneel = false }
                }
                .buttonStyle(.glass)
                Button("Sessie stoppen") {
                    let dag = staat.sessieStart.map { iso($0) } ?? vandaag
                    toonPaneel = false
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

    private func laad() async {
        guard let api = staat.api else { return }
        laden = true
        defer { laden = false }
        let nu = Date()
        let cal = Calendar(identifier: .gregorian)
        let van = String(format: "%04d-%02d", cal.component(.year, from: nu), cal.component(.month, from: nu) - 0)
        // twee maanden terug
        let start = cal.date(byAdding: .month, value: -2, to: nu) ?? nu
        let sleutel = String(format: "%04d-%02d", cal.component(.year, from: start), cal.component(.month, from: start))
        do {
            let agenda = try await api.agenda(van: sleutel, aantal: 6)
            maanden = agenda.maanden
            vandaag = agenda.vandaag
        } catch {
            staat.fout = error.localizedDescription
        }
        _ = van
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

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(spacing: 5) {
                ForEach(Array(maand.weken.enumerated()), id: \.offset) { _, week in
                    HStack(spacing: 5) {
                        ForEach(week) { dag in cel(dag) }
                        if week.count < 7 {
                            ForEach(0..<(7 - week.count), id: \.self) { _ in Color.clear.aspectRatio(1, contentMode: .fit) }
                        }
                    }
                }
            }
            .padding(7)
            .modifier(KlimKaart())
            HStack(spacing: 5) {
                Text(maand.naam.prefix(1).uppercased() + maand.naam.dropFirst())
                    .font(.system(size: 19, weight: .semibold))
                Text(String(maand.jaar)).font(.system(size: 17)).foregroundStyle(KlimTint.muted)
            }
            .fixedSize()
            .rotationEffect(.degrees(90), anchor: .topLeading)
            .offset(x: 24, y: 6)
            .frame(width: 24, height: 0, alignment: .topLeading)
        }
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
