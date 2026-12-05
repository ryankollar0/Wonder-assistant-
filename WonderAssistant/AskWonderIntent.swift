import AppIntents
import Foundation

/// “Hey Siri, ask Wonder …” — the closest legal substitute for an always-on wake word.
/// App Intents require iOS 16, so these types stay out of the iOS 15 launch path.
@available(iOS 16.0, *)
struct AskWonderIntent: AppIntent {
    static var title: LocalizedStringResource = "Ask Wonder"
    static var description = IntentDescription("Ask Wonder Assistant a question or give it a command.")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Question")
    var question: String?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let heard = question?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !heard.isEmpty {
            await MainActor.run {
                PilotNativeHost.shared.pendingHeard = heard
            }
        }
        return .result(dialog: "Opening Wonder Assistant to handle that.")
    }
}

/// Opens Wonder. Phrases cannot take a free-form String: Xcode 26 only allows AppEntity or AppEnum
/// parameters inside an App Shortcut utterance, and a bare “Hey Wonder” phrase is rejected because
/// every utterance must include the application name once. Siri hears “Ask Wonder Assistant”.
@available(iOS 16.0, *)
struct OpenWonderIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Wonder"
    static var description = IntentDescription("Open Wonder Assistant.")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        return .result()
    }
}

@available(iOS 16.0, *)
struct WonderAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenWonderIntent(),
            phrases: [
                "Ask \(.applicationName)",
                "Open \(.applicationName)",
                "Talk to \(.applicationName)"
            ],
            shortTitle: "Ask Wonder",
            systemImageName: "waveform"
        )
    }
}
