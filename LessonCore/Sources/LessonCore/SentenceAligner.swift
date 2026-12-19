import Foundation

/// 以動態規劃找出英文句與中文句的最佳對應，允許一對一、一對多、多對一與漏譯。
///
/// 判斷依據：
/// 1. 有機器翻譯參考時，比較「英文的機器翻譯」與「課本中文」的用字重疊程度（最可靠）。
/// 2. 沒有時，使用句長比例、數字、英文專有名詞與問號／驚嘆號。
/// 3. 段落起點是否一致。
public enum SentenceAligner {
    private static let shapes: [(en: Int, zh: Int, penalty: Double)] = [
        (1, 1, 0), (1, 2, 1.2), (2, 1, 1.2), (1, 3, 2.4), (3, 1, 2.4), (2, 2, 3.0), (1, 0, 3.5), (0, 1, 3.5),
    ]
    private static let similarityWeight = 8.0
    private static let reviewThreshold = 0.15

    /// - Parameter reference: 每句英文的機器翻譯，數量需與 `english` 相同；不符時忽略。
    public static func align(english: [Sentence], chinese: [Sentence], reference: [String]? = nil) -> [SentencePair] {
        let n = english.count, m = chinese.count
        guard n > 0 || m > 0 else { return [] }
        let reference = reference?.count == n ? reference : nil

        let enLengths = english.map { Double($0.text.count) }
        let zhLengths = chinese.map { Double($0.text.count) }
        let ratio = min(max(zhLengths.reduce(0, +) / max(enLengths.reduce(0, +), 1), 0.15), 1.0)
        let enFeatures = english.map { Features($0.text) }
        let zhFeatures = chinese.map { Features($0.text) }
        let referenceGrams = reference?.map(grams)
        let zhGrams = chinese.map { grams($0.text) }

        var cost = Array(repeating: Array(repeating: Double.infinity, count: m + 1), count: n + 1)
        var step = Array(repeating: Array(repeating: -1, count: m + 1), count: n + 1)
        var similarity = Array(repeating: Array(repeating: Double?.none, count: m + 1), count: n + 1)
        cost[0][0] = 0

        for i in 0...n {
            for j in 0...m where i + j > 0 {
                for (index, shape) in shapes.enumerated() where i >= shape.en && j >= shape.zh {
                    let previous = cost[i - shape.en][j - shape.zh]
                    guard previous.isFinite else { continue }
                    let en = (i - shape.en)..<i, zh = (j - shape.zh)..<j
                    var total = previous + shape.penalty
                    var sim: Double?

                    if !en.isEmpty, !zh.isEmpty {
                        let units = Double(en.count + zh.count) / 2
                        let lengthCost = lengthPenalty(
                            expected: enLengths[en].reduce(0, +) * ratio,
                            actual: zhLengths[zh].reduce(0, +)
                        )
                        if let referenceGrams {
                            let value = dice(merged(referenceGrams[en]), merged(zhGrams[zh]))
                            sim = value
                            total += similarityWeight * (1 - value) * units + lengthCost * 0.6
                        } else {
                            total += lengthCost
                        }
                        total += Features.mismatch(enFeatures[en], zhFeatures[zh])
                        if english[en.lowerBound].startsParagraph != chinese[zh.lowerBound].startsParagraph { total += 0.8 }
                        // 不鼓勵跨段落合併
                        total += 1.5 * Double(english[en].dropFirst().filter(\.startsParagraph).count)
                        total += 1.5 * Double(chinese[zh].dropFirst().filter(\.startsParagraph).count)
                    } else if referenceGrams != nil {
                        // 有翻譯參考時一般配對的成本較高，略過的成本也要跟著提高。
                        total += similarityWeight / 4
                    }

                    if total < cost[i][j] {
                        cost[i][j] = total
                        step[i][j] = index
                        similarity[i][j] = sim
                    }
                }
            }
        }

        var pairs: [SentencePair] = []
        var i = n, j = m
        while i > 0 || j > 0 {
            let shape = shapes[step[i][j]]
            let en = english[(i - shape.en)..<i].map(\.text)
            let zh = chinese[(j - shape.zh)..<j].map(\.text)
            let lowSimilarity = similarity[i][j].map { $0 < reviewThreshold } ?? false
            pairs.append(SentencePair(
                english: TextJoiner.join(en, language: .english),
                chinese: TextJoiner.join(zh, language: .chinese),
                needsReview: en.isEmpty || zh.isEmpty || lowSimilarity
            ))
            i -= shape.en
            j -= shape.zh
        }
        return pairs.reversed()
    }

    /// Gale–Church 概念：長度差距以標準差衡量，並設上限避免單一句主導結果。
    private static func lengthPenalty(expected: Double, actual: Double) -> Double {
        let delta = (actual - expected) / (max((expected + actual) / 2, 1) * 1.2).squareRoot()
        return min(delta * delta / 2, 8)
    }

    // MARK: 用字重疊

    private static func grams(_ text: String) -> [String: Int] {
        let chars = text.lowercased().filter { $0.isLetter || $0.isNumber }
        var result: [String: Int] = [:]
        for c in chars { result[String(c), default: 0] += 1 }
        for (a, b) in zip(chars, chars.dropFirst()) { result[String([a, b]), default: 0] += 1 }
        return result
    }

    private static func merged(_ items: ArraySlice<[String: Int]>) -> [String: Int] {
        items.count == 1 ? items.first! : items.reduce(into: [:]) { $0.merge($1, uniquingKeysWith: +) }
    }

    private static func dice(_ a: [String: Int], _ b: [String: Int]) -> Double {
        let total = a.values.reduce(0, +) + b.values.reduce(0, +)
        guard total > 0 else { return 0 }
        let shared = a.reduce(0) { $0 + min($1.value, b[$1.key] ?? 0) }
        return 2 * Double(shared) / Double(total)
    }
}

/// 不需翻譯就能比對的線索。
private struct Features {
    var numbers: Set<String>
    var latinWords: Set<String>
    var isQuestion: Bool
    var isExclamation: Bool

    init(_ text: String) {
        numbers = Set(text.split { !$0.isASCII || !$0.isNumber }.map(String.init))
        latinWords = Set(text.lowercased().split { !$0.isASCII || !$0.isLetter }.map(String.init).filter { $0.count > 1 })
        isQuestion = text.contains { "?？".contains($0) }
        isExclamation = text.contains { "!！".contains($0) }
    }

    static func mismatch(_ en: ArraySlice<Features>, _ zh: ArraySlice<Features>) -> Double {
        var cost = 0.0
        if en.contains(where: \.isQuestion) != zh.contains(where: \.isQuestion) { cost += 1.5 }
        if en.contains(where: \.isExclamation) != zh.contains(where: \.isExclamation) { cost += 0.5 }

        // 中文裡出現的數字與英文字，應該也在對應的英文句中；反向不一定成立（three → 3／三）。
        let enNumbers = en.reduce(into: Set<String>()) { $0.formUnion($1.numbers) }
        let zhNumbers = zh.reduce(into: Set<String>()) { $0.formUnion($1.numbers) }
        cost -= 1.5 * Double(min(enNumbers.intersection(zhNumbers).count, 2))
        if !enNumbers.isEmpty, !zhNumbers.isEmpty, enNumbers.isDisjoint(with: zhNumbers) { cost += 2 }

        let enWords = en.reduce(into: Set<String>()) { $0.formUnion($1.latinWords) }
        let zhWords = zh.reduce(into: Set<String>()) { $0.formUnion($1.latinWords) }
        cost -= 1.5 * Double(min(enWords.intersection(zhWords).count, 2))
        if !zhWords.isEmpty, enWords.isDisjoint(with: zhWords) { cost += 2 }
        return cost
    }
}
