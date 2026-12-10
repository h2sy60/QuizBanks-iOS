import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: Store
    @State private var tab: Tab = .home

    enum Tab: Hashable { case home, practice, exam, review, more }

    var body: some View {
        TabView(selection: $tab) {
            HomeView(goPractice: { tab = .practice }, goExam: { tab = .exam })
                .tabItem { Label("题库", systemImage: "books.vertical") }
                .tag(Tab.home)
            // .id(bank) resets per-page state when the bank switches.
            PracticeView()
                .id("practice-\(store.currentBankId)")
                .tabItem { Label("刷题", systemImage: "pencil.and.list.clipboard") }
                .tag(Tab.practice)
            ExamView()
                .id("exam-\(store.currentBankId)")
                .tabItem { Label("考试", systemImage: "timer") }
                .tag(Tab.exam)
            ReviewView()
                .id("review-\(store.currentBankId)")
                .tabItem { Label("错题收藏", systemImage: "bookmark") }
                .tag(Tab.review)
            MoreView()
                .id("more-\(store.currentBankId)")
                .tabItem { Label("更多", systemImage: "ellipsis.circle") }
                .tag(Tab.more)
        }
    }
}
