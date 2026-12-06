//
//  UserPreferences.swift
//  FlashcardApp
//
//  Created by Claude on 2026/09/07.
//

import Foundation
import UserNotifications

protocol UserPreferencesInterface: AnyObject {
    var appearance: String { get set }
    /// `LanguageOption` raw value: "system" or a language code.
    var language: String { get set }
    var isNotificationEnabled: Bool { get set }
    var reminderHour: Int { get set }
    var notificationAuthorizationStatus: UNAuthorizationStatus { get set }
    var isSoundEnabled: Bool { get set }
    var hasCompletedOnboarding: Bool { get set }
    /// `OnboardingGoal` raw value, or nil if not chosen yet.
    var studyGoal: String? { get set }
    /// `OnboardingLevel` raw value ("N5"..."N1" or "unknown"), or nil if not chosen yet.
    var studyLevel: String? { get set }
    /// Daily study minute goal (5, 10, or 20), or nil if not chosen yet.
    var dailyGoalMinutes: Int? { get set }
}

extension UserPreferencesInterface {
    var hasCompletedOnboarding: Bool {
        get { false }
        set {}
    }
    var studyGoal: String? {
        get { nil }
        set {}
    }
    var studyLevel: String? {
        get { nil }
        set {}
    }
    var dailyGoalMinutes: Int? {
        get { nil }
        set {}
    }
}

final class UserDefaultsPreferences: UserPreferencesInterface {

    static let shared = UserDefaultsPreferences()

    private let defaults: UserDefaults

    enum Keys {
        static let appearance = "com.flashcardapp.settings.appearance"
        static let language = "com.flashcardapp.settings.language"
        static let notification = "com.flashcardapp.settings.notification"
        static let reminderHour = "com.flashcardapp.settings.reminderHour"
        static let notificationAuthStatus = "com.flashcardapp.settings.notificationAuthStatus"
        static let sound = "com.flashcardapp.settings.sound"
        static let onboardingCompleted = "com.flashcardapp.onboarding.completed"
        static let studyGoal = "com.flashcardapp.settings.studyGoal"
        static let studyLevel = "com.flashcardapp.settings.studyLevel"
        static let dailyGoalMinutes = "com.flashcardapp.settings.dailyGoalMinutes"
        /// The key iOS itself reads for the app's language list at launch.
        static let appleLanguages = "AppleLanguages"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var appearance: String {
        get { defaults.string(forKey: Keys.appearance) ?? AppearanceOption.system.rawValue }
        set { defaults.set(newValue, forKey: Keys.appearance) }
    }

    var language: String {
        get { defaults.string(forKey: Keys.language) ?? LanguageOption.system.rawValue }
        set {
            let option = LanguageOption.resolve(newValue)
            defaults.set(option.rawValue, forKey: Keys.language)
            // The bundle's language is fixed when the app launches, so this takes effect on the next launch.
            if let languages = option.appleLanguages {
                defaults.set(languages, forKey: Keys.appleLanguages)
            } else {
                defaults.removeObject(forKey: Keys.appleLanguages)
            }
        }
    }

    var isNotificationEnabled: Bool {
        get { defaults.bool(forKey: Keys.notification) }
        set { defaults.set(newValue, forKey: Keys.notification) }
    }

    var reminderHour: Int {
        get {
            guard let stored = defaults.object(forKey: Keys.reminderHour) as? Int,
                  (0..<24).contains(stored) else { return 19 }
            return stored
        }
        set { if (0..<24).contains(newValue) { defaults.set(newValue, forKey: Keys.reminderHour) } }
    }

    var notificationAuthorizationStatus: UNAuthorizationStatus {
        get {
            let raw = defaults.integer(forKey: Keys.notificationAuthStatus)
            return UNAuthorizationStatus(rawValue: raw) ?? .notDetermined
        }
        set { defaults.set(newValue.rawValue, forKey: Keys.notificationAuthStatus) }
    }

    var isSoundEnabled: Bool {
        get { defaults.object(forKey: Keys.sound) == nil || defaults.bool(forKey: Keys.sound) }
        set { defaults.set(newValue, forKey: Keys.sound) }
    }

    var hasCompletedOnboarding: Bool {
        get { defaults.bool(forKey: Keys.onboardingCompleted) }
        set { defaults.set(newValue, forKey: Keys.onboardingCompleted) }
    }

    var studyGoal: String? {
        get { defaults.string(forKey: Keys.studyGoal) }
        set {
            if let newValue {
                defaults.set(newValue, forKey: Keys.studyGoal)
            } else {
                defaults.removeObject(forKey: Keys.studyGoal)
            }
        }
    }

    var studyLevel: String? {
        get { defaults.string(forKey: Keys.studyLevel) }
        set {
            if let newValue {
                defaults.set(newValue, forKey: Keys.studyLevel)
            } else {
                defaults.removeObject(forKey: Keys.studyLevel)
            }
        }
    }

    var dailyGoalMinutes: Int? {
        get {
            guard let stored = defaults.object(forKey: Keys.dailyGoalMinutes) as? Int,
                  [5, 10, 20].contains(stored) else { return nil }
            return stored
        }
        set {
            if let newValue, [5, 10, 20].contains(newValue) {
                defaults.set(newValue, forKey: Keys.dailyGoalMinutes)
            } else {
                defaults.removeObject(forKey: Keys.dailyGoalMinutes)
            }
        }
    }
}
