import Foundation

public struct Sentence: Equatable, Sendable {
    public var text: String
    /// 是否為段落的第一句，對齊時用來當作參考點。
    public var startsParagraph: Bool

    public init(_ text: String, startsParagraph: Bool = false) {
        self.text = text
        self.startsParagraph = startsParagraph
    }
}

public enum SentenceSplitter {
    /// 後面幾乎一定接著名稱或數字，句點不代表句尾。
    private static let abbreviations: Set<String> = [
        "mr", "mrs", "ms", "dr", "prof", "st", "mt", "jr", "sr", "vs", "gen", "col", "capt", "lt", "sgt",
        "rev", "hon", "fig", "e.g", "i.e", "cf", "al",
    ]

    /// 換行視為段落分隔，段落內再依標點斷句。
    public static func split(_ text: String, language: LessonLanguage) -> [Sentence] {
        text.components(separatedBy: .newlines).flatMap { paragraph -> [Sentence] in
            let pieces = language == .english ? splitEnglish(paragraph) : splitChinese(paragraph)
            return pieces.enumerated().map { Sentence($1, startsParagraph: $0 == 0) }
        }
    }

    private static func splitEnglish(_ paragraph: String) -> [String] {
        let chars = Array(paragraph)
        var result: [String] = []
        var start = 0
        var i = 0
        while i < chars.count {
            guard ".!?…".contains(chars[i]) else { i += 1; continue }
            let mark = i
            var end = i + 1
            while end < chars.count, ".!?…".contains(chars[end]) || TextJoiner.closers.contains(chars[end]) { end += 1 }
            i = end
            guard end < chars.count else { break }
            guard chars[end].isWhitespace else { continue }

            var next = end
            while next < chars.count, chars[next].isWhitespace { next += 1 }
            guard next < chars.count else { break }
            // 小寫開頭代表句子還沒結束，例如 "Stop!" he said.
            if chars[next].isLowercase { continue }
            if chars[mark] == ".", end == mark + 1, isAbbreviation(chars, before: mark, from: start, next: chars[next]) { continue }

            append(chars[start..<end], to: &result)
            start = next
            i = next
        }
        append(chars[start...], to: &result)
        return result
    }

    private static func isAbbreviation(_ chars: [Character], before mark: Int, from start: Int, next: Character) -> Bool {
        var wordStart = mark
        while wordStart > start, !chars[wordStart - 1].isWhitespace { wordStart -= 1 }
        let word = String(chars[wordStart..<mark]).trimmingCharacters(in: CharacterSet(charactersIn: "\"'“‘(["))
        if abbreviations.contains(word.lowercased()) { return true }
        if word.lowercased() == "no", next.isNumber { return true }
        // 姓名縮寫：J. K. Rowling（I 例外，通常是代名詞）
        return word.count == 1 && word != "I" && word.first!.isUppercase
    }

    private static func splitChinese(_ paragraph: String) -> [String] {
        let chars = Array(paragraph)
        var result: [String] = []
        var start = 0
        var i = 0
        while i < chars.count {
            guard "。！？!?".contains(chars[i]) else { i += 1; continue }
            var end = i + 1
            while end < chars.count, "。！？!?".contains(chars[end]) || TextJoiner.closers.contains(chars[end]) { end += 1 }
            append(chars[start..<end], to: &result)
            start = end
            i = end
        }
        append(chars[start...], to: &result)
        return result
    }

    private static func append(_ slice: ArraySlice<Character>, to result: inout [String]) {
        let text = String(slice).trimmingCharacters(in: .whitespaces)
        if !text.isEmpty { result.append(text) }
    }
}
