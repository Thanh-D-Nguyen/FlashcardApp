import Foundation

enum OnboardingStep: Int, CaseIterable, Equatable {
    case goal = 0
    case level = 1
    case schedule = 2
    case summary = 3

    var stepNumber: Int { rawValue + 1 }
    static var totalSteps: Int { allCases.count }

    var previous: OnboardingStep? {
        OnboardingStep(rawValue: rawValue - 1)
    }

    var next: OnboardingStep? {
        OnboardingStep(rawValue: rawValue + 1)
    }
}

enum OnboardingGoal: String, CaseIterable, Equatable {
    case exam = "exam"
    case lifeAndWork = "life_work"
    case travel = "travel"

    var title: String {
        switch self {
        case .exam:
            return NSLocalizedString("Pass JLPT / BJT", comment: "Onboarding goal option: exam preparation")
        case .lifeAndWork:
            return NSLocalizedString("Live or work in Japan", comment: "Onboarding goal option: life and work in Japan")
        case .travel:
            return NSLocalizedString("Travel to Japan", comment: "Onboarding goal option: traveling to Japan")
        }
    }

    var subtitle: String {
        switch self {
        case .exam:
            return NSLocalizedString("Structured lessons and spaced repetition for exams", comment: "Onboarding goal subtitle: exam")
        case .lifeAndWork:
            return NSLocalizedString("Daily expressions, workplace words and polite Japanese", comment: "Onboarding goal subtitle: life and work")
        case .travel:
            return NSLocalizedString("Essential phrases, signs and everyday conversations", comment: "Onboarding goal subtitle: travel")
        }
    }

    var symbolName: String {
        switch self {
        case .exam: return "graduationcap.fill"
        case .lifeAndWork: return "briefcase.fill"
        case .travel: return "airplane"
        }
    }

    var accessibilityIdentifier: String {
        "onboarding_goal_\(rawValue)"
    }
}

enum OnboardingLevel: String, CaseIterable, Equatable {
    case n5 = "N5"
    case n4 = "N4"
    case n3 = "N3"
    case n2 = "N2"
    case n1 = "N1"
    case unknown = "unknown"

    var badgeText: String {
        switch self {
        case .n5, .n4, .n3, .n2, .n1: return rawValue
        case .unknown: return "?"
        }
    }

    var title: String {
        switch self {
        case .n5:
            return NSLocalizedString("N5 · Beginner", comment: "Onboarding level option")
        case .n4:
            return NSLocalizedString("N4 · Elementary", comment: "Onboarding level option")
        case .n3:
            return NSLocalizedString("N3 · Intermediate", comment: "Onboarding level option")
        case .n2:
            return NSLocalizedString("N2 · Upper-intermediate", comment: "Onboarding level option")
        case .n1:
            return NSLocalizedString("N1 · Advanced", comment: "Onboarding level option")
        case .unknown:
            return NSLocalizedString("Not sure yet", comment: "Onboarding level option when learner does not know their level")
        }
    }

    var shortTitle: String {
        switch self {
        case .n5, .n4, .n3, .n2, .n1:
            return rawValue
        case .unknown:
            return NSLocalizedString("Not sure yet", comment: "Onboarding level short label when unknown")
        }
    }

    var subtitle: String {
        switch self {
        case .n5:
            return NSLocalizedString("Just starting out with hiragana and basics", comment: "Onboarding level description for N5")
        case .n4:
            return NSLocalizedString("Simple daily conversations and basic kanji", comment: "Onboarding level description for N4")
        case .n3:
            return NSLocalizedString("Everyday reading, news and workplace basics", comment: "Onboarding level description for N3")
        case .n2:
            return NSLocalizedString("Business Japanese, articles and meetings", comment: "Onboarding level description for N2")
        case .n1:
            return NSLocalizedString("Nuanced expressions and complex texts", comment: "Onboarding level description for N1")
        case .unknown:
            return NSLocalizedString("Start from N5 and adjust anytime", comment: "Onboarding level description when unsure")
        }
    }

    /// Real curriculum level code supported by `BJTLessonAPI` (`J5`…`J1`).
    var bjtLevelCode: String {
        switch self {
        case .n5, .unknown: return "J5"
        case .n4: return "J4"
        case .n3: return "J3"
        case .n2: return "J2"
        case .n1: return "J1"
        }
    }

    /// Level stored in `DayJourneyStore` (`N5`…`N1`).
    var dayJourneyLevel: String {
        switch self {
        case .n5, .unknown: return "N5"
        case .n4: return "N4"
        case .n3: return "N3"
        case .n2: return "N2"
        case .n1: return "N1"
        }
    }

    var accessibilityIdentifier: String {
        "onboarding_level_\(rawValue.lowercased())"
    }
}

enum OnboardingDailyMinutes: Int, CaseIterable, Equatable {
    case five = 5
    case ten = 10
    case twenty = 20

    var title: String {
        String.localizedStringWithFormat(
            NSLocalizedString("%lld min", comment: "Short daily study duration in minutes"),
            rawValue
        )
    }

    var longTitle: String {
        String.localizedStringWithFormat(
            NSLocalizedString("%lld min / day", comment: "Daily study goal summary"),
            rawValue
        )
    }

    var subtitle: String {
        switch self {
        case .five:
            return NSLocalizedString("Gentle", comment: "Daily study pace label for 5 minutes")
        case .ten:
            return NSLocalizedString("Recommended", comment: "Daily study pace label for 10 minutes")
        case .twenty:
            return NSLocalizedString("Focused", comment: "Daily study pace label for 20 minutes")
        }
    }

    /// Maps into `TodayBudget`'s supported session lengths without modifying Today's allowed bounds.
    var todayBudgetMinutes: Int {
        switch self {
        case .five: return 5
        case .ten, .twenty: return 10
        }
    }

    var accessibilityIdentifier: String {
        "onboarding_minutes_\(rawValue)"
    }
}

enum OnboardingReminderState: Equatable {
    case pending
    case enabled(hour: Int)
    case denied(hour: Int)
}

enum OnboardingStartDestination: Equatable {
    case today
    case studyDeck(deckID: String, deckName: String, cardCount: Int)
    case lessonReader(slug: String, title: String, levelCode: String)
    case travelStarter
    case createDeck
}

struct OnboardingDraft: Equatable {
    static let defaultReminderHour = 19
    static let quickReminderHours = [8, 12, 19, 21]

    var goal: OnboardingGoal?
    var level: OnboardingLevel?
    var dailyMinutes: OnboardingDailyMinutes = .ten
    var reminderHour: Int = OnboardingDraft.defaultReminderHour
    var reminderState: OnboardingReminderState = .pending

    static func formattedHour(_ hour: Int) -> String {
        String(format: "%02d:00", max(0, min(23, hour)))
    }
}

struct OnboardingViewState: Equatable {
    let step: OnboardingStep
    let draft: OnboardingDraft
    let isRequestingPermission: Bool
    let canContinue: Bool
    let startDestination: OnboardingStartDestination
    let startPreviewTitle: String
    let startPreviewDetail: String
    var isLoadingStarter = false
}
