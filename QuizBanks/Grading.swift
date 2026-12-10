import Foundation

/// Grading ported from the HTML systems (normalizeText / normalizeBlank /
/// checkBlankMatch / autoGradeSubjective in 409.html and 103.html).
enum Grading {

    static func normalizeText(_ value: String) -> String {
        var s = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        s = s.components(separatedBy: .whitespacesAndNewlines).joined()
        let replacements: [(String, String)] = [
            ("＞", ">"), ("＜", "<"), ("＋", "+"),
            ("－", "-"), ("−", "-"), ("—", "-"),
            ("·", ""), ("•", ""), ("．", ""), (".", ""),
            ("₂", "2"), ("₃", "3"), ("₄", "4"), ("₅", "5"),
            ("⁺", "+"), ("⁻", "-"), ("²", "2"), ("³", "3"),
        ]
        for (from, to) in replacements {
            s = s.replacingOccurrences(of: from, with: to)
        }
        return s
    }

    /// normalizeText plus stripping parenthesised asides.
    static func normalizeBlank(_ value: String) -> String {
        var s = normalizeText(value)
        // Remove （...） and (...) segments.
        for (open, close) in [("（", "）"), ("(", ")")] {
            while let start = s.range(of: open),
                  let end = s.range(of: close, range: start.upperBound..<s.endIndex) {
                s.removeSubrange(start.lowerBound..<end.upperBound)
            }
        }
        return s
    }

    /// Fill-blank match: exact after normalization, parenthetical-alias
    /// match, or >=70% of the enumerated items present (409 rule); the
    /// 103 腐殖质 special case is kept too.
    static func blankMatches(user: String, expected: String) -> Bool {
        let u = normalizeBlank(user)
        if u.isEmpty { return false }
        let eFull = normalizeBlank(expected)
        if u == eFull { return true }
        if let open = expected.firstIndex(where: { $0 == "（" || $0 == "(" }),
           let close = expected[expected.index(after: open)...]
               .firstIndex(where: { $0 == "）" || $0 == ")" }) {
            let alias = String(expected[expected.index(after: open)..<close])
            if u == normalizeBlank(alias) { return true }
        }
        if eFull.contains("腐殖质"),
           u.replacingOccurrences(of: "土", with: "")
               == eFull.replacingOccurrences(of: "土", with: "") {
            return true
        }
        let separators = CharacterSet(charactersIn: "、，,和或")
        let items = expected.components(separatedBy: separators)
            .map(normalizeBlank).filter { $0.count >= 2 }
        if items.count >= 2 {
            let hit = items.count { u.contains($0) }
            if Double(hit) >= ceil(Double(items.count) * 0.7) { return true }
        }
        return false
    }

    struct SubjectiveResult: Sendable {
        var hitKeypoints: [Int]
        var score: Double
        var maxScore: Double
        var percent: Int
        var status: AnswerStatus {
            percent >= 80 ? .correct : (percent >= 50 ? .fuzzy : .wrong)
        }
    }

    /// Keyword/keypoint scoring: a keypoint hits when any of its match
    /// phrases appears in the normalized answer; score rounds to 0.5.
    static func gradeSubjective(_ question: Question, userText: String,
                                maxScore: Double) -> SubjectiveResult {
        let kps = question.keypoints
        guard !kps.isEmpty else {
            return SubjectiveResult(hitKeypoints: [], score: 0,
                                    maxScore: maxScore, percent: 0)
        }
        let norm = normalizeText(userText)
        var hits: [Int] = []
        if !norm.isEmpty {
            for (idx, kp) in kps.enumerated() {
                let matched = kp.match.contains { phrase in
                    let n = normalizeText(phrase)
                    return !n.isEmpty && norm.contains(n)
                }
                if matched { hits.append(idx) }
            }
        }
        let ratio = Double(hits.count) / Double(kps.count)
        let score = (ratio * maxScore * 2).rounded() / 2
        return SubjectiveResult(hitKeypoints: hits, score: score,
                                maxScore: maxScore,
                                percent: Int((ratio * 100).rounded()))
    }

    /// Default practice max score, mirroring getDefaultMaxScore:
    /// term 3; short 7 in the 409 bank, 5/10 by answer length in 103.
    /// Unified: term 3, short with long reference answer 10, else 7 when
    /// the bank has no term questions, otherwise 5.
    static func defaultMaxScore(_ question: Question, bankHasTerm: Bool) -> Double {
        switch question.type {
        case .term: return 3
        case .short:
            if bankHasTerm {
                return (question.answerText?.count ?? 0) >= 450 ? 10 : 5
            }
            return 7
        default: return 1
        }
    }

    struct ObjectiveResult: Sendable {
        var status: AnswerStatus
        var fillHits: [Bool] = []
    }

    static func gradeObjective(_ question: Question, answer: UserAnswer) -> ObjectiveResult {
        switch question.type {
        case .single:
            return ObjectiveResult(
                status: answer.keys.first == question.answerKeys.first && !answer.keys.isEmpty
                    ? .correct : .wrong)
        case .multi:
            return ObjectiveResult(
                status: Set(answer.keys) == Set(question.answerKeys) && !answer.keys.isEmpty
                    ? .correct : .wrong)
        case .tf:
            return ObjectiveResult(
                status: answer.boolValue != nil && answer.boolValue == question.answerBool
                    ? .correct : .wrong)
        case .fill:
            let hits = question.fillAnswers.enumerated().map { idx, expected in
                blankMatches(user: idx < answer.blanks.count ? answer.blanks[idx] : "",
                             expected: expected)
            }
            return ObjectiveResult(status: hits.allSatisfy { $0 } ? .correct : .wrong,
                                   fillHits: hits)
        case .term, .short:
            return ObjectiveResult(status: .wrong)
        }
    }

    /// Score one exam question under a section's points rule.
    static func examScore(_ question: Question, answer: UserAnswer,
                          section: ExamSection) -> (score: Double, status: AnswerStatus,
                                                     subjective: SubjectiveResult?) {
        if question.type.isSubjective {
            let result = gradeSubjective(question, userText: answer.text,
                                         maxScore: section.pointsEach)
            return (result.score, result.status, result)
        }
        let objective = gradeObjective(question, answer: answer)
        if question.type == .fill {
            let hits = objective.fillHits.count { $0 }
            if section.pointsPerBlank == true {
                return (Double(hits) * section.pointsEach, objective.status, nil)
            }
            let raw = section.pointsEach * Double(hits)
                / Double(max(1, question.fillAnswers.count))
            return ((raw * 10).rounded() / 10, objective.status, nil)
        }
        return (objective.status == .correct ? section.pointsEach : 0,
                objective.status, nil)
    }

    /// Human-readable correct answer for review/search.
    static func answerSummary(_ question: Question) -> String {
        switch question.type {
        case .single, .multi:
            let texts = question.options
                .filter { question.answerKeys.contains($0.key) }
                .map { "\($0.key). \($0.text)" }
            return texts.isEmpty ? question.answerKeys.joined(separator: "、")
                                 : texts.joined(separator: "\n")
        case .tf:
            return question.answerBool == true ? "正确（√）" : "错误（×）"
        case .fill:
            return question.fillAnswers.enumerated()
                .map { "空\($0.offset + 1)：\($0.element)" }.joined(separator: "\n")
        case .term, .short:
            return question.answerText ?? ""
        }
    }
}
