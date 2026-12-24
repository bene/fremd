//
//  FSRS.swift
//  Fremd
//
//  Free Spaced Repetition Scheduler (FSRS-5, default parameters). Each card carries a
//  stability (days until recall drops to 90%) and a difficulty (1 to 10). Answers update
//  both; the next review is set for when recall is predicted to fall to the target.
//  https://github.com/open-spaced-repetition/fsrs4anki/wiki/The-Algorithm
//
//  New and forgotten cards repeat within the session (Again after 3 other cards, Hard after
//  6) until answered Good or Easy, then move out to days.
//

import Foundation

nonisolated struct FSRS: Sendable {
    enum Rating: Int, CaseIterable, Identifiable, Sendable {
        case again = 1, hard, good, easy

        var id: Int { rawValue }

        var title: String {
            switch self {
            case .again: String(localized: "Again")
            case .hard: String(localized: "Hard")
            case .good: String(localized: "Good")
            case .easy: String(localized: "Easy")
            }
        }
    }

    struct Memory: Equatable, Sendable {
        var state: CardState = .new
        var stability: Double = 0
        var difficulty: Double = 0
        var due: Date = .now
        var lastReview: Date?
        var reps: Int = 0
        var lapses: Int = 0
    }

    /// When a card comes back.
    enum Next: Equatable, Sendable {
        /// Later in this session, after this many other cards.
        case inSession(after: Int)
        case days(Int)
    }

    static let w: [Double] = [
        0.40255, 1.18385, 3.173, 15.69105, 7.1949, 0.5345, 1.4604, 0.0046, 1.54575, 0.1192,
        1.01925, 1.9395, 0.11, 0.29605, 2.2698, 0.2315, 2.9898, 0.51655, 0.6621,
    ]
    static let decay = -0.5
    static let factor = 19.0 / 81.0

    var retention = 0.9
    var maximumInterval = 3650.0

    // MARK: Scheduling

    func schedule(_ m: Memory, _ rating: Rating, now: Date = .now) -> (memory: Memory, next: Next) {
        var out = m
        out.reps += 1
        let r = Double(rating.rawValue)
        let w = Self.w

        switch m.state {
        case .new:
            out.stability = max(w[rating.rawValue - 1], 0.1)
            out.difficulty = initialDifficulty(r)
        case .learning, .relearning:
            // Same-day repetition: the short-term stability update.
            out.stability = max(0.1, m.stability * exp(w[17] * (r - 3 + w[18])))
            out.difficulty = nextDifficulty(m.difficulty, r)
        case .review:
            let elapsed = max(0, now.timeIntervalSince(m.lastReview ?? now) / 86_400)
            let recall = retrievability(elapsed: elapsed, stability: m.stability)
            out.difficulty = nextDifficulty(m.difficulty, r)
            if rating == .again {
                out.lapses += 1
                out.stability = min(m.stability, forgetStability(m.difficulty, m.stability, recall))
            } else {
                out.stability = recallStability(m.difficulty, m.stability, recall, rating)
            }
        }
        out.lastReview = now

        let next: Next
        switch rating {
        case .again:
            out.state = m.state == .new || m.state == .learning ? .learning : .relearning
            next = .inSession(after: 3)
        case .hard where m.state != .review:
            out.state = m.state == .new ? .learning : m.state
            next = .inSession(after: 6)
        default:
            out.state = .review
            var days = interval(out.stability)
            // Keep the buttons in order: Hard never beats Good, Easy always beats it.
            if m.state == .review, rating == .hard {
                days = min(days, max(1, interval(recallStability(m.difficulty, m.stability, retrievability(elapsed: max(0, now.timeIntervalSince(m.lastReview ?? now) / 86_400), stability: m.stability), .good)) - 1))
            }
            next = .days(days)
        }

        switch next {
        case let .inSession(after):
            out.due = now.addingTimeInterval(Double(after) * 60)
        case let .days(d):
            let start = Calendar.current.startOfDay(for: now)
            out.due = Calendar.current.date(byAdding: .day, value: d, to: start) ?? now.addingTimeInterval(Double(d) * 86_400)
        }
        return (out, next)
    }

    /// What each answer would do, for the labels under the buttons.
    func preview(_ m: Memory, now: Date = .now) -> [Rating: Next] {
        var result: [Rating: Next] = [:]
        for rating in Rating.allCases { result[rating] = schedule(m, rating, now: now).next }
        // Easy should always read as further out than Good.
        if case let .days(good)? = result[.good], case let .days(easy)? = result[.easy], easy <= good {
            result[.easy] = .days(good + 1)
        }
        return result
    }

    /// Already known on first sight: straight to a long interval.
    func markKnown(now: Date = .now) -> Memory {
        var m = Memory()
        m.state = .review
        m.stability = 90
        m.difficulty = 2
        m.reps = 1
        m.lastReview = now
        m.due = Calendar.current.date(byAdding: .day, value: 90, to: Calendar.current.startOfDay(for: now)) ?? now
        return m
    }

    // MARK: Formulas

    func retrievability(elapsed: Double, stability: Double) -> Double {
        guard stability > 0 else { return 0 }
        return pow(1 + Self.factor * elapsed / stability, Self.decay)
    }

    func interval(_ stability: Double) -> Int {
        let days = stability / Self.factor * (pow(retention, 1 / Self.decay) - 1)
        return Int(min(max(days.rounded(), 1), maximumInterval))
    }

    private func initialDifficulty(_ r: Double) -> Double {
        clamp(Self.w[4] - exp(Self.w[5] * (r - 1)) + 1)
    }

    private func nextDifficulty(_ d: Double, _ r: Double) -> Double {
        let delta = -Self.w[6] * (r - 3)
        let damped = d + delta * (10 - d) / 9
        return clamp(Self.w[7] * initialDifficulty(4) + (1 - Self.w[7]) * damped)
    }

    private func recallStability(_ d: Double, _ s: Double, _ recall: Double, _ rating: Rating) -> Double {
        let w = Self.w
        let hard = rating == .hard ? w[15] : 1
        let easy = rating == .easy ? w[16] : 1
        return s * (1 + exp(w[8]) * (11 - d) * pow(s, -w[9]) * (exp((1 - recall) * w[10]) - 1) * hard * easy)
    }

    private func forgetStability(_ d: Double, _ s: Double, _ recall: Double) -> Double {
        let w = Self.w
        return max(0.1, w[11] * pow(d, -w[12]) * (pow(s + 1, w[13]) - 1) * exp((1 - recall) * w[14]))
    }

    private func clamp(_ d: Double) -> Double { min(max(d, 1), 10) }
}

extension FSRS.Next {
    /// "Now", "1d", "12d", "3mo"
    var label: String {
        switch self {
        case .inSession: return String(localized: "Soon")
        case let .days(d):
            if d < 30 { return String(localized: "\(d)d", comment: "Days until the next review, abbreviated") }
            if d < 365 { return String(localized: "\(Int((Double(d) / 30).rounded()))mo", comment: "Months until the next review, abbreviated") }
            let years = (Double(d) / 365).formatted(.number.precision(.fractionLength(1)))
            return String(localized: "\(years)y", comment: "Years until the next review, abbreviated")
        }
    }
}
