import Foundation
import NaturalLanguage

enum ChineseScript {
    /// 判斷課本是繁體或簡體，讓參考翻譯使用相同字體，比對才準確。
    static func language(of text: String) -> Locale.Language {
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = [.traditionalChinese, .simplifiedChinese]
        recognizer.processString(text)
        return Locale.Language(identifier: recognizer.dominantLanguage == .simplifiedChinese ? "zh-Hans" : "zh-Hant")
    }
}
