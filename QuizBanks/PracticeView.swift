import SwiftUI

struct PracticeResult {
    var status: AnswerStatus
    var fillHits: [Bool]?
    var subjective: Grading.SubjectiveResult?
    var adjustedScore: Double?
}

/// Practice: filters, shuffle, only-unanswered, auto-next, study （背题）
/// mode, answer sheet, streak, bookmarks, notes, cloze masking.
struct PracticeView: View {
    @EnvironmentObject private var store: Store
    /// When set (from 错题本/收藏）, practice is scoped to these questions.
    var scopeIds: [Int]? = nil
    var scopeTitle: String? = nil
    var onClose: (() -> Void)? = nil

    @State private var filterType: QuestionType?
    @State private var filterTopic: String?
    @State private var onlyUnanswered = false
    @State private var shuffle = false
    @State private var autoNext = false
    @State private var studyMode = false
    @State private var clozeMode = false
    @State private var clozeRevealed = false
    @State private var queue: [Int] = []
    @State private var currentIdx = 0
    @State private var drafts: [Int: UserAnswer] = [:]
    @State private var results: [Int: PracticeResult] = [:]
    @State private var showSheet = false
    @State private var noteDraft = ""

    private var bank: Bank? { store.bank }
    private var currentQuestion: Question? {
        guard let bank, queue.indices.contains(currentIdx) else { return nil }
        return bank.question(id: queue[currentIdx])
    }

    var body: some View {
        NavigationStack {
            Group {
                if let bank {
                    content(bank: bank)
                } else {
                    EmptyStateView(icon: "books.vertical", title: "暂无题库")
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(scopeTitle ?? "刷题")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { BankSwitcherMenu() }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 12) {
                        Button { showSheet = true } label: {
                            Label("答题卡", systemImage: "square.grid.3x3")
                        }
                        .disabled(queue.isEmpty)
                        if let onClose {
                            Button("关闭", action: onClose)
                        }
                    }
                }
            }
            .sheet(isPresented: $showSheet) { answerSheet }
            .onAppear { if queue.isEmpty { rebuildQueue() } }
        }
    }

    @ViewBuilder
    private func content(bank: Bank) -> some View {
        VStack(spacing: 0) {
            filterBar(bank: bank)
            if let question = currentQuestion {
                ScrollView {
                    VStack(spacing: 14) {
                        statusBar(bank: bank)
                        Card {
                            VStack(alignment: .leading, spacing: 14) {
                                QuestionStemView(bank: bank, question: question)
                                if studyMode {
                                    Divider()
                                    answerBlock(bank: bank, question: question)
                                } else {
                                    AnswerInputView(
                                        question: question,
                                        answer: draftBinding(question.id),
                                        revealed: results[question.id] != nil,
                                        fillHits: results[question.id]?.fillHits,
                                        interactive: results[question.id] == nil,
                                        onPick: { gradeIfPickType(question) })
                                    actionRow(bank: bank, question: question)
                                }
                            }
                        }
                        if !studyMode, let result = results[question.id] {
                            resultCard(bank: bank, question: question, result: result)
                        }
                        noteCard(question: question)
                    }
                    .padding(16)
                }
                navBar
            } else {
                EmptyStateView(icon: "tray", title: "当前筛选下没有题目",
                               message: "换个题型/章节，或关闭「只看未做」试试。")
                Spacer()
            }
        }
    }

    // MARK: - Filters

    private func filterBar(bank: Bank) -> some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Chip(text: "全部题型", selected: filterType == nil) {
                        filterType = nil; rebuildQueue()
                    }
                    ForEach(bank.typeCounts) { entry in
                        Chip(text: "\(entry.type.label) \(entry.count)",
                             selected: filterType == entry.type) {
                            filterType = entry.type; rebuildQueue()
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Menu {
                        Button("全部章节") { filterTopic = nil; rebuildQueue() }
                        ForEach(bank.topics, id: \.self) { topic in
                            Button(topic) { filterTopic = topic; rebuildQueue() }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(filterTopic ?? "全部章节").lineLimit(1)
                            Image(systemName: "chevron.down").font(.caption2)
                        }
                        .font(.subheadline)
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(Color.white, in: Capsule())
                        .overlay(Capsule().stroke(Color.black.opacity(0.08)))
                    }
                    Chip(text: "只看未做", selected: onlyUnanswered) {
                        onlyUnanswered.toggle(); rebuildQueue()
                    }
                    Chip(text: "随机乱序", selected: shuffle) {
                        shuffle.toggle(); rebuildQueue()
                    }
                    Chip(text: "自动切题", selected: autoNext) { autoNext.toggle() }
                    Chip(text: "背题模式", selected: studyMode) { studyMode.toggle() }
                }
                .padding(.horizontal, 16)
            }
        }
        .padding(.vertical, 10)
    }

    private func statusBar(bank: Bank) -> some View {
        let done = store.state.progress.count
        return HStack {
            Text("第 \(currentIdx + 1) / \(queue.count) 题")
                .font(.subheadline.weight(.medium))
            Spacer()
            if store.streak > 1 {
                Label("连对 \(store.streak)", systemImage: "flame.fill")
                    .font(.subheadline).foregroundStyle(.orange)
            }
            Text("全库已做 \(done)/\(bank.questions.count)")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    // MARK: - Actions

    private func actionRow(bank: Bank, question: Question) -> some View {
        HStack(spacing: 12) {
            if results[question.id] == nil {
                if question.type == .multi || question.type == .fill
                    || question.type.isSubjective {
                    Button("提交答案") { grade(question, bank: bank) }
                        .buttonStyle(.glassProminent)
                } else {
                    Text("点选选项即判分").font(.caption).foregroundStyle(.secondary)
                }
                Button("看答案") { revealOnly(question, bank: bank) }
                    .buttonStyle(.glass)
            } else {
                Button("重做本题") {
                    results[question.id] = nil
                    drafts[question.id] = UserAnswer()
                }
                .buttonStyle(.glass)
            }
            Spacer()
            Button {
                store.toggleBookmark(question.id)
            } label: {
                Image(systemName: store.state.bookmarks.contains(question.id)
                      ? "star.fill" : "star")
                    .foregroundStyle(store.state.bookmarks.contains(question.id)
                                     ? Color.accentColor : Color.secondary)
            }
            .buttonStyle(.plain)
        }
    }

    private func resultCard(bank: Bank, question: Question,
                            result: PracticeResult) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label(result.status.label,
                          systemImage: result.status == .correct
                              ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.headline)
                        .foregroundStyle(statusColor(result.status))
                    if let subj = result.subjective {
                        Text("智能评分 \(trimmed(result.adjustedScore ?? subj.score))/\(trimmed(subj.maxScore)) 分 · 命中采分点 \(subj.hitKeypoints.count)/\(question.keypoints.count)")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                if let subj = result.subjective {
                    keypointList(question: question, hit: subj.hitKeypoints)
                    HStack {
                        Text("自评微调").font(.subheadline)
                        Slider(value: Binding(
                            get: { result.adjustedScore ?? subj.score },
                            set: { adjustScore(question, bank: bank, score: $0) }),
                            in: 0...subj.maxScore, step: 0.5)
                        Text("\(trimmed(result.adjustedScore ?? subj.score)) 分")
                            .font(.subheadline).monospacedDigit()
                    }
                }
                Divider()
                answerBlock(bank: bank, question: question)
            }
        }
    }

    private func keypointList(question: Question, hit: [Int]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(question.keypoints.indices, id: \.self) { idx in
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: hit.contains(idx)
                          ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(hit.contains(idx) ? Color.green : Color.secondary)
                    Text(question.keypoints[idx].label).font(.subheadline)
                }
            }
        }
    }

    /// Reference answer, with optional cloze masking of keypoint terms.
    @ViewBuilder
    private func answerBlock(bank: Bank, question: Question) -> some View {
        if question.type.isSubjective, !question.keypoints.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("参考答案").font(.headline)
                    Spacer()
                    Button(clozeMode ? "关闭遮盖" : "遮盖关键词背诵") {
                        clozeMode.toggle(); clozeRevealed = false
                    }
                    .font(.caption)
                    .buttonStyle(.glass)
                }
                if clozeMode && !clozeRevealed {
                    Text(clozeText(question))
                        .font(.body)
                        .onTapGesture { clozeRevealed = true }
                    Text("点按揭晓").font(.caption).foregroundStyle(.secondary)
                } else {
                    Text(question.answerText ?? "").font(.body).textSelection(.enabled)
                }
                BankImagesView(bank: bank, names: question.answerImages)
                if let explanation = question.explanation, !explanation.isEmpty {
                    Text("解析").font(.headline)
                    Text(explanation).font(.body)
                }
                BankImagesView(bank: bank, names: question.explanationImages)
            }
        } else {
            AnswerRevealView(bank: bank, question: question)
        }
    }

    private func clozeText(_ question: Question) -> String {
        var text = question.answerText ?? ""
        let terms = question.keypoints.flatMap(\.match)
            .filter { $0.count >= 2 }
            .sorted { $0.count > $1.count }
        for term in terms {
            text = text.replacingOccurrences(
                of: term, with: String(repeating: "▓", count: min(term.count, 6)))
        }
        return text
    }

    private func noteCard(question: Question) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Text("笔记").font(.headline)
                TextEditor(text: $noteDraft)
                    .frame(minHeight: 60)
                    .padding(6)
                    .background(Color(.secondarySystemBackground),
                                in: RoundedRectangle(cornerRadius: 10))
                HStack {
                    Spacer()
                    Button("保存笔记") { store.setNote(noteDraft, questionId: question.id) }
                        .buttonStyle(.glass)
                }
            }
        }
        .onAppear { noteDraft = store.state.notes[question.id] ?? "" }
        .onChange(of: question.id) { _, _ in
            noteDraft = store.state.notes[question.id] ?? ""
            clozeRevealed = false
        }
    }

    private var navBar: some View {
        HStack {
            Button { move(-1) } label: {
                Label("上一题", systemImage: "chevron.left")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
            .disabled(currentIdx <= 0)
            Button { move(1) } label: {
                Label("下一题", systemImage: "chevron.right")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .disabled(currentIdx >= queue.count - 1)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var answerSheet: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 48), spacing: 10)],
                          spacing: 10) {
                    ForEach(queue.indices, id: \.self) { idx in
                        let qid = queue[idx]
                        let status = store.state.progress[qid]?.status
                        Button {
                            currentIdx = idx
                            showSheet = false
                        } label: {
                            Text("\(idx + 1)")
                                .font(.subheadline.weight(idx == currentIdx ? .bold : .regular))
                                .frame(width: 44, height: 44)
                                .background(sheetColor(status: status, current: idx == currentIdx),
                                            in: RoundedRectangle(cornerRadius: 10))
                                .foregroundStyle(status == nil && idx != currentIdx
                                                 ? Color.primary : Color.white)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
            .navigationTitle("答题卡")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("关闭") { showSheet = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func sheetColor(status: AnswerStatus?, current: Bool) -> Color {
        if current { return .accentColor }
        guard let status else { return Color(.secondarySystemBackground) }
        return statusColor(status)
    }

    // MARK: - Logic

    private func rebuildQueue() {
        guard let bank else { queue = []; return }
        var ids: [Int]
        if let scopeIds {
            ids = scopeIds.filter { bank.question(id: $0) != nil }
        } else {
            ids = bank.questions.map(\.id)
        }
        ids = ids.filter { id in
            guard let q = bank.question(id: id) else { return false }
            if let filterType, q.type != filterType { return false }
            if let filterTopic, q.topic != filterTopic { return false }
            if onlyUnanswered, store.state.progress[id] != nil { return false }
            return true
        }
        queue = shuffle ? ids.shuffled() : ids
        currentIdx = 0
        // Restore stored answers/results for already-done questions.
        for id in queue where drafts[id] == nil {
            if let record = store.state.progress[id] {
                drafts[id] = record.answer
                results[id] = PracticeResult(
                    status: record.status, fillHits: nil,
                    subjective: record.maxScore.map {
                        Grading.SubjectiveResult(
                            hitKeypoints: record.hitKeypoints ?? [],
                            score: record.score ?? 0, maxScore: $0,
                            percent: $0 > 0 ? Int(((record.score ?? 0) / $0 * 100).rounded()) : 0)
                    },
                    adjustedScore: record.score)
            }
        }
    }

    private func draftBinding(_ qid: Int) -> Binding<UserAnswer> {
        Binding(get: { drafts[qid] ?? UserAnswer() },
                set: { drafts[qid] = $0 })
    }

    private func move(_ delta: Int) {
        currentIdx = min(max(0, currentIdx + delta), max(0, queue.count - 1))
    }

    private func gradeIfPickType(_ question: Question) {
        guard let bank, results[question.id] == nil else { return }
        grade(question, bank: bank)
    }

    private func grade(_ question: Question, bank: Bank) {
        let answer = drafts[question.id] ?? UserAnswer()
        if question.type.isSubjective {
            let maxScore = Grading.defaultMaxScore(
                question, bankHasTerm: bank.questions.contains { $0.type == .term })
            let subj = Grading.gradeSubjective(question, userText: answer.text,
                                               maxScore: maxScore)
            results[question.id] = PracticeResult(
                status: subj.status, fillHits: nil, subjective: subj,
                adjustedScore: subj.score)
            store.record(questionId: question.id, status: subj.status, answer: answer,
                         score: subj.score, maxScore: maxScore,
                         hitKeypoints: subj.hitKeypoints)
        } else {
            let objective = Grading.gradeObjective(question, answer: answer)
            results[question.id] = PracticeResult(
                status: objective.status, fillHits: objective.fillHits,
                subjective: nil, adjustedScore: nil)
            store.record(questionId: question.id, status: objective.status, answer: answer)
            if autoNext, objective.status == .correct {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(650))
                    move(1)
                }
            }
        }
    }

    /// 看答案： reveal and count as wrong/fuzzy like peeking in HTML study flow.
    private func revealOnly(_ question: Question, bank: Bank) {
        let answer = drafts[question.id] ?? UserAnswer()
        if question.type.isSubjective {
            let maxScore = Grading.defaultMaxScore(
                question, bankHasTerm: bank.questions.contains { $0.type == .term })
            let subj = Grading.gradeSubjective(question, userText: answer.text,
                                               maxScore: maxScore)
            results[question.id] = PracticeResult(
                status: .fuzzy, fillHits: nil, subjective: subj,
                adjustedScore: subj.score)
            store.record(questionId: question.id, status: .fuzzy, answer: answer,
                         score: subj.score, maxScore: maxScore,
                         hitKeypoints: subj.hitKeypoints)
        } else {
            let objective = Grading.gradeObjective(question, answer: answer)
            results[question.id] = PracticeResult(
                status: .wrong, fillHits: objective.fillHits,
                subjective: nil, adjustedScore: nil)
            store.record(questionId: question.id, status: .wrong, answer: answer)
        }
    }

    private func adjustScore(_ question: Question, bank: Bank, score: Double) {
        guard var result = results[question.id], let subj = result.subjective else { return }
        result.adjustedScore = score
        let percent = subj.maxScore > 0 ? score / subj.maxScore * 100 : 0
        result.status = percent >= 80 ? .correct : (percent >= 50 ? .fuzzy : .wrong)
        results[question.id] = result
        store.record(questionId: question.id, status: result.status,
                     answer: drafts[question.id] ?? UserAnswer(),
                     score: score, maxScore: subj.maxScore,
                     hitKeypoints: subj.hitKeypoints)
    }
}
