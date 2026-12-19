import LessonCore
import SwiftUI

/// 逐句上下對照的閱讀畫面。
struct ReaderView: View {
    @Bindable var lesson: Lesson

    @AppStorage("hidesChinese") private var hidesChinese = false
    @AppStorage("textScale") private var textScale = 1.0
    @AppStorage("slowSpeech") private var slowSpeech = false
    @State private var revealed: Set<SentencePair.ID> = []
    @State private var editing: SentencePair?
    @State private var isEditingText = false
    @State private var isChoosingVoice = false
    @State private var player = SpeechPlayer()
    @State private var proofreadProgress: Double?
    @State private var proofreadMessage: String?

    private var reviewCount: Int { lesson.pairs.filter(\.needsReview).count }
    private var isProofreading: Bool { proofreadProgress != nil }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if let proofreadProgress {
                        ProgressView(value: proofreadProgress) {
                            Label("AI 正在校對原文與翻譯，可以先閱讀", systemImage: "sparkles").font(.subheadline)
                        }
                    } else if let proofreadMessage {
                        Label(proofreadMessage, systemImage: "sparkles")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    if reviewCount > 0, !isProofreading {
                        Label("有 \(reviewCount) 句可能沒對準，已用橘色標示。按「⋯」可以修正。", systemImage: "exclamationmark.triangle")
                            .font(.subheadline)
                            .foregroundStyle(.orange)
                    }
                    ForEach(lesson.pairs) { pair in
                        row(pair).id(pair.id)
                    }
                    supplement("單字", lesson.vocabularyText)
                    supplement("語言註記", lesson.notesText)
                }
                .padding()
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
            .onChange(of: player.currentID) { _, id in
                if let id { withAnimation { proxy.scrollTo(id, anchor: .center) } }
            }
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(lesson.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .sheet(item: $editing) { pair in
            PairEditorView(pair: pair) { english, chinese in
                lesson.pairs.applyEdit(pair.id, english: english, chinese: chinese)
            }
        }
        .sheet(isPresented: $isChoosingVoice) { VoicePickerView() }
        .sheet(isPresented: $isEditingText) { LessonEditorView(lesson: lesson) }
        .task(id: lesson.needsProofreading) { await proofread() }
        .onDisappear { player.stop() }
    }

    private func proofread() async {
        guard lesson.needsProofreading else { return }
        if case .unavailable(let reason) = ProofreadingAvailability.current {
            proofreadMessage = reason
            return
        }
        guard #available(iOS 26.0, *) else { return }
        proofreadMessage = nil
        proofreadProgress = 0
        defer { proofreadProgress = nil }
        do {
            let before = Dictionary(uniqueKeysWithValues: lesson.pairs.map { ($0.id, $0.english) })
            let result = try await PairProofreader(model: OnDeviceProofreader()).proofread(lesson.pairs) { value in
                await MainActor.run { proofreadProgress = value }
            }
            let corrected = result.pairs.filter { $0.originalEnglish != nil && before[$0.id] != $0.english }.count
            player.stop()
            lesson.apply(result.pairs)
            var summary = corrected > 0 ? "AI 校對完成，修正了 \(corrected) 組句子的原文。" : "AI 校對完成，原文沒有需要修正的地方。"
            if result.uncheckedCount > 0 { summary += "有 \(result.uncheckedCount) 組無法判斷翻譯是否相符。" }
            proofreadMessage = summary
        } catch {
            // 離開畫面而取消：保留待校對狀態，下次開啟再繼續。
        }
    }

    @ViewBuilder
    private func supplement(_ title: String, _ text: String) -> some View {
        let lines = text.components(separatedBy: .newlines).filter { !$0.isBlank }
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    Text(line).font(.system(size: 17 * textScale)).textSelection(.enabled)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 12))
            .padding(.top, 8)
        }
    }

    private func row(_ pair: SentencePair) -> some View {
        PairRow(
            pair: pair,
            textScale: textScale,
            isSpeaking: player.currentID == pair.id,
            isChineseHidden: hidesChinese && !revealed.contains(pair.id),
            onRestore: { if !isProofreading { lesson.pairs.restoreOriginal(pair.id) } },
            onSpeak: {
                if player.currentID == pair.id { player.stop() } else { player.play([pair], slow: slowSpeech) }
            },
            onReveal: {
                guard hidesChinese else { return }
                if revealed.remove(pair.id) == nil { revealed.insert(pair.id) }
            }
        ) {
            Button("從這句開始朗讀", systemImage: "play") {
                if let i = lesson.pairs.firstIndex(where: { $0.id == pair.id }) {
                    player.play(Array(lesson.pairs[i...]), slow: slowSpeech)
                }
            }
            Divider()
            Button("編輯或拆開", systemImage: "pencil") { editing = pair }.disabled(isProofreading)
            if pair.id != lesson.pairs.last?.id {
                Button("與下一句合併", systemImage: "arrow.down.to.line") {
                    player.stop()
                    lesson.pairs.mergeWithNext(pair.id)
                }
                .disabled(isProofreading)
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button(player.isPlaying ? "停止朗讀" : "朗讀全文", systemImage: player.isPlaying ? "stop.fill" : "play.fill") {
                if player.isPlaying { player.stop() } else { player.play(lesson.pairs, slow: slowSpeech) }
            }
            Button(hidesChinese ? "顯示中文" : "隱藏中文", systemImage: hidesChinese ? "eye.slash" : "eye") {
                hidesChinese.toggle()
                revealed = []
            }
            Menu("更多", systemImage: "ellipsis.circle") {
                Stepper("字體大小", value: $textScale, in: 0.8...2.0, step: 0.1)
                Toggle("慢速朗讀", isOn: $slowSpeech)
                Button("朗讀聲音", systemImage: "person.wave.2") {
                    player.stop()
                    isChoosingVoice = true
                }
                Divider()
                Button("AI 校對", systemImage: "sparkles") {
                    proofreadMessage = nil
                    if lesson.needsProofreading { Task { await proofread() } } else { lesson.needsProofreading = true }
                }
                .disabled(isProofreading)
                Button("編輯全文並重新對照", systemImage: "doc.text") {
                    player.stop()
                    isEditingText = true
                }
                .disabled(isProofreading)
            }
        }
    }
}

private struct PairRow<MenuItems: View>: View {
    let pair: SentencePair
    let textScale: Double
    let isSpeaking: Bool
    let isChineseHidden: Bool
    let onRestore: () -> Void
    let onSpeak: () -> Void
    let onReveal: () -> Void
    @ViewBuilder let menuItems: MenuItems

    @State private var showsOriginal = false
    @ScaledMetric(relativeTo: .title3) private var englishSize = 20
    @ScaledMetric(relativeTo: .body) private var chineseSize = 17

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 8) {
                Text(pair.english.isEmpty ? "（沒有對應的英文）" : pair.english)
                    .font(.system(size: englishSize * textScale, design: .serif))
                    .foregroundStyle(pair.english.isEmpty ? .secondary : .primary)
                    .textSelection(.enabled)
                chinese
                if let original = pair.originalEnglish { correction(original) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: 0) {
                Button(isSpeaking ? "停止" : "朗讀這句", systemImage: isSpeaking ? "stop.fill" : "speaker.wave.2", action: onSpeak)
                    .frame(width: 44, height: 44)
                    .disabled(pair.english.isEmpty)
                Menu { menuItems } label: {
                    Label("更多", systemImage: "ellipsis").frame(width: 44, height: 44)
                }
            }
            .labelStyle(.iconOnly)
        }
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .padding(.vertical, 12)
        .background(
            isSpeaking ? AnyShapeStyle(Color.accentColor.opacity(0.15)) : AnyShapeStyle(Color(.secondarySystemGroupedBackground)),
            in: .rect(cornerRadius: 12)
        )
        .overlay {
            if pair.needsReview {
                RoundedRectangle(cornerRadius: 12).strokeBorder(.orange, lineWidth: 1.5)
            }
        }
    }

    private func correction(_ original: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Button(showsOriginal ? "收起辨識原文" : "AI 已修正", systemImage: "sparkles") { showsOriginal.toggle() }
                .font(.footnote)
                .frame(minHeight: 32)
            if showsOriginal {
                Text(original).font(.footnote).foregroundStyle(.secondary)
                Button("改回辨識原文", action: onRestore).font(.footnote).frame(minHeight: 32)
            }
        }
    }

    @ViewBuilder
    private var chinese: some View {
        if isChineseHidden {
            Button("點一下看中文", action: onReveal)
                .font(.system(size: chineseSize * textScale))
                .frame(minHeight: 32)
        } else {
            Text(pair.chinese.isEmpty ? "（沒有對應的中文）" : pair.chinese)
                .font(.system(size: chineseSize * textScale))
                .foregroundStyle(.secondary)
                .onTapGesture(perform: onReveal)
        }
    }
}
