//
//  FremdApp.swift
//  Fremd
//

import SwiftUI
import SwiftData

@main
struct FremdApp: App {
    /// Launched with `-demo`: three weeks of sample history in a throwaway store.
    static var isDemo: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-demo")
        #else
        false
        #endif
    }

    static let schema = Schema([
        WordCard.self,
        ReviewLog.self,
        PracticeLog.self,
        StreakDay.self,
        LessonRecord.self,
        UsageRecord.self,
    ])

    @State private var library: ContentLibrary
    private let container: ModelContainer

    init() {
        SettingsKey.register()
        let demo = Self.isDemo
        #if DEBUG
        if demo || ProcessInfo.processInfo.arguments.contains("-skipOnboarding") {
            UserDefaults.standard.set(true, forKey: SettingsKey.onboarded)
        }
        if ProcessInfo.processInfo.arguments.contains("-onboarding") {
            UserDefaults.standard.set(false, forKey: SettingsKey.onboarded)
        }
        #endif
        let language = Language(rawValue: UserDefaults.standard.string(forKey: SettingsKey.language) ?? "") ?? .es
        do {
            let configuration = ModelConfiguration(schema: Self.schema, isStoredInMemoryOnly: demo)
            container = try ModelContainer(for: Self.schema, configurations: [configuration])
        } catch {
            fatalError("Could not create the store: \(error)")
        }
        #if DEBUG
        if demo { DemoData.seed(into: container.mainContext, language: language) }
        #endif
        _library = State(initialValue: ContentLibrary(language: language))
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(library)
        }
        .modelContainer(container)
    }
}
