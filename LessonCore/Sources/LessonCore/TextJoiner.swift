import Foundation

public enum LessonLanguage: Sendable {
    case english, chinese
}

extension Character {
    var isHan: Bool {
        unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) || (0x3400...0x4DBF).contains($0.value) }
    }
}

/// 把拍照後被切斷的行、頁接回連續文字。
public enum TextJoiner {
    static let terminators: Set<Character> = [".", "!", "?", "…", "。", "！", "？", ":", "：", ";", "；"]
    static let closers: Set<Character> = ["\"", "'", "”", "’", "」", "』", ")", "）", "]", "】", "》"]

    public static func join(_ parts: [String], language: LessonLanguage) -> String {
        parts.reduce(into: "") { result, part in
            let part = part.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !part.isEmpty else { return }
            guard let last = result.last, let first = part.first else {
                result = part
                return
            }
            switch language {
            case .english:
                // 行尾連字號：exam- / ple → example
                let beforeHyphen = result.dropLast().last
                if last == "-", beforeHyphen?.isLetter == true, first.isLowercase {
                    result.removeLast()
                    result += part
                } else {
                    result += " " + part
                }
            case .chinese:
                // 中文行與行之間不加空白，只有兩側都是英數字時才加。
                let bothLatin = last.isASCII && first.isASCII && (last.isLetter || last.isNumber) && (first.isLetter || first.isNumber)
                result += (bothLatin ? " " : "") + part
            }
        }
    }

    /// 合併多頁文字。段落跨頁時會接成同一段，否則換行。
    public static func joinPages(_ pages: [String], language: LessonLanguage) -> String {
        pages.reduce(into: "") { result, page in
            let page = page.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !page.isEmpty else { return }
            guard !result.isEmpty else {
                result = page
                return
            }
            if continues(result, into: page, language: language) {
                result = join([result, page], language: language)
            } else {
                result += "\n" + page
            }
        }
    }

    private static func continues(_ text: String, into next: String, language: LessonLanguage) -> Bool {
        guard !endsSentence(text), let first = next.first else { return false }
        switch language {
        case .english:
            return first.isLowercase
        case .chinese:
            // 太短的最後一行多半是標題，不往下接。
            let lastParagraph = text.split(separator: "\n").last ?? ""
            return lastParagraph.count > 15
        }
    }

    static func endsSentence(_ text: String) -> Bool {
        var tail = Substring(text)
        while let last = tail.last, closers.contains(last) || last.isWhitespace { tail.removeLast() }
        guard let last = tail.last else { return false }
        return terminators.contains(last)
    }
}
