import Foundation
import LessonCore
import SwiftData

@Model
final class Lesson {
    var title: String
    var createdAt: Date
    /// 辨識並校對後的全文，換行代表段落。
    var englishText: String
    var chineseText: String
    var pairs: [SentencePair]
    /// 尚待 AI 校對；中途離開時，下次開啟會重新校對。
    var needsProofreading: Bool = false

    /// 單字與語言註記，每行一條。
    var vocabularyText: String = ""
    var notesText: String = ""

    init(title: String) {
        self.title = title
        self.createdAt = .now
        self.englishText = ""
        self.chineseText = ""
        self.pairs = []
    }

    /// 套用校對結果，並同步修正全文，之後重新對照才不會把錯字帶回來。
    func apply(_ proofread: [SentencePair]) {
        for pair in proofread {
            guard let original = pair.originalEnglish else { continue }
            let old = SentenceSplitter.split(original, language: .english).map(\.text)
            let new = SentenceSplitter.split(pair.english, language: .english).map(\.text)
            guard old.count == new.count else { continue }
            for (a, b) in zip(old, new) where a != b {
                if let range = englishText.range(of: a) { englishText.replaceSubrange(range, with: b) }
            }
        }
        pairs = proofread
        needsProofreading = false
    }
}
