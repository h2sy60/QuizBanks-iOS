import SwiftUI

struct PracticeResult {
    var status: AnswerStatus
    var fillHits: [Bool]?
    var subjective: Grading.SubjectiveResult?
    var adjustedScore: Double?
}

/// Practice: filters (in a sheet), shuffle, only-unanswered, auto-next,
/// study （背题） mode, answer sheet, streak, bookmarks, notes, cloze masking.
///
/// Scoped practice （错题/收藏/笔记专项重刷） always starts blank: stored
/// answers are never restored into `drafts`/`results`, so every question
/// is answerable again. History is untouched until re-graded, when
/// `Store.record` removes correct answers from the wrong book and keeps
/// wrong/fuzzy ones. Normal practice restores stored answers for review,
/// until 整组重新作答 (`freshSession`) clears the session the same way.
struct PracticeView: View {
    @EnvironmentObject private var store: Store
    /// When set (from 错题本/收藏/笔记）, practice is scoped to these questions.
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
    /// True after 整组重新作答： this session ignores stored answers.
    @State private var freshSession = false
    @State private var showSheet = false
    @State private var showFilters = false
    @State private var noteDraft = ""
    @State private var noteExpanded = false

    private var bank: Bank? { store.bank }
    private var isScoped: Bool { scopeIds != nil }
    /// Whether stored answers must stay hidden this session.
    private var blankSession: Bool { isScoped || freshSession }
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
            .background(Color.white)
            .navigationTitle(scopeTitle ?? "刷题")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { BankSwitcherMenu() }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 16) {
                        Button { showFilters = true } label: {
                            Label("筛选", systemImage: "line.3.horizontal.decrease")
                        }
                        if let onClose {
                            Button("关闭", action: onClose)
                        }
                    }
                }
            }
            .sheet(isPresented: $showSheet) { answerSheet }
            .sheet(isPresented: $showFilters) {
                if let bank { filterSheet(bank: bank) }
            }
            .onAppear { if queue.isEmpty { rebuildQueue() } }
        }
    }

    @ViewBuilder
    private func content(bank: Bank) -> some View {
        VStack(spacing: 0) {
            if let question = currentQuestion {
                progressHeader(bank: bank)
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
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
                            if let result = results[question.id] {
                                Divider()
                                resultSection(bank: bank, question: question,
                                              result: result)
                            }
                        }
                        Divider()
                        noteSection(question: question)
                    }
                    .padding(.horizontal, Layout.pagePadding)
                    .padding(.vertical, 16)
                }
                bottomBar(question: question)
            } else {
                EmptyStateView(icon: "tray", title: "当前筛选下没有题目",
                               message: "点右上角「筛选」换个题型/章节，或关闭「只看未做」试试。")
                Spacer()
            }
        }
        .onChange(of: currentQuestion?.id) { _, newId in
            noteDraft = newId.flatMap { store.state.notes[$0] } ?? ""
            noteExpanded = false
            clozeRevealed = false
        }
        .onAppear {
            if let question = currentQuestion {
                noteDraft = store.state.notes[question.id] ?? ""
            }
        }
    }

    // MARK: - Header / bottom bar

    private func progressHeader(bank: Bank) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Text("第 \(currentIdx + 1) / \(queue.count) 题")
                    .font(.subheadline.weight(.medium))
                if store.streak > 1 {
                    Label("连对 \(store.streak)", systemImage: "flame.fill")
                        .font(.subheadline).foregroundStyle(.orange)
                }
                Spacer()
                Text(blankSession
                     ? "本轮已答 \(results.count)/\(queue.count)"
                     : "全库已做 \(store.state.progress.count)/\(bank.questions.count)")
                    .font(.caption).foregroundStyle(.secondary)
            }
            ProgressView(value: Double(currentIdx + 1),
                         total: Double(max(1, queue.count)))
            if let summary = filterSummary {
                Text(summary)
                    .font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, Layout.pagePadding)
        .padding(.top, 10)
        .padding(.bottom, 6)
    }

    private var filterSummary: String? {
        var parts: [String] = []
        if let filterType { parts.append(filterType.label) }
        if let filterTopic { parts.append(filterTopic) }
        if onlyUnanswered { parts.append("只看未做") }
        if shuffle { parts.append("随机乱序") }
        if autoNext { parts.append("自动切题") }
        if studyMode { parts.append("背题模式") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func bottomBar(question: Question) -> some View {
        HStack(spacing: 12) {
            Button { move(-1) } label: {
                Label("上一题", systemImage: "chevron.left")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
            .disabled(currentIdx <= 0)
            Button {
                store.toggleBookmark(question.id)
            } label: {
                Image(systemName: store.state.bookmarks.contains(question.id)
                      ? "star.fill" : "star")
                    .foregroundStyle(store.state.bookmarks.contains(question.id)
                                     ? Color.accentColor : Color.secondary)
                    .frame(width: 28)
            }
            .buttonStyle(.plain)
            Button { showSheet = true } label: {
                Image(systemName: "square.grid.3x3")
                    .foregroundStyle(Color.secondary)
                    .frame(width: 28)
            }
            .buttonStyle(.plain)
            .disabled(queue.isEmpty)
            Button { move(1) } label: {
                Label("下一题", systemImage: "chevron.right")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .disabled(currentIdx >= queue.count - 1)
        }
        .padding(.horizontal, Layout.pagePadding)
        .padding(.vertical, 10)
        .background(Color.white)
        .overlay(alignment: .top) { Divider() }
    }

    // MARK: - Filter sheet

    private func filterSheet(bank: Bank) -> some View {
        NavigationStack {
            List {
                Section("题型") {
                    filterRow(title: "全部题型", selected: filterType == nil) {
                        filterType = nil; rebuildQueue()
                    }
                    ForEach(bank.typeCounts) { entry in
                        filterRow(title: "\(entry.type.label) \(entry.count)",
                                  selected: filterType == entry.type) {
                            filterType = entry.type; rebuildQueue()
                        }
                    }
                }
                Section("章节") {
                    filterRow(title: "全部章节", selected: filterTopic == nil) {
                        filterTopic = nil; rebuildQueue()
                    }
                    ForEach(bank.topics, id: \.self) { topic in
                        filterRow(title: topic, selected: filterTopic == topic) {
                            filterTopic = topic; rebuildQueue()
                        }
                    }
                }
                Section("选项") {
                    Toggle("只看未做", isOn: rebuildBinding($onlyUnanswered))
                    Toggle("随机乱序", isOn: rebuildBinding($shuffle))
                    Toggle("自动切题", isOn: $autoNext)
                    Toggle("背题模式", isOn: $studyMode)
                }
                Section {
                    Button(isScoped ? "重新作答本组" : "整组重新作答") {
                        restartSession()
                        showFilters = false
                    }
                    Text("清空本轮作答从头再答，不删除历史进度；重新判分后覆盖原记录，答对移出错题本。")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("筛选")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { showFilters = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func filterRow(title: String, selected: Bool,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).foregroundStyle(Color.primary)
                Spacer()
                if selected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Color.accentColor)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Toggle binding that rebuilds the queue after the value changes.
    private func rebuildBinding(_ source: Binding<Bool>) -> Binding<Bool> {
        Binding(get: { source.wrappedValue },
                set: { source.wrappedValue = $0; rebuildQueue() })
    }

    // MARK: - Actions / result / note

    @ViewBuilder
    private func actionRow(bank: Bank, question: Question) -> some View {
        if results[question.id] == nil {
            HStack(spacing: 12) {
                if question.type == .multi || question.type == .fill
                    || question.type.isSubjective {
                    Button { grade(question, bank: bank) } label: {
                        Text("提交答案").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                }
                Button { revealOnly(question, bank: bank) } label: {
                    Text("看答案").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
            }
        } else {
            Button("重做本题") {
                results[question.id] = nil
                drafts[question.id] = UserAnswer()
            }
            .buttonStyle(.glass)
        }
    }

    private func resultSection(bank: Bank, question: Question,
                               result: PracticeResult) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Label(result.status.label,
                      systemImage: result.status == .correct
                          ? "checkmark.circle.fill"
                          : (result.status == .fuzzy
                             ? "minus.circle.fill" : "xmark.circle.fill"))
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
            answerBlock(bank: bank, question: question)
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

    /// Note collapsed to one line by default; tap to edit.
    private func noteSection(question: Question) -> some View {
        let saved = store.state.notes[question.id] ?? ""
        return VStack(alignment: .leading, spacing: 10) {
            Button {
                noteExpanded.toggle()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: saved.isEmpty ? "note.text" : "note.text.badge.plus")
                        .foregroundStyle(saved.isEmpty ? Color.secondary
                                                       : Color.accentColor)
                    Text("笔记").font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.primary)
                    Text(saved.isEmpty ? "添加笔记" : saved)
                        .font(.subheadline).foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: noteExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if noteExpanded {
                TextEditor(text: $noteDraft)
                    .frame(minHeight: 72)
                    .padding(6)
                    .background(Color.black.opacity(0.04),
                                in: RoundedRectangle(cornerRadius: 10))
                HStack {
                    Spacer()
                    Button("保存笔记") {
                        store.setNote(noteDraft, questionId: question.id)
                        noteExpanded = false
                    }
                    .buttonStyle(.glass)
                }
            }
        }
    }

    // MARK: - Answer sheet

    private var answerSheet: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 48), spacing: 10)],
                          spacing: 10) {
                    ForEach(queue.indices, id: \.self) { idx in
                        let qid = queue[idx]
                        // Scoped / fresh sessions colour by this round only,
                        // never by the stored history being re-done.
                        let status = blankSession
                            ? results[qid]?.status
                            : (results[qid]?.status
                               ?? store.state.progress[qid]?.status)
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
        guard let status else { return Color.black.opacity(0.06) }
        return statusColor(status)
    }

    // MARK: - Logic

    /// Clear this session's answers without touching stored history.
    private func restartSession() {
        freshSession = true
        drafts = [:]
        results = [:]
        currentIdx = 0
    }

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
            if onlyUnanswered {
                // In a blank session "unanswered" means not yet answered
                // this round; stored history must not empty the queue.
                if blankSession {
                    if results[id] != nil { return false }
                } else if store.state.progress[id] != nil {
                    return false
                }
            }
            return true
        }
        queue = shuffle ? ids.shuffled() : ids
        currentIdx = 0
        // Normal practice restores stored answers for review. Scoped
        // re-practice and fresh sessions never do, and this round's
        // existing drafts/results are never overwritten either way.
        guard !blankSession else { return }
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
