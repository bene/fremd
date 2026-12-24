//
//  ContentFormat.swift
//  Fremd
//
//  The on-disk formats for learning content. Every file names its format and version
//  ("fremd.words/1", "fremd.grammar/1", "fremd.usage/1"), so content can later be
//  downloaded instead of bundled. Steps and quiz questions are tagged unions keyed by
//  "type": a type this build doesn't know decodes as `.unsupported` and is skipped, so
//  newer content never breaks an older app. Text meant for the learner can be one string or
//  one per native language (`Localized`). See FORMAT.md next to the Xcode project.
//

import Foundation

// MARK: - Versions

nonisolated enum ContentFormat {
    /// The highest version of each format this build reads.
    /// Version 2 lets learner-facing text come in several native languages.
    static let versions = ["fremd.words": 2, "fremd.grammar": 2, "fremd.usage": 2]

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

// MARK: - Native language

/// The language the learner already speaks: translations and explanations are shown in it.
nonisolated enum NativeLanguage: String, CaseIterable, Identifiable, Codable, Sendable {
    case en, de

    var id: String { rawValue }

    /// The language's name in itself, as a picker shows it.
    var nativeName: String {
        switch self {
        case .en: "English"
        case .de: "Deutsch"
        }
    }

    static let key = "nativeLanguage"

    /// German on a device set to German, English otherwise.
    static var systemDefault: NativeLanguage {
        Locale.preferredLanguages.first?.hasPrefix("de") == true ? .de : .en
    }

    /// The learner's choice in Settings.
    static var current: NativeLanguage {
        UserDefaults.standard.string(forKey: key).flatMap(NativeLanguage.init) ?? systemDefault
    }
}

/// Text in several native languages, or one value for all of them. In JSON it is either the
/// plain value (`"the house"`, or `["…"]` for a list) or an object by language code
/// (`{"en": "the house", "de": "das Haus"}`). A language without its own value gets English.
nonisolated struct Localized<Value: Codable & Hashable & Sendable>: Codable, Hashable, Sendable {
    var values: [String: Value]

    init(_ value: Value) { values = ["en": value] }
    init(values: [String: Value]) { self.values = values }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(Value.self) {
            values = ["en": value]
        } else {
            values = try container.decode([String: Value].self)
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        if values.count == 1, let value = values["en"] {
            try container.encode(value)
        } else {
            try container.encode(values)
        }
    }

    /// The value in a language, or else in English; never in a third language.
    func value(for language: NativeLanguage) -> Value? {
        values[language.rawValue] ?? values["en"]
    }

    func has(_ language: NativeLanguage) -> Bool { values[language.rawValue] != nil }

    /// The value in the learner's native language.
    var current: Value? { value(for: .current) }
}

typealias LocalizedText = Localized<String>

extension Localized where Value == String {
    var text: String { current ?? "" }
}

// MARK: - Language

nonisolated enum Language: String, CaseIterable, Identifiable, Codable, Sendable {
    case es, fr, it

    var id: String { rawValue }

    var name: String {
        switch self {
        case .es: String(localized: "Spanish")
        case .fr: String(localized: "French")
        case .it: String(localized: "Italian")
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
    /// Short translation for the card.
    var glossText: LocalizedText?
    /// Fuller meanings, most common first.
    var sensesText: Localized<[String]>?
    /// Noun gender: `m`, `f` or `mf`.
    var gender: String?
    var ipa: String?
    /// One example (version 1), or several, each translated into some native languages.
    var exampleOne: Example?
    var examples: [Example]?

    enum CodingKeys: String, CodingKey {
        case rank, word, pos, perMillion, forms, gender, ipa, examples
        case glossText = "gloss", sensesText = "senses", exampleOne = "example"
    }

    var gloss: String? { glossText?.current }

    /// Senses in the same language as the gloss, so a card never mixes two languages.
    var senses: [String]? {
        let native = NativeLanguage.current
        let language: NativeLanguage = glossText?.has(native) == true ? native : .en
        return sensesText?.values[language.rawValue]
    }

    /// An example translated into the gloss's language if there is one. Otherwise the sentence
    /// alone: a German card shows no English translation.
    var example: Example? {
        let all = (examples ?? []) + (exampleOne.map { [$0] } ?? [])
        let native = NativeLanguage.current
        let language: NativeLanguage = glossText?.has(native) == true ? native : .en
        if let match = all.first(where: { $0.translationText.has(language) }) {
            return Example(text: match.text, translationText: Localized(values: match.translationText.values.filter { $0.key == language.rawValue }))
        }
        return all.first.map { Example(text: $0.text, translationText: Localized(values: [:])) }
    }

    /// Stable identity across list rebuilds: rank can shift, headword and part of speech don't.
    var id: String { "\(word)|\(pos)" }

    var primaryPOS: String { pos.split(separator: "/").first.map(String.init) ?? pos }
}

nonisolated struct Example: Codable, Hashable, Sendable {
    var text: String
    var translationText: LocalizedText

    enum CodingKeys: String, CodingKey {
        case text, translationText = "translation"
    }

    var translation: String { translationText.text }
}

// MARK: - Grammar

/// One grammar session: `grammar-<lang>-<slug>.json`.
nonisolated struct GrammarSession: Codable, Identifiable, Hashable, Sendable {
    var format: String
    var id: String
    var language: Language
    var titleText: LocalizedText
    var summaryText: LocalizedText
    /// CEFR level, A1 to C2.
    var level: String
    /// Sessions are grouped by unit and sorted by `order`.
    var unitText: LocalizedText
    var order: Int
    var minutes: Int
    var steps: [LessonStep]

    enum CodingKeys: String, CodingKey {
        case format, id, language, level, order, minutes, steps
        case titleText = "title", summaryText = "summary", unitText = "unit"
    }

    var title: String { titleText.text }
    var summary: String { summaryText.text }
    var unit: String { unitText.text }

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
    var titleText: LocalizedText
    var bodyText: LocalizedText?
    var table: TableBlock?
    var examples: [Example]?
    var tipText: LocalizedText?

    enum CodingKeys: String, CodingKey {
        case table, examples
        case titleText = "title", bodyText = "body", tipText = "tip"
    }

    var title: String { titleText.text }
    var body: String? { bodyText?.text }
    var tip: String? { tipText?.text }
}

nonisolated struct TableBlock: Codable, Sendable, Hashable {
    var columnTexts: [LocalizedText]?
    var rowTexts: [[LocalizedText]]
    /// Column drawn in the accent color, such as the endings of a conjugation table.
    var highlight: Int?

    enum CodingKeys: String, CodingKey {
        case highlight, columnTexts = "columns", rowTexts = "rows"
    }

    var columns: [String]? { columnTexts?.map(\.text) }
    var rows: [[String]] { rowTexts.map { $0.map(\.text) } }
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
        case let .trueFalse(e): e.answer ? String(localized: "True") : String(localized: "False")
        }
    }
}

/// Pick one option. `prompt` may contain `___` for a blank.
nonisolated struct Choice: Codable, Sendable, Hashable {
    var promptText: LocalizedText
    var translationText: LocalizedText?
    var optionTexts: [LocalizedText]
    var answer: Int
    var explanationText: LocalizedText?

    enum CodingKeys: String, CodingKey {
        case answer
        case promptText = "prompt", translationText = "translation", optionTexts = "options"
        case explanationText = "explanation"
    }

    var prompt: String { promptText.text }
    var translation: String? { translationText?.text }
    var options: [String] { optionTexts.map(\.text) }
    var explanation: String? { explanationText?.text }
}

/// Type the missing word. `text` marks the answer in brackets: "Nosotros [hablamos] español."
nonisolated struct Cloze: Codable, Sendable, Hashable {
    var text: String
    var alternatives: [String]?
    var hintText: LocalizedText?
    var translationText: LocalizedText?
    var explanationText: LocalizedText?

    enum CodingKeys: String, CodingKey {
        case text, alternatives
        case hintText = "hint", translationText = "translation", explanationText = "explanation"
    }

    var hint: String? { hintText?.text }
    var translation: String? { translationText?.text }
    var explanation: String? { explanationText?.text }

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
    var promptText: LocalizedText
    var answer: String
    var distractors: [String]?
    var explanationText: LocalizedText?

    enum CodingKeys: String, CodingKey {
        case answer, distractors
        case promptText = "prompt", explanationText = "explanation"
    }

    var prompt: String { promptText.text }
    var explanation: String? { explanationText?.text }

    var tokens: [String] { answer.split(separator: " ").map(String.init) }
}

/// Connect each item on the left with its partner on the right.
nonisolated struct Match: Codable, Sendable, Hashable {
    var promptText: LocalizedText?
    var pairTexts: [[LocalizedText]]
    var explanationText: LocalizedText?

    enum CodingKeys: String, CodingKey {
        case promptText = "prompt", pairTexts = "pairs", explanationText = "explanation"
    }

    var prompt: String? { promptText?.text }
    var pairs: [[String]] { pairTexts.map { $0.map(\.text) } }
    var explanation: String? { explanationText?.text }
}

nonisolated struct TrueFalse: Codable, Sendable, Hashable {
    var statementText: LocalizedText
    var answer: Bool
    var explanationText: LocalizedText?

    enum CodingKeys: String, CodingKey {
        case answer, statementText = "statement", explanationText = "explanation"
    }

    var statement: String { statementText.text }
    var explanation: String? { explanationText?.text }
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
    var summaryText: LocalizedText?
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

    enum CodingKeys: String, CodingKey {
        case format, id, language, kind, genre, title, level, minutes, published, source, media
        case segments, glossary, quiz, summaryText = "summary"
    }

    var summary: String? { summaryText?.text }

    var isAudio: Bool { kind == "audio" && media != nil }
    var questions: [Exercise] { quiz.compactMap(\.exercise) }

    static func == (a: UsageItem, b: UsageItem) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

nonisolated struct UsageSource: Codable, Sendable, Hashable {
    var nameText: LocalizedText
    var author: String?
    var year: Int?
    var url: String?
    var licenseText: LocalizedText?

    enum CodingKeys: String, CodingKey {
        case author, year, url, nameText = "name", licenseText = "license"
    }

    var name: String { nameText.text }
    var license: String? { licenseText?.text }
}

nonisolated struct Media: Codable, Sendable, Hashable {
    /// A file in the app bundle, or an https URL.
    var src: String
    /// Seconds.
    var duration: Double
}

nonisolated struct Segment: Codable, Sendable, Hashable {
    var text: String
    var translationText: LocalizedText?
    var speaker: String?
    /// Seconds into the clip, for transcripts.
    var start: Double?
    var end: Double?

    enum CodingKeys: String, CodingKey {
        case text, speaker, start, end, translationText = "translation"
    }

    var translation: String? { translationText?.text }
}

nonisolated struct GlossaryItem: Codable, Sendable, Hashable {
    var term: String
    var meaningText: LocalizedText

    enum CodingKeys: String, CodingKey {
        case term, meaningText = "meaning"
    }

    var meaning: String { meaningText.text }
}
