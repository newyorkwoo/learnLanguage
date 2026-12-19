import LessonCore
import PhotosUI
import SwiftData
import SwiftUI
import Translation
import VisionKit

/// 新增課文，或修改既有課文的全文後重新對照。
struct LessonEditorView: View {
    let lesson: Lesson?
    var onSave: (Lesson) -> Void = { _ in }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var title: String
    @State private var draft: LessonDraft
    @State private var photos: [PhotosPickerItem] = []
    @State private var showsCamera = false
    @State private var cameraError: String?
    @State private var isAligning = false
    @State private var translationConfig: TranslationSession.Configuration?

    init(lesson: Lesson?, onSave: @escaping (Lesson) -> Void = { _ in }) {
        self.lesson = lesson
        self.onSave = onSave
        _title = State(initialValue: lesson?.title ?? "")
        _draft = State(initialValue: LessonDraft(lesson: lesson))
    }

    private var canAlign: Bool {
        !isAligning && !draft.isWorking && !draft[.english].isBlank && !draft[.chinese].isBlank
    }

    var body: some View {
        NavigationStack {
            Form {
                captureSection
                if !draft.removed.isEmpty || !draft.corrections.isEmpty { changesSection }
                Section("標題") {
                    TextField("未填寫時使用課文第一句", text: $title)
                }
                ForEach(LessonDraft.Category.allCases) { category in
                    // 單字與註記不是每課都有，有內容才顯示。
                    if category == .english || category == .chinese || !draft[category].isEmpty {
                        textSection(category)
                    }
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
        // 必須掛在 Form 外面：掛在 Section 上會套用到每一列，開啟多個相機而互相關閉。
        .fullScreenCover(isPresented: $showsCamera) {
            DocumentCamera { images in
                showsCamera = false
                guard !images.isEmpty else { return }
                Task { await draft.add(pageCount: images.count) { images[$0] } }
            } onError: { error in
                showsCamera = false
                cameraError = "無法使用相機：\(error.localizedDescription)"
            }
            .ignoresSafeArea()
        }
        .onChange(of: photos) { _, items in
            guard !items.isEmpty else { return }
            photos = []
            Task {
                await draft.add(pageCount: items.count) { i in
                    guard let data = try? await items[i].loadTransferable(type: Data.self) else { return nil }
                    return UIImage(data: data)
                }
            }
        }
        .interactiveDismissDisabled(isAligning || draft.isWorking || !draft.isEmpty)
        .translationTask(translationConfig) { session in
            let sentences = SentenceSplitter.split(draft[.english], language: .english)
            // 使用者拒絕下載語言或翻譯失敗時，改用句長等線索對齊。
            let requests = sentences.map { TranslationSession.Request(sourceText: $0.text) }
            let reference = try? await session.translations(from: requests).map(\.targetText)
            guard !Task.isCancelled else { return }
            finish(reference: reference)
        }
    }

    // MARK: 區塊

    private var captureSection: some View {
        Section {
            HStack(spacing: 12) {
                if VNDocumentCameraViewController.isSupported {
                    Button {
                        cameraError = nil
                        showsCamera = true
                    } label: {
                        Label("拍照", systemImage: "camera").frame(maxWidth: .infinity)
                    }
                }
                PhotosPicker(selection: $photos, selectionBehavior: .ordered, matching: .images) {
                    Label("從相簿選", systemImage: "photo.on.rectangle").frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(draft.isWorking)

            if let message = draft.workingMessage {
                HStack(spacing: 8) {
                    ProgressView()
                    Text(message).foregroundStyle(.secondary)
                }
            }
            ForEach(draft.messages + [cameraError].compactMap { $0 }, id: \.self) { message in
                Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
            }
            if !draft.isWorking, !draft.isEmpty {
                if draft[.chinese].isBlank {
                    Label("還沒有中文翻譯，請加拍有翻譯的那一頁。", systemImage: "info.circle").foregroundStyle(.secondary)
                } else if draft[.english].isBlank {
                    Label("還沒有英文原文，請加拍有原文的那一頁。", systemImage: "info.circle").foregroundStyle(.secondary)
                }
                Button("重新自動分類", systemImage: "sparkles") { Task { await draft.resort() } }
            }
        } footer: {
            Text("課文和翻譯可以一起拍，也可以分開拍多頁。會自動分成原文、翻譯、單字和語言註記，並刪除頁碼、練習題等無關內容。")
        }
    }

    private var changesSection: some View {
        Section {
            if !draft.removed.isEmpty {
                DisclosureGroup("已刪除 \(draft.removed.count) 段無關內容") {
                    ForEach(Array(draft.removed.enumerated()), id: \.offset) { index, block in
                        HStack {
                            Text(block).font(.footnote).foregroundStyle(.secondary)
                            Spacer()
                            Menu("放回") {
                                ForEach(LessonDraft.Category.allCases) { category in
                                    Button(category.rawValue) { draft.restore(removedAt: index, to: category) }
                                }
                            }
                            .font(.footnote)
                        }
                    }
                }
            }
            if !draft.corrections.isEmpty {
                DisclosureGroup("已修正 \(draft.corrections.count) 句原文") {
                    ForEach(draft.corrections, id: \.self) { correction in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(correction.original).strikethrough().foregroundStyle(.secondary)
                                Text(correction.corrected)
                            }
                            .font(.footnote)
                            Spacer()
                            Button("還原") { draft.revert(correction) }.font(.footnote).buttonStyle(.borderless)
                        }
                    }
                }
            }
        }
        .disabled(draft.isWorking)
    }

    private func textSection(_ category: LessonDraft.Category) -> some View {
        Section {
            TextEditor(text: Binding(get: { draft[category] }, set: { draft[category] = $0 }))
                .frame(minHeight: category == .english || category == .chinese ? 140 : 80, maxHeight: 320)
                .disabled(draft.isWorking)
                .accessibilityLabel(category.rawValue)
                .overlay(alignment: .topLeading) {
                    if draft[category].isEmpty {
                        Text("拍照後自動填入，也可以直接貼上")
                            .foregroundStyle(.tertiary)
                            .padding(.top, 8)
                            .padding(.leading, 5)
                            .allowsHitTesting(false)
                    }
                }
        } header: {
            Text(category.rawValue)
        } footer: {
            if category == .chinese, lesson != nil {
                Text("重新對照會取代目前的對照結果，包括你手動修改過的句子。")
            }
        }
    }

    // MARK: 對照

    private func startAligning() async {
        isAligning = true
        let source = Locale.Language(identifier: "en")
        let target = ChineseScript.language(of: draft[.chinese])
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
        let sentences = SentenceSplitter.split(draft[.english], language: .english)
        let pairs = SentenceAligner.align(
            english: sentences,
            chinese: SentenceSplitter.split(draft[.chinese], language: .chinese),
            reference: reference
        )
        let name = title.isBlank ? String((sentences.first?.text ?? "未命名課文").prefix(60)) : title
        let saved = lesson ?? Lesson(title: name)
        saved.title = name
        saved.englishText = draft[.english]
        saved.chineseText = draft[.chinese]
        saved.vocabularyText = draft[.vocabulary]
        saved.notesText = draft[.notes]
        saved.pairs = pairs
        saved.needsProofreading = true
        if lesson == nil { context.insert(saved) }
        try? context.save()
        onSave(saved)
        dismiss()
    }
}

extension String {
    var isBlank: Bool { allSatisfy(\.isWhitespace) }
}
