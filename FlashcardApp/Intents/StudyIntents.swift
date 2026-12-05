//
//  StudyIntents.swift
//  FlashcardApp
//
//  App Intents that put the app in Siri, Spotlight and Shortcuts. `StartReviewIntent` lives in `Shared/StudyDeepLink.swift` because the
//  widget button uses it too. Intents read only the App Group snapshot or open a `kiokoto://` link: none opens Realm or the network.
//

import AppIntents
import Foundation

enum StudyIntentError: Error, CustomLocalizedStringResourceConvertible, Equatable {
    /// The app has not written a snapshot yet (it was never opened, or reading the study data failed): there is no true number to say.
    case noSnapshot

    var localizedStringResource: LocalizedStringResource {
        "Open the app to refresh your due cards."
    }
}

/// Says how many cards are due today without opening the app.
struct DueCountIntent: AppIntent {
    static let title: LocalizedStringResource = "Cards due today"
    static let description = IntentDescription("Tells you how many cards are due today.")

    /// The count at `now` from the stored snapshot (rolled over a midnight when the snapshot is from yesterday).
    static func dueCount(store: StudySnapshotStoring = StudySnapshotStore(), now: Date = Date(),
                         calendar: Calendar = .current) throws -> Int {
        guard let due = store.load()?.display(at: now, calendar: calendar)?.dueToday else { throw StudyIntentError.noSnapshot }
        return due
    }

    func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        let count = try Self.dueCount()
        return .result(value: count, dialog: IntentDialog("You have \(count) cards due today"))
    }
}

/// Opens the Dictionary tab and looks up `query`.
struct SearchDictionaryIntent: AppIntent {
    static let title: LocalizedStringResource = "Search dictionary"
    static let description = IntentDescription("Open the Dictionary and look up a word or phrase.")

    @Parameter(title: "Word", requestValueDialog: IntentDialog("What do you want to look up?"))
    var query: String

    static var parameterSummary: some ParameterSummary {
        Summary("Search the dictionary for \(\.$query)")
    }

    init() {}
    init(query: String) { self.query = query }

    /// The link this intent opens; a blank query still opens the Dictionary.
    static let supportedModes: IntentModes = .foreground(.immediate)

    static func link(for query: String) -> StudyDeepLink { .dictionarySearch(query: query) }

    @MainActor func perform() async throws -> some IntentResult {
        DeepLinkRouter.shared.handle(url: Self.link(for: query).url)
        return .result()
    }
}

struct FlashcardShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartReviewIntent(),
                    phrases: ["Start review in \(.applicationName)", "Review my cards in \(.applicationName)"],
                    shortTitle: "Start review", systemImageName: "rectangle.stack.fill")
        AppShortcut(intent: DueCountIntent(),
                    phrases: ["How many cards are due in \(.applicationName)", "Cards due today in \(.applicationName)"],
                    shortTitle: "Cards due today", systemImageName: "number.circle.fill")
        AppShortcut(intent: SearchDictionaryIntent(),
                    phrases: ["Search the dictionary in \(.applicationName)", "Look up a word in \(.applicationName)"],
                    shortTitle: "Search dictionary", systemImageName: "character.book.closed.fill")
    }
}
