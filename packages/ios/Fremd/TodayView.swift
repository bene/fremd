//
//  TodayView.swift
//  Fremd
//
//  The day at a glance: the three goals, the streak, and the one thing to do next.
//

import SwiftUI
import SwiftData

struct TodayView: View {
    @Environment(ContentLibrary.self) private var library
    @Environment(\.modelContext) private var context
    @Query(sort: \PracticeLog.startedAt) private var logs: [PracticeLog]
    @Query private var streakDays: [StreakDay]
    @Query(sort: \LessonRecord.completedAt, order: .reverse) private var lessons: [LessonRecord]
    @Query(sort: \UsageRecord.completedAt, order: .reverse) private var usageRecords: [UsageRecord]
    @Query private var cards: [WordCard]
    @AppStorage(SettingsKey.newPerDay) private var newPerDay = 10
    @AppStorage(Part.words.goalKey) private var goalWords = Part.words.defaultGoal
    @AppStorage(Part.grammar.goalKey) private var goalGrammar = Part.grammar.defaultGoal
    @AppStorage(Part.usage.goalKey) private var goalUsage = Part.usage.defaultGoal

    @State private var session: SessionRoute?
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 60)) { timeline in
                let now = timeline.date
                let today = Day.key(now)
                let goals: [Part: Int] = [.words: goalWords, .grammar: goalGrammar, .usage: goalUsage]
                let progress = DayProgress(day: today, logs: logs, goals: goals)
                let days = Set(streakDays.map(\.day))
                let streak = Streak.current(days, today: today)

                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        header(now: now, progress: progress, streak: streak, doneToday: days.contains(today))
                        DayCard(progress: progress, streak: streak, doneToday: days.contains(today))
                        primaryAction(progress)
                        partsList(progress)
                        WeekStrip(logs: logs, streakDays: days, now: now, goals: goals)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 32)
                    .frame(maxWidth: 680)
                    .frame(maxWidth: .infinity)
                }
            }
            .screenBackground()
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showSettings = true
                    } label: {
                        Label("Settings", systemImage: "slider.horizontal.3")
                    }
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sessionCover(item: $session) { SessionHost(route: $0) }
            .onAppear(perform: applyDebugLaunch)
        }
    }

    // MARK: Header

    private func header(now: Date, progress: DayProgress, streak: Int, doneToday: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(now.formatted(.dateTime.weekday(.wide)))
                .font(.stamp(.largeTitle))
                .foregroundStyle(Theme.ink)
            Text(subtitle(now: now, progress: progress, doneToday: doneToday))
                .font(.body)
                .foregroundStyle(Theme.inkSoft)
        }
        .padding(.top, 8)
    }

    private func subtitle(now: Date, progress: DayProgress, doneToday: Bool) -> String {
        let date = now.formatted(.dateTime.day().month(.wide))
        let lead = "\(date) · \(library.language.name)"
        if doneToday { return "\(lead) · " + String(localized: "every goal met") }
        if progress.totalSeconds < 30 { return "\(lead) · " + String(localized: "ready when you are") }
        let left = progress.activeParts.reduce(0) { $0 + progress.remaining($1) }
        return "\(lead) · " + String(localized: "\(Fmt.minutes(left)) to go")
    }

    // MARK: Main action

    @ViewBuilder
    private func primaryAction(_ progress: DayProgress) -> some View {
        let part = progress.nextPart
        Button {
            start(part ?? .words)
        } label: {
            if let part {
                Label("\(verb(part)) · \(Fmt.minutes(progress.remaining(part))) left", systemImage: "play.fill")
            } else {
                Label("Keep practicing", systemImage: "plus")
            }
        }
        .buttonStyle(.plate)
        .disabled(!library.isLoaded)
    }

    private func verb(_ part: Part) -> String {
        switch part {
        case .words: String(localized: "Practice words")
        case .grammar: String(localized: "Continue grammar")
        case .usage: nextUsage()?.isAudio == true ? String(localized: "Listen") : String(localized: "Read")
        }
    }

    private func start(_ part: Part) {
        switch part {
        case .words:
            session = .words()
        case .grammar:
            if let lesson = nextLesson() { session = .lesson(lesson) }
        case .usage:
            if let item = nextUsage() { session = .usage(item) }
        }
    }

    private func nextLesson() -> GrammarSession? {
        let done = LessonResults(records: lessons, language: library.language).best
        return library.grammar.first { done[$0.id] == nil }
            ?? library.grammar.min { (done[$0.id] ?? 0) < (done[$1.id] ?? 0) }
    }

    private func nextUsage() -> UsageItem? {
        let done = UsageResults(records: usageRecords, language: library.language).best
        return library.usage.first { done[$0.id] == nil } ?? library.usage.randomElement()
    }

    // MARK: Parts

    private func partsList(_ progress: DayProgress) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: String(localized: "Today's practice"))
            VStack(spacing: 0) {
                ForEach(Array(Part.allCases.enumerated()), id: \.element) { index, part in
                    Button {
                        start(part)
                    } label: {
                        PartRow(part: part, progress: progress, detail: detail(part))
                    }
                    .buttonStyle(.plain)
                    .disabled(!library.isLoaded)
                    if index < Part.allCases.count - 1 {
                        Divider().overlay(Theme.line).padding(.leading, 20)
                    }
                }
            }
            .background(Theme.surface, in: .rect(cornerRadius: 20, style: .continuous))
        }
    }

    private func detail(_ part: Part) -> String {
        switch part {
        case .words:
            let mine = cards.filter { $0.language == library.language.rawValue }
            let stats = DeckStats(cards: mine, library: library, newPerDay: newPerDay)
            if stats.sessionSize == 0 { return String(localized: "All caught up · learn more anytime") }
            return [stats.due > 0 ? String(localized: "\(stats.due) due") : nil, stats.newAvailable > 0 ? String(localized: "\(stats.newAvailable) new") : nil]
                .compactMap { $0 }.joined(separator: " · ")
        case .grammar:
            return nextLesson().map { String(localized: "Next: \($0.title)") } ?? String(localized: "No lessons yet")
        case .usage:
            return nextUsage().map { "\($0.genreName): \($0.title)" } ?? String(localized: "Nothing to read yet")
        }
    }

    private func applyDebugLaunch() {
        #if DEBUG
        guard session == nil, let screen = DebugLaunch.screen else { return }
        Task {
            while !library.isLoaded { try? await Task.sleep(for: .milliseconds(50)) }
            switch screen {
            case "review": session = .words()
            case "lesson":
                let lessons = library.grammar
                let pick = min(DebugLaunch.number("-lesson") ?? 0, lessons.count - 1)
                if pick >= 0 { session = .lesson(lessons[pick]) }
            case "reader": if let item = library.usage.first(where: { !$0.isAudio }) { session = .usage(item) }
            case "listen": if let item = library.usage.first(where: \.isAudio) { session = .usage(item) }
            case "settings": showSettings = true
            default: break
            }
        }
        #endif
    }
}

// MARK: - Day card

/// The day's goals as three plates on an ink card, with the streak.
private struct DayCard: View {
    let progress: DayProgress
    let streak: Int
    let doneToday: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(doneToday ? "Day complete" : "Today's goal")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.onInk.opacity(0.7))
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(Int(progress.totalSeconds / 60))")
                            .font(.stamp(size: 44))
                            .foregroundStyle(Theme.onInk)
                            .contentTransition(.numericText())
                        Text("of \(Int(progress.totalGoalSeconds / 60)) min")
                            .font(.headline)
                            .foregroundStyle(Theme.onInk.opacity(0.7))
                    }
                }
                Spacer()
                StreakBadge(streak: streak, lit: doneToday)
            }

            VStack(spacing: 14) {
                ForEach(Part.allCases) { part in
                    if progress.goals[part, default: 0] > 0 {
                        HStack(spacing: 12) {
                            Image(systemName: progress.isDone(part) ? "checkmark" : part.symbol)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(progress.isDone(part) ? Theme.onInk : part.color)
                                .frame(width: 26, height: 26)
                                .background(progress.isDone(part) ? part.color : part.color.opacity(0.18), in: .circle)
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Text(part.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Theme.onInk)
                                    Spacer()
                                    Text("\(Int(progress.seconds(part) / 60)) / \(progress.goals[part, default: 0]) min")
                                        .font(.caption.weight(.semibold).monospacedDigit())
                                        .foregroundStyle(Theme.onInk.opacity(0.6))
                                }
                                TrackBar(fraction: progress.fraction(part), color: part.color, height: 6, onInk: true)
                            }
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(part.title)
                        .accessibilityValue("\(Int(progress.seconds(part) / 60)) of \(progress.goals[part, default: 0]) minutes")
                    }
                }
            }
        }
        .padding(20)
        .environment(\.colorScheme, .dark)
        .background(Theme.inkCard, in: .rect(cornerRadius: 26, style: .continuous))
    }
}

struct StreakBadge: View {
    let streak: Int
    let lit: Bool

    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: "flame.fill")
                .font(.title2)
                .foregroundStyle(lit ? Theme.plateYellow : Theme.onInk.opacity(0.3))
                .symbolEffect(.bounce, value: lit)
            Text("\(streak)")
                .font(.stamp(.title3, .heavy))
                .foregroundStyle(Theme.onInk)
                .monospacedDigit()
            Text(streak == 1 ? "day" : "days")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.onInk.opacity(0.6))
        }
        .frame(width: 64, height: 84)
        .background(Theme.onInk.opacity(0.08), in: .rect(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Streak")
        .accessibilityValue(String(localized: "\(streak) days") + (lit ? String(localized: ", today done") : ""))
    }
}

private struct PartRow: View {
    let part: Part
    let progress: DayProgress
    let detail: String

    var body: some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(part.color)
                .frame(width: 6, height: 38)
            VStack(alignment: .leading, spacing: 3) {
                Text(part.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if progress.goals[part, default: 0] > 0 {
                GoalRing(fraction: progress.fraction(part), color: part.color, lineWidth: 4)
                    .frame(width: 30, height: 30)
            }
            Image(systemName: "chevron.right")
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.inkFaint)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Starts \(part.title) practice")
    }
}

// MARK: - Week strip

/// The current week as seven pegs; each part whose goal was met stacks a plate.
struct WeekStrip: View {
    let logs: [PracticeLog]
    let streakDays: Set<String>
    let now: Date
    let goals: [Part: Int]

    var body: some View {
        let cal = Calendar.current
        let start = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? cal.startOfDay(for: now)
        let days = (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: start) }

        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: String(localized: "This week"), detail: String(localized: "\(days.filter { streakDays.contains(Day.key($0)) }.count) of 7 days"))
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(days, id: \.self) { day in
                    let key = Day.key(day)
                    let progress = DayProgress(day: key, logs: logs, goals: goals)
                    let isToday = cal.isDate(day, inSameDayAs: now)
                    let complete = streakDays.contains(key)
                    VStack(spacing: 8) {
                        VStack(spacing: 2) {
                            Spacer(minLength: 0)
                            let met = Part.allCases.filter { progress.seconds($0) > 0 && (progress.isDone($0) || complete) }
                            if met.isEmpty {
                                Capsule()
                                    .fill(progress.totalSeconds > 0 ? Theme.inkSoft.opacity(0.5) : Theme.line)
                                    .frame(width: 4, height: 14)
                            } else {
                                ForEach(met.reversed()) { part in
                                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                                        .fill(part.color)
                                        .frame(width: 26, height: 9)
                                }
                            }
                        }
                        .frame(height: 36)

                        Text(day.formatted(.dateTime.weekday(.narrow)))
                            .font(.caption.weight(isToday ? .heavy : .medium))
                            .foregroundStyle(isToday ? Theme.onYellow : complete ? Theme.ink : Theme.inkSoft)
                            .frame(width: 26, height: 22)
                            .background {
                                if isToday { Capsule().fill(Theme.plateYellow) }
                            }
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(day.formatted(.dateTime.weekday(.wide)))
                    .accessibilityValue(complete ? "All goals met" : progress.totalSeconds > 0 ? "Practiced \(Fmt.minutes(progress.totalSeconds))" : "No practice")
                }
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 6)
            .background(Theme.surface, in: .rect(cornerRadius: 20, style: .continuous))
        }
    }
}
