import AVFoundation

/// 挑選聽起來最自然的英文語音。
enum VoiceCatalog {
    static let storageKey = "voiceIdentifier"

    /// 可用的英文語音，擬真程度高的在前；排除搞笑音效與機械音。
    static func voices() -> [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter {
                $0.language.hasPrefix("en")
                    && $0.voiceTraits.isDisjoint(with: [.isNoveltyVoice, .isPersonalVoice])
                    && !$0.identifier.contains("eloquence")
                    && !$0.identifier.contains("speech.synthesis.voice")
            }
            .sorted {
                if $0.quality != $1.quality { return $0.quality.rawValue > $1.quality.rawValue }
                if rank($0.language) != rank($1.language) { return rank($0.language) < rank($1.language) }
                return $0.name < $1.name
            }
    }

    /// 使用者選的語音；未選或已移除時，用目前品質最好的。
    static func current() -> AVSpeechSynthesisVoice? {
        if let id = UserDefaults.standard.string(forKey: storageKey), !id.isEmpty,
           let voice = AVSpeechSynthesisVoice(identifier: id) {
            return voice
        }
        let best = voices().first
        // 都只有基本品質時，沿用系統預設。
        return best.map { $0.quality == .default } ?? true ? AVSpeechSynthesisVoice(language: "en-US") : best
    }

    private static func rank(_ language: String) -> Int {
        ["en-US", "en-GB", "en-AU"].firstIndex(of: language) ?? 3
    }
}

extension AVSpeechSynthesisVoice {
    var isNatural: Bool { quality != .default }

    var detail: String {
        let region = Locale(identifier: "zh-Hant").localizedString(forRegionCode: String(language.suffix(2))) ?? language
        let level = switch quality {
        case .premium: "高級"
        case .enhanced: "增強"
        default: "基本"
        }
        return "\(region) · \(level)"
    }
}
