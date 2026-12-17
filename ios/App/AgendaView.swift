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
                    .padding(.horizontal, 12)
                    .padding(.top, 64)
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
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.glass)
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                Spacer()
                balk
            }

            if toonPaneel { paneel }
        }
        .task { await staat.verversIk() }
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
        GlassEffectContainer(spacing: 20) {
            HStack(spacing: 20) {
                Button { bestemming = .workouts } label: {
                    Image(systemName: "dumbbell.fill").frame(width: 52, height: 52)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)

                Button {
                    if staat.sessieStart == nil {
                        Task { await staat.startSessie() }
                    } else {
                        toonPaneel.toggle()
                    }
                } label: {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        HStack(spacing: 8) {
                            Image(systemName: staat.sessieStart == nil ? "play.fill" : "timer")
                            Text(timerTekst).monospacedDigit()
                        }
                        .font(.headline)
                        .padding(.horizontal, 8)
                        .frame(height: 52)
                    }
                }
                .buttonStyle(.glassProminent)
                .tint(staat.sessieStart == nil ? KlimTint.accent : .red)

                Button { gekozen = vandaag.isEmpty ? iso(Date()) : vandaag } label: {
                    Image(systemName: "plus").frame(width: 52, height: 52)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
            }
        }
        .padding(.bottom, 8)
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

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(spacing: 5) {
                ForEach(Array(maand.weken.enumerated()), id: \.offset) { _, week in
                    HStack(spacing: 5) {
                        ForEach(week) { dag in
                            Button { kies(dag.datum) } label: {
                                Text("\(dag.dag)")
                                    .font(.callout.weight(dag.vandaag ? .bold : .regular))
                                    .frame(maxWidth: .infinity)
                                    .aspectRatio(1, contentMode: .fit)
                                    .foregroundStyle(dag.level >= 5 ? Color.white : (dag.level > 0 ? Color(red: 0.11, green: 0.11, blue: 0.10) : KlimTint.tekst))
                                    .background(KlimTint.hitte(dag.level), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .strokeBorder(KlimTint.fase(dag.fase), lineWidth: dag.fase == nil ? 0 : 1.5)
                                    }
                                    .overlay {
                                        if dag.vandaag {
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .strokeBorder(Color.white.opacity(0.9), lineWidth: 1.5)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                        if week.count < 7 {
                            ForEach(0..<(7 - week.count), id: \.self) { _ in Color.clear.aspectRatio(1, contentMode: .fit) }
                        }
                    }
                }
            }
            Text(maand.naam.prefix(1).uppercased() + maand.naam.dropFirst())
                .font(.subheadline.weight(.semibold))
                .fixedSize()
                .frame(width: 18)
                .rotationEffect(.degrees(90))
                .padding(.top, 8)
        }
    }
}
