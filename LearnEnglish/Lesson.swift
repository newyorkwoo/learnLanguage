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

    init(title: String, englishText: String, chineseText: String, pairs: [SentencePair]) {
        self.title = title
        self.createdAt = .now
        self.englishText = englishText
        self.chineseText = chineseText
        self.pairs = pairs
    }
}
