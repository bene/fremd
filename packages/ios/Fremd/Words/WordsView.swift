//
//  WordsView.swift
//  Fremd
//
//  The Words tab: how much everyday language the learner covers, what's due, and every
//  word of the deck.
//

import SwiftUI
import SwiftData
import Charts

struct WordsView: View {
    @Environment(ContentLibrary.self) private var library

    var body: some View {
        NavigationStack {
            WordsContent(language: library.language)
                .navigationDestination(for: WordFilter.self) { filter in
                    WordListView(language: library.language, initialFilter: filter)
                }
        }
    }
}

/// What the deck looks like right now, from the cards and the deck.
struct DeckStats {
    var known = 0
    var mastered = 0
    var learning = 0
    var due = 0
    var newToday = 0
    var newAvailable = 0
    /// Words in the deck.
    var total = 0
    /// Share of running text made up of known words.
    var coverage = 0.0
    var ceiling = 0.0
    /// Per thousand words of the frequency list: known and learning.
    var bands: [(known: Int, learning: Int, size: Int)] = []
    /// Cards due on each of the next seven days, today first.
    var forecast: [Int] = []

    init(cards: [WordCard], library: ContentLibrary, newPerDay: Int, now: Date = .now) {
        let cal = Calendar.current
        let start = cal.startOfDay(for: now)
        let endOfDay = cal.date(byAdding: .day, value: 1, to: start) ?? now
        var byKey: [String: WordCard] = [:]
        for card in cards { byKey[card.key] = card }

        var perMillion = 0.0
        for card in cards {
            if card.isKnown {
                known += 1
                if card.isMastered { mastered += 1 }
                perMillion += library.entry(key: card.key)?.perMillion ?? 0
            } else if card.state != .new {
                learning += 1
            }
            if card.due < endOfDay { due += 1 }
            if !card.skipped && cal.isDate(card.introducedAt, inSameDayAs: now) { newToday += 1 }
        }
        coverage = perMillion / 1_000_000
        ceiling = library.deckCoverage
        total = library.deck.count
        newAvailable = min(max(0, newPerDay - newToday), max(0, library.deck.count - cards.count))

        let bandSize = 1000
        let bandCount = max(1, (library.deck.count + bandSize - 1) / bandSize)
        bands = (0..<bandCount).map { band in
            let slice = library.deck[(band * bandSize)..<min((band + 1) * bandSize, library.deck.count)]
            var k = 0, l = 0
            for entry in slice {
                guard let card = byKey[entry.id] else { continue }
                if card.isKnown { k += 1 } else if card.state != .new { l += 1 }
            }
            return (k, l, slice.count)
        }

        forecast = (0..<7).map { offset in
            let dayStart = cal.date(byAdding: .day, value: offset, to: start) ?? start
            let dayEnd = cal.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart
            return cards.filter { card in
                offset == 0 ? card.due < dayEnd : (card.due >= dayStart && card.due < dayEnd)
            }.count
        }
    }

    var sessionSize: Int { due + newAvailable }
}

enum WordFilter: String, CaseIterable, Hashable {
    case all, learning, known, new

    var title: String {
        switch self {
        case .all: String(localized: "All")
        case .learning: String(localized: "Learning")
        case .known: String(localized: "Known")
        case .new: String(localized: "New")
        }
    }
}

private struct WordsContent: View {
    let language: Language

    @Environment(ContentLibrary.self) private var library
    @AppStorage(SettingsKey.newPerDay) private var newPerDay = 10
    @Query private var cards: [WordCard]
    @State private var session: SessionRoute?

    init(language: Language) {
        self.language = language
        let code = language.rawValue
        _cards = Query(filter: #Predicate<WordCard> { $0.language == code })
    }

    var body: some View {
        let stats = DeckStats(cards: cards, library: library, newPerDay: newPerDay)
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                ScreenHeader(title: String(localized: "Words"), subtitle: String(localized: "The \(Fmt.number(library.deck.count)) most common \(language.name) words"))

                CoverageCard(stats: stats, language: language)

                Button {
                    session = .words(extraNew: stats.sessionSize == 0 ? 10 : 0)
                } label: {
                    if stats.sessionSize == 0 {
                        Label("Learn 10 more words", systemImage: "plus")
                    } else {
                        Label(startTitle(stats), systemImage: "rectangle.on.rectangle.angled")
                    }
                }
                .buttonStyle(.plate)

                BandsCard(stats: stats)

                if stats.known + stats.learning > 0 {
                    ForecastCard(forecast: stats.forecast)
                }

                VStack(alignment: .leading, spacing: 12) {
                    SectionTitle(title: String(localized: "Browse"))
                    VStack(spacing: 0) {
                        ForEach(Array(WordFilter.allCases.enumerated()), id: \.element) { index, filter in
                            NavigationLink(value: filter) {
                                HStack {
                                    Text(filter == .all ? String(localized: "All words") : filter.title)
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(Theme.ink)
                                    Spacer()
                                    Text(count(filter, stats))
                                        .font(.subheadline.monospacedDigit())
                                        .foregroundStyle(Theme.inkSoft)
                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(Theme.inkFaint)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 14)
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            if index < WordFilter.allCases.count - 1 {
                                Divider().overlay(Theme.line).padding(.leading, 16)
                            }
                        }
                    }
                    .background(Theme.surface, in: .rect(cornerRadius: 20, style: .continuous))
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .screenBackground()
        .sessionCover(item: $session) { SessionHost(route: $0) }
    }

    private func startTitle(_ stats: DeckStats) -> String {
        switch (stats.due, stats.newAvailable) {
        case (0, let n): String(localized: "Learn \(n) new words")
        case (let d, 0): String(localized: "Review \(d) cards")
        case (let d, let n): String(localized: "Review \(d) · \(n) new")
        }
    }

    private func count(_ filter: WordFilter, _ stats: DeckStats) -> String {
        switch filter {
        case .all: Fmt.number(library.deck.count)
        case .learning: Fmt.number(stats.learning)
        case .known: Fmt.number(stats.known)
        case .new: Fmt.number(max(0, library.deck.count - cards.count))
        }
    }
}

/// The headline: what share of everyday text the known words cover.
private struct CoverageCard: View {
    let stats: DeckStats
    let language: Language

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(Fmt.percent(stats.coverage))
                    .font(.stamp(size: 52))
                    .foregroundStyle(Theme.onInk)
                    .contentTransition(.numericText())
                    .fixedSize()
                Text("of everyday \(language.name)")
                    .font(.headline)
                    .foregroundStyle(Theme.onInk.opacity(0.75))
            }
            Text(stats.known == 0
                 ? "As you learn words, this shows how much of a typical text or conversation you can recognize."
                 : "The words you know make up this share of what you read and hear. The \(Fmt.number(stats.total)) words together cover \(Fmt.percent(stats.ceiling)).")
                .font(.subheadline)
                .foregroundStyle(Theme.onInk.opacity(0.65))
                .fixedSize(horizontal: false, vertical: true)

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.onInk.opacity(0.14))
                    Capsule().fill(Theme.words)
                        .frame(width: max(10, proxy.size.width * stats.coverage))
                    // The ceiling: everything the deck can teach.
                    Rectangle().fill(Theme.onInk.opacity(0.5))
                        .frame(width: 2, height: 16)
                        .offset(x: proxy.size.width * stats.ceiling - 1)
                }
            }
            .frame(height: 10)

            HStack(spacing: 0) {
                stat(stats.known, "known", Theme.words)
                stat(stats.mastered, "mastered", Theme.up)
                stat(stats.learning, "learning", Theme.plateYellow)
            }
        }
        .padding(20)
        .environment(\.colorScheme, .dark)
        .background(Theme.inkCard, in: .rect(cornerRadius: 26, style: .continuous))
    }

    private func stat(_ value: Int, _ label: LocalizedStringKey, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(Fmt.number(value))
                .font(.stamp(.title3, .heavy))
                .foregroundStyle(Theme.onInk)
                .monospacedDigit()
            HStack(spacing: 5) {
                Circle().fill(color).frame(width: 6, height: 6)
                Text(label)
            }
            .font(.caption)
            .foregroundStyle(Theme.onInk.opacity(0.6))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct BandsCard: View {
    let stats: DeckStats

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("By frequency")
                    .font(.stamp(.title3, .heavy))
                    .foregroundStyle(Theme.ink)
                Text("Each band of a thousand words is rarer than the one before")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
            }
            ForEach(Array(stats.bands.enumerated()), id: \.offset) { index, band in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("\(Fmt.number(index * 1000 + 1))–\(Fmt.number(index * 1000 + band.size))")
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(Theme.ink)
                        Spacer()
                        Text("\(band.known) known")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(Theme.inkSoft)
                    }
                    TrackBar(fraction: Double(band.known) / Double(max(band.size, 1)), color: Theme.words,
                             secondary: Double(band.learning) / Double(max(band.size, 1)), height: 8)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Words \(index * 1000 + 1) to \(index * 1000 + band.size)")
                .accessibilityValue("\(band.known) known, \(band.learning) learning")
            }
            HStack(spacing: 14) {
                legend(Theme.words, String(localized: "Known"))
                legend(Theme.words.opacity(0.35), String(localized: "Learning"))
            }
            .font(.caption)
            .foregroundStyle(Theme.inkSoft)
        }
        .card(padding: 16)
    }

    private func legend(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 12, height: 8)
            Text(text)
        }
    }
}

private struct ForecastCard: View {
    let forecast: [Int]

    var body: some View {
        let cal = Calendar.current
        let start = cal.startOfDay(for: .now)
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Coming up")
                    .font(.stamp(.title3, .heavy))
                    .foregroundStyle(Theme.ink)
                Text("\(forecast.reduce(0, +)) reviews in the next seven days")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
            }
            Chart {
                ForEach(Array(forecast.enumerated()), id: \.offset) { offset, count in
                    let day = cal.date(byAdding: .day, value: offset, to: start) ?? start
                    BarMark(x: .value("Day", day, unit: .day), y: .value("Cards", count))
                        .foregroundStyle(offset == 0 ? Theme.plateYellow : Theme.ink.opacity(0.8))
                        .cornerRadius(3)
                        .annotation(position: .top, spacing: 3) {
                            if count > 0 {
                                Text("\(count)")
                                    .font(.caption2.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(Theme.inkSoft)
                            }
                        }
                }
            }
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { value in
                    AxisValueLabel(format: .dateTime.weekday(.narrow), centered: true)
                        .foregroundStyle(Theme.inkSoft)
                }
            }
            .frame(height: 110)
        }
        .card(padding: 16)
    }
}

// MARK: - List

struct WordListView: View {
    let language: Language

    @Environment(ContentLibrary.self) private var library
    @Query private var cards: [WordCard]
    @State private var filter: WordFilter
    @State private var search = ""
    @State private var selected: WordEntry?

    init(language: Language, initialFilter: WordFilter) {
        self.language = language
        _filter = State(initialValue: initialFilter)
        let code = language.rawValue
        _cards = Query(filter: #Predicate<WordCard> { $0.language == code })
    }

    var body: some View {
        let byKey = Dictionary(cards.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        let folded = query.folding(options: .diacriticInsensitive, locale: nil)
        let entries = library.deck.filter { entry in
            let status = WordStatus(byKey[entry.id])
            switch filter {
            case .all: break
            case .learning: if status != .learning { return false }
            case .known: if status != .known && status != .mastered { return false }
            case .new: if byKey[entry.id] != nil { return false }
            }
            guard !query.isEmpty else { return true }
            return entry.word.folding(options: .diacriticInsensitive, locale: nil).hasPrefix(folded)
                || entry.forms.contains { $0.lowercased().hasPrefix(query) }
                || (entry.gloss?.lowercased().contains(query) ?? false)
        }

        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: []) {
                PillPicker(selection: $filter, options: WordFilter.allCases) { $0.title }
                    .padding(.bottom, 14)
                Text("\(Fmt.number(entries.count)) words")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                    .padding(.bottom, 8)
                ForEach(entries) { entry in
                    Button {
                        selected = entry
                    } label: {
                        WordRow(entry: entry, language: language, status: WordStatus(byKey[entry.id]))
                    }
                    .buttonStyle(.plain)
                    Divider().overlay(Theme.line).padding(.leading, 56)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .screenBackground()
        .navigationTitle(filter == .all ? String(localized: "All words") : filter.title)
        .inlineNavigationTitle()
        .searchable(text: $search, prompt: "Word or meaning")
        .sheet(item: $selected) { entry in
            WordDetailSheet(entry: entry, language: language)
        }
        .hideTabBar()
    }
}

private struct WordRow: View {
    let entry: WordEntry
    let language: Language
    let status: WordStatus

    var body: some View {
        HStack(spacing: 12) {
            Text("\(entry.rank)")
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(Theme.inkFaint)
                .frame(width: 36, alignment: .trailing)
            StatusPip(status: status)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.headline(in: language))
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                Text(entry.gloss ?? "")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Capsule()
                .fill(PartOfSpeech.color(entry.primaryPOS))
                .frame(width: 4, height: 16)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 10)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityValue(status.title)
    }
}
