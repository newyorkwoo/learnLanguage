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
    @State private var player = SpeechPlayer()

    private var reviewCount: Int { lesson.pairs.filter(\.needsReview).count }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if reviewCount > 0 {
                        Label("有 \(reviewCount) 句可能沒對準，已用橘色標示。按「⋯」可以修正。", systemImage: "exclamationmark.triangle")
                            .font(.subheadline)
                            .foregroundStyle(.orange)
                    }
                    ForEach(lesson.pairs) { pair in
                        row(pair).id(pair.id)
                    }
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
        .sheet(isPresented: $isEditingText) { LessonEditorView(lesson: lesson) }
        .onDisappear { player.stop() }
    }

    private func row(_ pair: SentencePair) -> some View {
        PairRow(
            pair: pair,
            textScale: textScale,
            isSpeaking: player.currentID == pair.id,
            isChineseHidden: hidesChinese && !revealed.contains(pair.id),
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
            Button("編輯或拆開", systemImage: "pencil") { editing = pair }
            if pair.id != lesson.pairs.last?.id {
                Button("與下一句合併", systemImage: "arrow.down.to.line") {
                    player.stop()
                    lesson.pairs.mergeWithNext(pair.id)
                }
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
                Divider()
                Button("編輯全文並重新對照", systemImage: "doc.text") {
                    player.stop()
                    isEditingText = true
                }
            }
        }
    }
}

private struct PairRow<MenuItems: View>: View {
    let pair: SentencePair
    let textScale: Double
    let isSpeaking: Bool
    let isChineseHidden: Bool
    let onSpeak: () -> Void
    let onReveal: () -> Void
    @ViewBuilder let menuItems: MenuItems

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
