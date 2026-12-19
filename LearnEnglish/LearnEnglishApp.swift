import SwiftData
import SwiftUI

@main
struct LearnEnglishApp: App {
    var body: some Scene {
        WindowGroup {
            LessonListView()
        }
        .modelContainer(for: Lesson.self)
    }
}
