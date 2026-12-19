import Foundation

/// 校對用的語言模型。無法判斷時回傳 nil，該句會維持原狀。
public protocol ProofreadingModel: Sendable {
    func correct(english: String, chinese: String) async -> String?
    func matches(english: String, chinese: String) async -> Bool?
}

/// 逐句修正英文的辨識錯誤，並確認中英文互為翻譯；不符時嘗試調整相鄰句子的分界。
public struct PairProofreader: Sendable {
    public struct Result: Sendable {
        public var pairs: [SentencePair]
        /// 模型沒有回答、因此未檢查的句數。
        public var uncheckedCount: Int
    }

    private let model: any ProofreadingModel

    public init(model: any ProofreadingModel) { self.model = model }

    public func proofread(
        _ input: [SentencePair],
        progress: @Sendable (Double) async -> Void = { _ in }
    ) async throws -> Result {
        var pairs = input
        let total = Double(max(pairs.count, 1))

        // 先修正英文，錯字才不會干擾配對判斷。
        for i in pairs.indices {
            try Task.checkCancellation()
            await correct(&pairs[i])
            await progress(0.6 * Double(i + 1) / total)
        }

        var verdicts = [Bool?](repeating: nil, count: pairs.count)
        for i in pairs.indices {
            try Task.checkCancellation()
            verdicts[i] = await verdict(pairs[i])
            await progress(0.6 + 0.35 * Double(i + 1) / total)
        }

        try await repair(&pairs, &verdicts)
        for i in pairs.indices {
            if let verdict = verdicts[i] { pairs[i].needsReview = !verdict }
        }
        try Task.checkCancellation()
        await progress(1)
        return Result(pairs: pairs, uncheckedCount: verdicts.filter { $0 == nil }.count)
    }

    private func correct(_ pair: inout SentencePair) async {
        guard !pair.english.isEmpty,
              let proposed = await model.correct(english: pair.english, chinese: pair.chinese),
              let fixed = CorrectionGuard.accepted(original: pair.english, proposed: proposed)
        else { return }
        pair.originalEnglish = pair.originalEnglish ?? pair.english
        pair.english = fixed
    }

    /// 缺少一邊的句子必定不符，不需詢問模型。
    private func verdict(_ pair: SentencePair) async -> Bool? {
        if pair.english.isEmpty || pair.chinese.isEmpty { return false }
        return await model.matches(english: pair.english, chinese: pair.chinese)
    }

    private func repair(_ pairs: inout [SentencePair], _ verdicts: inout [Bool?]) async throws {
        var i = 0
        while i + 1 < pairs.count {
            if verdicts[i] == false || verdicts[i + 1] == false {
                let bothWrong = verdicts[i] == false && verdicts[i + 1] == false
                for candidate in Self.regroupings(pairs[i], pairs[i + 1], allowsMerge: bothWrong) {
                    try Task.checkCancellation()
                    var allMatch = true
                    for pair in candidate where allMatch { allMatch = await verdict(pair) == true }
                    guard allMatch else { continue }
                    var candidate = candidate
                    // 換了對應的中文，可能多出新的線索，再修正一次。
                    for k in candidate.indices { await correct(&candidate[k]) }
                    pairs.replaceSubrange(i...(i + 1), with: candidate)
                    verdicts.replaceSubrange(i...(i + 1), with: candidate.map { _ in true })
                    break
                }
            }
            i += 1
        }
    }

    /// 相鄰兩組的其他分法：把交界處的一句移到另一組，最後才考慮合併。
    static func regroupings(_ a: SentencePair, _ b: SentencePair, allowsMerge: Bool) -> [[SentencePair]] {
        // 修正過的英文不搬動，避免和保留的辨識原文對不上。
        let canMoveEnglish = a.originalEnglish == nil && b.originalEnglish == nil
        let enA = sentences(a.english, .english), enB = sentences(b.english, .english)
        let zhA = sentences(a.chinese, .chinese), zhB = sentences(b.chinese, .chinese)
        let en = enA + enB, zh = zhA + zhB

        var result: [[SentencePair]] = []
        for (e, z) in [(0, -1), (0, 1), (-1, 0), (1, 0)] {
            let cutE = enA.count + e, cutZ = zhA.count + z
            guard e == 0 || canMoveEnglish, cutE > 0, cutE < en.count, cutZ > 0, cutZ < zh.count else { continue }
            var first = a, second = b
            if e != 0 {
                first.english = TextJoiner.join(Array(en[..<cutE]), language: .english)
                second.english = TextJoiner.join(Array(en[cutE...]), language: .english)
            }
            first.chinese = TextJoiner.join(Array(zh[..<cutZ]), language: .chinese)
            second.chinese = TextJoiner.join(Array(zh[cutZ...]), language: .chinese)
            result.append([first, second])
        }
        // 兩組都不符或有一邊缺漏時才合併，常見於兩句合譯成一句。
        let hasGap = [a.english, a.chinese, b.english, b.chinese].contains("")
        if allowsMerge || hasGap, !en.isEmpty, !zh.isEmpty, en.count <= 3, zh.count <= 3 {
            var merged = [a, b]
            merged.mergeWithNext(a.id)
            result.append(merged)
        }
        return result
    }

    private static func sentences(_ text: String, _ language: LessonLanguage) -> [String] {
        SentenceSplitter.split(text, language: language).map(\.text)
    }
}
