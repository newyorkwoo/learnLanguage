import LessonCore
import SwiftData
import SwiftUI
import Translation

/// 新增課文，或修改既有課文的全文後重新對照。
struct LessonEditorView: View {
    let lesson: Lesson?
    var onSave: (Lesson) -> Void = { _ in }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var title: String
    @State private var english: String
    @State private var chinese: String
    @State private var recognizing = 0
    @State private var isAligning = false
    @State private var camera: CameraRequest?
    @State private var translationConfig: TranslationSession.Configuration?

    init(lesson: Lesson?, onSave: @escaping (Lesson) -> Void = { _ in }) {
        self.lesson = lesson
        self.onSave = onSave
        _title = State(initialValue: lesson?.title ?? "")
        _english = State(initialValue: lesson?.englishText ?? "")
        _chinese = State(initialValue: lesson?.chineseText ?? "")
    }

    private var canAlign: Bool {
        !isAligning && recognizing == 0 && !english.isBlank && !chinese.isBlank
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("標題") {
                    TextField("未填寫時使用課文第一句", text: $title)
                }
                PageInputSection(title: "英文原文", language: .english, text: $english, recognizing: $recognizing, camera: $camera)
                PageInputSection(title: "中文翻譯", language: .chinese, text: $chinese, recognizing: $recognizing, camera: $camera)
                Section {
                } footer: {
                    Text(lesson == nil
                        ? "產生對照前請先校對辨識結果。換行代表新的段落。"
                        : "重新對照會取代目前的對照結果，包括你手動修改過的句子。")
                }
            }
            .disabled(isAligning)
            .navigationTitle(lesson == nil ? "新增課文" : "編輯全文")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isAligning {
                        ProgressView()
                    } else {
                        Button(lesson == nil ? "產生對照" : "重新對照") { Task { await startAligning() } }
                            .disabled(!canAlign)
                    }
                }
            }
        }
        .fullScreenCover(item: $camera) { request in
            DocumentCamera { images in
                camera = nil
                request.onFinish(images)
            } onError: { error in
                camera = nil
                request.onError(error)
            }
            .ignoresSafeArea()
        }
        .interactiveDismissDisabled(isAligning || !english.isBlank || !chinese.isBlank)
        .translationTask(translationConfig) { session in
            let sentences = SentenceSplitter.split(english, language: .english)
            // 使用者拒絕下載語言或翻譯失敗時，改用句長等線索對齊。
            let requests = sentences.map { TranslationSession.Request(sourceText: $0.text) }
            let reference = try? await session.translations(from: requests).map(\.targetText)
            guard !Task.isCancelled else { return }
            finish(reference: reference)
        }
    }

    private func startAligning() async {
        isAligning = true
        let source = Locale.Language(identifier: "en")
        let target = ChineseScript.language(of: chinese)
        if await LanguageAvailability().status(from: source, to: target) == .unsupported {
            finish(reference: nil)
        } else if translationConfig?.target == target {
            translationConfig?.invalidate()
        } else {
            translationConfig = .init(source: source, target: target)
        }
    }

    private func finish(reference: [String]?) {
        guard isAligning else { return }
        let sentences = SentenceSplitter.split(english, language: .english)
        let pairs = SentenceAligner.align(
            english: sentences,
            chinese: SentenceSplitter.split(chinese, language: .chinese),
            reference: reference
        )
        let name = title.isBlank ? String((sentences.first?.text ?? "未命名課文").prefix(60)) : title
        let saved: Lesson
        if let lesson {
            lesson.title = name
            lesson.englishText = english
            lesson.chineseText = chinese
            lesson.pairs = pairs
            saved = lesson
        } else {
            saved = Lesson(title: name, englishText: english, chineseText: chinese, pairs: pairs)
            context.insert(saved)
        }
        try? context.save()
        onSave(saved)
        dismiss()
    }
}

extension String {
    var isBlank: Bool { allSatisfy(\.isWhitespace) }
}
