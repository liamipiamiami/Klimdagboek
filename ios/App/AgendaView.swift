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
    @State private var toonVandaag = false
    @State private var vandaagMaandId: String?
    @State private var venster: CGFloat = 800
    @State private var metingen: [MaandMeet] = []
    @State private var magBijladen = false
    @State private var vragen: VragenContext?
    @State private var korteSessie = false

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
        GeometryReader { geo in
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 22) {
                        Color.clear.frame(height: 1).id("ouder").onAppear {
                            guard magBijladen else { return }
                            Task { await meer(vooruit: false, proxy: proxy) }
                        }
                        ForEach(maanden) { maand in
                            MaandRij(maand: maand) { nieuweSessie = false; gekozen = $0 }
                                .id(maand.id)
                                .onAppear {
                                    if magBijladen, maand.id == maanden.last?.id { Task { await meer(vooruit: true, proxy: nil) } }
                                }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 6)
                    .padding(.bottom, 16)
                }
                .coordinateSpace(name: "agenda")
                .onPreferenceChange(MaandYKey.self) { metingen = $0; herberekenVandaag() }
                .background {
                    GeometryReader { zicht in
                        Color.clear
                            .onAppear { venster = zicht.size.height }
                            .onChange(of: zicht.size.height) { _, hoogte in venster = hoogte; herberekenVandaag() }
                    }
                }
                .safeAreaInset(edge: .top, spacing: 0) { profiel }
                .safeAreaInset(edge: .bottom, spacing: 4) {
                    VStack(spacing: 8) {
                        if toonVandaag {
                            Button {
                                if let id = vandaagMaandId {
                                    withAnimation(.smooth) { proxy.scrollTo(id, anchor: .top) }
                                }
                            } label: {
                                Text("Vandaag")
                                    .font(.system(size: 16, weight: .semibold))
                                    .padding(.horizontal, 8)
                            }
                            .buttonStyle(.glass)
                        }
                        balk
                    }
                }
                .overlay { if toonPaneel { paneel } }
                .task {
                    await laad()
                    if let id = vandaagMaandId {
                        proxy.scrollTo(id, anchor: .top)
                    }
                    try? await Task.sleep(for: .milliseconds(400))
                    if let id = vandaagMaandId {
                        proxy.scrollTo(id, anchor: .top)
                    }
                    magBijladen = true
                    startKlaar = true
                    herberekenVandaag()
                }
            }
            .onAppear { venster = geo.size.height }
            .onChange(of: geo.size.height) { _, hoogte in venster = hoogte }
        }
        .task { await staat.verversIk() }
        .onChange(of: gekozen) { _, nieuw in if nieuw == nil { Task { await laad() } } }
        .onChange(of: bestemming?.id) { _, nieuw in if nieuw == nil { Task { await laad() } } }
        .sheet(isPresented: Binding(get: { gekozen != nil }, set: { if !$0 { gekozen = nil; nieuweSessie = false } })) {
            NavigationStack {
                if let gekozen {
                    if nieuweSessie {
                        let sessieDag = staat.sessieStart.map { iso($0) }
                        SessieScherm(
                            datum: gekozen,
                            nieuw: true,
                            blokkenVanSessie: sessieDag == gekozen ? staat.sessieBlokken : [:],
                            concept: sessieDag == gekozen ? staat.sessieId : nil
                        ) {
                            staat.sessieStart = nil
                            staat.sessieId = nil
                            staat.sessieBlokken = [:]
                        }
                    } else {
                        DagLijst(datum: gekozen)
                    }
                }
            }
            .presentationDetents([.large])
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
        .fullScreenCover(item: $vragen) { ctx in
            VragenlijstScherm(context: ctx)
        }
        .alert("Korte sessie", isPresented: $korteSessie) {
            Button("Stoppen zonder vragenlijst", role: .destructive) {
                Task { await staat.annuleerSessie(); toonPaneel = false }
            }
            Button("Doorgaan", role: .cancel) {}
        } message: {
            Text("Deze sessie duurt nog geen minuut.")
        }
        .alert("Klimdagboek", isPresented: Binding(get: { staat.fout != nil }, set: { if !$0 { staat.fout = nil } })) {
            Button("Oké", role: .cancel) { staat.fout = nil }
        } message: {
            Text(staat.fout ?? "")
        }
    }

    private var profiel: some View {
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
                        .frame(width: 44, height: 44).clipShape(Circle())
                } else {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.title3)
                        .frame(width: 44, height: 44)
                }
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
        }
        .padding(.horizontal, 12)
        .padding(.top, 2)
        .padding(.bottom, 4)
    }

    /// Past op een iPhone 13 mini, ook met Display Zoom: de zijknoppen blijven binnen het scherm.
    private var balk: some View {
        HStack(spacing: 6) {
            Button { bestemming = .workouts } label: {
                Image(systemName: "dumbbell.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 48, height: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: Circle())

            Button {
                if staat.sessieStart == nil {
                    Task { await staat.startSessie() }
                } else {
                    toonPaneel.toggle()
                }
            } label: {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    HStack(spacing: 6) {
                        Image(systemName: staat.sessieStart == nil ? "play.fill" : "timer")
                        Text(timerTekst)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .font(.system(size: 16, weight: .semibold))
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity, minHeight: 48)
                }
            }
            .buttonStyle(.glassProminent)
            .tint(staat.sessieStart == nil ? KlimTint.accent : .red)

            Button { nieuweSessie = true; gekozen = vandaag.isEmpty ? iso(Date()) : vandaag } label: {
                Image(systemName: "plus")
                    .font(.system(size: 22, weight: .medium))
                    .frame(width: 48, height: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: Circle())
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 4)
    }

    private static let blokKleuren: [Color] = [
        Color(red: 0.55, green: 0.40, blue: 0.96), Color(red: 0.30, green: 0.64, blue: 1),
        Color(red: 0.31, green: 0.84, blue: 0.54), Color(red: 1, green: 0.64, blue: 0.23),
        Color(red: 1, green: 0.37, blue: 0.45), Color(red: 0.95, green: 0.80, blue: 0.30),
    ]

    /// Minuten sinds de laatste tik: die gaan naar het blok waarop je nu tikt.
    private var teVerdelen: Int {
        guard let start = staat.sessieStart else { return 0 }
        return max(0, Int(Date().timeIntervalSince(staat.laatstBlok ?? start) / 60))
    }

    private var verdeeld: Int { staat.sessieBlokken.values.reduce(0, +) }

    private var paneel: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.28)
                .ignoresSafeArea()
                .onTapGesture { toonPaneel = false }
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                VStack(spacing: 14) {
                    VStack(spacing: 4) {
                        Text(tijdRegel).font(.system(size: 20, weight: .semibold)).monospacedDigit()
                        Text("Nog te verdelen: \(teVerdelen) min")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(teVerdelen > 0 ? KlimTint.accent : KlimTint.muted)
                        Text("Tik op een blok om die tijd eraan toe te voegen")
                            .font(.system(size: 13)).foregroundStyle(KlimTint.muted)
                    }
                    verdeelBalk
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(Array((staat.ik?.blokken ?? []).enumerated()), id: \.offset) { i, blok in
                            blokKnop(blok, kleur: Self.blokKleuren[i % Self.blokKleuren.count])
                        }
                    }
                    HStack(spacing: 10) {
                        Button(role: .destructive) {
                            Task { await staat.annuleerSessie(); toonPaneel = false }
                        } label: {
                            Text("Annuleer").font(.system(size: 17, weight: .semibold)).frame(maxWidth: .infinity, minHeight: 50)
                        }
                        .buttonStyle(.glass)
                        Button {
                            guard staat.sessieStart != nil else { return }
                            if let start = staat.sessieStart, Date().timeIntervalSince(start) < 60 {
                                korteSessie = true
                                return
                            }
                            if let ctx = staat.pakVoorVragen() {
                                toonPaneel = false
                                vragen = ctx
                            }
                        } label: {
                            Text("Sessie stoppen").font(.system(size: 17, weight: .semibold)).frame(maxWidth: .infinity, minHeight: 50)
                        }
                        .buttonStyle(.glassProminent)
                    }
                }
                .padding(16)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
        }
    }

    /// Balk met de tijd per blok en, grijs, de tijd die nog verdeeld moet worden.
    private var verdeelBalk: some View {
        let blokken = staat.ik?.blokken ?? []
        let totaal = CGFloat(max(1, verdeeld + teVerdelen))
        return GeometryReader { geo in
            HStack(spacing: 2) {
                ForEach(Array(blokken.enumerated()), id: \.offset) { i, blok in
                    let min = staat.sessieBlokken[blok.id] ?? 0
                    if min > 0 {
                        Capsule()
                            .fill(Self.blokKleuren[i % Self.blokKleuren.count])
                            .frame(width: max(8, geo.size.width * CGFloat(min) / totaal))
                    }
                }
                Capsule().fill(Color.white.opacity(teVerdelen > 0 ? 0.22 : 0.08)).frame(maxWidth: .infinity)
            }
        }
        .frame(height: 10)
    }

    private func blokKnop(_ blok: BlokSoort, kleur: Color) -> some View {
        let min = staat.sessieBlokken[blok.id] ?? 0
        return Button {
            staat.vink(blok.id)
        } label: {
            VStack(spacing: 3) {
                HStack(spacing: 6) {
                    if min > 0 { Circle().fill(kleur).frame(width: 8, height: 8) }
                    Text(blok.naam).font(.system(size: 17, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                }
                Text(min > 0 ? "\(min) min" : "–").font(.system(size: 14)).foregroundStyle(KlimTint.muted)
            }
            .frame(maxWidth: .infinity, minHeight: 58)
        }
        .buttonStyle(.glass)
    }

    private var timerTekst: String {
        guard let start = staat.sessieStart else { return "Start sessie" }
        let sec = max(0, Int(Date().timeIntervalSince(start)))
        if sec >= 3600 { return String(format: "%d:%02d:%02d", sec / 3600, (sec / 60) % 60, sec % 60) }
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
        do {
            let geladen = try await api.agenda(van: sleutel(nu), aantal: 14)
            vandaag = geladen.vandaag
            maanden = geladen.maanden
            vandaagMaandId = geladen.maanden.first { $0.weken.flatMap { $0 }.contains(where: \.vandaag) }?.id
            herberekenVandaag()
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

    /// De knop verschijnt zodra de maand van vandaag uit beeld is, ook als die door lui scrollen niet meer geladen is.
    private func herberekenVandaag() {
        guard startKlaar, let id = vandaagMaandId else { return }
        guard let f = metingen.first(where: { $0.id == id }) else {
            toonVandaag = !metingen.isEmpty
            return
        }
        toonVandaag = f.minY + f.hoogte < 8 || f.minY > venster - 12
    }

    private func iso(_ date: Date) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = TimeZone(identifier: "Europe/Amsterdam")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }
}

struct MaandMeet: Equatable {
    var id: String
    var minY: CGFloat
    var hoogte: CGFloat
}

struct MaandYKey: PreferenceKey {
    static var defaultValue: [MaandMeet] = []
    static func reduce(value: inout [MaandMeet], nextValue: () -> [MaandMeet]) {
        value.append(contentsOf: nextValue())
    }
}

/// Draait een label een kwartslag en laat het in de layout alleen de hoogte van de tekst breed zijn.
struct Gekanteld: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let size = child.sizeThatFits(.unspecified)
        return CGSize(width: size.height, height: size.width)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let child = subviews.first else { return }
        child.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: .unspecified)
    }
}

struct MaandRij: View {
    var maand: Maand
    var kies: (String) -> Void

    private static let dekking: [Double] = [0.05, 0.34, 0.40, 0.48, 0.56, 0.64, 0.72, 0.78, 0.84]
    private static let vandaagBlauw = Color(red: 0.498, green: 0.816, blue: 1)

    /// De dagen in rijen van zeven (1 t/m 7 op de eerste rij, zoals op de website).
    private var rijen: [[DagCel]] {
        let alle = maand.weken.flatMap { $0 }
        return stride(from: 0, to: alle.count, by: 7).map { Array(alle[$0..<min($0 + 7, alle.count)]) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(maand.naam.prefix(1).uppercased() + maand.naam.dropFirst()) \(String(maand.jaar))")
                .font(.system(size: 22, weight: .bold))
                .padding(.leading, 6)
            raster
                .padding(7)
                .frame(maxWidth: .infinity)
                .modifier(KlimKaart(radius: 20))
        }
        .background {
            GeometryReader { geo in
                Color.clear.preference(
                    key: MaandYKey.self,
                    value: [MaandMeet(id: maand.id, minY: geo.frame(in: .named("agenda")).minY, hoogte: geo.size.height)]
                )
            }
        }
    }

    /// Zeven gelijke vierkanten per rij, met dezelfde afronding als de website (13 pt, niet rond).
    private var raster: some View {
        VStack(spacing: 5) {
            ForEach(Array(rijen.enumerated()), id: \.offset) { _, rij in
                HStack(spacing: 5) {
                    ForEach(rij) { dag in cel(dag) }
                    ForEach(0..<(7 - rij.count), id: \.self) { _ in
                        Color.clear.aspectRatio(1, contentMode: .fit)
                    }
                }
            }
        }
    }

    private func cel(_ dag: DagCel) -> some View {
        let level = max(0, min(dag.level, 8))
        let basis = level > 0 ? KlimTint.hitte(level).opacity(Self.dekking[level]) : Color.white.opacity(0.05)
        let faseKleur = KlimTint.fase(dag.fase)
        return Button { kies(dag.datum) } label: {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    Text("\(dag.dag)")
                        .font(.system(size: 15, weight: dag.vandaag ? .bold : .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(dag.vandaag ? Self.vandaagBlauw : (level >= 5 ? Color.white : KlimTint.tekst))
                        .shadow(color: dag.vandaag ? Self.vandaagBlauw.opacity(0.9) : .clear, radius: 6)
                }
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
