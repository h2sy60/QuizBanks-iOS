import SwiftUI

/// Answer input for every question type, shared by practice and exam.
/// `revealed` highlights correct/incorrect choices after grading.
struct AnswerInputView: View {
    var question: Question
    @Binding var answer: UserAnswer
    var revealed: Bool = false
    var fillHits: [Bool]? = nil
    var interactive: Bool = true
    /// Called after a single-choice / true-false pick (practice auto-grades).
    var onPick: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch question.type {
            case .single, .multi:
                ForEach(question.options) { option in
                    optionRow(option)
                }
            case .tf:
                HStack(spacing: 12) {
                    tfButton(title: "正确 √", value: true)
                    tfButton(title: "错误 ×", value: false)
                }
            case .fill:
                ForEach(question.fillAnswers.indices, id: \.self) { idx in
                    HStack(spacing: 8) {
                        Text("空 \(idx + 1)")
                            .font(.subheadline).foregroundStyle(.secondary)
                        TextField("填写答案", text: blankBinding(idx))
                            .textFieldStyle(.roundedBorder)
                            .autocorrectionDisabled()
                            .disabled(!interactive)
                        if let hits = fillHits, idx < hits.count {
                            Image(systemName: hits[idx] ? "checkmark.circle.fill"
                                                         : "xmark.circle.fill")
                                .foregroundStyle(hits[idx] ? Color.green : Color.red)
                        }
                    }
                }
            case .term, .short:
                TextEditor(text: $answer.text)
                    .frame(minHeight: 130)
                    .padding(6)
                    .background(Color.black.opacity(0.04),
                                in: RoundedRectangle(cornerRadius: 10))
                    .disabled(!interactive)
                    .overlay(alignment: .topLeading) {
                        if answer.text.isEmpty {
                            Text("写下你的答案，提交后按采分点智能评分")
                                .font(.subheadline).foregroundStyle(.tertiary)
                                .padding(12)
                                .allowsHitTesting(false)
                        }
                    }
            }
        }
    }

    private func blankBinding(_ idx: Int) -> Binding<String> {
        Binding(
            get: { idx < answer.blanks.count ? answer.blanks[idx] : "" },
            set: { newValue in
                while answer.blanks.count <= idx { answer.blanks.append("") }
                answer.blanks[idx] = newValue
            })
    }

    private func optionRow(_ option: QuestionOption) -> some View {
        let selected = answer.keys.contains(option.key)
        let isCorrect = question.answerKeys.contains(option.key)
        var border = Color.black.opacity(0.08)
        var background = Color.black.opacity(0.03)
        if revealed {
            if isCorrect {
                border = .green; background = Color.green.opacity(0.10)
            } else if selected {
                border = .red; background = Color.red.opacity(0.10)
            }
        } else if selected {
            border = .accentColor; background = Color.accentColor.opacity(0.10)
        }
        return Button {
            guard interactive else { return }
            if question.type == .single {
                answer.keys = [option.key]
                onPick?()
            } else if selected {
                answer.keys.removeAll { $0 == option.key }
            } else {
                answer.keys.append(option.key)
            }
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Text(option.key)
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 28, height: 28)
                    .background(selected || (revealed && isCorrect)
                                ? Color.accentColor : Color(.secondarySystemBackground),
                                in: Circle())
                    .foregroundStyle(selected || (revealed && isCorrect)
                                     ? Color.white : Color.primary)
                Text(option.text)
                    .font(.body)
                    .multilineTextAlignment(.leading)
                    .foregroundStyle(Color.primary)
                Spacer(minLength: 0)
                if revealed && isCorrect {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                } else if revealed && selected {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(background, in: RoundedRectangle(cornerRadius: Layout.cornerRadius))
            .overlay(RoundedRectangle(cornerRadius: Layout.cornerRadius).stroke(border, lineWidth: 1.2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func tfButton(title: String, value: Bool) -> some View {
        let selected = answer.boolValue == value
        let isCorrect = question.answerBool == value
        var border = Color.black.opacity(0.08)
        var background = Color.black.opacity(0.03)
        if revealed {
            if isCorrect { border = .green; background = Color.green.opacity(0.10) }
            else if selected { border = .red; background = Color.red.opacity(0.10) }
        } else if selected {
            border = .accentColor; background = Color.accentColor.opacity(0.10)
        }
        return Button {
            guard interactive else { return }
            answer.boolValue = value
            onPick?()
        } label: {
            Text(title)
                .font(.body.weight(.medium))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(background, in: RoundedRectangle(cornerRadius: Layout.cornerRadius))
                .overlay(RoundedRectangle(cornerRadius: Layout.cornerRadius).stroke(border, lineWidth: 1.2))
                .foregroundStyle(Color.primary)
        }
        .buttonStyle(.plain)
    }
}

/// Question stem card header: type/topic tags + stem + question images.
struct QuestionStemView: View {
    var bank: Bank
    var question: Question
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("\(question.type.label) · \(question.topic)")
                    .font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                Text("#\(question.id)").font(.caption).foregroundStyle(.tertiary)
            }
            Text(question.question)
                .font(.title3.weight(.medium))
                .textSelection(.enabled)
            BankImagesView(bank: bank, names: question.questionImages)
        }
    }
}
