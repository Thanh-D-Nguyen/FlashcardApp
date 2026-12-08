import UIKit

protocol TodayWireframeInterface: AnyObject {
    func showStudy(deckId: String, cardIDs: [String]?)
    func showStudy(deckId: String, cardIDs: [String]?, onFirstSavedAttempt: (() -> Void)?)
    /// The whole flow for a new deck (type it or generate it); `onFinish` runs when a deck may have been made or the flow was left.
    func showCreateDeck(onFinish: @escaping () -> Void)
    func showDeckChooser(_ choices: [TodayDeckChoice], selectedID: String?, onSelect: @escaping (String) -> Void)
    func showPlannedStudy(deckID: String, cardIDs: [String]?, reportsDueCount: Bool)
    func resumeReview(_ checkpoint: StudyCheckpoint)
    func showTrialOnboarding()
    func showWeeklyProgress(_ progress: TodayWeeklyProgress, decks: [TodayDeckChoice], plan: TodayExamPlan?,
                            now: Date, calendar: Calendar, estimate: @escaping (TodayExamPlan) -> Int?, save: @escaping (TodayExamPlan?) -> Void)
    func showBudgetChooser(current: Int, offersShortReview: Bool, onShortReview: @escaping () -> Void, onSelect: @escaping (Int) -> Void)
    func showBudgetChooser(current: Int, onSelect: @escaping (Int) -> Void)
    func showLevels()
    func showScenarios()
    /// One structured lesson, opened from the lesson slot.
    func showLesson(slug: String, title: String)
    func showFeaturedCard(_ card: TodayFeaturedCard, imageCredit: String?)
    /// One Daily Radar card, read in the app.
    func showRadarCard(_ item: DailyRadarItem)
    /// Deck chooser for saving words/expressions from a Radar or Life card.
    func showSaveDeckChooser(_ choices: [TodayDeckChoice], newDeckTitle: String?, onSelect: @escaping (DictionaryDeckTarget) -> Void)
    func showLifeLesson(cityID: String, lesson: LifeLesson)
    func showLifeLesson(cityID: String, lesson: LifeLesson, onPracticeCompleted: (() -> Void)?)
    func showCityChooser(selectedID: String, onSelect: @escaping (String) -> Void)
    /// The system page of this app's settings, where the learner can allow the location again.
    func openAppSettings()
}

extension TodayWireframeInterface {
    func showPlannedStudy(deckID: String, cardIDs: [String]?, reportsDueCount: Bool) { showStudy(deckId: deckID, cardIDs: cardIDs) }
    func resumeReview(_ checkpoint: StudyCheckpoint) {}
    func showTrialOnboarding() {}
    func showWeeklyProgress(_ progress: TodayWeeklyProgress, decks: [TodayDeckChoice], plan: TodayExamPlan?,
                            now: Date, calendar: Calendar, estimate: @escaping (TodayExamPlan) -> Int?, save: @escaping (TodayExamPlan?) -> Void) {}
    func showBudgetChooser(current: Int, offersShortReview: Bool, onShortReview: @escaping () -> Void, onSelect: @escaping (Int) -> Void) {
        showBudgetChooser(current: current, onSelect: onSelect)
    }
    func showFeaturedCard(_ card: TodayFeaturedCard, imageCredit: String?) {}

    func showStudy(deckId: String, cardIDs: [String]?, onFirstSavedAttempt: (() -> Void)?) {
        showStudy(deckId: deckId, cardIDs: cardIDs)
    }

    func showLifeLesson(cityID: String, lesson: LifeLesson, onPracticeCompleted: (() -> Void)?) {
        showLifeLesson(cityID: cityID, lesson: lesson)
    }

    func showSaveDeckChooser(_ choices: [TodayDeckChoice], newDeckTitle: String?, onSelect: @escaping (DictionaryDeckTarget) -> Void) {}
}

final class TodayWireframe: BaseWireframe<TodayViewController> {
    private let clock = SystemDaypartProvider()

    init() {
        let controller = TodayViewController()
        super.init(viewController: controller)
        controller.title = MainTab.today.title
        controller.tabBarItem = MainTab.today.tabBarItem
        let clock = self.clock
        let presenter = TodayPresenter(interactor: TodayInteractor(calendar: clock.calendar), wireframe: self,
                                    daypartProvider: clock,
                                    life: TodayLifeHubLoader(weather: TodayLifeLoader(), now: { clock.now() }, calendar: clock.calendar),
                                    lessons: TodayLessonSlotProvider(),
                                    streak: TodayStreakLoader(now: { clock.now() }, calendar: { clock.calendar }),
                                    radar: TodayRadarLoader(now: { clock.now() }, calendar: { clock.calendar }))
        presenter.view = controller
        controller.presenter = presenter
    }
}

extension TodayWireframe: TodayWireframeInterface {
    func showRadarCard(_ item: DailyRadarItem) {
        let detail = DailyRadarCardViewController(item: item, date: clock.now(), calendar: clock.calendar) { [weak self] destination in
            switch destination {
            case .scenarios: self?.showScenarios()
            case .levels: self?.showLevels()
            }
        }
        navigationController?.pushViewController(detail, animated: true)
    }

    func showSaveDeckChooser(_ choices: [TodayDeckChoice], newDeckTitle: String?, onSelect: @escaping (DictionaryDeckTarget) -> Void) {
        let sheet = UIAlertController(title: NSLocalizedString("Save words to", comment: "Deck chooser title"), message: nil, preferredStyle: .actionSheet)
        if let newDeckTitle {
            sheet.addAction(UIAlertAction(title: newDeckTitle, style: .default) { _ in onSelect(.newDictionaryDeck) })
        }
        for choice in choices {
            let cards = String.localizedStringWithFormat(NSLocalizedString("%lld cards", comment: ""), choice.cardCount)
            sheet.addAction(UIAlertAction(title: "\(choice.name) · \(cards)", style: .default) { _ in onSelect(.existing(deckID: choice.id)) })
        }
        sheet.addAction(UIAlertAction(title: NSLocalizedString("Cancel", comment: ""), style: .cancel))
        present(sheet)
    }

    func showStudy(deckId: String, cardIDs: [String]?) {
        showStudy(deckId: deckId, cardIDs: cardIDs, onFirstSavedAttempt: nil)
    }

    func showStudy(deckId: String, cardIDs: [String]?, onFirstSavedAttempt: (() -> Void)?) {
        navigationController?.pushWireframe(CardStudyWireframe(deckId: deckId, cardIDs: cardIDs, onFirstSavedAttempt: onFirstSavedAttempt))
    }

    func showCreateDeck(onFinish: @escaping () -> Void) {
        NewDeckFlow.presentCompleteFlow(from: viewController, onFinish: onFinish)
    }

    func showDeckChooser(_ choices: [TodayDeckChoice], selectedID: String?, onSelect: @escaping (String) -> Void) {
        let sheet = UIAlertController(title: NSLocalizedString("Study deck", comment: ""), message: nil, preferredStyle: .actionSheet)
        for choice in choices {
            let cards = String.localizedStringWithFormat(NSLocalizedString("%lld cards", comment: ""), choice.cardCount)
            let mark = choice.id == selectedID ? "✓ " : ""
            sheet.addAction(UIAlertAction(title: "\(mark)\(choice.name) · \(cards)", style: .default) { _ in onSelect(choice.id) })
        }
        sheet.addAction(UIAlertAction(title: NSLocalizedString("Cancel", comment: ""), style: .cancel))
        present(sheet)
    }

    func showPlannedStudy(deckID: String, cardIDs: [String]?, reportsDueCount: Bool) {
        navigationController?.pushWireframe(CardStudyWireframe(deckId: deckID, cardIDs: cardIDs, resumeEnabled: true,
                                                                reportsDueCount: reportsDueCount),
                                            animated: !UIAccessibility.isReduceMotionEnabled)
    }

    func resumeReview(_ checkpoint: StudyCheckpoint) {
        navigationController?.pushWireframe(CardStudyWireframe(deckId: checkpoint.deckID, checkpoint: checkpoint, resumeEnabled: true),
                                            animated: !UIAccessibility.isReduceMotionEnabled)
    }

    func showTrialOnboarding() {
        navigationController?.pushWireframe(OnboardingWireframe(isTrial: true), animated: !UIAccessibility.isReduceMotionEnabled)
    }

    func showWeeklyProgress(_ progress: TodayWeeklyProgress, decks: [TodayDeckChoice], plan: TodayExamPlan?,
                            now: Date, calendar: Calendar, estimate: @escaping (TodayExamPlan) -> Int?, save: @escaping (TodayExamPlan?) -> Void) {
        let screen = TodayWeeklyProgressViewController(progress: progress, decks: decks, plan: plan, now: now,
                                                        calendar: calendar, estimate: estimate, save: save)
        navigationController?.pushViewController(screen, animated: !UIAccessibility.isReduceMotionEnabled)
    }

    static func returnToToday(from controller: UIViewController) {
        guard let navigation = controller.navigationController,
              let tabs = controller.tabBarController as? MainTabbarController,
              let today = tabs.viewControllers?[MainTab.today.rawValue] as? UINavigationController else {
            controller.navigationController?.popViewController(animated: !UIAccessibility.isReduceMotionEnabled)
            return
        }
        if navigation === today {
            today.popToRootViewController(animated: !UIAccessibility.isReduceMotionEnabled)
        } else {
            navigation.popViewController(animated: false)
            today.popToRootViewController(animated: false)
            tabs.selectedIndex = MainTab.today.rawValue
        }
    }

    func showBudgetChooser(current: Int, onSelect: @escaping (Int) -> Void) {
        showBudgetChooser(current: current, offersShortReview: false, onShortReview: {}, onSelect: onSelect)
    }

    func showBudgetChooser(current: Int, offersShortReview: Bool, onShortReview: @escaping () -> Void, onSelect: @escaping (Int) -> Void) {
        let sheet = UIAlertController(title: NSLocalizedString("Session length", comment: ""),
                                      message: NSLocalizedString("Time is an estimate, not a countdown.", comment: ""), preferredStyle: .actionSheet)
        if offersShortReview {
            let title = String(format: NSLocalizedString("Review %lld cards", comment: ""), locale: AppLanguage.current.locale, 5)
            sheet.addAction(UIAlertAction(title: title, style: .default) { _ in onShortReview() })
        }
        for minutes in TodayBudget.allowedMinutes {
            let mark = minutes == current ? "✓ " : ""
            sheet.addAction(UIAlertAction(title: mark + String.localizedStringWithFormat(NSLocalizedString("%lld minutes", comment: ""), minutes),
                                          style: .default) { _ in onSelect(minutes) })
        }
        sheet.addAction(UIAlertAction(title: NSLocalizedString("Cancel", comment: ""), style: .cancel))
        present(sheet)
    }

    func showLevels() {
        navigationController?.pushWireframe(HomeWireframe())
    }

    func showScenarios() {
        navigationController?.pushWireframe(ScenarioListWireframe())
    }

    func showFeaturedCard(_ card: TodayFeaturedCard, imageCredit: String?) {
        let detail = TodayFeaturedCardViewController(featured: card, imageCredit: imageCredit)
        navigationController?.pushViewController(detail, animated: !UIAccessibility.isReduceMotionEnabled)
    }

    func showLesson(slug: String, title: String) {
        navigationController?.pushWireframe(LessonReaderWireframe(slug: slug, title: title),
                                            animated: !UIAccessibility.isReduceMotionEnabled)
    }

    func showLifeLesson(cityID: String, lesson: LifeLesson) {
        showLifeLesson(cityID: cityID, lesson: lesson, onPracticeCompleted: nil)
    }

    func showLifeLesson(cityID: String, lesson: LifeLesson, onPracticeCompleted: (() -> Void)?) {
        navigationController?.pushWireframe(LifeLessonWireframe(cityID: cityID, lesson: lesson, onPracticeCompleted: onPracticeCompleted))
    }

    func showCityChooser(selectedID: String, onSelect: @escaping (String) -> Void) {
        let language = AppLanguage.current
        let sheet = UIAlertController(title: NSLocalizedString("Today's weather", comment: "City chooser title"),
                                      message: NSLocalizedString("Choose a city. Your location is never used.", comment: ""), preferredStyle: .actionSheet)
        for city in LifeCity.all {
            let mark = city.id == selectedID ? "✓ " : ""
            sheet.addAction(UIAlertAction(title: mark + city.displayName(language), style: .default) { _ in onSelect(city.id) })
        }
        sheet.addAction(UIAlertAction(title: NSLocalizedString("Cancel", comment: ""), style: .cancel))
        present(sheet)
    }

    func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    private func present(_ sheet: UIAlertController) {
        // On iPhone it is the system's own sheet; only a wide screen needs an anchor.
        if viewController.traitCollection.userInterfaceIdiom == .pad {
            sheet.popoverPresentationController?.sourceView = viewController.view
            sheet.popoverPresentationController?.sourceRect = CGRect(x: viewController.view.bounds.midX, y: viewController.view.bounds.midY, width: 0, height: 0)
        }
        viewController.present(sheet, animated: true)
    }
}
