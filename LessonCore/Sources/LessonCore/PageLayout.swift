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
    /// 回傳以換行分隔段落的文字。中英文混排時，語言改變處會分段。
    public static func text(from lines: [TextLine]) -> String {
        let blocks = readingOrder(lines)
        return blocks.map(paragraphs).joined(separator: "\n")
    }

    /// 找出頁面上最大的並排區域，上方、左欄、右欄、下方依序閱讀，並遞迴處理。
    static func readingOrder(_ lines: [TextLine]) -> [[TextLine]] {
        guard !lines.isEmpty else { return [] }
        let sorted = lines.sorted { $0.box.midY < $1.box.midY }
        for count in stride(from: sorted.count, through: 6, by: -1) {
            for start in 0...(sorted.count - count) {
                guard let (left, right) = splitColumns(Array(sorted[start..<(start + count)])) else { continue }
                return readingOrder(Array(sorted[..<start])) + readingOrder(left) + readingOrder(right)
                    + readingOrder(Array(sorted[(start + count)...]))
            }
        }
        return [rows(sorted)]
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
                // 太窄的多半是表格（例如單字與中文），不是課文欄位。
                let widths = [left, right].map { median($0.map(\.box.width)) }
                if overlap > 0, widths.allSatisfy({ $0 > 0.2 }) { return (left, right) }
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

    private static func paragraphs(in lines: [TextLine]) -> String {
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
            // 明顯沒寫滿的一行：標題或條目
            let standsAlone = right - previous.box.maxX > (right - left) * 0.35
            let ended = TextJoiner.endsSentence(previous.text)
            let languageChange = previous.text.isMostlyChinese != line.text.isMostlyChinese
            let vocabulary = PageSorter.isVocabularyEntry(previous.text) || PageSorter.isVocabularyEntry(line.text)
            if bigGap || standsAlone || languageChange || vocabulary || (sizeChange && previousEndedShort) || (ended && (indented || previousEndedShort)) {
                result.append([line.text])
            } else {
                result[result.count - 1].append(line.text)
            }
        }
        return result
            .map { TextJoiner.join($0, language: $0[0].isMostlyChinese ? .chinese : .english) }
            .joined(separator: "\n")
    }

    private static func median(_ values: [CGFloat]) -> CGFloat {
        values.isEmpty ? 0 : values.sorted()[values.count / 2]
    }
}
