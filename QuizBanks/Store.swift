import Foundation
import SwiftUI

/// App state: bundled + imported banks, one independent BankState per bank.
/// Switching banks only changes `currentBankId`; every bank's progress,
/// wrong book, bookmarks, notes and exam records persist separately.
@MainActor
final class Store: ObservableObject {
    @Published private(set) var banks: [Bank] = []
    @Published private(set) var customBankIds: Set<String> = []
    @Published var currentBankId: String = ""
    @Published private(set) var states: [String: BankState] = [:]
    @Published private(set) var loadError: String?
    /// Practice streak for the current session (HTML ui.streak).
    @Published var streak: Int = 0

    private static let bundledFiles = ["bank-solid-waste", "bank-env-chemistry",
                                       "bank-modern-history"]
    private let defaults = UserDefaults.standard
    private var imageCache: [String: UIImage] = [:]

    init() {
        var loaded: [Bank] = []
        for name in Self.bundledFiles {
            guard let url = Bundle.main.url(forResource: name, withExtension: "json") else {
                loadError = "题库文件缺失：\(name).json"
                continue
            }
            do {
                loaded.append(try JSONDecoder().decode(Bank.self, from: Data(contentsOf: url)))
            } catch {
                loadError = "题库加载失败 \(name)：\(error.localizedDescription)"
            }
        }
        // Imported custom banks live as JSON files in Documents/CustomBanks.
        var customIds: Set<String> = []
        for url in Self.customBankURLs() {
            if let data = try? Data(contentsOf: url),
               let bank = try? JSONDecoder().decode(Bank.self, from: data),
               !loaded.contains(where: { $0.id == bank.id }) {
                loaded.append(bank)
                customIds.insert(bank.id)
            }
        }
        banks = loaded
        customBankIds = customIds
        states = Self.loadStates()
        let saved = defaults.string(forKey: "currentBankId") ?? ""
        currentBankId = loaded.contains { $0.id == saved } ? saved : (loaded.first?.id ?? "")
    }

    // MARK: - Current bank

    var bank: Bank? { banks.first { $0.id == currentBankId } }
    var state: BankState { states[currentBankId] ?? BankState() }

    func switchBank(to id: String) {
        guard banks.contains(where: { $0.id == id }) else { return }
        currentBankId = id
        streak = 0
        defaults.set(id, forKey: "currentBankId")
    }

    func state(for bankId: String) -> BankState { states[bankId] ?? BankState() }

    private func updateState(_ mutate: (inout BankState) -> Void) {
        var s = state
        mutate(&s)
        states[currentBankId] = s
        saveStates()
    }

    // MARK: - Progress / wrong book / bookmarks / notes

    /// Mirrors HTML recordResult: correct removes from wrong book,
    /// wrong/fuzzy adds; streak tracks consecutive correct answers.
    func record(questionId: Int, status: AnswerStatus, answer: UserAnswer,
                score: Double? = nil, maxScore: Double? = nil,
                hitKeypoints: [Int]? = nil) {
        updateState { s in
            s.progress[questionId] = ProgressRecord(
                status: status, answer: answer, score: score,
                maxScore: maxScore, hitKeypoints: hitKeypoints)
            if status == .correct {
                s.wrongBook.removeAll { $0 == questionId }
            } else if !s.wrongBook.contains(questionId) {
                s.wrongBook.append(questionId)
            }
        }
        streak = status == .correct ? streak + 1 : 0
    }

    func toggleBookmark(_ questionId: Int) {
        updateState { s in
            if s.bookmarks.contains(questionId) {
                s.bookmarks.removeAll { $0 == questionId }
            } else {
                s.bookmarks.append(questionId)
            }
        }
    }

    func setNote(_ note: String, questionId: Int) {
        updateState { s in
            if note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                s.notes[questionId] = nil
            } else {
                s.notes[questionId] = note
            }
        }
    }

    func removeFromWrongBook(_ questionId: Int) {
        updateState { $0.wrongBook.removeAll { $0 == questionId } }
    }

    func resetCurrentBank() {
        updateState { $0 = BankState() }
        streak = 0
    }

    // MARK: - Exam

    func saveActiveExam(_ exam: ActiveExam?) {
        updateState { $0.activeExam = exam }
    }

    func addExamHistory(_ entry: ExamHistoryEntry) {
        updateState { s in
            s.examHistory.append(entry)
            s.activeExam = nil
        }
    }

    func updateExamHistory(id: UUID, score: Double, sectionScores: [String: Double]) {
        updateState { s in
            if let idx = s.examHistory.firstIndex(where: { $0.id == id }) {
                s.examHistory[idx].score = score
                s.examHistory[idx].sectionScores = sectionScores
            }
        }
    }

    /// Build a paper for a plan (random pick per section; fill sections
    /// may target an exact blank total via DFS like pickFillExactBlanks;
    /// essay sections prefer long reference answers, excluded elsewhere).
    func buildPaper(plan: ExamPlan, bank: Bank) -> [ExamPaperGroup] {
        var used: Set<Int> = []
        // Reserve essay/long-answer picks first so short sections don't take them.
        var reserved: [String: [Question]] = [:]
        for section in plan.sections where section.preferLongAnswer == true {
            let pool = bank.questions.filter {
                $0.type == section.type && ($0.answerText?.count ?? 0) >= 260
            }
            let picks = Array((pool.isEmpty
                ? bank.questions.filter { $0.type == section.type } : pool)
                .shuffled().prefix(section.count))
            reserved[section.id] = picks
            used.formUnion(picks.map(\.id))
        }
        return plan.sections.map { section in
            if let picks = reserved[section.id] { return ExamPaperGroup(section: section, questions: picks) }
            let pool = bank.questions.filter { $0.type == section.type && !used.contains($0.id) }
            var picks: [Question]
            if let target = section.fillBlankTarget, section.type == .fill {
                picks = Self.pickFillExactBlanks(pool, target: target)
            } else {
                picks = Array(pool.shuffled().prefix(section.count))
            }
            used.formUnion(picks.map(\.id))
            return ExamPaperGroup(section: section, questions: picks)
        }
    }

    private static func pickFillExactBlanks(_ pool: [Question], target: Int) -> [Question] {
        let shuffled = pool.shuffled()
        var result: [Question]?
        func dfs(_ idx: Int, _ sum: Int, _ chosen: [Question]) {
            if result != nil { return }
            if sum == target { result = chosen; return }
            if sum > target || idx >= shuffled.count { return }
            let count = shuffled[idx].fillAnswers.count
            if sum + count <= target {
                dfs(idx + 1, sum + count, chosen + [shuffled[idx]])
            }
            dfs(idx + 1, sum, chosen)
        }
        dfs(0, 0, [])
        return result ?? Array(shuffled.prefix(7))
    }

    // MARK: - Images (base64 data URIs inside bank JSON)

    func image(named name: String, bank: Bank) -> UIImage? {
        let cacheKey = "\(bank.id)/\(name)"
        if let cached = imageCache[cacheKey] { return cached }
        guard let uri = bank.images[name],
              let comma = uri.firstIndex(of: ","),
              let data = Data(base64Encoded: String(uri[uri.index(after: comma)...])),
              let image = UIImage(data: data) else { return nil }
        imageCache[cacheKey] = image
        return image
    }

    // MARK: - Custom bank import / delete

    enum ImportError: LocalizedError {
        case invalid(String)
        var errorDescription: String? {
            switch self { case .invalid(let m): return m }
        }
    }

    func importBank(data: Data) throws -> Bank {
        let bank: Bank
        do {
            bank = try JSONDecoder().decode(Bank.self, from: data)
        } catch {
            throw ImportError.invalid("JSON 解析失败：\(error.localizedDescription)")
        }
        guard !bank.id.isEmpty, !bank.title.isEmpty, !bank.questions.isEmpty else {
            throw ImportError.invalid("题库缺少 id、title 或 questions")
        }
        guard Set(bank.questions.map(\.id)).count == bank.questions.count else {
            throw ImportError.invalid("题目 id 有重复")
        }
        for q in bank.questions {
            switch q.type {
            case .single, .multi:
                guard !q.options.isEmpty, !q.answerKeys.isEmpty else {
                    throw ImportError.invalid("第 \(q.id) 题缺少选项或答案")
                }
            case .tf:
                guard q.answerBool != nil else {
                    throw ImportError.invalid("第 \(q.id) 题缺少 answerBool")
                }
            case .fill:
                guard !q.fillAnswers.isEmpty else {
                    throw ImportError.invalid("第 \(q.id) 题缺少 fillAnswers")
                }
            case .term, .short:
                guard q.answerText != nil else {
                    throw ImportError.invalid("第 \(q.id) 题缺少 answerText")
                }
            }
        }
        // Replace an existing custom bank with the same id; refuse to
        // shadow a bundled bank.
        if banks.contains(where: { $0.id == bank.id }), !customBankIds.contains(bank.id) {
            throw ImportError.invalid("id「\(bank.id)」与内置题库冲突，请换一个 id")
        }
        let url = Self.customBankDirectory()
            .appendingPathComponent("\(bank.id).json")
        try data.write(to: url, options: .atomic)
        banks.removeAll { $0.id == bank.id }
        banks.append(bank)
        customBankIds.insert(bank.id)
        imageCache = imageCache.filter { !$0.key.hasPrefix("\(bank.id)/") }
        return bank
    }

    func deleteCustomBank(id: String) {
        guard customBankIds.contains(id) else { return }
        try? FileManager.default.removeItem(
            at: Self.customBankDirectory().appendingPathComponent("\(id).json"))
        banks.removeAll { $0.id == id }
        customBankIds.remove(id)
        states[id] = nil
        saveStates()
        if currentBankId == id, let first = banks.first {
            switchBank(to: first.id)
        }
    }

    private static func customBankDirectory() -> URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("CustomBanks", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func customBankURLs() -> [URL] {
        (try? FileManager.default.contentsOfDirectory(
            at: customBankDirectory(), includingPropertiesForKeys: nil))?
            .filter { $0.pathExtension == "json" } ?? []
    }

    // MARK: - Backup export / import

    func exportBackup() throws -> URL {
        let backup = BackupFile(
            exportedAt: Date(), currentBankId: currentBankId, states: states,
            customBanks: banks.filter { customBankIds.contains($0.id) })
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("题海拾光-进度备份.json")
        try encoder.encode(backup).write(to: url, options: .atomic)
        return url
    }

    func importBackup(data: Data) throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let backup: BackupFile
        do {
            backup = try decoder.decode(BackupFile.self, from: data)
        } catch {
            throw ImportError.invalid("备份文件解析失败：\(error.localizedDescription)")
        }
        for bank in backup.customBanks {
            let encoded = try JSONEncoder().encode(bank)
            _ = try importBank(data: encoded)
        }
        states = backup.states
        saveStates()
        if banks.contains(where: { $0.id == backup.currentBankId }) {
            switchBank(to: backup.currentBankId)
        }
    }

    // MARK: - Persistence

    private static func statesURL() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("bank-states.json")
    }

    private static func loadStates() -> [String: BankState] {
        guard let data = try? Data(contentsOf: statesURL()),
              let decoded = try? JSONDecoder().decode([String: BankState].self, from: data)
        else { return [:] }
        return decoded
    }

    private func saveStates() {
        if let data = try? JSONEncoder().encode(states) {
            try? data.write(to: Self.statesURL(), options: .atomic)
        }
    }
}
