import LessonCore
import SwiftData
import SwiftUI

struct LessonListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Lesson.createdAt, order: .reverse) private var lessons: [Lesson]
    @State private var selection: Lesson?
    @State private var isAdding = false
    @State private var pendingDeletion: Lesson?

    var body: some View {
        NavigationSplitView {
            List(lessons, selection: $selection) { lesson in
                NavigationLink(value: lesson) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(lesson.title).font(.headline)
                        Text("\(lesson.pairs.count) 句 · \(lesson.createdAt.formatted(date: .abbreviated, time: .omitted))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
                .swipeActions {
                    Button("刪除") { pendingDeletion = lesson }.tint(.red)
                }
                .contextMenu {
                    Button("刪除", systemImage: "trash", role: .destructive) { pendingDeletion = lesson }
                }
            }
            .navigationTitle("我的課文")
            .toolbar {
                Button("新增課文", systemImage: "plus") { isAdding = true }
            }
            .overlay {
                if lessons.isEmpty {
                    ContentUnavailableView {
                        Label("還沒有課文", systemImage: "text.book.closed")
                    } description: {
                        Text("拍下英文課文和中文翻譯，就能一句一句上下對照閱讀。")
                    } actions: {
                        Button("新增課文") { isAdding = true }.buttonStyle(.borderedProminent)
                    }
                }
            }
        } detail: {
            NavigationStack {
                if let selection {
                    ReaderView(lesson: selection).id(selection.persistentModelID)
                } else {
                    ContentUnavailableView("選擇一篇課文", systemImage: "book")
                }
            }
        }
        .sheet(isPresented: $isAdding) {
            LessonEditorView(lesson: nil) { selection = $0 }
        }
        .confirmationDialog(
            "要刪除「\(pendingDeletion?.title ?? "")」嗎？",
            isPresented: Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } }),
            titleVisibility: .visible,
            presenting: pendingDeletion
        ) { lesson in
            Button("刪除課文", role: .destructive) {
                if selection == lesson { selection = nil }
                context.delete(lesson)
            }
        } message: { _ in
            Text("刪除後無法復原。")
        }
    }
}
