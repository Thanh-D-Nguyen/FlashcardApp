//
//  StartUpInteractor.swift
//  SnackOverflowApp
//
//  Created by タイン・グエン on 2023/01/09.
//  Copyright (c) 2023 ___ORGANIZATIONNAME___. All rights reserved.
//
//

import Foundation

protocol StartUpInteractorInterface: AnyObject {
    /// Opens and migrates the local Realm store, then starts sync. Both callbacks run on the main thread.
    func prepareDatabase(onComplete: @escaping () -> Void, onError: @escaping (AppError) -> Void)
    func shouldShowOnboarding() -> Bool
}

extension StartUpInteractorInterface {
    func shouldShowOnboarding() -> Bool { false }
}

final class StartUpInteractor {
    private let realmService: RealmService
    private let onboarding: OnboardingInteractorInterface
    private let preferences: UserPreferencesInterface

    init(realmService: RealmService = .shared,
         onboarding: OnboardingInteractorInterface = OnboardingInteractor(),
         preferences: UserPreferencesInterface = UserDefaultsPreferences.shared) {
        self.realmService = realmService
        self.onboarding = onboarding
        self.preferences = preferences
    }
}

extension StartUpInteractor: StartUpInteractorInterface {
    func prepareDatabase(onComplete: @escaping () -> Void, onError: @escaping (AppError) -> Void) {
        realmService.configuration(onComplete: {
            #if DEBUG
            DebugFixtures.seedCardsIfRequested()
            #endif
            SyncCoordinator.shared.start()
            onComplete()
        }, onError: onError)
    }

    func shouldShowOnboarding() -> Bool {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-ResetOnboarding") {
            preferences.hasCompletedOnboarding = false
            return true
        }
        if arguments.contains("-SkipOnboarding")
            || arguments.contains("-InitialTab")
            || arguments.contains("-OpenStudyReminder")
            || arguments.contains("-OpenDeepLink") {
            return false
        }
        #endif
        if DeepLinkRouter.shared.pending != nil {
            return false
        }
        return onboarding.shouldShowOnboarding()
    }
}
