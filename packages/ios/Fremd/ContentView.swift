//
//  ContentView.swift
//  Fremd
//
//  Tabs: Today, Words, Grammar, Usage and Progress.
//

import SwiftUI
import SwiftData

enum AppTab: Hashable {
    case today, words, grammar, usage, progress
}

struct ContentView: View {
    @Environment(ContentLibrary.self) private var library
    @AppStorage(SettingsKey.language) private var language: Language = .es
    @AppStorage(SettingsKey.onboarded) private var onboarded = false
    @AppStorage(SettingsKey.nativeLanguage) private var native: NativeLanguage = .systemDefault
    @State private var tab: AppTab = DebugLaunch.initialTab

    var body: some View {
        Group {
            if onboarded {
                TabView(selection: $tab) {
                    Tab("Today", systemImage: "sun.max", value: AppTab.today) {
                        TodayView()
                    }
                    Tab("Words", systemImage: Part.words.symbol, value: AppTab.words) {
                        WordsView()
                    }
                    Tab("Grammar", systemImage: Part.grammar.symbol, value: AppTab.grammar) {
                        GrammarView()
                    }
                    Tab("Usage", systemImage: Part.usage.symbol, value: AppTab.usage) {
                        UsageView()
                    }
                    Tab("Progress", systemImage: "chart.line.uptrend.xyaxis", value: AppTab.progress) {
                        ProgressScreen()
                    }
                }
                .tint(Theme.tint)
                // Content text is read in the native language when a view draws it, so a
                // change of language redraws every screen.
                .id(native)
                .transition(.opacity)
            } else {
                OnboardingView {
                    withAnimation(.snappy) { onboarded = true }
                }
                .transition(.opacity)
            }
        }
        .onChange(of: language, initial: true) { _, new in library.switchTo(new) }
    }
}

/// Debug-only launch arguments for jumping straight to a screen (`-screen words`).
enum DebugLaunch {
    static var screen: String? {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let index = args.firstIndex(of: "-screen"), index + 1 < args.count { return args[index + 1] }
        #endif
        return nil
    }

    /// The number after a launch argument, as in `-step 3`.
    static func number(_ name: String) -> Int? {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let index = args.firstIndex(of: name), index + 1 < args.count { return Int(args[index + 1]) }
        #endif
        return nil
    }

    /// The text after a launch argument, as in `-lookup coches`.
    static func value(_ name: String) -> String? {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let index = args.firstIndex(of: name), index + 1 < args.count { return args[index + 1] }
        #endif
        return nil
    }

    static func flag(_ name: String) -> Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains(name)
        #else
        return false
        #endif
    }

    static var initialTab: AppTab {
        switch screen {
        case "words": .words
        case "grammar": .grammar
        case "usage": .usage
        case "progress": .progress
        default: .today
        }
    }
}

#Preview {
    ContentView()
        .environment(ContentLibrary(language: .es))
        .modelContainer(DemoData.previewContainer)
}
