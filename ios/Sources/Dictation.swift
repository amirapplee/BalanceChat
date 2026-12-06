import Foundation
import AVFoundation
import Speech

/// تبدیل گفتار فارسی به متن با میکروفون
@MainActor
final class Dictation: ObservableObject {
    @Published var listening = false
    @Published var error: String?

    private var engine: AVAudioEngine?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?

    func toggle(onText: @escaping (String) -> Void) {
        if listening { stop() } else { start(onText: onText) }
    }

    private func start(onText: @escaping (String) -> Void) {
        SFSpeechRecognizer.requestAuthorization { status in
            DispatchQueue.main.async {
                guard status == .authorized else {
                    self.error = "دسترسی به شناخت گفتار داده نشد (تنظیمات > حریم خصوصی > Speech Recognition)"
                    return
                }
                AVAudioSession.sharedInstance().requestRecordPermission { ok in
                    DispatchQueue.main.async {
                        guard ok else {
                            self.error = "دسترسی به میکروفون داده نشد (تنظیمات > حریم خصوصی > میکروفون)"
                            return
                        }
                        self.begin(onText: onText)
                    }
                }
            }
        }
    }

    private func begin(onText: @escaping (String) -> Void) {
        do {
            let engine = AVAudioEngine()
            self.engine = engine

            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let req = SFSpeechAudioBufferRecognitionRequest()
            req.shouldReportPartialResults = true
            request = req

            guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "fa-IR")) ?? SFSpeechRecognizer() else {
                self.error = "شناخت گفتار در دسترس نیست"
                stop()
                return
            }

            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                req.append(buffer)
            }

            engine.prepare()
            try engine.start()
            listening = true

            task = recognizer.recognitionTask(with: req) { result, err in
                DispatchQueue.main.async {
                    if let r = result { onText(r.bestTranscription.formattedString) }
                    if err != nil || (result?.isFinal ?? false) { self.stop() }
                }
            }
        } catch {
            self.error = "شروع شنیدن ناموفق: \(error.localizedDescription)"
            stop()
        }
    }

    func stop() {
        engine?.stop()
        engine?.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        engine = nil
        request = nil
        task = nil
        listening = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
