//
//  ProgressScreen.swift
//  Fremd
//
//  How the learning is going: the streak, time spent, words learned, lessons and quizzes.
//

import SwiftUI
import SwiftData
import Charts

struct ProgressScreen: View {
    @Environment(ContentLibrary.self) private var library
    @Query(sort: \PracticeLog.startedAt) private var logs: [PracticeLog]
    @Query private var streakDays: [StreakDay]
    @Query private var cards: [WordCard]
    @Query(sort: \ReviewLog.reviewedAt) private var reviews: [ReviewLog]
    @Query private var lessons: [LessonRecord]
    @Query private var usage: [UsageRecord]
    @AppStorage(SettingsKey.newPerDay) private var newPerDay = 10

    var body: some View {
        NavigationStack {
            let language = library.language
            let code = language.rawValue
            let myCards = cards.filter { $0.language == code }
            let stats = DeckStats(cards: myCards, library: library, newPerDay: newPerDay)
            let days = Set(streakDays.map(\.day))
            let myLogs = logs.filter { $0.language == code }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 28) {
                    ScreenHeader(title: String(localized: "Progress"), subtitle: subtitle(language: language, logs: myLogs))

                    StreakCard(days: days, logs: logs)

                    WeekOverview(logs: logs, reviews: reviews.filter { $0.language == code })

                    MinutesChart(logs: logs)

                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle(title: String(localized: "Vocabulary"), detail: String(localized: "\(Fmt.percent(stats.coverage)) coverage"))
                        VocabularyCard(cards: myCards, stats: stats)
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle(title: String(localized: "Lessons and reading"))
                        resultsCard(language: language)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .screenBackground()
        }
    }

    private func subtitle(language: Language, logs: [PracticeLog]) -> String {
        guard let first = logs.first?.startedAt else { return String(localized: "Your \(language.name) at a glance") }
        return String(localized: "Learning \(language.name) since \(first.formatted(.dateTime.day().month(.wide)))")
    }

    private func resultsCard(language: Language) -> some View {
        let lessonBest = LessonResults(records: lessons, language: language).best
        let usageBest = UsageResults(records: usage, language: language).best
        let readCount = library.usage.filter { !$0.isAudio && usageBest[$0.id] != nil }.count
        let heardCount = library.usage.filter { $0.isAudio && usageBest[$0.id] != nil }.count
        let lessonAverage = lessonBest.isEmpty ? nil : lessonBest.values.reduce(0, +) / Double(lessonBest.count)
        let quizAverage = usageBest.isEmpty ? nil : usageBest.values.reduce(0, +) / Double(usageBest.count)

        return VStack(spacing: 0) {
            resultRow(color: Theme.grammar, symbol: Part.grammar.symbol,
                      title: String(localized: "\(lessonBest.count) of \(library.grammar.count) lessons done"),
                      detail: lessonAverage.map { String(localized: "Best scores average \(Fmt.percent($0))") } ?? String(localized: "Start with the first lesson in Grammar"),
                      fraction: library.grammar.isEmpty ? 0 : Double(lessonBest.count) / Double(library.grammar.count))
            Divider().overlay(Theme.line).padding(.leading, 62)
            resultRow(color: Theme.usage, symbol: "book.closed",
                      title: String(localized: "\(readCount) texts read") + ", " + String(localized: "\(heardCount) clips heard"),
                      detail: quizAverage.map { String(localized: "Quizzes average \(Fmt.percent($0))") } ?? String(localized: "Quizzes follow every text and clip"),
                      fraction: library.usage.isEmpty ? 0 : Double(readCount + heardCount) / Double(library.usage.count))
        }
        .background(Theme.surface, in: .rect(cornerRadius: 20, style: .continuous))
    }

    private func resultRow(color: Color, symbol: String, title: String, detail: String, fraction: Double) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(color)
                .frame(width: 34, height: 34)
                .background(color.opacity(0.13), in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.ink)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
            }
            Spacer()
            GoalRing(fraction: fraction, color: color, lineWidth: 4)
                .frame(width: 28, height: 28)
        }
        .padding(14)
    }
}

// MARK: - Streak

private struct StreakCard: View {
    let days: Set<String>
    let logs: [PracticeLog]

    var body: some View {
        let today = Day.key(.now)
        let current = Streak.current(days, today: today)
        let best = Streak.best(days)
        let practiced = Set(logs.filter { $0.seconds > 30 }.map(\.day))

        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(current)")
                            .font(.stamp(size: 52))
                            .foregroundStyle(Theme.onInk)
                        Text(current == 1 ? "day streak" : "days in a row")
                            .font(.headline)
                            .foregroundStyle(Theme.onInk.opacity(0.75))
                    }
                    Text(days.contains(today) ? "Today is done. See you tomorrow." : current > 0 ? "Meet today's goals to keep it going." : "Meet every goal in a day to start one.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.onInk.opacity(0.65))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(best)")
                        .font(.stamp(.title3, .heavy))
                        .foregroundStyle(Theme.onInk)
                    Text("best")
                        .font(.caption)
                        .foregroundStyle(Theme.onInk.opacity(0.6))
                }
            }

            CalendarHeatmap(completed: days, practiced: practiced, weeks: 16)
                .frame(height: 7 * 14 + 6 * 3)

            HStack(spacing: 14) {
                legend(Theme.plateYellow, String(localized: "All goals met"))
                legend(Theme.onInk.opacity(0.3), String(localized: "Practiced"))
            }
            .font(.caption)
            .foregroundStyle(Theme.onInk.opacity(0.6))
        }
        .padding(20)
        .environment(\.colorScheme, .dark)
        .background(Theme.inkCard, in: .rect(cornerRadius: 26, style: .continuous))
    }

    private func legend(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 10, height: 10)
            Text(text)
        }
    }
}

/// The last weeks as a grid of days: columns are weeks, rows weekdays.
private struct CalendarHeatmap: View {
    let completed: Set<String>
    let practiced: Set<String>
    let weeks: Int

    var body: some View {
        let cal = Calendar.current
        let thisWeek = cal.dateInterval(of: .weekOfYear, for: .now)?.start ?? cal.startOfDay(for: .now)
        let firstWeek = cal.date(byAdding: .weekOfYear, value: -(weeks - 1), to: thisWeek) ?? thisWeek
        let todayKey = Day.key(.now)

        GeometryReader { proxy in
            let spacing: CGFloat = 3
            let size = min(14, (proxy.size.width - CGFloat(weeks - 1) * spacing) / CGFloat(weeks))
            HStack(alignment: .top, spacing: spacing) {
                ForEach(0..<weeks, id: \.self) { week in
                    VStack(spacing: spacing) {
                        ForEach(0..<7, id: \.self) { weekday in
                            let date = cal.date(byAdding: .day, value: week * 7 + weekday, to: firstWeek) ?? firstWeek
                            let key = Day.key(date)
                            let future = date > .now && key != todayKey
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(color(key: key, future: future))
                                .frame(width: size, height: size)
                                .overlay {
                                    if key == todayKey {
                                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                                            .strokeBorder(Theme.onInk, lineWidth: 1.5)
                                    }
                                }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .accessibilityElement()
        .accessibilityLabel("Calendar of the last \(weeks) weeks")
        .accessibilityValue("\(completed.count) days with every goal met")
    }

    private func color(key: String, future: Bool) -> Color {
        if future { return .clear }
        if completed.contains(key) { return Theme.plateYellow }
        if practiced.contains(key) { return Theme.onInk.opacity(0.3) }
        return Theme.onInk.opacity(0.08)
    }
}

// MARK: - Week overview

private struct WeekOverview: View {
    let logs: [PracticeLog]
    let reviews: [ReviewLog]

    var body: some View {
        let cal = Calendar.current
        let now = Date.now
        let thisStart = cal.date(byAdding: .day, value: -6, to: cal.startOfDay(for: now)) ?? now
        let lastStart = cal.date(byAdding: .day, value: -7, to: thisStart) ?? now
        let minutes = { (from: Date, to: Date) in logs.filter { $0.startedAt >= from && $0.startedAt < to }.reduce(0) { $0 + $1.seconds } / 60 }
        let thisMinutes = minutes(thisStart, now.addingTimeInterval(1))
        let lastMinutes = minutes(lastStart, thisStart)
        let thisReviews = reviews.filter { $0.reviewedAt >= thisStart }
        let lastReviews = reviews.filter { $0.reviewedAt >= lastStart && $0.reviewedAt < thisStart }
        let recall = { (r: [ReviewLog]) in r.isEmpty ? 0 : Double(r.filter { $0.rating > 1 }.count) / Double(r.count) }
        let newThis = thisReviews.filter(\.wasNew).count
        let newLast = lastReviews.filter(\.wasNew).count

        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: String(localized: "Last 7 days"), detail: String(localized: "vs. the week before"))
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 20) {
                GridRow {
                    tile("\(Int(thisMinutes))", String(localized: "Minutes"), change: thisMinutes - lastMinutes, hasPrevious: lastMinutes > 0) { "\(Int($0))" }
                    tile("\(thisReviews.count)", String(localized: "Cards answered"), change: Double(thisReviews.count - lastReviews.count), hasPrevious: !lastReviews.isEmpty) { "\(Int($0))" }
                }
                GridRow {
                    tile("\(newThis)", String(localized: "New words"), change: Double(newThis - newLast), hasPrevious: newLast > 0) { "\(Int($0))" }
                    tile(thisReviews.isEmpty ? "–" : Fmt.percent(recall(thisReviews)), String(localized: "Recalled"),
                         change: (recall(thisReviews) - recall(lastReviews)) * 100, hasPrevious: !lastReviews.isEmpty && !thisReviews.isEmpty) { String(localized: "\(Int($0)) pts") }
                }
            }
            .card()
        }
    }

    private func tile(_ value: String, _ label: String, change: Double, hasPrevious: Bool, format: @escaping (Double) -> String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value)
                .font(.stamp(.title2, .heavy))
                .foregroundStyle(Theme.ink)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.footnote)
                .foregroundStyle(Theme.inkSoft)
            ChangeLabel(change: change, hasPrevious: hasPrevious, format: format)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// "+4" with an arrow, compared with the previous period.
struct ChangeLabel: View {
    let change: Double
    let hasPrevious: Bool
    let format: (Double) -> String

    var body: some View {
        if !hasPrevious {
            Text("No earlier data")
                .font(.caption)
                .foregroundStyle(Theme.inkFaint)
        } else {
            let up = change > 0.5, down = change < -0.5
            HStack(spacing: 3) {
                Image(systemName: up ? "arrow.up.right" : down ? "arrow.down.right" : "equal")
                    .imageScale(.small)
                Text(up || down ? "\(up ? "+" : "−")\(format(abs(change)))" : "Same")
            }
            .font(.caption.weight(.bold).monospacedDigit())
            .foregroundStyle(up ? Theme.up : down ? Theme.down : Theme.inkSoft)
        }
    }
}

// MARK: - Minutes chart

private struct MinutesChart: View {
    let logs: [PracticeLog]

    @AppStorage(Part.words.goalKey) private var goalWords = Part.words.defaultGoal
    @AppStorage(Part.grammar.goalKey) private var goalGrammar = Part.grammar.defaultGoal
    @AppStorage(Part.usage.goalKey) private var goalUsage = Part.usage.defaultGoal

    struct Bar: Identifiable {
        let day: Date
        let part: Part
        let minutes: Double
        var id: String { "\(day.timeIntervalSince1970)-\(part.rawValue)" }
    }

    var body: some View {
        let cal = Calendar.current
        let start = cal.date(byAdding: .day, value: -13, to: cal.startOfDay(for: .now)) ?? .now
        let days = (0..<14).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
        let bars = days.flatMap { day in
            let key = Day.key(day)
            return Part.allCases.map { part in
                Bar(day: day, part: part, minutes: logs.filter { $0.day == key && $0.part == part }.reduce(0) { $0 + $1.seconds } / 60)
            }
        }
        let goal = Double(goalWords + goalGrammar + goalUsage)
        let total = bars.reduce(0) { $0 + $1.minutes }

        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Daily minutes")
                    .font(.stamp(.title3, .heavy))
                    .foregroundStyle(Theme.ink)
                Text("\(Int(total / 14)) minutes a day over two weeks. The line is your daily goal.")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
            }
            Chart {
                ForEach(bars) { bar in
                    BarMark(x: .value("Day", bar.day, unit: .day), y: .value("Minutes", bar.minutes))
                        .foregroundStyle(by: .value("Part", bar.part.title))
                        .cornerRadius(2)
                }
                if goal > 0 {
                    RuleMark(y: .value("Goal", goal))
                        .foregroundStyle(Theme.inkSoft)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
            }
            .chartForegroundStyleScale([
                Part.words.title: Theme.words,
                Part.grammar.title: Theme.grammar,
                Part.usage.title: Theme.usage,
            ])
            .chartLegend(position: .bottom, alignment: .leading)
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                    AxisGridLine().foregroundStyle(Theme.line)
                    AxisValueLabel().foregroundStyle(Theme.inkSoft)
                }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: 2)) {
                    AxisValueLabel(format: .dateTime.weekday(.narrow), centered: true)
                        .foregroundStyle(Theme.inkSoft)
                }
            }
            .frame(height: 190)
        }
        .card(padding: 16)
    }
}

// MARK: - Vocabulary

private struct VocabularyCard: View {
    let cards: [WordCard]
    let stats: DeckStats

    var body: some View {
        let cal = Calendar.current
        let start = cal.date(byAdding: .day, value: -29, to: cal.startOfDay(for: .now)) ?? .now
        let started = cards.filter { $0.state != .new }
        // Running total of words started, day by day.
        let points: [(Date, Int)] = (0..<30).compactMap { offset in
            guard let day = cal.date(byAdding: .day, value: offset, to: start),
                  let end = cal.date(byAdding: .day, value: 1, to: day) else { return nil }
            return (day, started.filter { $0.introducedAt < end }.count)
        }

        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(Fmt.number(started.count))")
                        .font(.stamp(.title, .heavy))
                        .foregroundStyle(Theme.ink)
                    Text("words started")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSoft)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(Fmt.number(stats.mastered))")
                        .font(.stamp(.title3, .heavy))
                        .foregroundStyle(Theme.up)
                    Text("held 3+ weeks")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSoft)
                }
            }
            Chart {
                ForEach(points, id: \.0) { point in
                    AreaMark(x: .value("Day", point.0, unit: .day), y: .value("Words", point.1))
                        .foregroundStyle(LinearGradient(colors: [Theme.words.opacity(0.35), Theme.words.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                        .interpolationMethod(.monotone)
                    LineMark(x: .value("Day", point.0, unit: .day), y: .value("Words", point.1))
                        .foregroundStyle(Theme.words)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .interpolationMethod(.monotone)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) {
                    AxisGridLine().foregroundStyle(Theme.line)
                    AxisValueLabel().foregroundStyle(Theme.inkSoft)
                }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: 7)) {
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                        .foregroundStyle(Theme.inkSoft)
                }
            }
            .frame(height: 150)
            Text("Words started over the last 30 days")
                .font(.caption)
                .foregroundStyle(Theme.inkSoft)
        }
        .card(padding: 16)
    }
}
