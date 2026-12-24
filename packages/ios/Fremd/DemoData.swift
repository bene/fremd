//
//  DemoData.swift
//  Fremd
//
//  Three weeks of plausible history for previews and `-demo` launches.
//

import Foundation
import SwiftData

enum DemoData {
    static var previewContainer: ModelContainer = {
        let configuration = ModelConfiguration(schema: FremdApp.schema, isStoredInMemoryOnly: true)
        let container = try! ModelContainer(for: FremdApp.schema, configurations: [configuration])
        seed(into: container.mainContext, language: .es)
        return container
    }()

    static func seed(into context: ModelContext, language: Language) {
        var rng = SeededGenerator(seed: 42)
        let cal = Calendar.current
        let now = Date.now
        let today = cal.startOfDay(for: now)
        let deck = loadDeck(language)

        // Practice: 22 days back, one missed day, one short day, today half done.
        let missed: Set<Int> = [16]
        let shortDay = 12
        let goals = DayProgress.goalsNow()
        var cardIndex = 0
        for back in stride(from: 22, through: 0, by: -1) {
            guard !missed.contains(back), let day = cal.date(byAdding: .day, value: -back, to: today) else { continue }
            let key = Day.key(day)
            var total = 0.0
            for part in Part.allCases {
                let goal = Double(goals[part, default: 0]) * 60
                var seconds = goal * Double.random(in: 1.0...1.6, using: &rng)
                if back == 0 {
                    seconds = part == .words ? goal * 1.1 : part == .grammar ? goal * 0.4 : 0
                }
                if back == shortDay && part == .usage { seconds = goal * 0.5 } // practiced, but short of the goal
                guard seconds > 0 else { continue }
                let start = cal.date(bySettingHour: 7 + Int.random(in: 0...12, using: &rng), minute: Int.random(in: 0...59, using: &rng), second: 0, of: day) ?? day
                let log = PracticeLog(part: part, language: language, at: start)
                log.seconds = seconds
                context.insert(log)
                total += seconds
            }
            if back > 0 && back != shortDay {
                context.insert(StreakDay(day: key, minutes: total / 60, at: day.addingTimeInterval(20 * 3600)))
            }

            // Words: about 14 new a day, the most frequent first; a few marked as known.
            let introduced = back == 0 ? 6 : Int.random(in: 10...18, using: &rng)
            for _ in 0..<introduced where cardIndex < deck.count {
                let entry = deck[cardIndex]
                cardIndex += 1
                let card = WordCard(language: language, entry: entry, now: day.addingTimeInterval(9 * 3600))
                let age = Double(back)
                if cardIndex < 60 && cardIndex % 4 == 0 {
                    card.memory = FSRS().markKnown(now: card.introducedAt)
                    card.skipped = true
                } else {
                    let strength = Double.random(in: 0.3...1.6, using: &rng)
                    card.state = back == 0 ? .learning : (Double.random(in: 0...1, using: &rng) < 0.04 ? .relearning : .review)
                    card.stability = max(0.5, age * strength * 1.3)
                    card.difficulty = Double.random(in: 3...7, using: &rng)
                    card.reps = max(1, Int(age / 3) + 1)
                    card.lapses = Int.random(in: 0...1, using: &rng)
                    card.lastReview = cal.date(byAdding: .day, value: -Int(min(age, Double.random(in: 0...4, using: &rng))), to: now)
                    // Spread due dates: a handful today, the rest over the coming weeks.
                    let dueToday = card.state != .review || Double.random(in: 0...1, using: &rng) < 0.07
                    let dueIn = dueToday ? 0 : Int.random(in: 1...max(2, Int(card.stability)), using: &rng)
                    card.due = cal.date(byAdding: .day, value: dueIn, to: today) ?? today
                }
                context.insert(card)
            }

            // Reviews answered that day.
            for _ in 0..<(back == 0 ? 30 : Int.random(in: 40...90, using: &rng)) {
                let entry = deck[Int.random(in: 0..<max(1, cardIndex), using: &rng)]
                let roll = Double.random(in: 0...1, using: &rng)
                let rating: FSRS.Rating = roll < 0.12 ? .again : roll < 0.25 ? .hard : roll < 0.9 ? .good : .easy
                let at = day.addingTimeInterval(Double.random(in: 8...21, using: &rng) * 3600)
                context.insert(ReviewLog(language: language, key: entry.id, rating: rating, wasNew: Double.random(in: 0...1, using: &rng) < 0.2, at: at))
            }
        }

        // Results: the first lessons and texts are done.
        let lessonIDs = ["\(language.rawValue).articles-gender", "\(language.rawValue).present-regular"]
        for (index, id) in lessonIDs.enumerated() {
            context.insert(LessonRecord(language: language, lessonID: id, score: [0.9, 0.75][index],
                                        at: cal.date(byAdding: .day, value: -(12 - index * 5), to: now) ?? now))
        }
        let book = ["es": "book-quijote", "fr": "book-verne", "it": "book-pinocchio"][language.rawValue] ?? ""
        context.insert(UsageRecord(language: language, itemID: "\(language.rawValue).\(book)", score: 0.75,
                                   at: cal.date(byAdding: .day, value: -3, to: now) ?? now))
        try? context.save()
    }

    private static func loadDeck(_ language: Language) -> [WordEntry] {
        guard let url = Bundle.main.url(forResource: "words-\(language.rawValue)", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let deck = try? JSONDecoder().decode(WordDeck.self, from: data) else { return [] }
        return deck.words
    }
}

/// Deterministic randomness, so demo screens look the same on every launch.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
