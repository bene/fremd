//
//  ContentLibrary.swift
//  Fremd
//
//  Loads one language's content from the app bundle: the word deck, grammar sessions and
//  usage items. Files are found by name (`words-es.json`, `grammar-es-*.json`,
//  `usage-es-*.json`), so adding content means dropping in a file.
//

import Foundation
import Observation

@Observable
final class ContentLibrary {
    private(set) var language: Language
    private(set) var deck: [WordEntry] = []
    private(set) var grammar: [GrammarSession] = []
    private(set) var usage: [UsageItem] = []
    private(set) var credit: String = ""
    private(set) var isLoaded = false
    private(set) var problems: [String] = []

    /// Lower-cased form → index into `deck`, most frequent headword first.
    @ObservationIgnored private var formIndex: [String: Int] = [:]
    @ObservationIgnored private var keyIndex: [String: Int] = [:]
    @ObservationIgnored private var loadTask: Task<Void, Never>?

    /// Share of running text covered by the whole deck: the ceiling for coverage.
    private(set) var deckCoverage: Double = 0

    init(language: Language) {
        self.language = language
        load()
    }

    func switchTo(_ language: Language) {
        guard language != self.language else { return }
        self.language = language
        deck = []; grammar = []; usage = []; isLoaded = false
        load()
    }

    private func load() {
        loadTask?.cancel()
        let language = self.language
        loadTask = Task {
            let loaded = await Task.detached(priority: .userInitiated) { Loader.load(language) }.value
            guard !Task.isCancelled, language == self.language else { return }
            deck = loaded.deck?.words ?? []
            credit = loaded.deck?.credit ?? ""
            grammar = loaded.grammar
            usage = loaded.usage
            problems = loaded.problems
            formIndex = loaded.formIndex
            keyIndex = Dictionary(deck.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
            deckCoverage = deck.reduce(0) { $0 + $1.perMillion } / 1_000_000
            isLoaded = true
            for problem in problems { print("Content: \(problem)") }
        }
    }

    // MARK: Lookup

    func entry(key: String) -> WordEntry? {
        keyIndex[key].map { deck[$0] }
    }

    /// The headword a word in a text belongs to: "fue" → ser, "casas" → casa.
    func lookup(_ token: String) -> WordEntry? {
        let form = Self.normalize(token)
        guard !form.isEmpty else { return nil }
        if let index = formIndex[form] { return deck[index] }
        // Elided articles and pronouns: l'homme, dell'acqua, qu'il.
        if let apostrophe = form.firstIndex(where: { $0 == "'" || $0 == "’" }) {
            let rest = String(form[form.index(after: apostrophe)...])
            if let index = formIndex[rest] { return deck[index] }
        }
        return nil
    }

    func session(id: String) -> GrammarSession? { grammar.first { $0.id == id } }
    func item(id: String) -> UsageItem? { usage.first { $0.id == id } }

    nonisolated static func normalize(_ token: String) -> String {
        token.lowercased()
            .trimmingCharacters(in: .punctuationCharacters.union(.whitespaces).union(.symbols))
            .replacingOccurrences(of: "’", with: "'")
    }
}

// MARK: - Loading

private nonisolated enum Loader {
    struct Result: Sendable {
        var deck: WordDeck?
        var grammar: [GrammarSession] = []
        var usage: [UsageItem] = []
        var formIndex: [String: Int] = [:]
        var problems: [String] = []
    }

    static func load(_ language: Language) -> Result {
        var result = Result()
        let decoder = JSONDecoder()
        let bundle = Bundle.main
        let files = bundle.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? []

        if let url = bundle.url(forResource: "words-\(language.rawValue)", withExtension: "json") {
            do {
                let data = try Data(contentsOf: url)
                guard ContentFormat.isSupported(data, "fremd.words") else {
                    throw CocoaError(.fileReadCorruptFile, userInfo: [NSLocalizedDescriptionKey: "unsupported format"])
                }
                let deck = try decoder.decode(WordDeck.self, from: data)
                result.deck = deck
                result.formIndex = formIndex(deck.words)
            } catch {
                result.problems.append("words-\(language.rawValue).json: \(error)")
            }
        } else {
            result.problems.append("words-\(language.rawValue).json is missing")
        }

        for url in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            let name = url.deletingPathExtension().lastPathComponent
            do {
                // A file in a version this build doesn't know is skipped before decoding:
                // it was written for a newer app.
                if name.hasPrefix("grammar-\(language.rawValue)-") {
                    let data = try Data(contentsOf: url)
                    guard ContentFormat.isSupported(data, "fremd.grammar") else { continue }
                    result.grammar.append(try decoder.decode(GrammarSession.self, from: data))
                } else if name.hasPrefix("usage-\(language.rawValue)-") {
                    let data = try Data(contentsOf: url)
                    guard ContentFormat.isSupported(data, "fremd.usage") else { continue }
                    result.usage.append(try decoder.decode(UsageItem.self, from: data))
                }
            } catch {
                result.problems.append("\(url.lastPathComponent): \(error)")
            }
        }
        result.grammar.sort { ($0.order, $0.title) < ($1.order, $1.title) }
        result.usage.sort { (levelRank($0.level), $0.title) < (levelRank($1.level), $1.title) }
        return result
    }

    /// Each form points at the most frequent headword it belongs to.
    static func formIndex(_ words: [WordEntry]) -> [String: Int] {
        var index: [String: Int] = [:]
        for (i, entry) in words.enumerated() {
            for form in [entry.word] + entry.forms {
                let key = ContentLibrary.normalize(form)
                if index[key] == nil { index[key] = i }
            }
        }
        return index
    }
}

nonisolated func levelRank(_ level: String) -> Int {
    ["A1", "A2", "B1", "B2", "C1", "C2"].firstIndex(of: level.uppercased()) ?? 9
}
