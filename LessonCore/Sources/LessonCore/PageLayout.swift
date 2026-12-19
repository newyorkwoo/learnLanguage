import CoreGraphics
import Foundation

/// 一行辨識結果。座標為 0...1，原點在左上角。
public struct TextLine: Sendable {
    public var text: String
    public var box: CGRect

    public init(_ text: String, box: CGRect) {
        self.text = text
        self.box = box
    }
}

/// 依版面位置決定閱讀順序（支援雙欄）並還原段落。
public enum PageLayout {
    /// 回傳以換行分隔段落的文字。
    public static func text(from lines: [TextLine], language: LessonLanguage) -> String {
        let blocks = readingOrder(lines)
        return TextJoiner.joinPages(blocks.map { paragraphs(in: $0, language: language) }, language: language)
    }

    /// 遞迴切割版面：先找直向空白（分欄），再找大的橫向空白（標題與內文）。
    static func readingOrder(_ lines: [TextLine]) -> [[TextLine]] {
        if let (left, right) = splitColumns(lines) { return readingOrder(left) + readingOrder(right) }
        // 橫向切割只在能露出分欄時才採用，否則保留整塊，交給段落判斷。
        let sorted = lines.sorted { $0.box.midY < $1.box.midY }
        for cut in 1..<max(sorted.count, 1) {
            let top = Array(sorted[..<cut]), bottom = Array(sorted[cut...])
            guard top.map(\.box.maxY).max()! <= bottom.map(\.box.minY).min()! + 0.002 else { continue }
            if splitColumns(bottom) != nil || splitColumns(top) != nil {
                return readingOrder(top) + readingOrder(bottom)
            }
        }
        return lines.isEmpty ? [] : [rows(sorted)]
    }

    private static func splitColumns(_ lines: [TextLine]) -> (left: [TextLine], right: [TextLine])? {
        guard lines.count >= 6 else { return nil }
        let sorted = lines.sorted { $0.box.minX < $1.box.minX }
        var edge = sorted[0].box.maxX
        for i in 1..<sorted.count {
            if sorted[i].box.minX - edge > 0.015, i >= 3, sorted.count - i >= 3 {
                let left = Array(sorted[..<i]), right = Array(sorted[i...])
                // 兩側必須上下重疊，才是並排的欄位。
                let overlap = min(left.map(\.box.maxY).max()!, right.map(\.box.maxY).max()!)
                    - max(left.map(\.box.minY).min()!, right.map(\.box.minY).min()!)
                if overlap > 0 { return (left, right) }
            }
            edge = max(edge, sorted[i].box.maxX)
        }
        return nil
    }

    /// 同一橫列被切成多段時，由左至右合併。
    private static func rows(_ sorted: [TextLine]) -> [TextLine] {
        var groups: [[TextLine]] = []
        for line in sorted {
            if let last = groups.last?.last, abs(last.box.midY - line.box.midY) < min(last.box.height, line.box.height) * 0.5 {
                groups[groups.count - 1].append(line)
            } else {
                groups.append([line])
            }
        }
        return groups.map { group in
            let parts = group.sorted { $0.box.minX < $1.box.minX }
            return TextLine(
                parts.map(\.text).joined(separator: " "),
                box: parts.dropFirst().reduce(parts[0].box) { $0.union($1.box) }
            )
        }
    }

    private static func paragraphs(in lines: [TextLine], language: LessonLanguage) -> String {
        guard let first = lines.first else { return "" }
        let height = median(lines.map(\.box.height))
        let gap = median(zip(lines, lines.dropFirst()).map { $1.box.minY - $0.box.maxY })
        let left = median(lines.map(\.box.minX))
        let right = lines.map(\.box.maxX).max()!

        var result: [[String]] = [[first.text]]
        for (previous, line) in zip(lines, lines.dropFirst()) {
            let bigGap = line.box.minY - previous.box.maxY > gap + height * 0.6
            let sizeChange = max(previous.box.height, line.box.height) > min(previous.box.height, line.box.height) * 1.45
            let indented = line.box.minX - left > height * 0.8 && previous.box.minX - left < height * 0.5
            let previousEndedShort = right - previous.box.maxX > height * 3
            let ended = TextJoiner.endsSentence(previous.text)
            if bigGap || (sizeChange && previousEndedShort) || (ended && (indented || previousEndedShort)) {
                result.append([line.text])
            } else {
                result[result.count - 1].append(line.text)
            }
        }
        return result.map { TextJoiner.join($0, language: language) }.joined(separator: "\n")
    }

    private static func median(_ values: [CGFloat]) -> CGFloat {
        values.isEmpty ? 0 : values.sorted()[values.count / 2]
    }
}
