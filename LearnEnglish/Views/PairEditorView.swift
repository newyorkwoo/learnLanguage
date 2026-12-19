import LessonCore
import SwiftUI

/// 修改單句內容；用換行把一組拆成多組。
struct PairEditorView: View {
    let onSave: (_ english: String, _ chinese: String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var english: String
    @State private var chinese: String

    init(pair: SentencePair, onSave: @escaping (String, String) -> Void) {
        self.onSave = onSave
        _english = State(initialValue: pair.english)
        _chinese = State(initialValue: pair.chinese)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("英文") { TextEditor(text: $english).frame(minHeight: 110).accessibilityLabel("英文") }
                Section {
                    TextEditor(text: $chinese).frame(minHeight: 110).accessibilityLabel("中文")
                } header: {
                    Text("中文")
                } footer: {
                    Text("想拆成兩句時，在英文和中文要斷開的地方各按一次換行。兩邊都清空則會刪除這組句子。")
                }
            }
            .navigationTitle("編輯句子")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") {
                        onSave(english, chinese)
                        dismiss()
                    }
                }
            }
        }
    }
}
