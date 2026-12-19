import AVFoundation
import LessonCore
import SwiftUI

/// 試聽並選擇朗讀的聲音。
struct VoicePickerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(VoiceCatalog.storageKey) private var selectedID = ""
    @AppStorage("slowSpeech") private var slowSpeech = false
    @State private var voices = VoiceCatalog.voices()
    @State private var player = SpeechPlayer()

    private var natural: [AVSpeechSynthesisVoice] { voices.filter(\.isNatural) }
    private var basic: [AVSpeechSynthesisVoice] { voices.filter { !$0.isNatural } }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    row(name: "自動", detail: "使用已下載的最自然聲音", id: "")
                }
                Section {
                    ForEach(natural, id: \.identifier) { row(name: $0.name, detail: $0.detail, id: $0.identifier) }
                    if natural.isEmpty {
                        Label("還沒有下載擬真聲音，目前只能用基本聲音。", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                    }
                } header: {
                    Text("擬真聲音")
                } footer: {
                    Text("下載方式：打開 iPhone 或 iPad 的「設定」→「輔助使用」，進入朗讀內容的設定，選「聲音」→「英文」，點一個名字，下載標示「高級」或「增強」的版本。免費，下載後回到這裡就會出現。Siri 的聲音無法給其他 App 使用。")
                }
                if !basic.isEmpty {
                    Section("基本聲音") {
                        ForEach(basic, id: \.identifier) { row(name: $0.name, detail: $0.detail, id: $0.identifier) }
                    }
                }
            }
            .navigationTitle("朗讀聲音")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVSpeechSynthesizer.availableVoicesDidChangeNotification).receive(on: RunLoop.main)) { _ in
            voices = VoiceCatalog.voices()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { voices = VoiceCatalog.voices() }
        }
        .onDisappear { player.stop() }
    }

    private func row(name: String, detail: String, id: String) -> some View {
        Button {
            selectedID = id
            player.play([SentencePair(english: "Last Saturday, we went to the night market. What do you want to eat?", chinese: "")], slow: slowSpeech)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).foregroundStyle(.primary)
                    Text(detail).font(.footnote).foregroundStyle(.secondary)
                }
                Spacer()
                if selectedID == id { Image(systemName: "checkmark").foregroundStyle(.tint) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selectedID == id ? .isSelected : [])
        .accessibilityHint("選擇並試聽")
    }
}
