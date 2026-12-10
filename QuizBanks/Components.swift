import SwiftUI

/// Shared layout constants: one spacing / corner-radius scale everywhere.
enum Layout {
    static let pagePadding: CGFloat = 20
    static let sectionSpacing: CGFloat = 20
    static let cornerRadius: CGFloat = 14
}

/// Flat content surface (no shadow stack). Liquid Glass is reserved for
/// navigation / control layers: tab bar, toolbars, bottom main buttons.
struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.black.opacity(0.035),
                        in: RoundedRectangle(cornerRadius: Layout.cornerRadius))
            .overlay(RoundedRectangle(cornerRadius: Layout.cornerRadius)
                .stroke(Color.black.opacity(0.06)))
    }
}

struct Chip: View {
    var text: String
    var selected: Bool
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.subheadline)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(selected ? Color.accentColor
                                     : Color.black.opacity(0.05),
                            in: Capsule())
                .foregroundStyle(selected ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
    }
}

struct TagLabel: View {
    var text: String
    var color: Color = .secondary
    var body: some View {
        Text(text)
            .font(.caption)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.12), in: Capsule())
            .foregroundStyle(color)
    }
}

/// Bank switcher for toolbars: one tap to switch banks from any page.
struct BankSwitcherMenu: View {
    @EnvironmentObject private var store: Store
    var body: some View {
        Menu {
            ForEach(store.banks) { bank in
                Button {
                    store.switchBank(to: bank.id)
                } label: {
                    if bank.id == store.currentBankId {
                        Label("\(bank.title)（\(bank.questions.count) 题）",
                              systemImage: "checkmark")
                    } else {
                        Text("\(bank.title)（\(bank.questions.count) 题）")
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "books.vertical")
                Text(store.bank?.title ?? "选择题库")
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.caption2)
            }
            .font(.subheadline.weight(.medium))
        }
    }
}

struct BankImagesView: View {
    @EnvironmentObject private var store: Store
    var bank: Bank
    var names: [String]
    var body: some View {
        ForEach(names, id: \.self) { name in
            if let image = store.image(named: name, bank: bank) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10)
                        .stroke(Color.black.opacity(0.08)))
            }
        }
    }
}

/// Reference answer + explanation block shown after grading / in 背题 mode.
struct AnswerRevealView: View {
    var bank: Bank
    var question: Question
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("参考答案").font(.headline)
            Text(Grading.answerSummary(question))
                .font(.body)
                .textSelection(.enabled)
            BankImagesView(bank: bank, names: question.answerImages)
            if let explanation = question.explanation, !explanation.isEmpty {
                Text("解析").font(.headline)
                Text(explanation).font(.body).textSelection(.enabled)
            }
            BankImagesView(bank: bank, names: question.explanationImages)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct EmptyStateView: View {
    var icon: String
    var title: String
    var message: String = ""
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text(title).font(.headline)
            if !message.isEmpty {
                Text(message).font(.subheadline).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

func statusColor(_ status: AnswerStatus) -> Color {
    switch status {
    case .correct: return .green
    case .wrong: return .red
    case .fuzzy: return .orange
    }
}
