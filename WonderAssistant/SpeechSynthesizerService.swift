import AVFoundation
import Foundation

/// AVSpeechSynthesizer talk-back, with word-boundary events so the talking face can lip-sync.
final class SpeechSynthesizerService: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = SpeechSynthesizerService()

    weak var emitter: NativeBridge?
    var onAndroidEvent: (([String: Any]) -> Void)?
    var currentUtteranceId: String = ""

    private let synth = AVSpeechSynthesizer()
    private var currentText = ""
    private var speaking = false

    private override init() {
        super.init()
        synth.delegate = self
    }

    func speak(text: String, rate: CGFloat, pitch: CGFloat, lang: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            emitAndroid(["type": "tts.end", "spoke": false])
            return
        }
        stop(emitEnd: false)
        currentText = trimmed
        speaking = true

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(
                .playAndRecord,
                mode: .spokenAudio,
                options: [.defaultToSpeaker, .allowBluetoothHFP, .allowBluetoothA2DP, .duckOthers]
            )
            try session.setActive(true, options: [])
        } catch {
            NSLog("Wonder Assistant: TTS audio session failed: \(error.localizedDescription)")
        }

        let utterance = AVSpeechUtterance(string: trimmed)
        utterance.voice = pickVoice(lang: lang.isEmpty ? "en-US" : lang)
        // AVSpeechUtterance default rate is 0.5; the web layer uses ~1.02 relative to SpeechSynthesis.
        let webRate = max(0.5, min(2.0, rate))
        utterance.rate = Float(AVSpeechUtteranceDefaultSpeechRate) * Float(webRate)
        utterance.pitchMultiplier = Float(max(0.5, min(2.0, pitch)))
        utterance.preUtteranceDelay = 0
        utterance.postUtteranceDelay = 0
        synth.speak(utterance)
    }

    func stop() {
        stop(emitEnd: true)
    }

    private func stop(emitEnd: Bool) {
        if synth.isSpeaking || speaking {
            synth.stopSpeaking(at: .immediate)
        }
        speaking = false
        currentText = ""
        if emitEnd {
            emitAndroid(["type": "tts.end", "spoke": false, "cancelled": true])
        }
    }

    private func pickVoice(lang: String) -> AVSpeechSynthesisVoice? {
        let preferredNames = ["Samantha", "Karen", "Moira", "Nicky", "Susan"]
        let voices = AVSpeechSynthesisVoice.speechVoices()
        for name in preferredNames {
            if let match = voices.first(where: { $0.name.localizedCaseInsensitiveContains(name) && $0.language.hasPrefix("en") }) {
                return match
            }
        }
        if let exact = AVSpeechSynthesisVoice(language: lang) { return exact }
        if let en = AVSpeechSynthesisVoice(language: "en-US") { return en }
        return voices.first
    }

    // MARK: AVSpeechSynthesizerDelegate

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        speaking = true
        emitAndroid(["type": "tts.start", "text": utterance.speechString])
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString characterRange: NSRange, utterance: AVSpeechUtterance) {
        let start = characterRange.location
        let end = characterRange.location + characterRange.length
        emitAndroid(["type": "tts.word", "start": start, "end": end, "name": "word"])
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        speaking = false
        emitAndroid(["type": "tts.end", "spoke": true])
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        speaking = false
        emitAndroid(["type": "tts.end", "spoke": false, "cancelled": true])
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didPause utterance: AVSpeechUtterance) {}

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didContinue utterance: AVSpeechUtterance) {}

    private func emitAndroid(_ event: [String: Any]) {
        emitter?.emit(event)
        var ev = event
        ev["utteranceId"] = currentUtteranceId
        onAndroidEvent?(ev)
    }
}
