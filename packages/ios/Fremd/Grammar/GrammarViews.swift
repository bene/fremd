//
//  GrammarViews.swift
//  Fremd
//
//  The Grammar tab: lessons by unit, and the lesson player.
//

import SwiftUI
import SwiftData

struct GrammarView: View {
    @Environment(ContentLibrary.self) private var library
    @Query(sort: \LessonRecord.completedAt, order: .reverse) private var records: [LessonRecord]
    @State private var session: SessionRoute?

    var body: some View {
        NavigationStack {
            let results = LessonResults(records: records, language: library.language)
            let next = library.grammar.first { results.best[$0.id] == nil }
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    ScreenHeader(title: String(localized: "Grammar"),
                                 subtitle: String(localized: "\(results.completedCount(in: library.grammar)) of \(library.grammar.count) lessons done"))

                    if let next {
                        NextLessonCard(session: next) { session = .lesson(next) }
                    } else if !library.grammar.isEmpty {
                        allDone
                    }

                    ForEach(units, id: \.self) { unit in
                        VStack(alignment: .leading, spacing: 12) {
                            SectionTitle(title: unit)
                            VStack(spacing: 0) {
                                let lessons = library.grammar.filter { $0.unit == unit }
                                ForEach(Array(lessons.enumerated()), id: \.element.id) { index, lesson in
                                    Button {
                                        session = .lesson(lesson)
                                    } label: {
                                        LessonRow(lesson: lesson, best: results.best[lesson.id], isNext: lesson.id == next?.id)
                                    }
                                    .buttonStyle(.plain)
                                    if index < lessons.count - 1 {
                                        Divider().overlay(Theme.line).padding(.leading, 64)
                                    }
                                }
                            }
                            .background(Theme.surface, in: .rect(cornerRadius: 20, style: .continuous))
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

    private var units: [String] {
        var seen: [String] = []
        for lesson in library.grammar where !seen.contains(lesson.unit) { seen.append(lesson.unit) }
        return seen
    }

    private var allDone: some View {
        HStack(spacing: 14) {
            Image(systemName: "checkmark.seal.fill")
                .font(.title)
                .foregroundStyle(Theme.grammar)
            VStack(alignment: .leading, spacing: 2) {
                Text("Every lesson done")
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                Text("Repeat one to keep it fresh. More lessons arrive with content updates.")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
            }
        }
        .card()
    }
}

struct LessonResults {
    var best: [String: Double] = [:]

    init(records: [LessonRecord], language: Language) {
        for record in records where record.language == language.rawValue {
            best[record.lessonID] = max(best[record.lessonID] ?? 0, record.score)
        }
    }

    func completedCount(in lessons: [GrammarSession]) -> Int {
        lessons.filter { best[$0.id] != nil }.count
    }
}

struct NextLessonCard: View {
    let session: GrammarSession
    let onStart: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                Circle().fill(Theme.grammar).frame(width: 8, height: 8)
                Text("Up next · \(session.unit)")
                Spacer()
                LevelChip(level: session.level, onInk: true)
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.onInk.opacity(0.7))

            Text(session.title)
                .font(.stamp(.title, .black))
                .foregroundStyle(Theme.onInk)
                .fixedSize(horizontal: false, vertical: true)
            Text(session.summary)
                .font(.subheadline)
                .foregroundStyle(Theme.onInk.opacity(0.75))
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 18) {
                Label("\(session.minutes) min", systemImage: "clock")
                Label("\(session.exerciseCount) exercises", systemImage: "checklist")
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.onInk.opacity(0.6))

            Button("Start lesson", action: onStart)
                .buttonStyle(.plate)
                .padding(.top, 4)
        }
        .padding(20)
        .environment(\.colorScheme, .dark)
        .background(Theme.inkCard, in: .rect(cornerRadius: 26, style: .continuous))
    }
}

struct LessonRow: View {
    let lesson: GrammarSession
    let best: Double?
    var isNext = false

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(best != nil ? Theme.grammar : Theme.sunken)
                if best != nil {
                    Image(systemName: "checkmark")
                        .font(.subheadline.weight(.black))
                        .foregroundStyle(.white)
                } else {
                    Text("\(lesson.order)")
                        .font(.stamp(.subheadline, .heavy))
                        .foregroundStyle(isNext ? Theme.grammar : Theme.inkSoft)
                }
            }
            .frame(width: 34, height: 34)
            .overlay(Circle().strokeBorder(isNext ? Theme.grammar : .clear, lineWidth: 2))

            VStack(alignment: .leading, spacing: 3) {
                Text(lesson.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                Text(lesson.summary)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 4) {
                LevelChip(level: lesson.level)
                Text(best.map { "Best \(Fmt.percent($0))" } ?? "\(lesson.minutes) min")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Theme.inkSoft)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .contentShape(.rect)
    }
}

// MARK: - Player

struct LessonPlayerView: View {
    let session: GrammarSession

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var clock: PracticeClock
    @State private var flow: StepFlow
    @State private var finished = false

    init(session: GrammarSession) {
        self.session = session
        _clock = State(initialValue: PracticeClock(part: .grammar, language: session.language))
        _flow = State(initialValue: StepFlow(steps: session.steps))
    }

    var body: some View {
        SessionScaffold(clock: clock, progress: finished ? nil : flow.progress, title: finished ? session.title : nil, onClose: { dismiss() }) {
            if finished {
                ResultView(
                    title: String(localized: "Lesson done"),
                    subtitle: session.title,
                    score: flow.score,
                    detail: String(localized: "\(flow.correctCount) of \(flow.exerciseCount) right on the first try"),
                    accent: Theme.grammar,
                    clock: clock,
                    again: String(localized: "Practice again"),
                    onAgain: {
                        flow = StepFlow(steps: session.steps)
                        withAnimation(.snappy) { finished = false }
                    },
                    onDone: { dismiss() }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            } else {
                StepFlowView(flow: flow, language: session.language, accent: Theme.grammar) {
                    context.insert(LessonRecord(language: session.language, lessonID: session.id, score: flow.score))
                    try? context.save()
                    withAnimation(.snappy) { finished = true }
                }
            }
        }
    }
}

/// End of a lesson or a quiz: the score, and what next.
struct ResultView: View {
    let title: String
    let subtitle: String
    let score: Double
    let detail: String
    let accent: Color
    let clock: PracticeClock
    var again: String? = nil
    var onAgain: (() -> Void)? = nil
    let onDone: () -> Void

    @State private var shown = 0.0

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(title)
                            .font(.stamp(.largeTitle))
                            .foregroundStyle(Theme.ink)
                        Text(subtitle)
                            .foregroundStyle(Theme.inkSoft)
                    }

                    HStack(spacing: 20) {
                        ZStack {
                            GoalRing(fraction: shown, color: accent, lineWidth: 12)
                                .opacity(shown >= 1 ? 1 : 1)
                            Text(Fmt.percent(score))
                                .font(.stamp(.title2, .heavy))
                                .foregroundStyle(Theme.ink)
                                .opacity(score >= 1 ? 0 : 1)
                        }
                        .frame(width: 110, height: 110)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(verdict)
                                .font(.headline)
                                .foregroundStyle(Theme.ink)
                            Text(detail)
                                .font(.subheadline)
                                .foregroundStyle(Theme.inkSoft)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .card()

                    HStack(spacing: 12) {
                        GoalRing(fraction: clock.fraction, color: clock.part.color, lineWidth: 4)
                            .frame(width: 30, height: 30)
                        Text(clock.isGoalMet
                             ? "\(clock.part.title) goal met for today"
                             : "\(Fmt.minutes(clock.goalSeconds - clock.todaySeconds)) left on today's \(clock.part.title) goal")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.ink)
                    }
                    .card(padding: 14, radius: 18)
                }
                .padding(20)
                .frame(maxWidth: 560, alignment: .leading)
                .frame(maxWidth: .infinity)
            }

            VStack(spacing: 10) {
                Button("Finish", action: onDone).buttonStyle(.plate)
                if let again, let onAgain {
                    Button(again, action: onAgain).buttonStyle(.slab)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: 560)
        }
        .onAppear {
            withAnimation(.spring(duration: 0.9, bounce: 0.2).delay(0.15)) { shown = score }
        }
        .sensoryFeedback(.success, trigger: shown >= 0.8)
    }

    private var verdict: String {
        switch score {
        case 0.9...: String(localized: "Excellent")
        case 0.7..<0.9: String(localized: "Solid work")
        case 0.5..<0.7: String(localized: "Getting there")
        default: String(localized: "Worth another go")
        }
    }
}
