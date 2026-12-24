//
//  StepFlow.swift
//  Fremd
//
//  Runs a list of steps (teaching cards and exercises) one at a time. An exercise answered
//  wrong comes back once at the end; the score counts first tries only.
//

import Foundation
import Observation

nonisolated enum AnswerResult: Equatable, Sendable {
    case correct
    /// Right apart from accents: counted as correct, with a note.
    case almost(expected: String)
    case wrong

    var isCorrect: Bool { self != .wrong }
}

/// The learner's input for one exercise.
@Observable
final class ExerciseModel {
    let exercise: Exercise

    // choice / true-false
    var selected: Int?
    // cloze
    var typed = ""
    // order
    let tiles: [String]
    var placed: [Int] = []
    // match
    let rightOrder: [Int]
    var matched: Set<Int> = []
    var pickedLeft: Int?
    var matchMistakes = 0
    var lastMiss: (left: Int, right: Int)?

    private(set) var result: AnswerResult?

    init(_ exercise: Exercise) {
        self.exercise = exercise
        switch exercise {
        case let .order(order):
            tiles = (order.tokens + (order.distractors ?? [])).shuffled()
            rightOrder = []
        case let .match(match):
            tiles = []
            var order = Array(match.pairs.indices)
            // Never leave every pair lined up.
            repeat { order.shuffle() } while order.count > 1 && order == Array(match.pairs.indices)
            rightOrder = order
        default:
            tiles = []
            rightOrder = []
        }
    }

    var canCheck: Bool {
        guard result == nil else { return false }
        switch exercise {
        case .choice, .trueFalse: return selected != nil
        case .cloze: return !typed.trimmingCharacters(in: .whitespaces).isEmpty
        case .order: return !placed.isEmpty
        case let .match(m): return matched.count == m.pairs.count
        }
    }

    /// Match exercises check themselves once every pair is found.
    var checksItself: Bool { if case .match = exercise { true } else { false } }

    @discardableResult
    func check() -> AnswerResult {
        let outcome: AnswerResult
        switch exercise {
        case let .choice(c):
            outcome = selected == c.answer ? .correct : .wrong
        case let .trueFalse(t):
            outcome = (selected == 0) == t.answer ? .correct : .wrong
        case let .cloze(c):
            outcome = Self.compare(typed, accepted: [c.answer] + (c.alternatives ?? []))
        case let .order(o):
            let built = placed.map { tiles[$0] }.joined(separator: " ")
            outcome = Self.compare(built, accepted: [o.answer], strictAccents: true)
        case .match:
            outcome = matchMistakes == 0 ? .correct : .wrong
        }
        result = outcome
        return outcome
    }

    // MARK: Match

    func pickLeft(_ index: Int) {
        guard result == nil, !matched.contains(index) else { return }
        pickedLeft = pickedLeft == index ? nil : index
    }

    /// Returns whether the pick completed a pair.
    @discardableResult
    func pickRight(_ pairIndex: Int) -> Bool {
        guard result == nil, let left = pickedLeft, !matched.contains(pairIndex) else { return false }
        pickedLeft = nil
        if left == pairIndex {
            matched.insert(pairIndex)
            if case let .match(m) = exercise, matched.count == m.pairs.count { check() }
            return true
        }
        matchMistakes += 1
        lastMiss = (left, pairIndex)
        return false
    }

    // MARK: Comparing answers

    nonisolated static func compare(_ input: String, accepted: [String], strictAccents: Bool = false) -> AnswerResult {
        let given = normalize(input)
        for answer in accepted where normalize(answer) == given { return .correct }
        if !strictAccents {
            let folded = fold(given)
            for answer in accepted where fold(normalize(answer)) == folded { return .almost(expected: answer) }
        }
        return .wrong
    }

    nonisolated static func normalize(_ s: String) -> String {
        s.lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: ".!?¡¿,;: "))
    }

    nonisolated static func fold(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive], locale: nil)
    }
}

/// Moves through steps, re-queueing missed exercises once.
@Observable
final class StepFlow {
    struct Item: Identifiable {
        let id = UUID()
        let step: LessonStep
        /// Position in the original list, for scoring.
        let origin: Int
        let isRetry: Bool
    }

    private(set) var items: [Item]
    private(set) var index = 0
    private(set) var model: ExerciseModel?
    private(set) var firstTry: [Int: Bool] = [:]
    private(set) var isFinished = false

    init(steps: [LessonStep]) {
        items = steps.enumerated().compactMap { offset, step in
            if case .unsupported = step { return nil }
            return Item(step: step, origin: offset, isRetry: false)
        }
        #if DEBUG
        if let step = DebugLaunch.number("-step"), !items.isEmpty { index = min(step, items.count - 1) }
        #endif
        prepare()
        if items.isEmpty { isFinished = true }
    }

    var current: Item? { items.indices.contains(index) ? items[index] : nil }
    var progress: Double { items.isEmpty ? 1 : Double(index) / Double(items.count) }
    var exerciseCount: Int { Set(items.filter(\.step.isExercise).map(\.origin)).count }
    var correctCount: Int { firstTry.values.filter { $0 }.count }
    var score: Double { exerciseCount == 0 ? 1 : Double(correctCount) / Double(exerciseCount) }
    var retryCount: Int { items.filter(\.isRetry).count }

    /// After checking: record the first try, and queue a retry for a miss.
    func record(_ result: AnswerResult) {
        guard let item = current else { return }
        if firstTry[item.origin] == nil { firstTry[item.origin] = result.isCorrect }
        if !result.isCorrect && !item.isRetry {
            items.append(Item(step: item.step, origin: item.origin, isRetry: true))
        }
    }

    func advance() {
        if index + 1 < items.count {
            index += 1
            prepare()
        } else {
            index = items.count
            model = nil
            isFinished = true
        }
    }

    private func prepare() {
        model = current?.step.exercise.map(ExerciseModel.init)
    }
}
