import Foundation

/// 把關 AI 的修正：逐字比對，只採用像「辨識錯誤」的改動，其餘保留原文，避免課文被改寫。
public enum CorrectionGuard {
    /// 回傳可採用的修正；沒有任何可採用的改動時回傳 nil。
    public static func accepted(original: String, proposed: String) -> String? {
        let old = original.split(whereSeparator: \.isWhitespace).map(String.init)
        let new = proposed.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !old.isEmpty, !new.isEmpty else { return nil }

        var result: [String] = []
        for (a, b) in hunks(old, new) {
            result += a == b ? a : (repaired(a, b) ?? a)
        }
        let text = result.joined(separator: " ")
        return text == old.joined(separator: " ") ? nil : text
    }

    /// 一段不同的文字：字數相同時逐字判斷，否則視為空白錯誤（ifhe → if he）。
    private static func repaired(_ a: [String], _ b: [String]) -> [String]? {
        guard !a.isEmpty, !b.isEmpty else { return nil }
        if a.count == b.count { return zip(a, b).map { repaired($0, $1) ?? $0 } }
        guard let joined = repaired(a.joined(), b.joined()) else {
            return core(a.joined()) == core(b.joined()) ? keepingEdges(of: a, in: b) : nil
        }
        return joined == a.joined() ? nil : keepingEdges(of: a, in: b)
    }

    private static func repaired(_ a: String, _ b: String) -> String? {
        let x = core(a), y = core(b)
        // 只有引號或標點樣式不同，以原文為準。
        guard x != y, !y.isEmpty else { return nil }
        // 數字不可改成別的數字。
        if x.allSatisfy(\.isNumber), y.contains(where: \.isNumber) { return nil }
        let p = Array(normalized(x)), q = Array(normalized(y))
        guard distance(p, q) <= max(1, max(p.count, q.count) / 4) else { return nil }
        // 極短的字差一個字母就是另一個字（is／it、a／I），只接受形近的混淆。
        if max(p.count, q.count) <= 2, p != q { return nil }
        return keepingEdges(of: [a], in: [b])[0]
    }

    private static func keepingEdges(of a: [String], in b: [String]) -> [String] {
        var b = b
        let lead = leading(a[0]), tail = trailing(a[a.count - 1])
        if !lead.isEmpty { b[0] = lead + b[0].dropFirst(leading(b[0]).count) }
        if !tail.isEmpty { b[b.count - 1] = b[b.count - 1].dropLast(trailing(b[b.count - 1]).count) + tail }
        return b
    }

    /// 把辨識時容易混淆的字形視為相同。
    private static func normalized(_ word: String) -> String {
        var text = word.replacingOccurrences(of: "I", with: "l").lowercased()
        for (from, to) in [("rn", "m"), ("vv", "w"), ("cl", "d"), ("1", "l"), ("|", "l"), ("0", "o"), ("5", "s"), ("8", "b")] {
            text = text.replacingOccurrences(of: from, with: to)
        }
        // i 與 l 在句首大寫時常互相誤認（lt → It）
        return text.replacingOccurrences(of: "i", with: "l")
    }

    private static func leading(_ word: String) -> String {
        String(word.prefix { !$0.isLetter && !$0.isNumber })
    }

    private static func trailing(_ word: String) -> String {
        String(word.reversed().prefix { !$0.isLetter && !$0.isNumber }.reversed())
    }

    private static func core(_ word: String) -> String {
        String(word.dropFirst(leading(word).count).dropLast(trailing(word).count))
    }

    /// 以最長共同子序列切出相同與不同的區段。
    private static func hunks(_ a: [String], _ b: [String]) -> [([String], [String])] {
        var length = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in a.indices.reversed() {
            for j in b.indices.reversed() {
                length[i][j] = a[i] == b[j] ? length[i + 1][j + 1] + 1 : max(length[i + 1][j], length[i][j + 1])
            }
        }
        var result: [([String], [String])] = []
        var i = 0, j = 0, pendingA: [String] = [], pendingB: [String] = []
        func flush() {
            if !pendingA.isEmpty || !pendingB.isEmpty { result.append((pendingA, pendingB)) }
            pendingA = []
            pendingB = []
        }
        while i < a.count || j < b.count {
            if i < a.count, j < b.count, a[i] == b[j] {
                flush()
                result.append(([a[i]], [b[j]]))
                i += 1
                j += 1
            } else if j == b.count || (i < a.count && length[i + 1][j] >= length[i][j + 1]) {
                pendingA.append(a[i])
                i += 1
            } else {
                pendingB.append(b[j])
                j += 1
            }
        }
        flush()
        return result
    }

    private static func distance(_ a: [Character], _ b: [Character]) -> Int {
        var row = Array(0...b.count)
        for (i, x) in a.enumerated() {
            var diagonal = row[0]
            row[0] = i + 1
            for (j, y) in b.enumerated() {
                let next = min(row[j] + 1, row[j + 1] + 1, diagonal + (x == y ? 0 : 1))
                diagonal = row[j + 1]
                row[j + 1] = next
            }
        }
        return row[b.count]
    }
}
