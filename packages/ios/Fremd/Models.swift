//
//  Models.swift
//  Fremd
//
//  What the learner has done, stored with SwiftData. Content (words, lessons, texts) comes
//  from bundled files and is referenced by stable ids. Every property has a default so the
//  store can later sync through CloudKit.
//

import Foundation
import SwiftData

// MARK: - Parts of the day

enum Part: String, CaseIterable, Identifiable, Codable {
    case words, grammar, usage

    var id: String { rawValue }

    var title: String {
        switch self {
        case .words: String(localized: "Words")
        case .grammar: String(localized: "Grammar")
        case .usage: String(localized: "Usage")
        }
    }

    var symbol: String {
        switch self {
        case .words: "rectangle.on.rectangle.angled"
        case .grammar: "text.book.closed"
        case .usage: "headphones"
        }
    }

    var activity: String {
        switch self {
        case .words: String(localized: "Flash cards")
        case .grammar: String(localized: "Lessons")
        case .usage: String(localized: "Read and listen")
        }
    }

    var goalKey: String { "goal.\(rawValue)" }

    var defaultGoal: Int {
        switch self {
        case .words: 5
        case .grammar: 5
        case .usage: 10
        }
    }
}

// MARK: - Word cards

nonisolated enum CardState: Int, Codable, Sendable {
    case new = 0, learning, review, relearning
}

/// A word the learner has started. Words never seen have no card.
@Model
final class WordCard {
    var language: String = ""
    /// `word|pos`, as in `WordEntry.id`.
    var key: String = ""
    var rank: Int = 0
    var stateRaw: Int = 0
    var stability: Double = 0
    var difficulty: Double = 0
    var due: Date = Date.now
    var lastReview: Date?
    var reps: Int = 0
    var lapses: Int = 0
    var introducedAt: Date = Date.now
    /// Marked as already known on first sight.
    var skipped: Bool = false

    init(language: Language, entry: WordEntry, now: Date = .now) {
        self.language = language.rawValue
        self.key = entry.id
        self.rank = entry.rank
        self.introducedAt = now
        self.due = now
    }

    var state: CardState {
        get { CardState(rawValue: stateRaw) ?? .new }
        set { stateRaw = newValue.rawValue }
    }

    var memory: FSRS.Memory {
        get { FSRS.Memory(state: state, stability: stability, difficulty: difficulty, due: due, lastReview: lastReview, reps: reps, lapses: lapses) }
        set {
            state = newValue.state
            stability = newValue.stability
            difficulty = newValue.difficulty
            due = newValue.due
            lastReview = newValue.lastReview
            reps = newValue.reps
            lapses = newValue.lapses
        }
    }

    /// Recalled at the last review and scheduled a day or more out.
    var isKnown: Bool { state == .review }
    /// Held for three weeks or more: the word is in long-term memory.
    var isMastered: Bool { state == .review && stability >= 21 }
}

/// One answer to one flash card, for accuracy and activity stats.
@Model
final class ReviewLog {
    var language: String = ""
    var key: String = ""
    var rating: Int = 0
    var reviewedAt: Date = Date.now
    var day: String = ""
    var wasNew: Bool = false

    init(language: Language, key: String, rating: FSRS.Rating, wasNew: Bool, at date: Date = .now) {
        self.language = language.rawValue
        self.key = key
        self.rating = rating.rawValue
        self.reviewedAt = date
        self.day = Day.key(date)
        self.wasNew = wasNew
    }
}

// MARK: - Time

/// Time spent on one part in one sitting. A day's minutes are the sum of its logs.
@Model
final class PracticeLog {
    var day: String = ""
    var partRaw: String = ""
    var language: String = ""
    var startedAt: Date = Date.now
    var seconds: Double = 0

    init(part: Part, language: Language, at date: Date = .now) {
        self.day = Day.key(date)
        self.partRaw = part.rawValue
        self.language = language.rawValue
        self.startedAt = date
    }

    var part: Part { Part(rawValue: partRaw) ?? .words }
}

/// A day on which every goal was met. Written once, so changing goals later doesn't
/// rewrite history.
@Model
final class StreakDay {
    var day: String = ""
    var completedAt: Date = Date.now
    var minutes: Double = 0

    init(day: String, minutes: Double, at date: Date = .now) {
        self.day = day
        self.minutes = minutes
        self.completedAt = date
    }
}

// MARK: - Results

@Model
final class LessonRecord {
    var language: String = ""
    var lessonID: String = ""
    var completedAt: Date = Date.now
    /// Share of exercises right on the first try, 0 to 1.
    var score: Double = 0

    init(language: Language, lessonID: String, score: Double, at date: Date = .now) {
        self.language = language.rawValue
        self.lessonID = lessonID
        self.score = score
        self.completedAt = date
    }
}

@Model
final class UsageRecord {
    var language: String = ""
    var itemID: String = ""
    var completedAt: Date = Date.now
    var score: Double = 0

    init(language: Language, itemID: String, score: Double, at date: Date = .now) {
        self.language = language.rawValue
        self.itemID = itemID
        self.score = score
        self.completedAt = date
    }
}

// MARK: - Days

/// Days as local calendar strings ("2026-12-24"): what a streak counts.
nonisolated enum Day {
    static func key(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func date(_ key: String, calendar: Calendar = .current) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    static func adding(_ days: Int, to key: String, calendar: Calendar = .current) -> String {
        guard let date = date(key, calendar: calendar),
              let moved = calendar.date(byAdding: .day, value: days, to: date) else { return key }
        return Self.key(moved, calendar: calendar)
    }
}
