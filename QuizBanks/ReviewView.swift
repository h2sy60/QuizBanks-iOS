import SwiftUI

/// Wrong book / bookmarks / notes, each with one-tap scoped re-practice.
struct ReviewView: View {
    @EnvironmentObject private var store: Store
    @State private var tab = 0
    @State private var practiceScope: Scope?

    private struct Scope: Identifiable {
        var id: String { title }
        var title: String
        var ids: [Int]
    }

    var body: some View {
        NavigationStack {
            Group {
                if let bank = store.bank {
                    content(bank: bank)
                } else {
                    EmptyStateView(icon: "bookmark", title: "暂无题库")
                }
            }
            .background(Color.white)
            .navigationTitle("错题收藏")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { BankSwitcherMenu() }
            }
            .fullScreenCover(item: $practiceScope) { scope in
                PracticeView(scopeIds: scope.ids, scopeTitle: scope.title,
                             onClose: { practiceScope = nil })
                    .environmentObject(store)
            }
        }
    }

    private func content(bank: Bank) -> some View {
        let state = store.state
        let wrong = state.wrongBook.compactMap { bank.question(id: $0) }
        let marked = state.bookmarks.compactMap { bank.question(id: $0) }
        let noted = state.notes.keys.sorted().compactMap { bank.question(id: $0) }
        return VStack(spacing: 0) {
            Picker("分类", selection: $tab) {
                Text("错题本 \(wrong.count)").tag(0)
                Text("收藏 \(marked.count)").tag(1)
                Text("笔记 \(noted.count)").tag(2)
            }
            .pickerStyle(.segmented)
            .padding(Layout.pagePadding)

            let list = tab == 0 ? wrong : (tab == 1 ? marked : noted)
            if list.isEmpty {
                EmptyStateView(
                    icon: tab == 0 ? "checkmark.seal" : "bookmark",
                    title: tab == 0 ? "错题本是空的" : (tab == 1 ? "还没有收藏" : "还没有笔记"),
                    message: tab == 0 ? "答错的题会自动收录到这里。" : "刷题时点星标收藏、写笔记。")
                Spacer()
            } else {
                ScrollView {
                    VStack(spacing: 12) {
                        Button {
                            practiceScope = Scope(
                                title: tab == 0 ? "错题专项重刷"
                                    : (tab == 1 ? "收藏专项重刷" : "笔记题重刷"),
                                ids: list.map(\.id))
                        } label: {
                            Label("一键专项重刷（\(list.count) 题）",
                                  systemImage: "arrow.counterclockwise")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glassProminent)
                        ForEach(list) { question in
                            Card {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack(spacing: 6) {
                                        TagLabel(text: question.type.label,
                                                 color: .accentColor)
                                        TagLabel(text: question.topic)
                                        if let status = state.progress[question.id]?.status {
                                            TagLabel(text: status.label,
                                                     color: statusColor(status))
                                        }
                                        Spacer()
                                        if tab == 0 {
                                            Button("移出错题本") {
                                                store.removeFromWrongBook(question.id)
                                            }
                                            .font(.caption)
                                        } else if tab == 1 {
                                            Button("取消收藏") {
                                                store.toggleBookmark(question.id)
                                            }
                                            .font(.caption)
                                        }
                                    }
                                    Text(question.question).font(.body)
                                    if let note = state.notes[question.id], tab == 2 {
                                        Text("笔记：\(note)")
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                    }
                                    DisclosureGroup("参考答案") {
                                        AnswerRevealView(bank: bank, question: question)
                                            .padding(.top, 8)
                                    }
                                    .font(.subheadline)
                                }
                            }
                        }
                    }
                    .padding(Layout.pagePadding)
                }
            }
        }
    }
}
