import SwiftUI
import UniformTypeIdentifiers

/// Home: current bank as one large card, other banks as compact rows
/// (tap a row to switch), import as a secondary entry at the bottom.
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
                VStack(alignment: .leading, spacing: Layout.sectionSpacing) {
                    if let error = store.loadError {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                            .font(.subheadline)
                    }
                    if let current = store.bank {
                        currentBankCard(current)
                    }
                    let others = store.banks.filter { $0.id != store.currentBankId }
                    if !others.isEmpty {
                        VStack(alignment: .leading, spacing: 0) {
                            Text("切换题库")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .padding(.bottom, 4)
                            ForEach(others) { bank in
                                bankRow(bank)
                                if bank.id != others.last?.id {
                                    Divider()
                                }
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Button {
                            importing = true
                        } label: {
                            Label("导入自定义题库 JSON",
                                  systemImage: "square.and.arrow.down")
                                .font(.subheadline)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Color.accentColor)
                        Text("导入格式见「更多 → 导入格式说明」；导入后出现在题库列表，可随时切换，进度独立保存。")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.top, 4)
                }
                .padding(Layout.pagePadding)
            }
            .background(Color.white)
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

    private func currentBankCard(_ bank: Bank) -> some View {
        let state = store.state(for: bank.id)
        let done = state.progress.count
        let correct = state.progress.values.count { $0.status == .correct }
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(bank.title).font(.title3.weight(.semibold))
                    Text(bank.subtitle.isEmpty
                         ? "\(bank.questions.count) 题" : bank.subtitle)
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                TagLabel(text: "当前题库", color: .accentColor)
                if store.customBankIds.contains(bank.id) {
                    deleteButton(bank)
                }
            }
            ProgressView(value: Double(done),
                         total: Double(max(1, bank.questions.count)))
            Text("已做 \(done)/\(bank.questions.count) · 答对 \(correct) · 错题 \(state.wrongBook.count) · 收藏 \(state.bookmarks.count)")
                .font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Button(action: goPractice) {
                    Text("开始刷题").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                Button(action: goExam) {
                    Text("模拟考试").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
            }
        }
        .padding(16)
        .background(Color.black.opacity(0.035),
                    in: RoundedRectangle(cornerRadius: Layout.cornerRadius))
        .overlay(RoundedRectangle(cornerRadius: Layout.cornerRadius)
            .stroke(Color.accentColor.opacity(0.45), lineWidth: 1.2))
    }

    private func bankRow(_ bank: Bank) -> some View {
        let state = store.state(for: bank.id)
        let done = state.progress.count
        return HStack(spacing: 12) {
            Button {
                store.switchBank(to: bank.id)
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(bank.title).font(.body.weight(.medium))
                            .foregroundStyle(Color.primary)
                        Text("\(bank.questions.count) 题 · 已做 \(done) · 错题 \(state.wrongBook.count)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if store.customBankIds.contains(bank.id) {
                deleteButton(bank)
            }
        }
        .padding(.vertical, 12)
    }

    private func deleteButton(_ bank: Bank) -> some View {
        Button(role: .destructive) { bankToDelete = bank } label: {
            Image(systemName: "trash")
        }
        .buttonStyle(.plain)
        .foregroundStyle(.red)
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
