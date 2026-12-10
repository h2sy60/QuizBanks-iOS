import Combine
import SwiftUI

struct ExamQuestionResult: Identifiable {
    var id: Int { question.id }
    var section: ExamSection
    var question: Question
    var answer: UserAnswer
    var score: Double
    var status: AnswerStatus
    var subjective: Grading.SubjectiveResult?
}

/// Mock exam: plan rules from bank JSON, timer, resume, grading,
/// score report with subjective slider adjustment, history.
struct ExamView: View {
    @EnvironmentObject private var store: Store

    private enum Phase { case intro, active, result }
    @State private var phase: Phase = .intro
    @State private var plan: ExamPlan?
    @State private var paper: [ExamPaperGroup] = []
    @State private var answers: [Int: UserAnswer] = [:]
    @State private var secondsLeft = 0
    @State private var paused = false
    @State private var confirmSubmit = false
    @State private var results: [ExamQuestionResult] = []
    @State private var historyEntryId: UUID?
    @State private var tickCount = 0

    private var bank: Bank? { store.bank }
    private var totalQuestions: Int { paper.reduce(0) { $0 + $1.questions.count } }
    private var answeredCount: Int {
        paper.flatMap(\.questions).count { !(answers[$0.id]?.isEmpty ?? true) }
    }
    private var totalScore: Double { results.reduce(0) { $0 + $1.score } }

    var body: some View {
        NavigationStack {
            Group {
                if let bank {
                    switch phase {
                    case .intro: intro(bank: bank)
                    case .active: activePaper(bank: bank)
                    case .result: resultView(bank: bank)
                    }
                } else {
                    EmptyStateView(icon: "timer", title: "暂无题库")
                }
            }
            .background(Color.white)
            .navigationTitle("模拟考试")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { BankSwitcherMenu() }
                if phase == .active {
                    ToolbarItem(placement: .topBarTrailing) {
                        Text(timeText)
                            .font(.headline).monospacedDigit()
                            .foregroundStyle(secondsLeft < 300 ? Color.red : Color.primary)
                    }
                }
            }
            .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
                tick()
            }
            .confirmationDialog("交卷？", isPresented: $confirmSubmit,
                                titleVisibility: .visible) {
                Button("确认交卷") { submit() }
                Button("继续答题", role: .cancel) {}
            } message: {
                Text("已答 \(answeredCount)/\(totalQuestions) 题，交卷后立即判分。")
            }
        }
    }

    private var timeText: String {
        String(format: "%02d:%02d", secondsLeft / 60, secondsLeft % 60)
    }

    // MARK: - Intro / history

    private func intro(bank: Bank) -> some View {
        ScrollView {
            VStack(spacing: 14) {
                if let saved = store.state.activeExam {
                    Card {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("有未完成的考试", systemImage: "clock.arrow.circlepath")
                                .font(.headline)
                            Text("\(saved.planTitle) · 剩余 \(saved.secondsLeft / 60) 分 \(saved.secondsLeft % 60) 秒 · 已答 \(saved.answers.values.count { !$0.isEmpty }) 题")
                                .font(.subheadline).foregroundStyle(.secondary)
                            HStack {
                                Button("继续考试") { resume(saved, bank: bank) }
                                    .buttonStyle(.glassProminent)
                                Button("放弃", role: .destructive) {
                                    store.saveActiveExam(nil)
                                }
                                .buttonStyle(.glass)
                            }
                        }
                    }
                }
                ForEach(bank.effectiveExamPlans) { plan in
                    Card {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(plan.title).font(.headline)
                                Spacer()
                                TagLabel(text: "\(plan.minutes) 分钟 · \(trimmed(plan.totalScore)) 分",
                                         color: .accentColor)
                            }
                            Text(plan.ruleText)
                                .font(.subheadline).foregroundStyle(.secondary)
                            Button("开始考试") { start(plan: plan, bank: bank) }
                                .buttonStyle(.glassProminent)
                        }
                    }
                }
                if !store.state.examHistory.isEmpty {
                    Card {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("考试记录").font(.headline)
                            ForEach(store.state.examHistory.reversed()) { entry in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(entry.planTitle).font(.subheadline)
                                        Text(entry.date.formatted(
                                            date: .abbreviated, time: .shortened))
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text("\(trimmed(entry.score))/\(trimmed(entry.totalScore))")
                                        .font(.headline).monospacedDigit()
                                }
                                Divider()
                            }
                        }
                    }
                }
            }
            .padding(Layout.pagePadding)
        }
    }

    // MARK: - Active paper

    private func activePaper(bank: Bank) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text("已答 \(answeredCount)/\(totalQuestions)")
                    .font(.subheadline)
                Spacer()
                Button(paused ? "继续" : "暂停") {
                    paused.toggle()
                    persistActive()
                }
                .buttonStyle(.glass)
                Button("交卷") { confirmSubmit = true }
                    .buttonStyle(.glassProminent)
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            if paused {
                EmptyStateView(icon: "pause.circle", title: "已暂停",
                               message: "点「继续」恢复计时与答题。")
                Spacer()
            } else {
                ScrollView {
                    VStack(spacing: 18) {
                        ForEach(paper) { group in
                            VStack(alignment: .leading, spacing: 12) {
                                Text("\(group.section.label)（\(group.questions.count) 题 · 共 \(trimmed(group.section.maxScore)) 分）")
                                    .font(.headline)
                                ForEach(Array(group.questions.enumerated()),
                                        id: \.element.id) { idx, question in
                                    VStack(alignment: .leading, spacing: 12) {
                                        Text("第 \(idx + 1) 题")
                                            .font(.caption).foregroundStyle(.secondary)
                                        QuestionStemView(bank: bank, question: question)
                                        AnswerInputView(
                                            question: question,
                                            answer: answerBinding(question.id))
                                    }
                                    .padding(.vertical, 6)
                                    Divider()
                                }
                            }
                        }
                        Button("交卷判分") { confirmSubmit = true }
                            .buttonStyle(.glassProminent)
                            .padding(.bottom, 20)
                    }
                    .padding(Layout.pagePadding)
                }
            }
        }
    }

    // MARK: - Result

    private func resultView(bank: Bank) -> some View {
        ScrollView {
            VStack(spacing: 14) {
                Card {
                    VStack(spacing: 8) {
                        Text(plan?.title ?? "成绩单").font(.headline)
                        Text("\(trimmed(totalScore)) / \(trimmed(plan?.totalScore ?? 100))")
                            .font(.largeTitle.bold()).monospacedDigit()
                        ForEach(paper) { group in
                            let score = results
                                .filter { $0.section.id == group.section.id }
                                .reduce(0) { $0 + $1.score }
                            HStack {
                                Text(group.section.label)
                                Spacer()
                                Text("\(trimmed(score))/\(trimmed(group.section.maxScore))")
                                    .monospacedDigit()
                            }
                            .font(.subheadline)
                        }
                        Text("错题已自动收录到错题本，主观题可拖动滑块微调分数。")
                            .font(.caption).foregroundStyle(.secondary)
                        Button("返回考试首页") { phase = .intro }
                            .buttonStyle(.glassProminent)
                    }
                    .frame(maxWidth: .infinity)
                }
                ForEach(results) { result in
                    resultRow(bank: bank, result: result)
                }
            }
            .padding(Layout.pagePadding)
        }
    }

    private func resultRow(bank: Bank, result: ExamQuestionResult) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    TagLabel(text: result.section.label, color: .accentColor)
                    Label(result.status.label,
                          systemImage: result.status == .correct
                              ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(statusColor(result.status))
                    Spacer()
                    Text("\(trimmed(result.score))/\(trimmed(result.section.pointsEach)) 分")
                        .font(.subheadline).monospacedDigit()
                }
                Text(result.question.question).font(.body.weight(.medium))
                BankImagesView(bank: bank, names: result.question.questionImages)
                if let subj = result.subjective {
                    Text("你的答案：\(result.answer.text.isEmpty ? "（未作答）" : result.answer.text)")
                        .font(.subheadline)
                    Text("命中采分点 \(subj.hitKeypoints.count)/\(result.question.keypoints.count)："
                         + result.question.keypoints.enumerated()
                            .map { subj.hitKeypoints.contains($0.offset) ? "✓\($0.element.label)" : "✗\($0.element.label)" }
                            .joined(separator: "；"))
                        .font(.caption).foregroundStyle(.secondary)
                    HStack {
                        Text("微调").font(.subheadline)
                        Slider(value: Binding(
                            get: { result.score },
                            set: { adjust(resultId: result.id, score: $0) }),
                            in: 0...result.section.pointsEach, step: 0.5)
                    }
                }
                DisclosureGroup("参考答案") {
                    AnswerRevealView(bank: bank, question: result.question)
                        .padding(.top, 8)
                }
                .font(.subheadline)
            }
        }
    }

    // MARK: - Logic

    private func answerBinding(_ qid: Int) -> Binding<UserAnswer> {
        Binding(get: { answers[qid] ?? UserAnswer() },
                set: { answers[qid] = $0; persistActive() })
    }

    private func start(plan: ExamPlan, bank: Bank) {
        self.plan = plan
        paper = store.buildPaper(plan: plan, bank: bank)
        answers = [:]
        secondsLeft = plan.minutes * 60
        paused = false
        results = []
        phase = .active
        persistActive()
    }

    private func resume(_ saved: ActiveExam, bank: Bank) {
        let found = bank.effectiveExamPlans.first { $0.id == saved.planId }
        plan = found ?? ExamPlan(id: saved.planId, title: saved.planTitle,
                                 minutes: saved.minutes,
                                 totalScore: saved.totalScore, sections: [])
        paper = saved.sectionOrder.compactMap { sectionId in
            guard let section = found?.sections.first(where: { $0.id == sectionId })
            else { return nil }
            let questions = (saved.sectionQuestionIds[sectionId] ?? [])
                .compactMap { bank.question(id: $0) }
            return ExamPaperGroup(section: section, questions: questions)
        }
        answers = saved.answers
        secondsLeft = saved.secondsLeft
        paused = false
        phase = .active
    }

    private func persistActive() {
        guard phase == .active, let plan else { return }
        store.saveActiveExam(ActiveExam(
            planId: plan.id, planTitle: plan.title, minutes: plan.minutes,
            totalScore: plan.totalScore,
            sectionQuestionIds: Dictionary(uniqueKeysWithValues:
                paper.map { ($0.section.id, $0.questions.map(\.id)) }),
            sectionOrder: paper.map(\.section.id),
            answers: answers, secondsLeft: secondsLeft, startedAt: Date()))
    }

    private func tick() {
        guard phase == .active, !paused else { return }
        if secondsLeft > 0 {
            secondsLeft -= 1
            tickCount += 1
            if tickCount % 10 == 0 { persistActive() }
        }
        if secondsLeft == 0 { submit() }
    }

    private func submit() {
        guard phase == .active, let plan else { return }
        var graded: [ExamQuestionResult] = []
        var sectionScores: [String: Double] = [:]
        for group in paper {
            for question in group.questions {
                let answer = answers[question.id] ?? UserAnswer()
                let outcome = Grading.examScore(question, answer: answer,
                                                section: group.section)
                graded.append(ExamQuestionResult(
                    section: group.section, question: question, answer: answer,
                    score: outcome.score, status: outcome.status,
                    subjective: outcome.subjective))
                sectionScores[group.section.id, default: 0] += outcome.score
                store.record(questionId: question.id, status: outcome.status,
                             answer: answer, score: outcome.score,
                             maxScore: group.section.pointsEach,
                             hitKeypoints: outcome.subjective?.hitKeypoints)
            }
        }
        results = graded
        let entry = ExamHistoryEntry(
            id: UUID(), date: Date(), planTitle: plan.title,
            score: graded.reduce(0) { $0 + $1.score },
            totalScore: plan.totalScore, sectionScores: sectionScores)
        historyEntryId = entry.id
        store.addExamHistory(entry)
        phase = .result
    }

    private func adjust(resultId: Int, score: Double) {
        guard let idx = results.firstIndex(where: { $0.id == resultId }) else { return }
        results[idx].score = score
        let percent = results[idx].section.pointsEach > 0
            ? score / results[idx].section.pointsEach * 100 : 0
        results[idx].status = percent >= 80 ? .correct
            : (percent >= 50 ? .fuzzy : .wrong)
        store.record(questionId: resultId, status: results[idx].status,
                     answer: results[idx].answer, score: score,
                     maxScore: results[idx].section.pointsEach,
                     hitKeypoints: results[idx].subjective?.hitKeypoints)
        if let historyEntryId {
            var sectionScores: [String: Double] = [:]
            for r in results { sectionScores[r.section.id, default: 0] += r.score }
            store.updateExamHistory(id: historyEntryId, score: totalScore,
                                    sectionScores: sectionScores)
        }
    }
}
