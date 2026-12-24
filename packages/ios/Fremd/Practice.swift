//
//  Practice.swift
//  Fremd
//
//  Daily goals, the streak, and the clock that times a session.
//

import Foundation
import Observation
import SwiftData

enum SettingsKey {
    static let language = "language"
    static let onboarded = "onboarded"
    static let newPerDay = "words.newPerDay"
    static let autoPlay = "words.autoPlay"
    static let speechRate = "speech.rate"
    static let nativeLanguage = NativeLanguage.key

    static func register() {
        var defaults: [String: Any] = [
            newPerDay: 10,
            autoPlay: true,
            speechRate: 0.45,
            language: Language.es.rawValue,
            nativeLanguage: NativeLanguage.systemDefault.rawValue,
        ]
        for part in Part.allCases { defaults[part.goalKey] = part.defaultGoal }
        UserDefaults.standard.register(defaults: defaults)
    }

    static func goal(_ part: Part) -> Int {
        UserDefaults.standard.integer(forKey: part.goalKey)
    }
}

// MARK: - A day's progress

struct DayProgress: Equatable {
    var day: String
    var seconds: [Part: Double]
    /// Minutes per part; 0 leaves a part out of the day.
    var goals: [Part: Int]

    init(day: String, logs: [PracticeLog], goals: [Part: Int]) {
        self.day = day
        var seconds: [Part: Double] = [:]
        for log in logs where log.day == day { seconds[log.part, default: 0] += log.seconds }
        self.seconds = seconds
        self.goals = goals
    }

    static func goalsNow() -> [Part: Int] {
        Dictionary(uniqueKeysWithValues: Part.allCases.map { ($0, SettingsKey.goal($0)) })
    }

    func seconds(_ part: Part) -> Double { seconds[part, default: 0] }
    func goalSeconds(_ part: Part) -> Double { Double(goals[part, default: 0]) * 60 }

    func fraction(_ part: Part) -> Double {
        let goal = goalSeconds(part)
        return goal > 0 ? min(seconds(part) / goal, 1) : 1
    }

    func isDone(_ part: Part) -> Bool { goalSeconds(part) == 0 || seconds(part) >= goalSeconds(part) }
    func remaining(_ part: Part) -> Double { max(0, goalSeconds(part) - seconds(part)) }

    var activeParts: [Part] { Part.allCases.filter { goals[$0, default: 0] > 0 } }
    var isComplete: Bool { !activeParts.isEmpty && activeParts.allSatisfy(isDone) }
    var totalSeconds: Double { seconds.values.reduce(0, +) }
    var totalGoalSeconds: Double { activeParts.reduce(0) { $0 + goalSeconds($1) } }

    /// Goal time done, capped per part: what the day's ring shows.
    var goalFraction: Double {
        let goal = totalGoalSeconds
        guard goal > 0 else { return 0 }
        return activeParts.reduce(0) { $0 + min(seconds($1), goalSeconds($1)) } / goal
    }

    /// The part to do next: the first with time left, in the day's order.
    var nextPart: Part? { activeParts.first { !isDone($0) } }
}

// MARK: - Streak

enum Streak {
    /// Days in a row with every goal met, ending today, or yesterday while today is still open.
    static func current(_ days: Set<String>, today: String = Day.key(.now)) -> Int {
        var cursor = days.contains(today) ? today : Day.adding(-1, to: today)
        var count = 0
        while days.contains(cursor) {
            count += 1
            cursor = Day.adding(-1, to: cursor)
        }
        return count
    }

    static func best(_ days: Set<String>) -> Int {
        var best = 0
        for day in days where !days.contains(Day.adding(-1, to: day)) {
            var length = 1
            var cursor = Day.adding(1, to: day)
            while days.contains(cursor) {
                length += 1
                cursor = Day.adding(1, to: cursor)
            }
            best = max(best, length)
        }
        return best
    }
}

// MARK: - Session clock

/// Times one sitting of one part while the session is on screen and the app is active.
/// Time is written to a `PracticeLog` every few seconds, and when the day's last goal is met
/// the day is added to the streak.
@Observable
final class PracticeClock {
    let part: Part
    let language: Language

    private(set) var sessionSeconds: Double = 0
    private(set) var priorSeconds: Double = 0
    private(set) var goalSeconds: Double = 0
    /// Set once when this part's goal is reached during the session.
    private(set) var goalReachedAt: Date?
    /// The new streak length, set when this session completed the day.
    var dayCompleted: Int?

    @ObservationIgnored private var context: ModelContext?
    @ObservationIgnored private var log: PracticeLog?
    @ObservationIgnored private var lastTick: Date?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var sinceFlush: Double = 0
    @ObservationIgnored private var active = true

    init(part: Part, language: Language) {
        self.part = part
        self.language = language
    }

    var todaySeconds: Double { priorSeconds + sessionSeconds }
    var fraction: Double { goalSeconds > 0 ? min(todaySeconds / goalSeconds, 1) : 1 }
    var isGoalMet: Bool { goalSeconds == 0 || todaySeconds >= goalSeconds }

    func start(context: ModelContext) {
        guard task == nil else { return }
        self.context = context
        let today = Day.key(.now)
        let logs = (try? context.fetch(FetchDescriptor<PracticeLog>(predicate: #Predicate { $0.day == today }))) ?? []
        priorSeconds = logs.filter { $0.part == part }.reduce(0) { $0 + $1.seconds }
        goalSeconds = Double(SettingsKey.goal(part)) * 60
        lastTick = .now
        task = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                self?.tick()
            }
        }
    }

    func setActive(_ isActive: Bool) {
        if isActive && !active { lastTick = .now }
        if !isActive && active { tick(); flush() }
        active = isActive
    }

    func stop() {
        tick()
        flush()
        task?.cancel()
        task = nil
    }

    private func tick() {
        guard active, let last = lastTick else { return }
        let now = Date.now
        // A long gap means the device slept: count none of it.
        let delta = now.timeIntervalSince(last)
        lastTick = now
        guard delta > 0, delta < 5 else { return }
        let wasMet = isGoalMet
        sessionSeconds += delta
        sinceFlush += delta
        if !wasMet && isGoalMet && goalSeconds > 0 {
            goalReachedAt = now
        }
        if sinceFlush >= 5 || (!wasMet && isGoalMet) { flush() }
    }

    private func flush() {
        sinceFlush = 0
        guard let context, sessionSeconds >= 1 else { return }
        if log == nil {
            let new = PracticeLog(part: part, language: language, at: Date.now.addingTimeInterval(-sessionSeconds))
            context.insert(new)
            log = new
        }
        log?.seconds = sessionSeconds
        checkDay(context)
        try? context.save()
    }

    private func checkDay(_ context: ModelContext) {
        let today = Day.key(.now)
        let logs = (try? context.fetch(FetchDescriptor<PracticeLog>(predicate: #Predicate { $0.day == today }))) ?? []
        let progress = DayProgress(day: today, logs: logs, goals: DayProgress.goalsNow())
        guard progress.isComplete else { return }
        let existing = (try? context.fetchCount(FetchDescriptor<StreakDay>(predicate: #Predicate { $0.day == today }))) ?? 0
        guard existing == 0 else { return }
        context.insert(StreakDay(day: today, minutes: progress.totalSeconds / 60))
        let days = Set(((try? context.fetch(FetchDescriptor<StreakDay>())) ?? []).map(\.day))
        dayCompleted = Streak.current(days, today: today)
    }
}

// MARK: - Formatting

enum Fmt {
    /// 4:05
    static func clock(_ seconds: Double) -> String {
        let s = max(0, Int(seconds.rounded(.down)))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    /// "3 min", "under a minute"
    static func minutes(_ seconds: Double) -> String {
        let m = Int((seconds / 60).rounded(.up))
        return String(localized: "\(max(m, 0)) min")
    }

    static func percent(_ fraction: Double) -> String {
        fraction.formatted(.percent.precision(.fractionLength(0)))
    }

    static func number(_ n: Int) -> String {
        n.formatted(.number)
    }
}
