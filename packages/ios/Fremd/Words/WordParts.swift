//
//  WordParts.swift
//  Fremd
//
//  Small pieces for showing a word: its article, part of speech, status and detail sheet.
//

import SwiftUI
import SwiftData

// MARK: - Grammar of a headword

extension WordEntry {
    /// The definite article for a noun, by gender and first letters: el / la, le / la / l', il / lo / la / l'.
    func article(in language: Language) -> String? {
        guard primaryPOS == "noun" || pos.contains("noun"), let gender else { return nil }
        let w = word.lowercased()
        let first = w.first.map(String.init) ?? ""
        let vowels = "aeiouàáâäèéêëìíîïòóôöùúûüœ"
        let startsWithVowel = vowels.contains(first)

        switch language {
        case .es:
            // Feminine nouns with a stressed a- take el: el agua, el alma.
            let stressedA: Set = ["agua", "alma", "área", "arma", "hambre", "águila", "hacha", "aula", "ala", "alba",
                                  "ancla", "asma", "hada", "haba", "habla", "ave", "aura", "ama", "ansia", "acta", "alza", "aria"]
            switch gender {
            case "m": return "el"
            case "f": return stressedA.contains(w) ? "el" : "la"
            default: return "el/la"
            }
        case .fr:
            if startsWithVowel { return "l’" }
            switch gender {
            case "m": return "le"
            case "f": return "la"
            default: return "le/la"
            }
        case .it:
            switch gender {
            case "m":
                if startsWithVowel { return "l’" }
                let lo = ["gn", "ps", "pn", "x", "y", "z"].contains { w.hasPrefix($0) }
                    || (w.hasPrefix("s") && w.count > 1 && !vowels.contains(w[w.index(after: w.startIndex)]))
                return lo ? "lo" : "il"
            case "f": return startsWithVowel ? "l’" : "la"
            default: return "il/la"
            }
        }
    }

    /// "la casa", "l’homme", "ser"
    func headline(in language: Language) -> String {
        guard let article = article(in: language) else { return word }
        return article.hasSuffix("’") ? article + word : "\(article) \(word)"
    }

    var genderName: String? {
        switch gender {
        case "m": String(localized: "masculine")
        case "f": String(localized: "feminine")
        case "mf": String(localized: "masculine or feminine")
        default: nil
        }
    }

    var posName: String {
        pos.split(separator: "/").map { PartOfSpeech.name(String($0)) }.joined(separator: " · ")
    }
}

enum PartOfSpeech {
    static func name(_ code: String) -> String {
        switch code {
        case "noun": String(localized: "Noun")
        case "verb": String(localized: "Verb")
        case "adj": String(localized: "Adjective")
        case "adv": String(localized: "Adverb")
        case "pron": String(localized: "Pronoun")
        case "det": String(localized: "Determiner")
        case "art": String(localized: "Article")
        case "prep": String(localized: "Preposition")
        case "conj": String(localized: "Conjunction")
        case "num": String(localized: "Number")
        case "interj": String(localized: "Interjection")
        default: code.capitalized
        }
    }

    /// Plate colors by word class, like fit's muscle groups.
    static func color(_ code: String) -> Color {
        switch code {
        case "noun": Color(light: 0x2456C8, dark: 0x6D93F2)
        case "verb": Color(light: 0xD23A2E, dark: 0xF0604F)
        case "adj": Color(light: 0x23924F, dark: 0x4CC27F)
        case "adv": Color(light: 0xD99A00, dark: 0xF4B400)
        case "pron", "det", "art": Color(light: 0x6E4FE0, dark: 0x9F86F7)
        default: Color(light: 0x4F6E7D, dark: 0x8AAAB9)
        }
    }
}

// MARK: - Status

enum WordStatus {
    case new, learning, known, mastered

    init(_ card: WordCard?) {
        guard let card else { self = .new; return }
        if card.isMastered { self = .mastered }
        else if card.isKnown { self = .known }
        else if card.state == .new { self = .new }
        else { self = .learning }
    }

    var title: String {
        switch self {
        case .new: String(localized: "New")
        case .learning: String(localized: "Learning")
        case .known: String(localized: "Known")
        case .mastered: String(localized: "Mastered")
        }
    }

    var color: Color {
        switch self {
        case .new: Theme.inkFaint
        case .learning: Theme.caution
        case .known: Theme.words
        case .mastered: Theme.up
        }
    }
}

struct StatusPip: View {
    let status: WordStatus

    var body: some View {
        Circle()
            .fill(status == .new ? .clear : status.color)
            .overlay(Circle().strokeBorder(status.color, lineWidth: status == .new ? 1.5 : 0))
            .frame(width: 9, height: 9)
            .accessibilityLabel(status.title)
    }
}

// MARK: - Detail sheet

/// A word looked up from a list or a text: meaning, forms, example and status.
struct WordDetailSheet: View {
    let entry: WordEntry
    let language: Language
    /// The form tapped in a text, when it differs from the headword.
    var tappedForm: String? = nil

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var cards: [WordCard]

    init(entry: WordEntry, language: Language, tappedForm: String? = nil) {
        self.entry = entry
        self.language = language
        self.tappedForm = tappedForm
        let key = entry.id, code = language.rawValue
        _cards = Query(filter: #Predicate<WordCard> { $0.key == key && $0.language == code })
    }

    var body: some View {
        let card = cards.first
        let status = WordStatus(card)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Tag(text: entry.posName, color: PartOfSpeech.color(entry.primaryPOS))
                            Text("#\(entry.rank)")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(Theme.inkSoft)
                        }
                        if let tappedForm, ContentLibrary.normalize(tappedForm) != entry.word.lowercased() {
                            Text("“\(tappedForm)” is a form of")
                                .font(.subheadline)
                                .foregroundStyle(Theme.inkSoft)
                        }
                        Text(entry.headline(in: language))
                            .font(.stamp(.largeTitle))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(2)
                            .minimumScaleFactor(0.5)
                        if let ipa = entry.ipa {
                            Text(ipa)
                                .font(.subheadline)
                                .foregroundStyle(Theme.inkSoft)
                        }
                    }
                    Spacer()
                    Button {
                        Speaker.shared.say(entry.word, in: language)
                    } label: {
                        Image(systemName: "speaker.wave.2.fill")
                    }
                    .buttonStyle(RoundIconButtonStyle(size: 48))
                    .accessibilityLabel("Pronounce")
                }

                WordMeaning(entry: entry, language: language)

                HStack(spacing: 12) {
                    StatusPip(status: status)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(status.title)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Theme.ink)
                        Text(statusLine(card))
                            .font(.footnote)
                            .foregroundStyle(Theme.inkSoft)
                    }
                    Spacer()
                }
                .card(padding: 16, radius: 18)

                if card == nil {
                    Button {
                        addToReviews()
                    } label: {
                        Label("Add to my reviews", systemImage: "plus")
                    }
                    .buttonStyle(.plate)
                }
            }
            .padding(20)
        }
        .screenBackground()
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func statusLine(_ card: WordCard?) -> String {
        guard let card else { return String(localized: "Not in your reviews yet. It comes up in rank order, or add it now.") }
        if card.skipped { return String(localized: "Marked as known. It comes back in a few months to check.") }
        let due = card.due <= .now ? String(localized: "due now") : String(localized: "next review \(card.due.formatted(.relative(presentation: .named)))")
        return String(localized: "Seen \(card.reps) times") + ", " + due
    }

    /// Starts the word as a learning card that's due now, so it leads the next session.
    private func addToReviews() {
        let card = WordCard(language: language, entry: entry)
        card.state = .learning
        card.stability = 0.4
        card.difficulty = 5
        card.due = .now
        context.insert(card)
        try? context.save()
    }
}

/// Translation, other meanings, forms and an example.
struct WordMeaning: View {
    let entry: WordEntry
    let language: Language
    var onInk = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(entry.gloss ?? "–")
                .font(.title2.weight(.bold))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)

            if let senses = entry.senses, !senses.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(senses.prefix(3).enumerated()), id: \.offset) { _, sense in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Circle().fill(Theme.inkFaint).frame(width: 4, height: 4)
                            Text(sense)
                                .font(.subheadline)
                                .foregroundStyle(Theme.inkSoft)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }

            if !entry.forms.isEmpty || entry.genderName != nil {
                FlowLayout(spacing: 6, lineSpacing: 6) {
                    if let gender = entry.genderName {
                        Text(gender)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.ink)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(PartOfSpeech.color("noun").opacity(0.13), in: .capsule)
                    }
                    ForEach(entry.forms.prefix(6), id: \.self) { form in
                        Text(form)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(Theme.ink.opacity(0.8))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Theme.sunken, in: .capsule)
                    }
                }
            }

            if let example = entry.example {
                ExampleRow(example: example, language: language)
                    .background(Theme.sunken.opacity(0.6), in: .rect(cornerRadius: 14, style: .continuous))
            }
        }
    }
}
