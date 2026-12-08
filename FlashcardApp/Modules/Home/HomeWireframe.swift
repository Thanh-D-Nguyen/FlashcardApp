import UIKit

protocol HomeWireframeInterface: AnyObject {
    func showLevel(_ level: BJTLevelDTO, kind: HomeContentKind)
    func showEntry(_ entry: LevelEntry, level: BJTLevelDTO)
    func showLessons(level: BJTLevelDTO)
    func showKanjiPreview(_ rows: [HomeRow], save: @escaping () throws -> J4KanjiStudyGroup)
}

final class HomeWireframe: BaseWireframe<HomeViewController>, HomeWireframeInterface {
    init(level: BJTLevelDTO? = nil, kind: HomeContentKind = .vocabulary) {
        let controller = HomeViewController()
        super.init(viewController: controller)
        controller.title = level?.localizedName(for: .current) ?? NSLocalizedString("Levels", comment: "")
        controller.presenter = HomePresenter(interactor: HomeInteractor(), wireframe: self, level: level, kind: kind)
    }

    func showLevel(_ level: BJTLevelDTO, kind: HomeContentKind) {
        let controller = HomeWireframe(level: level, kind: kind).viewController
        if let navigationController {
            if !UIAccessibility.isReduceMotionEnabled {
                controller.preferredTransition = .zoom { [weak self] _ in
                    self?.viewController.transitionSourceView(forLevelCode: level.code)
                }
            }
            navigationController.pushViewController(controller, animated: true)
        } else {
            let navigation = UINavigationController(rootViewController: controller)
            controller.navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .close,
                primaryAction: UIAction { [weak navigation] _ in navigation?.dismiss(animated: true) })
            viewController.present(navigation, animated: true)
        }
    }

    func showEntry(_ entry: LevelEntry, level: BJTLevelDTO) {
        navigationController?.pushWireframe(LevelEntryDetailWireframe(entry: entry, level: level))
    }

    func showKanjiPreview(_ rows: [HomeRow], save: @escaping () throws -> J4KanjiStudyGroup) {
        let preview = J4KanjiPreviewViewController(rows: rows)
        preview.cancel = { [weak preview] in preview?.dismiss(animated: true) }
        preview.save = { [weak self, weak preview] in
            guard let self, let preview else { return }
            do {
                let outcome = try save()
                let locale = AppLanguage.current.locale
                let message = String(format: NSLocalizedString("Added: %1$@. Already saved: %2$@.", comment: ""),
                                     outcome.added.formatted(.number.locale(locale)),
                                     outcome.alreadySaved.formatted(.number.locale(locale)))
                let alert = UIAlertController(title: NSLocalizedString("J4 group saved", comment: ""), message: message, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: NSLocalizedString("Done", comment: ""), style: .cancel) { [weak preview] _ in
                    preview?.dismiss(animated: true)
                })
                alert.addAction(UIAlertAction(title: NSLocalizedString("Study now", comment: ""), style: .default) { [weak self, weak preview] _ in
                    preview?.dismiss(animated: true) { [weak self] in
                        self?.navigationController?.pushWireframe(CardStudyWireframe(deckId: outcome.deckID, cardIDs: outcome.cardIDs))
                    }
                })
                preview.present(alert, animated: true)
            } catch {
                let alert = UIAlertController(title: NSLocalizedString("Couldn’t save the J4 group", comment: ""),
                                              message: error.localizedDescription, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: NSLocalizedString("OK", comment: ""), style: .cancel))
                preview.present(alert, animated: true)
            }
        }
        viewController.present(UINavigationController(rootViewController: preview), animated: true)
    }

    func showLessons(level: BJTLevelDTO) {
        navigationController?.pushWireframe(LessonListWireframe(level: level))
    }
}
