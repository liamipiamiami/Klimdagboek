import AppIntents

/// De app vult dit bij het starten in; de widget zelf voert niets uit.
enum LogHaak {
    static var uitvoeren: (@MainActor (String) async -> Void)?
}

/// Knop in de Live Activity. iOS voert een LiveActivityIntent in het app-proces uit, ook met een vergrendeld scherm.
@available(iOS 17.0, *)
struct LogOnderdeelIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Log onderdeel"

    @Parameter(title: "Onderdeel")
    var sleutel: String

    init() {}
    init(sleutel: String) { self.sleutel = sleutel }

    func perform() async throws -> some IntentResult {
        await LogHaak.uitvoeren?(sleutel)
        return .result()
    }
}
