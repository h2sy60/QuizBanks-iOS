import SwiftUI
import UniformTypeIdentifiers

/// Home: bank list with one-tap switching + current-bank overview.
struct HomeView: View {
    @EnvironmentObject private var store: Store
    var goPractice: () -> Void
    var goExam: () -> Void
    @State private var importing = false
    @State private var message: String?
    @State private var bankToDelete: Bank?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if let error = store.loadError {
                        Card { Label(error, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red) }
                    }
                    ForEach(store.banks) { bank in
                        bankCard(bank)
                    }
                    Button {
                        importing = true
                    } label: {
                        Label("导入自定义题库 JSON", systemImage: "square.and.arrow.down")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.glass)
                    Text("导入格式见「更多 → 导入格式说明」；导入后题库会出现在列表中，可随时切换，进度独立保存。")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("题海拾光")
            .fileImporter(isPresented: $importing,
                          allowedContentTypes: [.json]) { result in
                handleImport(result)
            }
            .alert("提示", isPresented: Binding(
                get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("好", role: .cancel) {}
            } message: { Text(message ?? "") }
            .confirmationDialog("删除自定义题库？", isPresented: Binding(
                get: { bankToDelete != nil },
                set: { if !$0 { bankToDelete = nil } }),
                titleVisibility: .visible) {
                if let bank = bankToDelete {
                    Button("删除「\(bank.title)」及其进度", role: .destructive) {
                        store.deleteCustomBank(id: bank.id)
                        bankToDelete = nil
                    }
                }
                Button("取消", role: .cancel) { bankToDelete = nil }
            }
        }
    }

    private func bankCard(_ bank: Bank) -> some View {
        let state = store.state(for: bank.id)
        let done = state.progress.count
        let correct = state.progress.values.count { $0.status == .correct }
        let isCurrent = bank.id == store.currentBankId
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(bank.title).font(.headline)
                        Text(bank.subtitle.isEmpty
                             ? "\(bank.questions.count) 题" : bank.subtitle)
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if isCurrent {
                        TagLabel(text: "当前题库", color: .accentColor)
                    }
                    if store.customBankIds.contains(bank.id) {
                        Button(role: .destructive) { bankToDelete = bank } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.red)
                    }
                }
                HStack(spacing: 6) {
                    ForEach(bank.typeCounts) { entry in
                        TagLabel(text: "\(entry.type.label) \(entry.count)")
                    }
                }
                ProgressView(value: Double(done),
                             total: Double(max(1, bank.questions.count)))
                HStack {
                    Text("已做 \(done)/\(bank.questions.count) · 答对 \(correct) · 错题 \(state.wrongBook.count) · 收藏 \(state.bookmarks.count)")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    if isCurrent {
                        Button("开始刷题", action: goPractice)
                            .buttonStyle(.glassProminent)
                        Button("模拟考试", action: goExam)
                            .buttonStyle(.glass)
                    } else {
                        Button("切换到此题库") { store.switchBank(to: bank.id) }
                            .buttonStyle(.glassProminent)
                    }
                }
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 16)
            .stroke(isCurrent ? Color.accentColor : Color.clear, lineWidth: 1.5))
    }

    private func handleImport(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error):
            message = "导入失败：\(error.localizedDescription)"
        case .success(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let bank = try store.importBank(data: Data(contentsOf: url))
                store.switchBank(to: bank.id)
                message = "已导入「\(bank.title)」（\(bank.questions.count) 题），已切换为当前题库。"
            } catch {
                message = "导入失败：\(error.localizedDescription)"
            }
        }
    }
}
