import SwiftUI
import UniformTypeIdentifiers

/// More: quick search, timeline (when the bank has one), mastery stats,
/// backup export/import, custom-bank format, reset.
struct MoreView: View {
    @EnvironmentObject private var store: Store

    var body: some View {
        NavigationStack {
            List {
                if let bank = store.bank {
                    Section(bank.title) {
                        NavigationLink {
                            SearchView(bank: bank)
                        } label: { Label("题库速查", systemImage: "magnifyingglass") }
                        if !bank.timeline.isEmpty {
                            NavigationLink {
                                TimelineView(bank: bank)
                            } label: { Label("历史时间轴", systemImage: "timeline.selection") }
                        }
                        NavigationLink {
                            StatsView(bank: bank)
                        } label: { Label("掌握度统计", systemImage: "chart.bar") }
                    }
                }
                Section("数据") {
                    NavigationLink {
                        BackupView()
                    } label: { Label("进度备份与恢复", systemImage: "externaldrive") }
                    NavigationLink {
                        ImportFormatView()
                    } label: { Label("导入题库格式说明", systemImage: "doc.text") }
                }
                Section {
                    Text("题海拾光 1.0.0 · 题库与图片全部内置，零在线。进度按题库独立保存在本机。")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("更多")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { BankSwitcherMenu() }
            }
        }
    }
}

// MARK: - Quick search

struct SearchView: View {
    @EnvironmentObject private var store: Store
    var bank: Bank
    @State private var query = ""
    @State private var filterType: QuestionType?
    @State private var expandAll = false

    private var results: [Question] {
        bank.questions.filter { q in
            if let filterType, q.type != filterType { return false }
            if query.isEmpty { return true }
            let haystack = q.question + " " + q.topic + " "
                + q.options.map(\.text).joined(separator: " ") + " "
                + (q.answerText ?? "") + " " + q.fillAnswers.joined(separator: " ")
            return haystack.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Chip(text: "全部", selected: filterType == nil) { filterType = nil }
                        ForEach(bank.typeCounts) { entry in
                            Chip(text: entry.type.label,
                                 selected: filterType == entry.type) {
                                filterType = entry.type
                            }
                        }
                        Chip(text: expandAll ? "收起答案" : "展开全部答案",
                             selected: expandAll) { expandAll.toggle() }
                    }
                }
                Text("共 \(results.count) 题").font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ForEach(results) { question in
                    Card {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 6) {
                                TagLabel(text: question.type.label, color: .accentColor)
                                TagLabel(text: question.topic)
                                Spacer()
                                Text("#\(question.id)").font(.caption)
                                    .foregroundStyle(.tertiary)
                            }
                            Text(question.question).font(.body)
                            BankImagesView(bank: bank, names: question.questionImages)
                            if expandAll {
                                Divider()
                                AnswerRevealView(bank: bank, question: question)
                            } else {
                                DisclosureGroup("参考答案") {
                                    AnswerRevealView(bank: bank, question: question)
                                        .padding(.top, 8)
                                }
                                .font(.subheadline)
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("题库速查")
        .searchable(text: $query, prompt: "搜索题干、选项或答案")
    }
}

// MARK: - Timeline

struct TimelineView: View {
    var bank: Bank
    @State private var filterEra: String?

    private var nodes: [TimelineNode] {
        bank.timeline
            .filter { filterEra == nil || $0.era == filterEra }
            .sorted { ($0.year, $0.month) < ($1.year, $1.month) }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Chip(text: "全部时期", selected: filterEra == nil) {
                            filterEra = nil
                        }
                        ForEach(bank.topics, id: \.self) { era in
                            Chip(text: era, selected: filterEra == era) {
                                filterEra = era
                            }
                        }
                    }
                }
                ForEach(nodes) { node in
                    HStack(alignment: .top, spacing: 12) {
                        VStack(spacing: 4) {
                            Circle().fill(Color.accentColor)
                                .frame(width: 10, height: 10)
                            Rectangle().fill(Color.black.opacity(0.12))
                                .frame(width: 2)
                        }
                        Card {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 6) {
                                    Text(node.dateText).font(.headline)
                                    TagLabel(text: node.era)
                                }
                                Text(node.title).font(.body)
                                if !node.answerText.isEmpty {
                                    Text(node.answerText)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                } else if let q = bank.question(id: node.qId) {
                                    Text(Grading.answerSummary(q))
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("历史时间轴")
    }
}

// MARK: - Stats

struct StatsView: View {
    @EnvironmentObject private var store: Store
    var bank: Bank

    var body: some View {
        let state = store.state
        ScrollView {
            VStack(spacing: 14) {
                Card {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("总体").font(.headline)
                        let done = state.progress.count
                        let correct = state.progress.values.count { $0.status == .correct }
                        let fuzzy = state.progress.values.count { $0.status == .fuzzy }
                        let wrong = state.progress.values.count { $0.status == .wrong }
                        Text("已做 \(done)/\(bank.questions.count) · 正确 \(correct) · 模糊 \(fuzzy) · 错误 \(wrong)")
                            .font(.subheadline)
                        ProgressView(value: Double(done),
                                     total: Double(max(1, bank.questions.count)))
                        Text("错题本 \(state.wrongBook.count) · 收藏 \(state.bookmarks.count) · 笔记 \(state.notes.count) · 考试 \(state.examHistory.count) 次")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Card {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("分题型掌握度").font(.headline)
                        ForEach(bank.typeCounts) { entry in
                            masteryRow(label: entry.type.label,
                                       questions: bank.questions.filter { $0.type == entry.type },
                                       state: state)
                        }
                    }
                }
                Card {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("分章节掌握度").font(.headline)
                        ForEach(bank.topics, id: \.self) { topic in
                            masteryRow(label: topic,
                                       questions: bank.questions.filter { $0.topic == topic },
                                       state: state)
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("掌握度统计")
    }

    private func masteryRow(label: String, questions: [Question],
                            state: BankState) -> some View {
        let done = questions.count { state.progress[$0.id] != nil }
        let correct = questions.count { state.progress[$0.id]?.status == .correct }
        let rate = done > 0 ? Int(Double(correct) / Double(done) * 100) : 0
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label).font(.subheadline).lineLimit(1)
                Spacer()
                Text("\(correct)/\(done) 答对 · \(rate)%（共 \(questions.count) 题）")
                    .font(.caption).foregroundStyle(.secondary)
            }
            ProgressView(value: Double(correct), total: Double(max(1, questions.count)))
        }
    }
}

// MARK: - Backup / reset

struct BackupView: View {
    @EnvironmentObject private var store: Store
    @State private var exportURL: URL?
    @State private var importing = false
    @State private var message: String?
    @State private var confirmReset = false

    var body: some View {
        List {
            Section("进度备份") {
                Button("生成备份文件") {
                    do { exportURL = try store.exportBackup() }
                    catch { message = "导出失败：\(error.localizedDescription)" }
                }
                if let exportURL {
                    ShareLink(item: exportURL) {
                        Label("分享 / 保存备份 JSON", systemImage: "square.and.arrow.up")
                    }
                }
                Button("从备份文件恢复") { importing = true }
                Text("备份包含全部题库的进度、错题、收藏、笔记、考试记录与导入的自定义题库。恢复会覆盖当前数据。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("重置") {
                Button("重置当前题库进度", role: .destructive) {
                    confirmReset = true
                }
                Text("只清除「\(store.bank?.title ?? "")」的进度、错题、收藏、笔记与考试记录，其他题库不受影响。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("进度备份与恢复")
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            handleImport(result)
        }
        .alert("提示", isPresented: Binding(
            get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("好", role: .cancel) {}
        } message: { Text(message ?? "") }
        .confirmationDialog("重置当前题库？", isPresented: $confirmReset,
                            titleVisibility: .visible) {
            Button("确认重置", role: .destructive) {
                store.resetCurrentBank()
                message = "已重置当前题库。"
            }
            Button("取消", role: .cancel) {}
        }
    }

    private func handleImport(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error):
            message = "恢复失败：\(error.localizedDescription)"
        case .success(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                try store.importBackup(data: Data(contentsOf: url))
                message = "已从备份恢复。"
            } catch {
                message = "恢复失败：\(error.localizedDescription)"
            }
        }
    }
}

// MARK: - Import format

struct ImportFormatView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("在首页点「导入自定义题库 JSON」，从「文件」选择符合下面格式的 JSON。导入后出现在题库列表，可切换、可删除，进度独立保存。")
                Text(Self.example)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 12))
                Text("字段说明")
                    .font(.headline)
                Text("""
                · id：题库唯一标识（英文/数字/连字符），不能与内置题库相同；同 id 再次导入会覆盖。
                · type：single 单选 / multi 多选 / tf 判断 / fill 填空 / term 名词解释 / short 简答论述。
                · single/multi 用 options + answerKeys；tf 用 answerBool；fill 用 fillAnswers（每空一个）；term/short 用 answerText + keypoints（采分点 label 与关键词 match，智能评分用）。
                · topic 为章节名；topics 可省略（自动汇总）。explanation 为解析，可省略。
                · images 为「图片名 → data:image/png;base64,...」映射，题目用 questionImages / answerImages / explanationImages 引用，可省略。
                · examPlans 可省略，省略时自动生成随机组卷；格式与内置题库相同（sections 含 type/count/pointsEach，填空可用 fillBlankTarget + pointsPerBlank）。
                """)
                .font(.subheadline)
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("导入题库格式说明")
    }

    private static let example = """
    {
      "schemaVersion": 1,
      "id": "my-bank",
      "title": "我的题库",
      "subtitle": "示例",
      "topics": ["第一章"],
      "questions": [
        {"id": 1, "type": "single", "topic": "第一章",
         "question": "1+1=?",
         "options": [{"key": "A", "text": "1"},
                     {"key": "B", "text": "2"}],
         "answerKeys": ["B"]},
        {"id": 2, "type": "tf", "topic": "第一章",
         "question": "地球是圆的。", "answerBool": true},
        {"id": 3, "type": "fill", "topic": "第一章",
         "question": "中国的首都是______。",
         "fillAnswers": ["北京"]},
        {"id": 4, "type": "short", "topic": "第一章",
         "question": "简述光合作用。",
         "answerText": "植物利用光能合成有机物……",
         "keypoints": [{"label": "利用光能",
                        "match": ["光能", "阳光"]}]}
      ]
    }
    """
}
