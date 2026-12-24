//
//  SettingsView.swift
//  Fremd
//

import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.language) private var language: Language = .es
    @AppStorage(SettingsKey.nativeLanguage) private var native: NativeLanguage = .systemDefault
    @AppStorage(Part.words.goalKey) private var goalWords = Part.words.defaultGoal
    @AppStorage(Part.grammar.goalKey) private var goalGrammar = Part.grammar.defaultGoal
    @AppStorage(Part.usage.goalKey) private var goalUsage = Part.usage.defaultGoal
    @AppStorage(SettingsKey.newPerDay) private var newPerDay = 10
    @AppStorage(SettingsKey.autoPlay) private var autoPlay = true
    @AppStorage(SettingsKey.speechRate) private var speechRate = 0.45

    @Environment(ContentLibrary.self) private var library

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("I'm learning", selection: $language) {
                        ForEach(Language.allCases) { language in
                            Text("\(language.name) · \(language.nativeName)").tag(language)
                        }
                    }
                    .listRowBackground(Theme.surface)
                    Picker("I speak", selection: $native) {
                        ForEach(NativeLanguage.allCases) { native in
                            Text(native.nativeName).tag(native)
                        }
                    }
                    .listRowBackground(Theme.surface)
                } header: {
                    Text("Language")
                } footer: {
                    Text("Each language keeps its own words, lessons and results. Your streak and daily minutes count across all of them. Translations and explanations are shown in the language you speak.")
                }

                Section {
                    goalPicker(.words, $goalWords)
                    goalPicker(.grammar, $goalGrammar)
                    goalPicker(.usage, $goalUsage)
                } header: {
                    Text("Daily goals")
                } footer: {
                    Text("\(goalWords + goalGrammar + goalUsage) minutes a day. A day joins your streak once every goal is met. Turn a part off to leave it out. Days already completed stay completed.")
                }

                Section {
                    Picker("New words a day", selection: $newPerDay) {
                        ForEach([5, 10, 15, 20, 30, 50], id: \.self) { Text("\($0)").tag($0) }
                    }
                    .listRowBackground(Theme.surface)
                    Toggle("Say each word aloud", isOn: $autoPlay)
                        .tint(Theme.words)
                        .listRowBackground(Theme.surface)
                    Picker("Speaking speed", selection: $speechRate) {
                        Text("Slow").tag(0.38)
                        Text("Normal").tag(0.45)
                        Text("Natural").tag(0.52)
                    }
                    .listRowBackground(Theme.surface)
                    Button("Hear a sample") {
                        Speaker.shared.say(sample, in: language)
                    }
                    .listRowBackground(Theme.surface)
                } header: {
                    Text("Words")
                } footer: {
                    Text("New words come in order of frequency, most common first. Reviews are scheduled with FSRS so each word comes back just before you'd forget it. For a more natural voice, download an enhanced \(language.name) voice in the system's Spoken Content settings.")
                }

                Section {
                    Text("Word frequency list based on wordfreq by Robyn Speer, OpenSubtitles and Wiktionary. Translations from the English and German Wiktionary via kaikki.org. Licensed under CC BY-SA 4.0.")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSoft)
                        .listRowBackground(Theme.surface)
                    Text("Book excerpts are in the public domain. News texts, broadcasts and podcasts are samples written for Fremd; their audio uses system voices.")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSoft)
                        .listRowBackground(Theme.surface)
                } header: {
                    Text("Sources")
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Settings")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var sample: String {
        switch language {
        case .es: "Hola, ¿qué tal? Vamos a aprender algo nuevo hoy."
        case .fr: "Bonjour, ça va ? On apprend quelque chose de nouveau aujourd’hui."
        case .it: "Ciao, come va? Oggi impariamo qualcosa di nuovo."
        }
    }

    private func goalPicker(_ part: Part, _ value: Binding<Int>) -> some View {
        Picker(selection: value) {
            Text("Off").tag(0)
            ForEach([2, 5, 10, 15, 20, 30, 45, 60], id: \.self) { Text("\($0) min").tag($0) }
        } label: {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(part.color)
                    .frame(width: 5, height: 22)
                Text(part.title)
            }
        }
        .listRowBackground(Theme.surface)
    }
}

// MARK: - Onboarding

struct OnboardingView: View {
    let onDone: () -> Void

    @AppStorage(SettingsKey.language) private var language: Language = .es
    @AppStorage(SettingsKey.nativeLanguage) private var native: NativeLanguage = .systemDefault
    @AppStorage(Part.words.goalKey) private var goalWords = Part.words.defaultGoal
    @AppStorage(Part.grammar.goalKey) private var goalGrammar = Part.grammar.defaultGoal
    @AppStorage(Part.usage.goalKey) private var goalUsage = Part.usage.defaultGoal
    @State private var page = 0

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                Group {
                    if page == 0 { languagePage } else { goalsPage }
                }
                .padding(.horizontal, 24)
                .padding(.top, 40)
                .padding(.bottom, 24)
                .frame(maxWidth: 560, alignment: .leading)
                .frame(maxWidth: .infinity)
                .id(page)
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                        removal: .move(edge: .leading).combined(with: .opacity)))
            }

            VStack(spacing: 12) {
                HStack(spacing: 6) {
                    ForEach(0..<2, id: \.self) { index in
                        Capsule()
                            .fill(index == page ? Theme.ink : Theme.line)
                            .frame(width: index == page ? 22 : 8, height: 8)
                    }
                }
                .animation(.snappy, value: page)
                Button(page == 0 ? "Continue" : "Start learning \(language.name)") {
                    if page == 0 {
                        withAnimation(.spring(duration: 0.45, bounce: 0.15)) { page = 1 }
                    } else {
                        onDone()
                    }
                }
                .buttonStyle(.plate)
                .disabled(page == 1 && goalWords + goalGrammar + goalUsage == 0)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
            .frame(maxWidth: 560)
        }
        .screenBackground()
    }

    private var languagePage: some View {
        VStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: 14) {
                PlateStripe(colors: Part.allCases.map(\.color), height: 10)
                    .frame(width: 120)
                Text("A language, a few minutes a day.")
                    .font(.stamp(.largeTitle))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Fremd splits each day into three parts: the words you'll meet most, the grammar that holds them together, and real texts and audio to use them on.")
                    .font(.body)
                    .foregroundStyle(Theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("What would you like to learn?")
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                ForEach(Language.allCases) { option in
                    Button {
                        language = option
                        Speaker.shared.say(option.greeting, in: option)
                    } label: {
                        HStack(spacing: 14) {
                            Text(option.rawValue.uppercased())
                                .font(.stamp(.headline, .heavy))
                                .foregroundStyle(language == option ? Theme.onYellow : Theme.ink)
                                .frame(width: 48, height: 48)
                                .background(language == option ? Theme.plateYellow : Theme.sunken, in: .circle)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(option.name)
                                    .font(.headline)
                                    .foregroundStyle(Theme.ink)
                                Text("\(option.nativeName) · \(option.greeting)")
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.inkSoft)
                            }
                            Spacer()
                            Image(systemName: language == option ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(language == option ? Theme.ink : Theme.line)
                        }
                        .padding(14)
                        .background(Theme.surface, in: .rect(cornerRadius: 20, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(language == option ? Theme.ink : .clear, lineWidth: 2))
                        .contentShape(.rect)
                    }
                    .buttonStyle(PressableStyle())
                    .sensoryFeedback(.selection, trigger: language)
                    .accessibilityAddTraits(language == option ? .isSelected : [])
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("Translations in")
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                PillPicker(selection: $native, options: NativeLanguage.allCases) { $0.nativeName }
            }
        }
    }

    private var goalsPage: some View {
        VStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Set your daily goals")
                    .font(.stamp(.largeTitle))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Meet all three in a day and your streak grows. You can change them anytime in Settings.")
                    .font(.body)
                    .foregroundStyle(Theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 12) {
                GoalStepper(part: .words, description: String(localized: "Flash cards of the \(Fmt.number(5_000)) most common words, spaced so they stick."), minutes: $goalWords)
                GoalStepper(part: .grammar, description: String(localized: "Short lessons that explain one idea, then practice it."), minutes: $goalGrammar)
                GoalStepper(part: .usage, description: String(localized: "News, book excerpts, radio and podcasts, with a quiz after."), minutes: $goalUsage)
            }

            HStack {
                Text("Every day")
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("\(goalWords + goalGrammar + goalUsage) min")
                    .font(.stamp(.title2, .heavy))
                    .foregroundStyle(Theme.ink)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: goalWords + goalGrammar + goalUsage)
            }
            .padding(.horizontal, 4)
        }
    }
}

private struct GoalStepper: View {
    let part: Part
    let description: String
    @Binding var minutes: Int

    private let steps = [0, 2, 5, 10, 15, 20, 30, 45, 60]

    var body: some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(part.color)
                .frame(width: 6)
                .padding(.vertical, 2)
            VStack(alignment: .leading, spacing: 3) {
                Text(part.title)
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                Text(description)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                Button { move(-1) } label: { Image(systemName: "minus") }
                    .buttonStyle(RoundIconButtonStyle(size: 32))
                    .disabled(minutes == steps.first)
                    .accessibilityLabel("Less")
                Text(minutes == 0 ? "Off" : "\(minutes)")
                    .font(.stamp(.headline, .heavy))
                    .foregroundStyle(minutes == 0 ? Theme.inkFaint : Theme.ink)
                    .monospacedDigit()
                    .frame(width: 34)
                    .contentTransition(.numericText())
                Button { move(1) } label: { Image(systemName: "plus") }
                    .buttonStyle(RoundIconButtonStyle(size: 32))
                    .disabled(minutes == steps.last)
                    .accessibilityLabel("More")
            }
        }
        .padding(14)
        .fixedSize(horizontal: false, vertical: true)
        .background(Theme.surface, in: .rect(cornerRadius: 20, style: .continuous))
        .sensoryFeedback(.selection, trigger: minutes)
        .accessibilityElement(children: .contain)
        .accessibilityValue(minutes == 0 ? "Off" : "\(minutes) minutes")
    }

    private func move(_ direction: Int) {
        let index = steps.firstIndex(of: minutes) ?? steps.firstIndex { $0 > minutes } ?? 0
        let next = min(max(0, index + direction), steps.count - 1)
        withAnimation(.snappy) { minutes = steps[next] }
    }
}
