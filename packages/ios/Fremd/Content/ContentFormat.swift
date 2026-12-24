//
//  ContentFormat.swift
//  Fremd
//
//  The on-disk formats for learning content. Every file names its format and version
//  ("fremd.words/1", "fremd.grammar/1", "fremd.usage/1"), so content can later be
//  downloaded instead of bundled. Steps and quiz questions are tagged unions keyed by
//  "type": a type this build doesn't know decodes as `.unsupported` and is skipped, so
//  newer content never breaks an older app. See FORMAT.md next to the Xcode project.
//

import Foundation

// MARK: - Versions

nonisolated enum ContentFormat {
    /// The highest version of each format this build reads.
    static let versions = ["fremd.words": 1, "fremd.grammar": 1, "fremd.usage": 1]

    private struct Header: Decodable { var format: String }

    /// Whether a file's `"format"` is `family/N` with a version this build reads.
    static func isSupported(_ data: Data, _ family: String) -> Bool {
        guard let header = try? JSONDecoder().decode(Header.self, from: data) else { return false }
        let parts = header.format.split(separator: "/")
        guard parts.count == 2, String(parts[0]) == family, let version = Int(parts[1]),
              let highest = versions[family] else { return false }
        return version >= 1 && version <= highest
    }
}

// MARK: - Language

nonisolated enum Language: String, CaseIterable, Identifiable, Codable, Sendable {
    case es, fr, it

    var id: String { rawValue }

    var name: String {
        switch self {
        case .es: "Spanish"
        case .fr: "French"
        case .it: "Italian"
        }
    }

    var nativeName: String {
        switch self {
        case .es: "Español"
        case .fr: "Français"
        case .it: "Italiano"
        }
    }

    var greeting: String {
        switch self {
        case .es: "¡Hola!"
        case .fr: "Bonjour !"
        case .it: "Ciao!"
        }
    }

    /// BCP 47 tag for speech synthesis.
    var speechCode: String {
        switch self {
        case .es: "es-ES"
        case .fr: "fr-FR"
        case .it: "it-IT"
        }
    }

    var locale: Locale { Locale(identifier: speechCode) }
}

// MARK: - Words

/// A ranked frequency list with translations: `words-<lang>.json`.
nonisolated struct WordDeck: Codable, Sendable {
    var format: String
    var language: Language
    var credit: String
    var license: String
    var words: [WordEntry]
}

nonisolated struct WordEntry: Codable, Hashable, Identifiable, Sendable {
    /// 1 is the most frequent word.
    var rank: Int
    /// The headword: infinitive for verbs, masculine singular for nouns and adjectives.
    var word: String
    /// `noun`, `verb`, `adj`, …; two values such as `noun/adj` when the word is used both ways.
    var pos: String
    /// Occurrences per million words of running text.
    var perMillion: Double
    /// The most frequent inflected forms, most frequent first.
    var forms: [String]
    /// Short English translation for the card.
    var gloss: String?
    /// Fuller meanings, most common first.
    var senses: [String]?
    /// Noun gender: `m`, `f` or `mf`.
    var gender: String?
    var ipa: String?
    var example: Example?

    /// Stable identity across list rebuilds: rank can shift, headword and part of speech don't.
    var id: String { "\(word)|\(pos)" }

    var primaryPOS: String { pos.split(separator: "/").first.map(String.init) ?? pos }
}

nonisolated struct Example: Codable, Hashable, Sendable {
    var text: String
    var translation: String
}

// MARK: - Grammar

/// One grammar session: `grammar-<lang>-<slug>.json`.
nonisolated struct GrammarSession: Codable, Identifiable, Hashable, Sendable {
    var format: String
    var id: String
    var language: Language
    var title: String
    var summary: String
    /// CEFR level, A1 to C2.
    var level: String
    /// Sessions are grouped by unit and sorted by `order`.
    var unit: String
    var order: Int
    var minutes: Int
    var steps: [LessonStep]

    var exerciseCount: Int { steps.filter(\.isExercise).count }

    static func == (a: GrammarSession, b: GrammarSession) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

nonisolated enum LessonStep: Codable, Sendable, Hashable {
    case explain(Explanation)
    case exercise(Exercise)
    /// A step type this build doesn't know. Skipped.
    case unsupported(String)

    var isExercise: Bool { if case .exercise = self { true } else { false } }
    var exercise: Exercise? { if case let .exercise(e) = self { e } else { nil } }

    private enum Key: String, CodingKey { case type }

    init(from decoder: Decoder) throws {
        let type = try decoder.container(keyedBy: Key.self).decode(String.self, forKey: .type)
        if type == "explain" {
            self = .explain(try Explanation(from: decoder))
        } else if let exercise = try Exercise(type: type, from: decoder) {
            self = .exercise(exercise)
        } else {
            self = .unsupported(type)
        }
    }

    func encode(to encoder: Encoder) throws {
        switch self {
        case let .explain(e):
            var c = encoder.container(keyedBy: Key.self)
            try c.encode("explain", forKey: .type)
            try e.encode(to: encoder)
        case let .exercise(e):
            try e.encode(to: encoder)
        case let .unsupported(type):
            var c = encoder.container(keyedBy: Key.self)
            try c.encode(type, forKey: .type)
        }
    }
}

/// Teaching card: a title, Markdown body, an optional table and examples.
nonisolated struct Explanation: Codable, Sendable, Hashable {
    var title: String
    var body: String?
    var table: TableBlock?
    var examples: [Example]?
    var tip: String?
}

nonisolated struct TableBlock: Codable, Sendable, Hashable {
    var columns: [String]?
    var rows: [[String]]
    /// Column drawn in the accent color, such as the endings of a conjugation table.
    var highlight: Int?
}

// MARK: - Exercises (shared by grammar sessions and usage quizzes)

nonisolated enum Exercise: Codable, Sendable, Hashable {
    case choice(Choice)
    case cloze(Cloze)
    case order(Order)
    case match(Match)
    case trueFalse(TrueFalse)

    private enum Key: String, CodingKey { case type }

    /// Returns nil for a type this build doesn't know.
    init?(type: String, from decoder: Decoder) throws {
        switch type {
        case "choice": self = .choice(try Choice(from: decoder))
        case "cloze": self = .cloze(try Cloze(from: decoder))
        case "order": self = .order(try Order(from: decoder))
        case "match": self = .match(try Match(from: decoder))
        case "truefalse": self = .trueFalse(try TrueFalse(from: decoder))
        default: return nil
        }
    }

    init(from decoder: Decoder) throws {
        let type = try decoder.container(keyedBy: Key.self).decode(String.self, forKey: .type)
        guard let value = try Exercise(type: type, from: decoder) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Unknown exercise type \(type)"))
        }
        self = value
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        switch self {
        case let .choice(e): try c.encode("choice", forKey: .type); try e.encode(to: encoder)
        case let .cloze(e): try c.encode("cloze", forKey: .type); try e.encode(to: encoder)
        case let .order(e): try c.encode("order", forKey: .type); try e.encode(to: encoder)
        case let .match(e): try c.encode("match", forKey: .type); try e.encode(to: encoder)
        case let .trueFalse(e): try c.encode("truefalse", forKey: .type); try e.encode(to: encoder)
        }
    }

    var explanation: String? {
        switch self {
        case let .choice(e): e.explanation
        case let .cloze(e): e.explanation
        case let .order(e): e.explanation
        case let .match(e): e.explanation
        case let .trueFalse(e): e.explanation
        }
    }

    /// The text spoken or shown as the right answer after a mistake.
    var solution: String {
        switch self {
        case let .choice(e): e.options.indices.contains(e.answer) ? e.options[e.answer] : ""
        case let .cloze(e): e.filledText
        case let .order(e): e.answer
        case .match: ""
        case let .trueFalse(e): e.answer ? "True" : "False"
        }
    }
}

/// Pick one option. `prompt` may contain `___` for a blank.
nonisolated struct Choice: Codable, Sendable, Hashable {
    var prompt: String
    var translation: String?
    var options: [String]
    var answer: Int
    var explanation: String?
}

/// Type the missing word. `text` marks the answer in brackets: "Nosotros [hablamos] español."
nonisolated struct Cloze: Codable, Sendable, Hashable {
    var text: String
    var alternatives: [String]?
    var hint: String?
    var translation: String?
    var explanation: String?

    var answer: String {
        guard let open = text.firstIndex(of: "["), let close = text[open...].firstIndex(of: "]") else { return "" }
        return String(text[text.index(after: open)..<close])
    }

    /// The sentence split around the blank.
    var parts: (before: String, after: String) {
        guard let open = text.firstIndex(of: "["), let close = text[open...].firstIndex(of: "]") else { return (text, "") }
        return (String(text[..<open]), String(text[text.index(after: close)...]))
    }

    var filledText: String { text.replacingOccurrences(of: "[", with: "").replacingOccurrences(of: "]", with: "") }
}

/// Build the sentence from word tiles. Tiles are `answer` split on spaces, plus distractors.
nonisolated struct Order: Codable, Sendable, Hashable {
    var prompt: String
    var answer: String
    var distractors: [String]?
    var explanation: String?

    var tokens: [String] { answer.split(separator: " ").map(String.init) }
}

/// Connect each item on the left with its partner on the right.
nonisolated struct Match: Codable, Sendable, Hashable {
    var prompt: String?
    var pairs: [[String]]
    var explanation: String?
}

nonisolated struct TrueFalse: Codable, Sendable, Hashable {
    var statement: String
    var answer: Bool
    var explanation: String?
}

// MARK: - Usage

/// A text or audio clip with a quiz: `usage-<lang>-<slug>.json`.
nonisolated struct UsageItem: Codable, Identifiable, Hashable, Sendable {
    var format: String
    var id: String
    var language: Language
    /// `text` or `audio`. Anything else is read as text.
    var kind: String
    /// `news`, `book`, `radio`, `podcast`, … Shown as the item's label.
    var genre: String
    var title: String
    var summary: String?
    var level: String
    var minutes: Int
    /// ISO date (2026-12-20), for news and clips.
    var published: String?
    var source: UsageSource
    var media: Media?
    /// Paragraphs of a text, or the timed transcript of a clip.
    var segments: [Segment]
    var glossary: [GlossaryItem]?
    var quiz: [LessonStep]

    var isAudio: Bool { kind == "audio" && media != nil }
    var questions: [Exercise] { quiz.compactMap(\.exercise) }

    static func == (a: UsageItem, b: UsageItem) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

nonisolated struct UsageSource: Codable, Sendable, Hashable {
    var name: String
    var author: String?
    var year: Int?
    var url: String?
    var license: String?
}

nonisolated struct Media: Codable, Sendable, Hashable {
    /// A file in the app bundle, or an https URL.
    var src: String
    /// Seconds.
    var duration: Double
}

nonisolated struct Segment: Codable, Sendable, Hashable {
    var text: String
    var translation: String?
    var speaker: String?
    /// Seconds into the clip, for transcripts.
    var start: Double?
    var end: Double?
}

nonisolated struct GlossaryItem: Codable, Sendable, Hashable {
    var term: String
    var meaning: String
}
