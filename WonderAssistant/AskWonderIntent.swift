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
                "Ask Wonder \(\.$question)",
                "Ask Wonder Assistant \(\.$question)",
                "Hey Wonder \(\.$question)",
                "Tell Wonder \(\.$question)"
            ],
            shortTitle: "Ask Wonder",
            systemImageName: "waveform"
        )
    }
}
