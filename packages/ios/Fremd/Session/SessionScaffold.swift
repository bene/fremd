//
//  SessionScaffold.swift
//  Fremd
//
//  The frame around every practice session: a close button, the lesson's progress, the
//  part's goal clock, a toast when the goal is met, and the celebration when the whole
//  day is done.
//

import SwiftUI
import SwiftData

struct SessionScaffold<Content: View>: View {
    let clock: PracticeClock
    /// Progress through this session, 0 to 1; nil hides the bar.
    var progress: Double? = nil
    var title: String? = nil
    let onClose: () -> Void
    @ViewBuilder let content: Content

    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @State private var showToast = false

    var body: some View {
        VStack(spacing: 0) {
            topBar
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .screenBackground()
        .overlay(alignment: .top) {
            if showToast {
                GoalToast(part: clock.part)
                    .padding(.top, 64)
                    .padding(.horizontal, 20)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .overlay {
            if let streak = clock.dayCompleted {
                DayCompleteOverlay(streak: streak) {
                    withAnimation(.snappy) { clock.dayCompleted = nil }
                }
                .transition(.opacity)
            }
        }
        .animation(.spring(duration: 0.45, bounce: 0.3), value: clock.dayCompleted)
        .onAppear { clock.start(context: context) }
        .onDisappear { clock.stop() }
        .onChange(of: scenePhase) { _, phase in clock.setActive(phase == .active) }
        .onChange(of: clock.goalReachedAt) { _, reached in
            guard reached != nil, clock.dayCompleted == nil else { return }
            withAnimation(.spring(duration: 0.4, bounce: 0.3)) { showToast = true }
            Task {
                try? await Task.sleep(for: .seconds(3.2))
                withAnimation(.snappy) { showToast = false }
            }
        }
        .sensoryFeedback(.success, trigger: clock.goalReachedAt)
    }

    private var topBar: some View {
        HStack(spacing: 14) {
            Button(action: onClose) {
                Image(systemName: "xmark")
            }
            .buttonStyle(RoundIconButtonStyle(size: 40))
            .accessibilityLabel("Close")

            if let progress {
                TrackBar(fraction: progress, color: clock.part.color, height: 10)
                    .frame(maxWidth: .infinity)
                    .accessibilityElement()
                    .accessibilityLabel("Progress")
                    .accessibilityValue(Fmt.percent(progress))
            } else if let title {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.inkSoft)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Spacer()
            }

            GoalClock(clock: clock)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }
}

/// Ring plus time left toward the part's goal.
struct GoalClock: View {
    let clock: PracticeClock

    var body: some View {
        HStack(spacing: 7) {
            GoalRing(fraction: clock.fraction, color: clock.part.color, lineWidth: 3.5)
                .frame(width: 20, height: 20)
            Group {
                if clock.goalSeconds == 0 {
                    Text(Fmt.clock(clock.sessionSeconds))
                } else if clock.isGoalMet {
                    Text("+\(Fmt.clock(clock.todaySeconds - clock.goalSeconds))")
                } else {
                    Text(Fmt.clock(clock.goalSeconds - clock.todaySeconds))
                }
            }
            .font(.subheadline.weight(.bold).monospacedDigit())
            .foregroundStyle(Theme.ink)
            .contentTransition(.numericText())
        }
        .padding(.leading, 8)
        .padding(.trailing, 12)
        .frame(height: 40)
        .background(Theme.surface, in: .capsule)
        .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(clock.part.title) goal")
        .accessibilityValue(clock.isGoalMet ? "Done" : "\(Fmt.minutes(clock.goalSeconds - clock.todaySeconds)) left")
    }
}

private struct GoalToast: View {
    let part: Part

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark")
                .font(.subheadline.weight(.black))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(part.color, in: .circle)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(part.title) goal reached")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.onInk)
                Text("Keep going, or close to move on.")
                    .font(.footnote)
                    .foregroundStyle(Theme.onInk.opacity(0.7))
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Theme.inkCard, in: .rect(cornerRadius: 18, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 16, y: 6)
    }
}

/// Every goal met: the streak grows.
struct DayCompleteOverlay: View {
    let streak: Int
    let onContinue: () -> Void

    @State private var loaded = false
    @State private var count = 0

    var body: some View {
        ZStack {
            Theme.ink.opacity(0.55).ignoresSafeArea()
                .onTapGesture(perform: onContinue)

            VStack(alignment: .leading, spacing: 18) {
                // The day's three plates slide onto the bar.
                HStack(spacing: 4) {
                    ForEach(Array(Part.allCases.enumerated()), id: \.offset) { index, part in
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(part.color)
                            .frame(width: 18, height: loaded ? 64 : 10)
                            .offset(y: loaded ? 0 : 30)
                            .opacity(loaded ? 1 : 0)
                            .animation(.spring(duration: 0.5, bounce: 0.45).delay(Double(index) * 0.12), value: loaded)
                    }
                    Rectangle()
                        .fill(Theme.onInk.opacity(0.35))
                        .frame(width: 60, height: 6)
                }
                .frame(height: 64)

                VStack(alignment: .leading, spacing: 6) {
                    Text("DAY COMPLETE")
                        .font(.stamp(.caption, .heavy))
                        .tracking(1.5)
                        .foregroundStyle(Theme.plateYellow)
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(count)")
                            .font(.stamp(size: 64))
                            .foregroundStyle(Theme.onInk)
                            .contentTransition(.numericText(value: Double(count)))
                        Text(streak == 1 ? "day streak" : "days in a row")
                            .font(.stamp(.title3, .heavy))
                            .foregroundStyle(Theme.onInk.opacity(0.85))
                    }
                    Text(streak == 1
                         ? "Every goal met today. Come back tomorrow to start a streak."
                         : "Every goal met today. That's \(streak) days running.")
                        .font(.body)
                        .foregroundStyle(Theme.onInk.opacity(0.7))
                        .fixedSize(horizontal: false, vertical: true)
                }

                Button("Keep going", action: onContinue)
                    .buttonStyle(.plate)
            }
            .padding(24)
            .background(Theme.inkCard, in: .rect(cornerRadius: 28, style: .continuous))
            .padding(.horizontal, 24)
            .environment(\.colorScheme, .dark)
        }
        .onAppear {
            loaded = true
            Task {
                let start = max(0, streak - 1)
                count = start
                try? await Task.sleep(for: .milliseconds(450))
                withAnimation(.spring(duration: 0.6, bounce: 0.3)) { count = streak }
            }
        }
        .sensoryFeedback(.success, trigger: count)
    }
}

extension Part {
    var color: Color {
        switch self {
        case .words: Theme.words
        case .grammar: Theme.grammar
        case .usage: Theme.usage
        }
    }
}

/// A full-screen session to open from anywhere.
enum SessionRoute: Identifiable, Hashable {
    case words(extraNew: Int = 0)
    case lesson(GrammarSession)
    case usage(UsageItem)

    var id: String {
        switch self {
        case let .words(extra): "words-\(extra)"
        case let .lesson(session): "lesson-\(session.id)"
        case let .usage(item): "usage-\(item.id)"
        }
    }
}

struct SessionHost: View {
    let route: SessionRoute

    var body: some View {
        switch route {
        case let .words(extra): ReviewSessionView(extraNew: extra)
        case let .lesson(session): LessonPlayerView(session: session)
        case let .usage(item): UsageSessionView(item: item)
        }
    }
}
