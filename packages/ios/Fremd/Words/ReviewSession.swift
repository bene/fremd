//
//  ReviewSession.swift
//  Fremd
//
//  Flash cards: due reviews first, with new words mixed in by frequency rank. Missed
//  cards come back a few cards later until they stick.
//

import SwiftUI
import SwiftData

@Observable
final class ReviewQueue {
    struct Item: Identifiable {
        let id = UUID()
        let entry: WordEntry
    }

    let language: Language
    private(set) var items: [Item]
    private(set) var reviewed = 0
    private(set) var correct = 0
    private(set) var learnedKeys: Set<String> = []
    private(set) var knownKeys: Set<String> = []
    private(set) var dueCount: Int
    private(set) var newCount: Int

    @ObservationIgnored private var cards: [String: WordCard]
    @ObservationIgnored private let scheduler = FSRS()

    init(library: ContentLibrary, context: ModelContext, newBudget: Int, now: Date = .now) {
        language = library.language
        let code = language.rawValue
        let all = (try? context.fetch(FetchDescriptor<WordCard>(predicate: #Predicate { $0.language == code }))) ?? []
        cards = Dictionary(all.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })

        let endOfDay = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now)) ?? now
        let due = all.filter { $0.due < endOfDay }
            .sorted { $0.due < $1.due }
            .compactMap { library.entry(key: $0.key) }

        let introducedToday = all.filter { !$0.skipped && Calendar.current.isDate($0.introducedAt, inSameDayAs: now) }.count
        let budget = max(0, newBudget - introducedToday)
        let fresh = Array(library.deck.lazy.filter { [cards] in cards[$0.id] == nil }.prefix(budget))

        // One new word after every three reviews keeps both moving.
        var queue: [Item] = []
        var newIterator = fresh.makeIterator()
        for (index, entry) in due.enumerated() {
            queue.append(Item(entry: entry))
            if index % 3 == 2, let next = newIterator.next() { queue.append(Item(entry: next)) }
        }
        while let next = newIterator.next() { queue.append(Item(entry: next)) }
        #if DEBUG
        // `-card <word>` puts that word first, for screenshots.
        if let word = DebugLaunch.value("-card"), let entry = library.deck.first(where: { $0.word == word }) {
            queue.removeAll { $0.entry.id == entry.id }
            queue.insert(Item(entry: entry), at: 0)
        }
        #endif

        items = queue
        dueCount = due.count
        newCount = fresh.count
    }

    var current: Item? { items.first }
    var isEmpty: Bool { items.isEmpty }
    var accuracy: Double { reviewed == 0 ? 0 : Double(correct) / Double(reviewed) }

    func card(for entry: WordEntry) -> WordCard? { cards[entry.id] }
    func isNew(_ entry: WordEntry) -> Bool { (cards[entry.id]?.state ?? .new) == .new }

    func preview(for entry: WordEntry) -> [FSRS.Rating: FSRS.Next] {
        scheduler.preview(cards[entry.id]?.memory ?? FSRS.Memory())
    }

    func answer(_ rating: FSRS.Rating, context: ModelContext) {
        guard let item = items.first else { return }
        let entry = item.entry
        let card = cards[entry.id] ?? {
            let new = WordCard(language: language, entry: entry)
            context.insert(new)
            cards[entry.id] = new
            return new
        }()
        let wasNew = card.state == .new
        let (memory, next) = scheduler.schedule(card.memory, rating)
        card.memory = memory
        if wasNew { card.introducedAt = .now }
        context.insert(ReviewLog(language: language, key: entry.id, rating: rating, wasNew: wasNew))

        reviewed += 1
        if rating != .again { correct += 1 }
        if wasNew { learnedKeys.insert(entry.id) }

        items.removeFirst()
        if case let .inSession(after) = next {
            items.insert(Item(entry: entry), at: min(after, items.count))
        }
        try? context.save()
    }

    /// A new word the learner already knows: out to a long interval, and off today's new budget.
    func markKnown(context: ModelContext) {
        guard let item = items.first else { return }
        let card = WordCard(language: language, entry: item.entry)
        card.memory = scheduler.markKnown()
        card.skipped = true
        context.insert(card)
        cards[item.entry.id] = card
        knownKeys.insert(item.entry.id)
        items.removeFirst()
        try? context.save()
    }

    func addNew(_ count: Int, from library: ContentLibrary) {
        let fresh = library.deck.lazy.filter { [cards, items] entry in
            cards[entry.id] == nil && !items.contains { $0.entry.id == entry.id }
        }.prefix(count)
        items.append(contentsOf: fresh.map { Item(entry: $0) })
        newCount += fresh.count
    }
}

// MARK: - Session

struct ReviewSessionView: View {
    var extraNew: Int = 0

    @Environment(ContentLibrary.self) private var library
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.newPerDay) private var newPerDay = 10
    @AppStorage(SettingsKey.autoPlay) private var autoPlay = true

    @State private var clock: PracticeClock
    @State private var queue: ReviewQueue?
    @State private var revealed = DebugLaunch.flag("-reveal")
    @State private var answeredCount = 0

    init(extraNew: Int = 0) {
        self.extraNew = extraNew
        let language = Language(rawValue: UserDefaults.standard.string(forKey: SettingsKey.language) ?? "") ?? .es
        _clock = State(initialValue: PracticeClock(part: .words, language: language))
    }

    var body: some View {
        SessionScaffold(clock: clock, title: subtitle, onClose: { dismiss() }) {
            if let queue {
                if let item = queue.current {
                    cardStage(queue: queue, item: item)
                } else {
                    ReviewSummary(queue: queue, clock: clock, onMore: {
                        withAnimation(.snappy) { queue.addNew(10, from: library) }
                    }, onDone: { dismiss() })
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            } else {
                ProgressView().frame(maxHeight: .infinity)
            }
        }
        .task(id: library.isLoaded) {
            guard library.isLoaded, queue == nil else { return }
            queue = ReviewQueue(library: library, context: context, newBudget: newPerDay + extraNew)
            speakCurrent()
        }
        .animation(.snappy, value: queue?.isEmpty)
    }

    private var subtitle: String? {
        guard let queue, !queue.isEmpty else { return nil }
        return String(localized: "\(queue.items.count) to go")
    }

    @ViewBuilder
    private func cardStage(queue: ReviewQueue, item: ReviewQueue.Item) -> some View {
        let isNew = queue.isNew(item.entry)
        VStack(spacing: 0) {
            ScrollView {
                FlashCard(entry: item.entry, language: library.language, isNew: isNew, revealed: revealed)
                    .onTapGesture { reveal() }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .id(item.id)
            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                    removal: .move(edge: .leading).combined(with: .opacity)))

            VStack(spacing: 10) {
                if revealed {
                    RatingBar(preview: queue.preview(for: item.entry)) { rating in
                        answer(rating, queue: queue)
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                } else {
                    if isNew {
                        Button("I already know this word") {
                            withAnimation(.spring(duration: 0.4, bounce: 0.15)) {
                                queue.markKnown(context: context)
                                revealed = false
                            }
                            speakCurrent()
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.tint)
                        .padding(.vertical, 4)
                    }
                    Button("Show answer") { reveal() }
                        .buttonStyle(.plate)
                        .keyboardShortcut(.space, modifiers: [])
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .animation(.spring(duration: 0.4, bounce: 0.15), value: item.id)
        .animation(.spring(duration: 0.35, bounce: 0.2), value: revealed)
        .sensoryFeedback(.impact(weight: .light), trigger: answeredCount)
    }

    private func reveal() {
        guard !revealed else { return }
        withAnimation(.spring(duration: 0.35, bounce: 0.2)) { revealed = true }
    }

    private func answer(_ rating: FSRS.Rating, queue: ReviewQueue) {
        withAnimation(.spring(duration: 0.4, bounce: 0.15)) {
            queue.answer(rating, context: context)
            revealed = false
        }
        answeredCount += 1
        speakCurrent()
    }

    private func speakCurrent() {
        guard autoPlay, let entry = queue?.current?.entry else { return }
        Speaker.shared.say(entry.word, in: library.language)
    }
}

// MARK: - Card

struct FlashCard: View {
    let entry: WordEntry
    let language: Language
    let isNew: Bool
    let revealed: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Tag(text: entry.posName, color: PartOfSpeech.color(entry.primaryPOS))
                if isNew {
                    Text("NEW")
                        .font(.stamp(.caption2, .heavy))
                        .foregroundStyle(Theme.onYellow)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Theme.plateYellow, in: .capsule)
                }
                Spacer()
                Text("#\(entry.rank)")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(Theme.inkFaint)
                    .accessibilityLabel("Rank \(entry.rank)")
            }

            VStack(spacing: 10) {
                Text(entry.headline(in: language))
                    .font(.stamp(size: 44))
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.45)
                if revealed, let ipa = entry.ipa {
                    Text(ipa)
                        .font(.callout)
                        .foregroundStyle(Theme.inkSoft)
                        .transition(.opacity)
                }
                Button {
                    Speaker.shared.say(entry.word, in: language)
                } label: {
                    Image(systemName: "speaker.wave.2.fill")
                }
                .buttonStyle(RoundIconButtonStyle(size: 44))
                .accessibilityLabel("Pronounce \(entry.word)")
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, revealed ? 24 : 92)

            if revealed {
                Divider().overlay(Theme.line)
                    .padding(.bottom, 18)
                WordMeaning(entry: entry, language: language)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                Text("Say it out loud, then tap to check")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkFaint)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(20)
        .padding(.top, 4)
        .background(Theme.surface)
        .overlay(alignment: .top) {
            // A plate edge in the word's class color.
            Rectangle()
                .fill(PartOfSpeech.color(entry.primaryPOS))
                .frame(height: 6)
        }
        .clipShape(.rect(cornerRadius: 28, style: .continuous))
        .shadow(color: Theme.ink.opacity(0.06), radius: 18, y: 8)
        .contentShape(.rect)
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Rating

struct RatingBar: View {
    let preview: [FSRS.Rating: FSRS.Next]
    let onRate: (FSRS.Rating) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ForEach(FSRS.Rating.allCases) { rating in
                Button {
                    onRate(rating)
                } label: {
                    VStack(spacing: 2) {
                        Text(rating.title)
                            .font(.subheadline.weight(.heavy))
                        Text(preview[rating]?.label ?? "")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .opacity(0.7)
                    }
                    .foregroundStyle(foreground(rating))
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .background(background(rating), in: .rect(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(rating == .good ? .clear : Theme.line, lineWidth: 1))
                    .contentShape(.rect)
                }
                .buttonStyle(PressableStyle())
                .keyboardShortcut(KeyEquivalent(Character("\(rating.rawValue)")), modifiers: [])
                .accessibilityHint(hint(rating))
            }
        }
    }

    private func foreground(_ rating: FSRS.Rating) -> Color {
        switch rating {
        case .again: Theme.down
        case .hard: Theme.caution
        case .good: Theme.onYellow
        case .easy: Theme.tint
        }
    }

    private func background(_ rating: FSRS.Rating) -> Color {
        rating == .good ? Theme.plateYellow : Theme.surface
    }

    private func hint(_ rating: FSRS.Rating) -> String {
        switch preview[rating] {
        case .inSession?: String(localized: "Shows the card again in a moment")
        case let .days(d)?: String(localized: "Next review in \(d) days")
        case nil: ""
        }
    }
}

// MARK: - Summary

private struct ReviewSummary: View {
    let queue: ReviewQueue
    let clock: PracticeClock
    let onMore: () -> Void
    let onDone: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    PlateStripe(colors: [Theme.words, Theme.words.opacity(0.6), Theme.words.opacity(0.3)], height: 10)
                        .frame(width: 110)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(queue.reviewed == 0 && queue.knownKeys.isEmpty ? "All caught up" : "Cards done")
                            .font(.stamp(.largeTitle))
                            .foregroundStyle(Theme.ink)
                        Text(queue.reviewed == 0 && queue.knownKeys.isEmpty
                             ? "Nothing is due and today's new words are in. Learn a few more, or come back tomorrow."
                             : "Nothing else is due right now. Missed words come back sooner, until they stick.")
                            .foregroundStyle(Theme.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if queue.reviewed > 0 || !queue.knownKeys.isEmpty {
                        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 18) {
                            GridRow {
                                stat("\(queue.reviewed)", String(localized: "Answers"))
                                stat(Fmt.percent(queue.accuracy), String(localized: "Recalled"))
                            }
                            GridRow {
                                stat("\(queue.learnedKeys.count)", String(localized: "New words"))
                                stat("\(queue.knownKeys.count)", String(localized: "Already known"))
                            }
                        }
                        .card()
                    }

                    if !clock.isGoalMet {
                        HStack(spacing: 12) {
                            GoalRing(fraction: clock.fraction, color: Theme.words, lineWidth: 4)
                                .frame(width: 30, height: 30)
                            Text("\(Fmt.minutes(clock.goalSeconds - clock.todaySeconds)) left on today's Words goal")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.ink)
                        }
                        .card(padding: 14, radius: 18)
                    }
                }
                .padding(20)
                .frame(maxWidth: 560, alignment: .leading)
                .frame(maxWidth: .infinity)
            }

            VStack(spacing: 10) {
                if clock.isGoalMet {
                    Button("Finish", action: onDone).buttonStyle(.plate)
                    Button("Learn 10 more words", action: onMore).buttonStyle(.slab)
                } else {
                    Button("Learn 10 more words", action: onMore).buttonStyle(.plate)
                    Button("Finish for now", action: onDone).buttonStyle(.slab)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: 560)
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.stamp(.title2, .heavy))
                .foregroundStyle(Theme.ink)
                .monospacedDigit()
            Text(label)
                .font(.footnote)
                .foregroundStyle(Theme.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
