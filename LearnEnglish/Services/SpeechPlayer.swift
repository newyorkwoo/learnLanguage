import AVFoundation
import LessonCore
import Observation

/// 朗讀英文句子，並記錄目前唸到哪一句。
@MainActor
@Observable
final class SpeechPlayer: NSObject, AVSpeechSynthesizerDelegate {
    private(set) var currentID: SentencePair.ID?
    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private var queue: [SentencePair] = []
    @ObservationIgnored private var current: AVSpeechUtterance?
    @ObservationIgnored private var rate = AVSpeechUtteranceDefaultSpeechRate
    @ObservationIgnored private var voice: AVSpeechSynthesisVoice?

    var isPlaying: Bool { currentID != nil }

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func play(_ pairs: [SentencePair], slow: Bool) {
        stop()
        // 靜音模式下仍可播放
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        rate = AVSpeechUtteranceDefaultSpeechRate * (slow ? 0.78 : 0.95)
        voice = VoiceCatalog.current()
        queue = pairs.filter { !$0.english.isEmpty }
        playNext()
    }

    func stop() {
        queue = []
        current = nil
        currentID = nil
        synthesizer.stopSpeaking(at: .immediate)
    }

    private func playNext() {
        guard !queue.isEmpty else {
            current = nil
            currentID = nil
            return
        }
        let pair = queue.removeFirst()
        let utterance = AVSpeechUtterance(string: pair.english)
        utterance.voice = voice
        utterance.rate = rate
        // 句與句之間留一點換氣的空檔
        utterance.postUtteranceDelay = 0.45
        current = utterance
        currentID = pair.id
        synthesizer.speak(utterance)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let finished = ObjectIdentifier(utterance)
        Task { @MainActor in
            // 忽略已被取消或取代的句子
            guard let current, ObjectIdentifier(current) == finished else { return }
            playNext()
        }
    }
}
