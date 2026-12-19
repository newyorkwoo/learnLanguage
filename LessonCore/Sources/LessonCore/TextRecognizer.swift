import CoreGraphics
import ImageIO
import Vision

/// 使用裝置內建的 Vision 辨識一頁課文，影像不會離開裝置。
public enum TextRecognizer {
    public static func recognize(
        _ image: CGImage,
        orientation: CGImagePropertyOrientation = .up,
        language: LessonLanguage
    ) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.recognitionLanguages = language == .english ? ["en-US"] : ["zh-Hant", "zh-Hans", "en-US"]
            try VNImageRequestHandler(cgImage: image, orientation: orientation).perform([request])

            let lines = (request.results ?? []).compactMap { observation -> TextLine? in
                guard let text = observation.topCandidates(1).first?.string else { return nil }
                let box = observation.boundingBox // 原點在左下角
                return TextLine(text, box: CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height))
            }
            return PageLayout.text(from: lines, language: language)
        }.value
    }
}
