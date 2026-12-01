import AppIntents
import Foundation

/// “Hey Siri, ask Wonder …” — the closest legal substitute for an always-on wake word.
struct AskWonderIntent: AppIntent {
    static var title: LocalizedStringResource = "Ask Wonder"
    static var description = IntentDescription("Ask Wonder Assistant a question or give it a command.")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Question")
    var question: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await MainActor.run {
            PilotNativeHost.shared.pendingHeard = question
        }
        return .result(dialog: "Opening Wonder Assistant to handle that.")
    }
}

struct WonderAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AskWonderIntent(),
            phrases: [
                // Xcode 26 rejects a bare “Hey Wonder” phrase: each utterance needs ${applicationName} once.
                // Siri hears “Ask Wonder Assistant …” because that is the app’s display name.
                "Ask \(.applicationName) \(\.$question)",
                "Tell \(.applicationName) \(\.$question)",
                "Ask \(.applicationName) to \(\.$question)"
            ],
            shortTitle: "Ask Wonder",
            systemImageName: "waveform"
        )
    }
}
