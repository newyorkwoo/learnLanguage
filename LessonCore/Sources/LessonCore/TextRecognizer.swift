import CoreGraphics
import ImageIO
import Vision

/// 使用裝置內建的 Vision 辨識一頁課本，中英文可混排。影像不會離開裝置。
public enum TextRecognizer {
    public static func recognize(_ image: CGImage, orientation: CGImagePropertyOrientation = .up) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            PageLayout.text(from: try lines(in: image, orientation: orientation))
        }.value
    }

    /// 中文模型能讀混排頁面，但英文較不準，所以純英文的行改用英文模型的結果。
    static func lines(in image: CGImage, orientation: CGImagePropertyOrientation) throws -> [TextLine] {
        let mixed = VNRecognizeTextRequest(), english = VNRecognizeTextRequest()
        mixed.recognitionLanguages = ["zh-Hant", "zh-Hans", "en-US"]
        english.recognitionLanguages = ["en-US"]
        for request in [mixed, english] {
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
        }
        try VNImageRequestHandler(cgImage: image, orientation: orientation).perform([mixed, english])

        let englishLines = textLines(english)
        return textLines(mixed).map { line in
            guard !line.text.contains(where: \.isHan),
                  let better = englishLines.first(where: { overlap($0.box, line.box) > 0.7 })
            else { return line }
            return TextLine(better.text, box: line.box)
        }
    }

    private static func textLines(_ request: VNRecognizeTextRequest) -> [TextLine] {
        (request.results ?? []).compactMap { observation in
            guard let text = observation.topCandidates(1).first?.string else { return nil }
            let box = observation.boundingBox // 原點在左下角
            return TextLine(text, box: CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height))
        }
    }

    /// 交集佔聯集的比例。
    private static func overlap(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let shared = a.intersection(b)
        guard !shared.isNull else { return 0 }
        let area = shared.width * shared.height
        return area / (a.width * a.height + b.width * b.height - area)
    }
}
