import Foundation

/// 一段文字在課本頁面上的角色。
public enum BlockRole: Sendable, Equatable {
    /// 課文本身，包含英文原文與中文翻譯。
    case passage
    case vocabulary
    /// 文法、用法、文化背景等語言註記。
    case note
    /// 頁碼、練習題、版權等無關內容。
    case clutter
}

/// 判斷一段文字的角色。無法判斷時回傳 nil。
public protocol BlockClassifier: Sendable {
    /// - Parameter page: 同一頁附近的段落，供模型參考；nil 表示只看這一段。
    func role(of block: String, page: [String]?) async -> BlockRole?
}

/// 把課本頁面自動分成原文、翻譯、單字與註記，刪除無關內容，並修正英文的辨識錯誤。
public struct PageSorter: Sendable {
    public struct Correction: Sendable, Hashable {
        public var original: String
        public var corrected: String
    }

    public struct Result: Sendable, Equatable {
        public var english: [String] = []
        public var chinese: [String] = []
        public var vocabulary: [String] = []
        public var notes: [String] = []
        public var removed: [String] = []
        public var corrections: [Correction] = []
    }

    /// 為 nil 時只依文字種類與固定規則分類。
    private let model: (any BlockClassifier & ProofreadingModel)?

    public init(model: (any BlockClassifier & ProofreadingModel)?) { self.model = model }

    /// - Parameter text: 一頁的辨識結果，以換行分隔段落。
    public func sort(_ text: String) async -> Result {
        let blocks = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        var result = Result()
        for i in blocks.indices {
            let block = blocks[i]
            switch await role(i, in: blocks) {
            case .passage:
                for part in Self.splitBilingual(block) {
                    if part.isMostlyChinese { result.chinese.append(part) } else { result.english.append(part) }
                }
            case .vocabulary: result.vocabulary.append(block)
            case .note: result.notes.append(block)
            case .clutter: result.removed.append(block)
            }
        }
        for i in result.english.indices { await correct(&result.english[i], log: &result.corrections) }
        return result
    }

    private func correct(_ block: inout String, log: inout [Correction]) async {
        guard let model else { return }
        var sentences = SentenceSplitter.split(block, language: .english).map(\.text)
        for i in sentences.indices {
            guard let proposed = await model.correct(english: sentences[i], chinese: ""),
                  let fixed = CorrectionGuard.accepted(original: sentences[i], proposed: proposed)
            else { continue }
            log.append(Correction(original: sentences[i], corrected: fixed))
            sentences[i] = fixed
        }
        block = sentences.joined(separator: " ")
    }

    private func role(_ i: Int, in blocks: [String]) async -> BlockRole {
        let block = blocks[i]
        if let role = Self.obviousRole(block) { return role }
        guard let model else { return .passage }
        let nearby = Array(blocks[max(0, i - 12)..<min(blocks.count, i + 13)])
        guard let role = await model.role(of: block, page: nearby), role != .passage else { return .passage }
        // 頁面上緊接著它的中文翻譯，就是課文。例如疑問句標題常被誤認為練習題。
        if !block.isMostlyChinese, role != .vocabulary, i + 1 < blocks.count, blocks[i + 1].isMostlyChinese,
           Self.obviousRole(blocks[i + 1]) == nil,
           await model.matches(english: block, chinese: blocks[i + 1]) == true {
            return .passage
        }
        // 弄丟課文比漏刪嚴重：完整段落要單獨複查一次，兩次都不是課文才算數。
        let language: LessonLanguage = block.isMostlyChinese ? .chinese : .english
        guard SentenceSplitter.split(block, language: language).count >= 2 else { return role }
        return await model.role(of: block, page: nil) == .passage ? .passage : role
    }

    /// 不需 AI 就能確定的類型。
    static func obviousRole(_ block: String) -> BlockRole? {
        guard block.contains(where: { $0.isLetter }) else { return .clutter }
        if matches(block, vocabularyPatterns) { return .vocabulary }
        if block.count <= 30, matches(block, headingPatterns) { return .clutter }
        if matches(block, notePatterns) { return .note }
        if block.count <= 80, matches(block, clutterPatterns) { return .clutter }
        return nil
    }

    /// 拆開寫在同一行的中英對照，例如「Save the Bees 拯救蜜蜂」。
    static func splitBilingual(_ block: String) -> [String] {
        guard let start = block.firstIndex(where: \.isHan), start > block.startIndex else { return [block] }
        // 中文前面的引號屬於中文
        var cut = start
        while cut > block.startIndex, "「『（《“".contains(block[block.index(before: cut)]) { cut = block.index(before: cut) }
        let english = block[..<cut].trimmingCharacters(in: .whitespaces)
        let chinese = block[cut...].trimmingCharacters(in: .whitespaces)
        guard english.split(separator: " ").count >= 2, !chinese.contains(where: { $0.isASCII && $0.isLetter }) else { return [block] }
        // 英文是完整句子，或整行是沒有句號的標題；「Tom Smith 去了台南。」則不拆。
        let isSentence = english.last.map { ".!?\"”".contains($0) } ?? false
        let isTitle = block.count <= 60 && !chinese.contains { "。，！？".contains($0) }
        return isSentence || isTitle ? [english, chinese] : [block]
    }

    /// 單字條目：開頭是英文字詞，後面接音標或詞性。
    static func isVocabularyEntry(_ block: String) -> Bool { matches(block, vocabularyPatterns) }

    private static func matches(_ block: String, _ patterns: [String]) -> Bool {
        patterns.contains { block.range(of: $0, options: [.regularExpression, .caseInsensitive]) != nil }
    }

    private static let vocabularyPatterns = [
        #"^(\d+\s*[.)、]?\s*)?[a-z][a-z' -]{0,30}\s*(\[[^\]]+\]|/[^/\s][^/]*/)"#,
        #"^(\d+\s*[.)、]?\s*)?[a-z][a-z' -]{0,30}\s*[(（\[]?\b(n|v|vt|vi|adj|adv|prep|conj|phr)\.[)）\]]?(\s|$|\p{Han})"#,
    ]

    /// 只有區塊名稱的小標題，App 已有自己的分區標題。
    private static let headingPatterns = [
        #"^(new\s+)?(vocabulary|words?( list| bank)?|phrases?|grammar( focus| notes?)?|language (notes?|focus)|notes?|exercises?|(reading )?comprehension|translation)(\s*\p{Han}*)$"#,
        #"^(課文|本文)?(單字|生字|字彙|詞彙|片語|文法|語法|句型|語言註記|語言注記|註記|註釋|注釋|翻譯|中文翻譯|課文翻譯|練習)(重點|解析|說明|題|表)?$"#,
    ]

    private static let notePatterns = [
        #"^(note|grammar|usage|tip|文法|語法|句型|用法|註|注|註釋|注釋|語言註記|語言注記)(重點|解析|說明)?\s*[:：]"#,
        #"\+\s*(V|N|O|S|adj|to V|p\.p|名詞|動詞|形容詞|副詞|主詞|受詞|原形|過去分詞)"#,
        #"(過去|現在|未來)(簡單|完成|進行)+式|主詞|受詞|助動詞|關係代名詞|不定詞|動名詞"#,
    ]

    /// 頁碼、單元標題列、網址、版權、編號題目、選項與填空。
    private static let clutterPatterns = [
        #"^(unit|lesson|chapter)\s*\d+\b[^.!?]*$"#,
        #"^第\s*[0-9一二三四五六七八九十]+\s*[課單元章][^。！？]*$"#,
        #"^p(age)?\.?\s*\d+$"#,
        #"(https?://|www\.)\S+"#,
        #"©|copyright\s+(©|\d{4})|all rights reserved|版權所有|翻印必究"#,
        #"^[(（]?A[)）.].*[(（]?B[)）.]"#,
        #"^\d+\s*[.)、]\s*.*[?？]$"#,
        #"_{3,}"#,
        #"\btrack\s*\d+\b"#,
    ]
}

extension String {
    /// 以中文為主。中文句子常夾雜英文人名，因此一個漢字抵兩個以上的英文字母。
    var isMostlyChinese: Bool {
        let han = reduce(0) { $0 + ($1.isHan ? 1 : 0) }
        let latin = reduce(0) { $0 + ($1.isASCII && $1.isLetter ? 1 : 0) }
        return han > 0 && han * 3 >= latin
    }
}
