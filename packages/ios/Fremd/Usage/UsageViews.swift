//
//  UsageViews.swift
//  Fremd
//
//  The Usage tab: texts and audio clips, each followed by a short quiz.
//

import SwiftUI
import SwiftData

struct UsageView: View {
    enum Filter: String, CaseIterable { case all, read, listen }

    @Environment(ContentLibrary.self) private var library
    @Query(sort: \UsageRecord.completedAt, order: .reverse) private var records: [UsageRecord]
    @State private var filter: Filter = .all
    @State private var session: SessionRoute?

    var body: some View {
        NavigationStack {
            let done = UsageResults(records: records, language: library.language)
            let items = library.usage.filter { item in
                switch filter {
                case .all: true
                case .read: !item.isAudio
                case .listen: item.isAudio
                }
            }
            let next = library.usage.first { done.best[$0.id] == nil }

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    ScreenHeader(title: String(localized: "Usage"), subtitle: String(localized: "Real language: read or listen, then a short quiz"))

                    if let next {
                        FeaturedUsageCard(item: next) { session = .usage(next) }
                    }

                    PillPicker(selection: $filter, options: Filter.allCases) {
                        switch $0 {
                        case .all: String(localized: "All")
                        case .read: String(localized: "Read")
                        case .listen: String(localized: "Listen")
                        }
                    }

                    VStack(spacing: 12) {
                        ForEach(items) { item in
                            Button {
                                session = .usage(item)
                            } label: {
                                UsageRow(item: item, best: done.best[item.id])
                            }
                            .buttonStyle(PressableStyle())
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
            .screenBackground()
            .sessionCover(item: $session) { SessionHost(route: $0) }
        }
    }
}

struct UsageResults {
    var best: [String: Double] = [:]

    init(records: [UsageRecord], language: Language) {
        for record in records where record.language == language.rawValue {
            best[record.itemID] = max(best[record.itemID] ?? 0, record.score)
        }
    }
}

extension UsageItem {
    var genreName: String {
        switch genre {
        case "news": String(localized: "News")
        case "book": String(localized: "Book")
        case "radio": String(localized: "Radio")
        case "podcast": String(localized: "Podcast")
        case "dialogue": String(localized: "Conversation")
        default: genre.capitalized
        }
    }

    var genreSymbol: String {
        switch genre {
        case "news": "newspaper"
        case "book": "book.closed"
        case "radio": "radio"
        case "podcast": "mic"
        case "dialogue": "bubble.left.and.bubble.right"
        default: isAudio ? "waveform" : "doc.text"
        }
    }

    var lengthLabel: String {
        if let media, isAudio { return Fmt.clock(media.duration) }
        return String(localized: "\(minutes) min read")
    }

    var sourceLine: String {
        var parts: [String] = []
        if let author = source.author { parts.append(author) }
        parts.append(source.name)
        if let year = source.year { parts.append(String(year)) }
        return parts.joined(separator: ", ")
    }
}

private struct FeaturedUsageCard: View {
    let item: UsageItem
    let onStart: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                Circle().fill(Theme.usage).frame(width: 8, height: 8)
                Text("Up next · \(item.genreName)")
                Spacer()
                LevelChip(level: item.level, onInk: true)
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.onInk.opacity(0.7))

            Text(item.title)
                .font(.stamp(.title, .black))
                .foregroundStyle(Theme.onInk)
                .fixedSize(horizontal: false, vertical: true)
            if let summary = item.summary {
                Text(summary)
                    .font(.subheadline)
                    .foregroundStyle(Theme.onInk.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if item.isAudio {
                Waveform(seed: item.id.hashValue, progress: 0, color: Theme.usage, base: Theme.onInk.opacity(0.25))
                    .frame(height: 34)
            }
            HStack(spacing: 18) {
                Label(item.lengthLabel, systemImage: item.isAudio ? "headphones" : "clock")
                Label("\(item.questions.count) questions", systemImage: "checklist")
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.onInk.opacity(0.6))

            Button(item.isAudio ? "Listen" : "Read", action: onStart)
                .buttonStyle(.plate)
                .padding(.top, 4)
        }
        .padding(20)
        .environment(\.colorScheme, .dark)
        .background(Theme.inkCard, in: .rect(cornerRadius: 26, style: .continuous))
    }
}

private struct UsageRow: View {
    let item: UsageItem
    let best: Double?

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: item.genreSymbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.usage)
                .frame(width: 42, height: 42)
                .background(Theme.usage.opacity(0.13), in: .rect(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(item.genreName.uppercased())
                        .font(.caption2.weight(.heavy))
                        .tracking(0.6)
                        .foregroundStyle(Theme.inkSoft)
                    LevelChip(level: item.level)
                }
                Text(item.title)
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.leading)
                if let summary = item.summary {
                    Text(summary)
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSoft)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                HStack(spacing: 12) {
                    Label(item.lengthLabel, systemImage: item.isAudio ? "headphones" : "clock")
                    if let best {
                        Label("Quiz \(Fmt.percent(best))", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(Theme.up)
                    }
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.inkSoft)
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: .rect(cornerRadius: 20, style: .continuous))
    }
}

/// Decorative bars for an audio clip, steady for a given seed.
struct Waveform: View {
    let seed: Int
    let progress: Double
    var color: Color = Theme.usage
    var base: Color = Theme.ink.opacity(0.15)

    var body: some View {
        GeometryReader { proxy in
            let count = max(12, Int(proxy.size.width / 6))
            HStack(alignment: .center, spacing: 2) {
                ForEach(0..<count, id: \.self) { index in
                    let height = Self.height(index, seed: seed)
                    Capsule()
                        .fill(Double(index) / Double(count) < progress ? color : base)
                        .frame(height: max(3, proxy.size.height * height))
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }

    private static func height(_ index: Int, seed: Int) -> Double {
        var x = UInt64(bitPattern: Int64(seed)) &+ UInt64(index) &* 0x9E3779B97F4A7C15
        x = (x ^ (x >> 30)) &* 0xBF58476D1CE4E5B9
        x = (x ^ (x >> 27)) &* 0x94D049BB133111EB
        x ^= x >> 31
        let noise = Double(x % 1000) / 1000
        let envelope = 0.55 + 0.45 * sin(Double(index) * 0.35)
        return 0.18 + 0.82 * noise * envelope
    }
}

// MARK: - Session

struct UsageSessionView: View {
    let item: UsageItem

    enum Phase { case consume, quiz, done }

    @Environment(ContentLibrary.self) private var library
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var clock: PracticeClock
    @State private var phase: Phase = .consume
    @State private var flow: StepFlow
    @State private var player = ClipPlayer()

    init(item: UsageItem) {
        self.item = item
        _clock = State(initialValue: PracticeClock(part: .usage, language: item.language))
        _flow = State(initialValue: StepFlow(steps: item.quiz))
    }

    var body: some View {
        SessionScaffold(clock: clock, progress: phase == .quiz ? flow.progress : nil,
                        title: phase == .consume ? item.genreName : (phase == .done ? item.title : nil),
                        onClose: close) {
            switch phase {
            case .consume:
                VStack(spacing: 0) {
                    if item.isAudio {
                        ListenView(item: item, player: player)
                    } else {
                        ReadView(item: item)
                    }
                    // Yellow marks the one thing to do next: for a clip that is
                    // the play button until it has been heard once.
                    Group {
                        if item.isAudio && player.finishedCount == 0 {
                            quizButton.buttonStyle(.slab)
                        } else {
                            quizButton.buttonStyle(.plate)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .frame(maxWidth: 640)
                    .animation(.snappy, value: player.finishedCount)
                }
                .transition(.opacity)
            case .quiz:
                StepFlowView(flow: flow, language: item.language, accent: Theme.usage) {
                    context.insert(UsageRecord(language: item.language, itemID: item.id, score: flow.score))
                    try? context.save()
                    withAnimation(.snappy) { phase = .done }
                }
                .transition(.move(edge: .trailing).combined(with: .opacity))
            case .done:
                ResultView(
                    title: String(localized: "Quiz done"),
                    subtitle: item.title,
                    score: flow.score,
                    detail: String(localized: "\(flow.correctCount) of \(flow.exerciseCount) right on the first try"),
                    accent: Theme.usage,
                    clock: clock,
                    again: item.isAudio ? String(localized: "Listen again") : String(localized: "Read again"),
                    onAgain: {
                        flow = StepFlow(steps: item.quiz)
                        withAnimation(.snappy) { phase = .consume }
                    },
                    onDone: close
                )
                .transition(.opacity)
            }
        }
    }

    private var quizButton: some View {
        Button {
            player.pause()
            withAnimation(.snappy) { phase = flow.isFinished ? .done : .quiz }
        } label: {
            Label("Take the quiz", systemImage: "checklist")
        }
    }

    private func close() {
        player.stop()
        dismiss()
    }
}

// MARK: - Reading

/// A word tapped in a text, for the lookup sheet.
struct Lookup: Identifiable {
    let id = UUID()
    let entry: WordEntry
    let form: String
}

private struct ReadView: View {
    let item: UsageItem

    @Environment(ContentLibrary.self) private var library
    @State private var showTranslation = false
    @State private var lookup: Lookup?
    @State private var missed: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                UsageHeader(item: item)

                Label("Tap any word to look it up", systemImage: "hand.tap")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.inkSoft)

                VStack(alignment: .leading, spacing: 18) {
                    ForEach(Array(item.segments.enumerated()), id: \.offset) { _, segment in
                        VStack(alignment: .leading, spacing: 6) {
                            if let speaker = segment.speaker {
                                Text(speaker.uppercased())
                                    .font(.caption2.weight(.heavy))
                                    .tracking(0.6)
                                    .foregroundStyle(Theme.usage)
                            }
                            TappableText(text: segment.text, onTap: tap)
                                .font(.system(.title3, design: .serif))
                                .lineSpacing(6)
                                .foregroundStyle(Theme.ink)
                            if showTranslation, let translation = segment.translation {
                                Text(translation)
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.inkSoft)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .transition(.opacity.combined(with: .move(edge: .top)))
                            }
                        }
                    }
                }

                TranslationToggle(isOn: $showTranslation)

                if let glossary = item.glossary, !glossary.isEmpty {
                    GlossaryCard(items: glossary, language: item.language)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .sheet(item: $lookup) { lookup in
            WordDetailSheet(entry: lookup.entry, language: item.language, tappedForm: lookup.form)
        }
        .overlay(alignment: .bottom) { MissedToast(word: $missed) }
        .task { await applyDebugLaunch() }
    }

    private func tap(_ word: String) {
        if let entry = library.lookup(word) {
            lookup = Lookup(entry: entry, form: word)
        } else {
            withAnimation(.snappy) { missed = word }
        }
    }

    /// `-lookup <word>` opens the lookup sheet for a word, as if it had been tapped.
    private func applyDebugLaunch() async {
        #if DEBUG
        guard let word = DebugLaunch.value("-lookup") else { return }
        try? await Task.sleep(for: .milliseconds(800)) // let the session cover settle first
        tap(word)
        #endif
    }
}

struct UsageHeader: View {
    let item: UsageItem

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Tag(text: item.genreName, color: Theme.usage)
                LevelChip(level: item.level)
                if let published = item.published, let date = Day.date(published) {
                    Text(date.formatted(date: .abbreviated, time: .omitted))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.inkSoft)
                }
            }
            Text(item.title)
                .font(.stamp(.title, .black))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text([item.sourceLine, item.source.license].compactMap(\.self).joined(separator: " · "))
                .font(.footnote)
                .foregroundStyle(Theme.inkSoft)
        }
        .padding(.top, 4)
    }
}

/// Text whose words are links: tapping one hands it to `onTap`.
struct TappableText: View {
    let text: String
    let onTap: (String) -> Void

    var body: some View {
        Text(Self.linked(text))
            .tint(Theme.ink)
            .environment(\.openURL, OpenURLAction { url in
                if let word = url.host(percentEncoded: false) ?? url.pathComponents.last {
                    onTap(word.removingPercentEncoding ?? word)
                }
                return .handled
            })
            .fixedSize(horizontal: false, vertical: true)
    }

    private static let wordPattern = /[\p{L}][\p{L}\p{M}'’\-]*/

    static func linked(_ text: String) -> AttributedString {
        var result = AttributedString()
        var cursor = text.startIndex
        for match in text.matches(of: wordPattern) {
            if cursor < match.range.lowerBound {
                result += AttributedString(String(text[cursor..<match.range.lowerBound]))
            }
            let word = String(text[match.range])
            var piece = AttributedString(word)
            var components = URLComponents()
            components.scheme = "fremd-word"
            components.host = word
            piece.link = components.url
            result += piece
            cursor = match.range.upperBound
        }
        if cursor < text.endIndex { result += AttributedString(String(text[cursor...])) }
        return result
    }
}

private struct TranslationToggle: View {
    @Binding var isOn: Bool

    var body: some View {
        Button {
            withAnimation(.snappy) { isOn.toggle() }
        } label: {
            Label(isOn ? "Hide translation" : "Show translation", systemImage: isOn ? "eye.slash" : "eye")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.tint)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Theme.tint.opacity(0.1), in: .capsule)
        }
        .buttonStyle(PressableStyle())
    }
}

private struct GlossaryCard: View {
    let items: [GlossaryItem]
    let language: Language

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: String(localized: "Key words"))
            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    HStack(alignment: .firstTextBaseline) {
                        Text(item.term)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Theme.ink)
                        Spacer(minLength: 12)
                        Text(item.meaning)
                            .font(.subheadline)
                            .foregroundStyle(Theme.inkSoft)
                            .multilineTextAlignment(.trailing)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .contentShape(.rect)
                    .onTapGesture { Speaker.shared.say(item.term, in: language) }
                    if index < items.count - 1 {
                        Divider().overlay(Theme.line).padding(.leading, 16)
                    }
                }
            }
            .background(Theme.surface, in: .rect(cornerRadius: 18, style: .continuous))
        }
    }
}

private struct MissedToast: View {
    @Binding var word: String?

    var body: some View {
        if let word {
            Text("“\(word)” isn’t among the \(Fmt.number(5_000)) most common words")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.onInk)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(Theme.inkCard, in: .capsule)
                .padding(.bottom, 12)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .task(id: word) {
                    try? await Task.sleep(for: .seconds(2.2))
                    withAnimation(.snappy) { self.word = nil }
                }
        }
    }
}

// MARK: - Listening

private struct ListenView: View {
    let item: UsageItem
    let player: ClipPlayer

    @Environment(ContentLibrary.self) private var library
    @State private var showTranscript = DebugLaunch.flag("-transcript")
    @State private var showTranslation = false
    @State private var lookup: Lookup?
    @State private var missed: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                UsageHeader(item: item)
                PlayerCard(item: item, player: player)

                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        SectionTitle(title: String(localized: "Transcript"))
                        Button(showTranscript ? "Hide" : "Show") {
                            withAnimation(.snappy) { showTranscript.toggle() }
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.tint)
                    }
                    if showTranscript {
                        transcript
                        TranslationToggle(isOn: $showTranslation)
                    } else {
                        Text(player.finishedCount == 0
                             ? "Listen once without reading. Then open the transcript to check what you missed."
                             : "Ready to check? Open the transcript, or take the quiz.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.inkSoft)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                            .background(Theme.surface, in: .rect(cornerRadius: 18, style: .continuous))
                    }
                }

                if let glossary = item.glossary, !glossary.isEmpty, showTranscript {
                    GlossaryCard(items: glossary, language: item.language)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            if let media = item.media { player.load(media) }
            if let seconds = DebugLaunch.number("-seek") { player.seek(to: Double(seconds)) }
        }
        .sheet(item: $lookup) { lookup in
            WordDetailSheet(entry: lookup.entry, language: item.language, tappedForm: lookup.form)
        }
        .overlay(alignment: .bottom) { MissedToast(word: $missed) }
    }

    private var transcript: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(item.segments.enumerated()), id: \.offset) { _, segment in
                let isCurrent = isPlaying(segment)
                HStack(alignment: .top, spacing: 12) {
                    Button {
                        if let start = segment.start {
                            player.seek(to: start)
                            if !player.isPlaying { player.play() }
                        }
                    } label: {
                        Image(systemName: isCurrent ? "speaker.wave.2.fill" : "play.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(isCurrent ? Theme.usage : Theme.inkFaint)
                            .frame(width: 28, height: 28)
                            .background(isCurrent ? Theme.usage.opacity(0.15) : Theme.sunken, in: .circle)
                    }
                    .buttonStyle(.plain)
                    .disabled(segment.start == nil)
                    .accessibilityLabel("Play from here")

                    VStack(alignment: .leading, spacing: 4) {
                        if let speaker = segment.speaker {
                            Text(speaker.uppercased())
                                .font(.caption2.weight(.heavy))
                                .tracking(0.6)
                                .foregroundStyle(Theme.usage)
                        }
                        TappableText(text: segment.text) { word in
                            if let entry = library.lookup(word) {
                                lookup = Lookup(entry: entry, form: word)
                            } else {
                                withAnimation(.snappy) { missed = word }
                            }
                        }
                        .font(.system(.body, design: .serif))
                        .lineSpacing(4)
                        .foregroundStyle(Theme.ink)
                        if showTranslation, let translation = segment.translation {
                            Text(translation)
                                .font(.footnote)
                                .foregroundStyle(Theme.inkSoft)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(10)
                .background(isCurrent ? Theme.usage.opacity(0.08) : .clear, in: .rect(cornerRadius: 14, style: .continuous))
                .animation(.snappy, value: isCurrent)
            }
        }
        .padding(6)
        .background(Theme.surface, in: .rect(cornerRadius: 20, style: .continuous))
    }

    private func isPlaying(_ segment: Segment) -> Bool {
        guard player.isPlaying || player.currentTime > 0, let start = segment.start, let end = segment.end else { return false }
        return player.currentTime >= start && player.currentTime < end
    }
}

private struct PlayerCard: View {
    let item: UsageItem
    let player: ClipPlayer

    @State private var scrubbing: Double?

    var body: some View {
        let duration = max(player.duration, 0.1)
        let time = scrubbing ?? player.currentTime
        VStack(spacing: 18) {
            GeometryReader { proxy in
                Waveform(seed: item.id.hashValue, progress: time / duration, color: Theme.usage, base: Theme.onInk.opacity(0.22))
                    .contentShape(.rect)
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            scrubbing = min(max(0, value.location.x / proxy.size.width), 1) * duration
                        }
                        .onEnded { _ in
                            if let scrubbing { player.seek(to: scrubbing) }
                            scrubbing = nil
                        })
            }
            .frame(height: 56)
            .accessibilityElement()
            .accessibilityLabel("Position")
            .accessibilityValue("\(Fmt.clock(time)) of \(Fmt.clock(duration))")
            .accessibilityAdjustableAction { direction in
                player.skip(by: direction == .increment ? 10 : -10)
            }

            HStack {
                Text(Fmt.clock(time))
                Spacer()
                Text("−" + Fmt.clock(duration - time))
            }
            .font(.caption.weight(.semibold).monospacedDigit())
            .foregroundStyle(Theme.onInk.opacity(0.6))
            .padding(.top, -8)

            HStack(spacing: 0) {
                Button {
                    player.setRate(player.rate == 1 ? 0.75 : 1)
                } label: {
                    Text(player.rate == 1 ? "1×" : "0.75×")
                        .font(.subheadline.weight(.heavy).monospacedDigit())
                        .foregroundStyle(player.rate == 1 ? Theme.onInk.opacity(0.7) : Theme.plateYellow)
                        .frame(width: 56, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Speed")
                .accessibilityValue(player.rate == 1 ? "Normal" : "Slower")
                Spacer(minLength: 0)
                Button { player.skip(by: -10) } label: { Image(systemName: "gobackward.10") }
                    .buttonStyle(RoundIconButtonStyle(size: 48, ground: Theme.onInk.opacity(0.1), foreground: Theme.onInk))
                    .accessibilityLabel("Back 10 seconds")
                Button { player.toggle() } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(RoundIconButtonStyle(size: 72, ground: Theme.plateYellow, foreground: Theme.onYellow))
                .padding(.horizontal, 16)
                .keyboardShortcut(.space, modifiers: [])
                .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
                Button { player.skip(by: 10) } label: { Image(systemName: "goforward.10") }
                    .buttonStyle(RoundIconButtonStyle(size: 48, ground: Theme.onInk.opacity(0.1), foreground: Theme.onInk))
                    .accessibilityLabel("Forward 10 seconds")
                Spacer(minLength: 0)
                Color.clear.frame(width: 56, height: 44)
            }

            if player.failed {
                Text("This clip couldn't be loaded.")
                    .font(.footnote)
                    .foregroundStyle(Theme.down)
            }
        }
        .padding(20)
        .environment(\.colorScheme, .dark)
        .background(Theme.inkCard, in: .rect(cornerRadius: 26, style: .continuous))
        .sensoryFeedback(.impact(weight: .light), trigger: player.isPlaying)
    }
}
