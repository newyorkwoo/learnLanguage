import LessonCore
import Observation
import UIKit

/// 編輯中的課文：接收照片，自動分成原文、翻譯、單字與註記。
@MainActor
@Observable
final class LessonDraft {
    enum Category: String, CaseIterable, Identifiable {
        case english = "英文原文"
        case chinese = "中文翻譯"
        case vocabulary = "單字"
        case notes = "語言註記"

        var id: Self { self }
        var language: LessonLanguage { self == .english ? .english : .chinese }
    }

    private(set) var texts: [Category: String]
    private(set) var removed: [String] = []
    private(set) var corrections: [PageSorter.Correction] = []
    private(set) var workingMessage: String?
    private(set) var messages: [String] = []

    var isWorking: Bool { workingMessage != nil }
    var isEmpty: Bool { texts.values.allSatisfy(\.isBlank) }

    init(lesson: Lesson?) {
        texts = [
            .english: lesson?.englishText ?? "", .chinese: lesson?.chineseText ?? "",
            .vocabulary: lesson?.vocabularyText ?? "", .notes: lesson?.notesText ?? "",
        ]
    }

    subscript(category: Category) -> String {
        get { texts[category] ?? "" }
        set { texts[category] = newValue }
    }

    // MARK: 加入內容

    /// 依序辨識並分類每一頁，接在現有內容之後。
    func add(pageCount: Int, image: (Int) async -> UIImage?) async {
        guard !isWorking else { return }
        begin()
        defer { workingMessage = nil }
        var failed = 0
        for i in 0..<pageCount {
            let position = pageCount > 1 ? "（\(i + 1)/\(pageCount)）" : ""
            workingMessage = "正在辨識文字\(position)…"
            guard let photo = await image(i), let cgImage = photo.cgImage,
                  let text = try? await TextRecognizer.recognize(cgImage, orientation: .init(photo.imageOrientation)),
                  !text.isBlank
            else {
                failed += 1
                continue
            }
            workingMessage = "正在分類與校對\(position)…"
            append(await sorter().sort(text))
        }
        if failed > 0 { messages.append("有 \(failed) 張照片讀不到文字，請在光線充足處重拍。") }
    }

    /// 把目前所有文字重新分類，適用於貼上的內容或舊課文。
    func resort() async {
        guard !isWorking else { return }
        begin()
        defer { workingMessage = nil }
        workingMessage = "正在分類與校對…"
        let all = Category.allCases.map { self[$0] }.joined(separator: "\n")
        let result = await sorter().sort(all)
        for category in Category.allCases { self[category] = "" }
        removed = []
        corrections = []
        append(result)
    }

    private func begin() {
        messages = []
        if case .unavailable(let reason) = ProofreadingAvailability.current {
            messages.append(reason + "目前只依文字種類分類，請自行檢查。")
        }
    }

    private func sorter() -> PageSorter {
        if #available(iOS 26.0, *), case .ready = ProofreadingAvailability.current {
            return PageSorter(model: OnDeviceProofreader())
        }
        return PageSorter(model: nil)
    }

    private func append(_ result: PageSorter.Result) {
        self[.english] = TextJoiner.joinPages([self[.english]] + result.english, language: .english)
        self[.chinese] = TextJoiner.joinPages([self[.chinese]] + result.chinese, language: .chinese)
        // 單字與註記每條各自一行，不跨段接續。
        addLines(result.vocabulary, to: .vocabulary)
        addLines(result.notes, to: .notes)
        removed += result.removed
        corrections += result.corrections
    }

    private func addLines(_ lines: [String], to category: Category) {
        self[category] = ([self[category]] + lines).filter { !$0.isBlank }.joined(separator: "\n")
    }

    // MARK: 復原

    /// 把誤刪的內容放回指定分類。
    func restore(removedAt index: Int, to category: Category) {
        guard removed.indices.contains(index) else { return }
        addLines([removed.remove(at: index)], to: category)
    }

    func revert(_ correction: PageSorter.Correction) {
        if let range = self[.english].range(of: correction.corrected) {
            self[.english].replaceSubrange(range, with: correction.original)
        }
        corrections.removeAll { $0 == correction }
    }
}

private extension CGImagePropertyOrientation {
    init(_ orientation: UIImage.Orientation) {
        switch orientation {
        case .up: self = .up
        case .upMirrored: self = .upMirrored
        case .down: self = .down
        case .downMirrored: self = .downMirrored
        case .left: self = .left
        case .leftMirrored: self = .leftMirrored
        case .right: self = .right
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
