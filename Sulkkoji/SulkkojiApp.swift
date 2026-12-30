import SwiftData
import SwiftUI

@main
struct SulkkojiApp: App {
    private let container: ModelContainer = {
        #if DEBUG
        if let container = DebugSeed.container() { return container }
        #endif
        do {
            return try ModelContainer(for: Drink.self)
        } catch {
            fatalError("저장소를 열 수 없음: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            RootView()
                .tint(Color.labelPaper)
                .preferredColorScheme(.dark)
        }
        .modelContainer(container)
    }
}
