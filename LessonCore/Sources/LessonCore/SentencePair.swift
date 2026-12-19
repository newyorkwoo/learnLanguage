import Foundation

/// 一組上下對照：一句（或數句）英文與對應的中文。
public struct SentencePair: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var english: String
    public var chinese: String
    /// 對齊時信心不足，建議使用者確認。
    public var needsReview: Bool
    /// AI 修正前的辨識原文；未修正時為 nil。
    public var originalEnglish: String?

    public init(id: UUID = UUID(), english: String, chinese: String, needsReview: Bool = false, originalEnglish: String? = nil) {
        self.id = id
        self.english = english
        self.chinese = chinese
        self.needsReview = needsReview
        self.originalEnglish = originalEnglish
    }
}

/// 手動修正對照結果的操作。
public extension Array where Element == SentencePair {
    /// 把指定的句子與下一句合併。
    mutating func mergeWithNext(_ id: UUID) {
        guard let i = firstIndex(where: { $0.id == id }), i + 1 < count else { return }
        let next = remove(at: i + 1)
        if self[i].originalEnglish != nil || next.originalEnglish != nil {
            self[i].originalEnglish = TextJoiner.join(
                [self[i].originalEnglish ?? self[i].english, next.originalEnglish ?? next.english], language: .english
            )
        }
        self[i].english = TextJoiner.join([self[i].english, next.english], language: .english)
        self[i].chinese = TextJoiner.join([self[i].chinese, next.chinese], language: .chinese)
        self[i].needsReview = false
    }

    /// 套用編輯結果。文字中的換行代表「從這裡拆成下一句」，兩種語言依序配對。
    mutating func applyEdit(_ id: UUID, english: String, chinese: String) {
        guard let i = firstIndex(where: { $0.id == id }) else { return }
        let en = Self.nonEmptyLines(english)
        let zh = Self.nonEmptyLines(chinese)
        let rows = Swift.max(en.count, zh.count)
        let replacement = (0..<rows).map { row in
            SentencePair(
                id: row == 0 ? id : UUID(),
                english: row < en.count ? en[row] : "",
                chinese: row < zh.count ? zh[row] : ""
            )
        }
        let original = self[i]
        replaceSubrange(i...i, with: replacement)
        if replacement.count == 1, self[i].english == original.english {
            self[i].originalEnglish = original.originalEnglish
        }
    }

    /// 放棄 AI 修正，改回辨識原文。
    mutating func restoreOriginal(_ id: UUID) {
        guard let i = firstIndex(where: { $0.id == id }), let original = self[i].originalEnglish else { return }
        self[i].english = original
        self[i].originalEnglish = nil
    }

    private static func nonEmptyLines(_ text: String) -> [String] {
        text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}
