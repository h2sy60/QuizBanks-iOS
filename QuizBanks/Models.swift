import Foundation

// MARK: - Bank data (bundled JSON + imported custom banks share this schema)

enum QuestionType: String, Codable, CaseIterable, Identifiable, Sendable {
    case single, multi, tf, fill, term, short
    var id: String { rawValue }
    var label: String {
        switch self {
        case .single: return "单选题"
        case .multi: return "多选题"
        case .tf: return "判断题"
        case .fill: return "填空题"
        case .term: return "名词解释"
        case .short: return "简答/论述"
        }
    }
    var isSubjective: Bool { self == .term || self == .short }
}

struct QuestionOption: Codable, Hashable, Identifiable, Sendable {
    var key: String
    var text: String
    var id: String { key }
}

struct Keypoint: Codable, Hashable, Sendable {
    var label: String
    var match: [String]
}

struct Question: Codable, Identifiable, Hashable, Sendable {
    var id: Int
    var origNum: Int?
    var type: QuestionType
    var topic: String
    var question: String
    var options: [QuestionOption]
    /// Correct option keys for single/multi.
    var answerKeys: [String]
    /// Correct value for tf.
    var answerBool: Bool?
    /// Reference answer for term/short.
    var answerText: String?
    /// Expected text per blank for fill.
    var fillAnswers: [String]
    var explanation: String?
    var keypoints: [Keypoint]
    var questionImages: [String]
    var answerImages: [String]
    var explanationImages: [String]

    enum CodingKeys: String, CodingKey {
        case id, origNum, type, topic, question, options, answerKeys, answerBool
        case answerText, fillAnswers, explanation, keypoints
        case questionImages, answerImages, explanationImages
    }

    // Tolerant decoding so hand-written custom banks may omit empty fields.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        origNum = try c.decodeIfPresent(Int.self, forKey: .origNum)
        type = try c.decode(QuestionType.self, forKey: .type)
        topic = try c.decodeIfPresent(String.self, forKey: .topic) ?? "未分类"
        question = try c.decode(String.self, forKey: .question)
        options = try c.decodeIfPresent([QuestionOption].self, forKey: .options) ?? []
        answerKeys = try c.decodeIfPresent([String].self, forKey: .answerKeys) ?? []
        answerBool = try c.decodeIfPresent(Bool.self, forKey: .answerBool)
        answerText = try c.decodeIfPresent(String.self, forKey: .answerText)
        fillAnswers = try c.decodeIfPresent([String].self, forKey: .fillAnswers) ?? []
        explanation = try c.decodeIfPresent(String.self, forKey: .explanation)
        keypoints = try c.decodeIfPresent([Keypoint].self, forKey: .keypoints) ?? []
        questionImages = try c.decodeIfPresent([String].self, forKey: .questionImages) ?? []
        answerImages = try c.decodeIfPresent([String].self, forKey: .answerImages) ?? []
        explanationImages = try c.decodeIfPresent([String].self, forKey: .explanationImages) ?? []
    }
}

struct ExamSection: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var label: String
    var type: QuestionType
    var count: Int
    var pointsEach: Double
    /// Fill sections may instead target an exact total blank count.
    var fillBlankTarget: Int?
    /// When true, pointsEach is per blank (not per question).
    var pointsPerBlank: Bool?
    /// Essay section: prefer questions with a long reference answer.
    var preferLongAnswer: Bool?

    enum CodingKeys: String, CodingKey {
        case id, label, type, count, pointsEach, fillBlankTarget, pointsPerBlank, preferLongAnswer
    }
    init(id: String, label: String, type: QuestionType, count: Int, pointsEach: Double,
         fillBlankTarget: Int? = nil, pointsPerBlank: Bool? = nil, preferLongAnswer: Bool? = nil) {
        self.id = id; self.label = label; self.type = type; self.count = count
        self.pointsEach = pointsEach; self.fillBlankTarget = fillBlankTarget
        self.pointsPerBlank = pointsPerBlank; self.preferLongAnswer = preferLongAnswer
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? id
        type = try c.decode(QuestionType.self, forKey: .type)
        count = try c.decodeIfPresent(Int.self, forKey: .count) ?? 0
        pointsEach = try c.decodeIfPresent(Double.self, forKey: .pointsEach) ?? 1
        fillBlankTarget = try c.decodeIfPresent(Int.self, forKey: .fillBlankTarget)
        pointsPerBlank = try c.decodeIfPresent(Bool.self, forKey: .pointsPerBlank)
        preferLongAnswer = try c.decodeIfPresent(Bool.self, forKey: .preferLongAnswer)
    }
    var maxScore: Double {
        if pointsPerBlank == true, let target = fillBlankTarget {
            return Double(target) * pointsEach
        }
        return Double(count) * pointsEach
    }
    var ruleText: String {
        if pointsPerBlank == true, let target = fillBlankTarget {
            return "\(label) \(target) 空 × \(trimmed(pointsEach)) 分"
        }
        return "\(label) \(count) 题 × \(trimmed(pointsEach)) 分"
    }
}

struct ExamPlan: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var title: String
    var minutes: Int
    var totalScore: Double
    var sections: [ExamSection]
    var ruleText: String { sections.map(\.ruleText).joined(separator: " · ") }
}

struct TimelineNode: Codable, Identifiable, Hashable, Sendable {
    var year: Int
    var month: Int
    var qId: Int
    var era: String
    var type: String
    var title: String
    var answerText: String
    var id: String { "\(year)-\(month)-\(qId)" }
    var dateText: String { month > 0 ? "\(year) 年 \(month) 月" : "\(year) 年" }
}

struct Bank: Codable, Identifiable, Sendable {
    var schemaVersion: Int
    var id: String
    var title: String
    var subtitle: String
    var topics: [String]
    var examPlans: [ExamPlan]
    var timeline: [TimelineNode]
    /// Image name -> data:image/...;base64,... string.
    var images: [String: String]
    var questions: [Question]

    enum CodingKeys: String, CodingKey {
        case schemaVersion, id, title, subtitle, topics, examPlans, timeline, images, questions
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        subtitle = try c.decodeIfPresent(String.self, forKey: .subtitle) ?? ""
        topics = try c.decodeIfPresent([String].self, forKey: .topics) ?? []
        examPlans = try c.decodeIfPresent([ExamPlan].self, forKey: .examPlans) ?? []
        timeline = try c.decodeIfPresent([TimelineNode].self, forKey: .timeline) ?? []
        images = try c.decodeIfPresent([String: String].self, forKey: .images) ?? [:]
        questions = try c.decode([Question].self, forKey: .questions)
        if topics.isEmpty {
            var seen: [String] = []
            for q in questions where !seen.contains(q.topic) { seen.append(q.topic) }
            topics = seen
        }
    }

    func question(id: Int) -> Question? { questions.first { $0.id == id } }
    var typeCounts: [TypeCount] {
        QuestionType.allCases.compactMap { t in
            let n = questions.count { $0.type == t }
            return n > 0 ? TypeCount(type: t, count: n) : nil
        }
    }
    /// Plans to offer; custom banks without plans get a generic paper.
    var effectiveExamPlans: [ExamPlan] {
        if !examPlans.isEmpty { return examPlans }
        let sections = typeCounts.map { entry in
            ExamSection(id: entry.type.rawValue, label: entry.type.label,
                        type: entry.type, count: min(10, entry.count), pointsEach: 1)
        }
        let total = sections.reduce(0) { $0 + $1.maxScore }
        return [ExamPlan(id: "generic", title: "随机组卷", minutes: 30,
                         totalScore: total, sections: sections)]
    }
}

struct ExamPaperGroup: Identifiable, Sendable {
    var section: ExamSection
    var questions: [Question]
    var id: String { section.id }
}

struct TypeCount: Identifiable, Sendable {
    var type: QuestionType
    var count: Int
    var id: String { type.rawValue }
}

func trimmed(_ value: Double) -> String {
    value == value.rounded() ? String(Int(value)) : String(format: "%.1f", value)
}

// MARK: - Per-bank user state (persisted independently per bank)

enum AnswerStatus: String, Codable, Sendable {
    case correct, wrong, fuzzy
    var label: String {
        switch self {
        case .correct: return "正确"
        case .wrong: return "错误"
        case .fuzzy: return "模糊"
        }
    }
}

/// One answer in practice or in an exam paper.
struct UserAnswer: Codable, Hashable, Sendable {
    var keys: [String] = []        // single/multi selection
    var boolValue: Bool? = nil     // tf
    var blanks: [String] = []      // fill, one entry per blank
    var text: String = ""          // term/short
    var isEmpty: Bool {
        keys.isEmpty && boolValue == nil && text.isEmpty
            && blanks.allSatisfy { $0.trimmingCharacters(in: .whitespaces).isEmpty }
    }
}

struct ProgressRecord: Codable, Hashable, Sendable {
    var status: AnswerStatus
    var answer: UserAnswer
    var score: Double?
    var maxScore: Double?
    var hitKeypoints: [Int]?
}

struct ExamHistoryEntry: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var date: Date
    var planTitle: String
    var score: Double
    var totalScore: Double
    var sectionScores: [String: Double]
}

/// An in-progress exam, persisted so it can be resumed after relaunch.
struct ActiveExam: Codable, Sendable {
    var planId: String
    var planTitle: String
    var minutes: Int
    var totalScore: Double
    /// Section id -> question ids, in paper order.
    var sectionQuestionIds: [String: [Int]]
    var sectionOrder: [String]
    var answers: [Int: UserAnswer]
    var secondsLeft: Int
    var startedAt: Date
}

struct BankState: Codable, Sendable {
    var progress: [Int: ProgressRecord] = [:]
    var wrongBook: [Int] = []
    var bookmarks: [Int] = []
    var notes: [Int: String] = [:]
    var examHistory: [ExamHistoryEntry] = []
    var activeExam: ActiveExam? = nil
}

/// Whole-app backup file (export/import).
struct BackupFile: Codable, Sendable {
    var schemaVersion: Int = 1
    var exportedAt: Date
    var currentBankId: String
    var states: [String: BankState]
    var customBanks: [Bank]
}
