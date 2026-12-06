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
    private let processArguments: () -> [String]
    private let processEnvironment: () -> [String: String]

    init(realmService: RealmService = .shared,
         onboarding: OnboardingInteractorInterface = OnboardingInteractor(),
         preferences: UserPreferencesInterface = UserDefaultsPreferences.shared,
         processArguments: @escaping () -> [String] = { ProcessInfo.processInfo.arguments },
         processEnvironment: @escaping () -> [String: String] = { ProcessInfo.processInfo.environment }) {
        self.realmService = realmService
        self.onboarding = onboarding
        self.preferences = preferences
        self.processArguments = processArguments
        self.processEnvironment = processEnvironment
    }

    static func isRunningUnderAutomatedTests(environment: [String: String]) -> Bool {
        if environment["XCTestConfigurationFilePath"] != nil
            || environment["XCTestBundlePath"] != nil
            || environment["XCTestSessionIdentifier"] != nil {
            return true
        }
        if let dyld = environment["DYLD_INSERT_LIBRARIES"],
           dyld.contains("XCTTargetBootstrapInject") || dyld.contains("XCTAutomationSupport") {
            return true
        }
        return false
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
        let arguments = processArguments()
        if arguments.contains("-ResetOnboarding") {
            preferences.hasCompletedOnboarding = false
            return true
        }
        if arguments.contains("-ShowOnboarding") {
            return onboarding.shouldShowOnboarding()
        }
        if arguments.contains("-SkipOnboarding")
            || arguments.contains("-InitialTab")
            || arguments.contains("-OpenStudyReminder")
            || arguments.contains("-OpenDeepLink") {
            return false
        }
        if Self.isRunningUnderAutomatedTests(environment: processEnvironment()) {
            return false
        }
        #endif
        if DeepLinkRouter.shared.pending != nil {
            return false
        }
        return onboarding.shouldShowOnboarding()
    }
}
