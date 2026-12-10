import SwiftUI

@main
struct QuizBanksApp: App {
    @StateObject private var store = Store()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .tint(Color(red: 0.10, green: 0.38, blue: 0.95))
                .preferredColorScheme(.light)
        }
    }
}
