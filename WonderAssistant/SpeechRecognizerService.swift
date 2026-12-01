import AVFoundation
import Foundation
import Speech

/// On-device-first speech recognition (SFSpeechRecognizer) exposed to the web layer.
final class SpeechRecognizerService: NSObject, SFSpeechRecognizerDelegate {
    static let shared = SpeechRecognizerService()

    weak var emitter: NativeBridge?
    var onAndroidEvent: (([String: Any]) -> Void)?

    private var recognizer: SFSpeechRecognizer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private let engine = AVAudioEngine()
    private var continuous = false
    private var wantListening = false
    private var lang = "en-US"
    private var forceNetwork = false

    private override init() {
        super.init()
    }

    func start(continuous: Bool, lang: String) {
        self.continuous = continuous
        self.lang = lang.isEmpty ? "en-US" : lang
        self.forceNetwork = false
        wantListening = true
        DispatchQueue.main.async {
            self.requestPermissionsAndStart()
        }
    }

    func stop() {
        wantListening = false
        DispatchQueue.main.async {
            self.stopEngine(emitEnd: true)
        }
    }

    private func requestPermissionsAndStart() {
        SFSpeechRecognizer.requestAuthorization { [weak self] speechStatus in
            AVAudioSession.sharedInstance().requestRecordPermission { micOK in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    guard self.wantListening else { return }
                    guard speechStatus == .authorized else {
                        let err: String
                        switch speechStatus {
                        case .denied: err = "not-allowed"
                        case .restricted: err = "not-allowed"
                        case .notDetermined: err = "not-allowed"
                        default: err = "not-allowed"
                        }
                        self.emit(["type": "speech.error", "error": err])
                        self.emit(["type": "speech.end"])
                        return
                    }
                    guard micOK else {
                        self.emit(["type": "speech.error", "error": "not-allowed"])
                        self.emit(["type": "speech.end"])
                        return
                    }
                    self.beginListening()
                }
            }
        }
    }

    private func beginListening() {
        stopEngine(emitEnd: false)
        let locale = Locale(identifier: lang)
        recognizer = SFSpeechRecognizer(locale: locale) ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
        recognizer?.delegate = self
        guard let recognizer = recognizer, recognizer.isAvailable else {
            emit(["type": "speech.error", "error": "service-not-allowed"])
            emit(["type": "speech.end"])
            return
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        if !forceNetwork && recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }
        self.request = request

        do {
            try activateAudio()
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
                self?.request?.append(buffer)
            }
            engine.prepare()
            try engine.start()
        } catch {
            emit(["type": "speech.error", "error": "audio-capture"])
            emit(["type": "speech.end"])
            return
        }

        if !self.forceNetwork {
            emit(["type": "speech.start"])
        }
        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            guard let self = self else { return }
            if let result = result {
                let text = result.bestTranscription.formattedString.trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty {
                    if result.isFinal {
                        self.emit(["type": "speech.result", "text": text])
                    } else {
                        self.emit(["type": "speech.interim", "text": text])
                    }
                }
                if result.isFinal && !self.continuous {
                    self.wantListening = false
                    self.stopEngine(emitEnd: true)
                    return
                }
            }
            if let error = error {
                let ns = error as NSError
                // Cancellation is expected when we stop.
                if ns.domain == "kAFAssistantErrorDomain" && ns.code == 216 { return }
                if ns.code == 301 { return } // recognition canceled
                // On-device model missing or unavailable — fall back to Apple's speech service.
                if self.wantListening && !self.forceNetwork && request.requiresOnDeviceRecognition {
                    self.forceNetwork = true
                    self.beginListening()
                    return
                }
                if self.wantListening && self.continuous {
                    self.emit(["type": "speech.error", "error": "aborted"])
                    self.restartAfterDelay()
                    return
                }
                self.emit(["type": "speech.error", "error": ns.localizedDescription])
                self.wantListening = false
                self.stopEngine(emitEnd: true)
            }
        }
    }

    private func restartAfterDelay() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self = self, self.wantListening, self.continuous else { return }
            self.beginListening()
        }
    }

    private func stopEngine(emitEnd: Bool) {
        task?.cancel()
        task = nil
        request?.endAudio()
        request = nil
        if engine.isRunning {
            engine.stop()
        }
        engine.inputNode.removeTap(onBus: 0)
        if emitEnd {
            emit(["type": "speech.end"])
        }
    }

    private func activateAudio() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(
            .playAndRecord,
            mode: .measurement,
            options: [.defaultToSpeaker, .allowBluetoothHFP, .allowBluetoothA2DP, .duckOthers]
        )
        try session.setActive(true, options: .notifyOthersOnDeactivation)
    }

    private func emit(_ event: [String: Any]) {
        emitter?.emit(event)
        onAndroidEvent?(event)
    }

    func speechRecognizer(_ speechRecognizer: SFSpeechRecognizer, availabilityDidChange available: Bool) {
        if !available && wantListening {
            emit(["type": "speech.error", "error": "service-not-allowed"])
        }
    }
}
