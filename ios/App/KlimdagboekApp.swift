import SwiftUI

@main
struct KlimdagboekApp: App {
    init() {
        LogHaak.uitvoeren = { sleutel in await LiveActivityManager.shared.log(sleutel) }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}
