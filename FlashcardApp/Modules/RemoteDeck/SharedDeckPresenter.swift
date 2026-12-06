import Foundation
import RxSwift

struct SharedDeckSample: Equatable {
    let id: String?
    let text: String
}

struct SharedDeckState: Equatable {
    enum Phase: Equatable {
        case loading
        case loaded
        /// The owner stopped sharing, or the link was never valid.
        case gone
        /// The signed-in viewer blocked this deck's author.
        case authorBlocked
        case failed(String)
    }

    var phase: Phase = .loading
    var title = ""
    var details = ""
    var samples: [String] = []
    var sampleItems: [SharedDeckSample] = []
    var isSaving = false
    var isModerating = false
    /// After an interrupted copy the outcome is unknown: saving again could make a second copy, so it is not offered.
    var canSave = false
    var saveTitle = ""
    var notice: String?
}

protocol SharedDeckViewInterface: AnyObject {
    func render(_ state: SharedDeckState)
}

protocol SharedDeckPresenterInterface: AnyObject {
    func viewDidLoad()
    func retry()
    func save()
    func reportDeck()
    func reportCard(id: String)
    func blockAuthor()
}

protocol SharedDeckWireframeInterface: AnyObject {
    func showSignIn(onFinish: @escaping () -> Void)
    /// The copy in the account, in place of this preview.
    func showAccountDeck(id: String)
    func chooseReportReason(onSelect: @escaping (String) -> Void)
    func chooseCardReportReason(onSelect: @escaping (String) -> Void)
    func confirmBlockAuthor(onConfirm: @escaping () -> Void)
}

extension SharedDeckWireframeInterface {
    func chooseReportReason(onSelect: @escaping (String) -> Void) {}
    func chooseCardReportReason(onSelect: @escaping (String) -> Void) { chooseReportReason(onSelect: onSelect) }
    func confirmBlockAuthor(onConfirm: @escaping () -> Void) {}
}

/// A deck someone shared by link: the public preview (anyone), and one "save to my account" that copies it (signed in).
final class SharedDeckPresenter: SharedDeckPresenterInterface {
    private let link: DeckShareLink
    private let interactor: DeckSharingInteractorInterface
    private let wireframe: SharedDeckWireframeInterface
    private let previewRequest = SerialDisposable()
    private let copyRequest = SerialDisposable()
    private let moderationRequest = SerialDisposable()
    private let scheduler: ImmediateSchedulerType
    weak var view: SharedDeckViewInterface?

    private(set) var state = SharedDeckState()
    private var copyOutcomeUnknown = false

    init(link: DeckShareLink, interactor: DeckSharingInteractorInterface, wireframe: SharedDeckWireframeInterface,
         scheduler: ImmediateSchedulerType = MainScheduler.instance) {
        self.link = link
        self.interactor = interactor
        self.wireframe = wireframe
        self.scheduler = scheduler
    }

    deinit {
        previewRequest.dispose()
        copyRequest.dispose()
        moderationRequest.dispose()
    }

    private static func text(_ key: String) -> String { NSLocalizedString(key, comment: "") }

    private func publish() {
        state.canSave = state.phase == .loaded && !state.isSaving && !state.isModerating && !copyOutcomeUnknown
        state.saveTitle = interactor.isSignedIn ? Self.text("Save to my account") : Self.text("Sign in to save")
        view?.render(state)
    }

    func viewDidLoad() { load() }

    func retry() { load() }

    private func load() {
        state.phase = .loading
        state.notice = nil
        publish()
        previewRequest.disposable = interactor.preview(link)
            .observe(on: self.scheduler)
            .subscribe(onSuccess: { [weak self] preview in
                guard let self else { return }
                let title = (AppLanguage.current == .japanese ? preview.titleJa?.trimmingCharacters(in: .whitespacesAndNewlines) : nil)
                    .flatMap { $0.isEmpty ? nil : $0 } ?? preview.titleVi
                self.state.phase = .loaded
                self.state.title = title
                self.state.details = String.localizedStringWithFormat(Self.text("%lld cards"), max(preview.cardCount, 0))
                let items: [SharedDeckSample] = preview.sampleCards.map { sample in
                    let formatted: String
                    if let reading = sample.reading?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !reading.isEmpty, reading != sample.frontText {
                        formatted = "\(sample.frontText)（\(reading)）"
                    } else {
                        formatted = sample.frontText
                    }
                    let validId = sample.id.flatMap { UUID(uuidString: $0) != nil ? $0 : nil }
                    return SharedDeckSample(id: validId, text: formatted)
                }
                self.state.sampleItems = items
                self.state.samples = items.map(\.text)
                self.publish()
            }, onFailure: { [weak self] error in
                guard let self else { return }
                switch error as? LearnerAPIError {
                case .notFound?:
                    self.state.phase = .gone
                case .forbidden?:
                    self.state.phase = .authorBlocked
                default:
                    self.state.phase = .failed(CardPresenter.message(for: error))
                }
                self.publish()
            })
    }

    func save() {
        guard state.canSave else { return }
        guard interactor.isSignedIn else {
            return wireframe.showSignIn { [weak self] in self?.load() }
        }
        state.isSaving = true
        state.notice = nil
        publish()
        copyRequest.disposable = interactor.copyToAccount(link)
            .observe(on: self.scheduler)
            .subscribe(onSuccess: { [weak self] id in
                guard let self else { return }
                self.state.isSaving = false
                self.publish()
                self.wireframe.showAccountDeck(id: id)
            }, onFailure: { [weak self] error in
                guard let self else { return }
                self.state.isSaving = false
                switch error as? LearnerAPIError {
                case .interrupted?:
                    self.copyOutcomeUnknown = true
                    self.state.notice = Self.text("We couldn't confirm the copy. Check your decks on the account before saving it again.")
                case .notFound?:
                    self.state.phase = .gone
                case .forbidden?:
                    self.state.phase = .authorBlocked
                    self.state.notice = nil
                default:
                    self.state.notice = CardPresenter.message(for: error)
                }
                self.publish()
            })
    }

    func reportDeck() {
        guard state.phase == .loaded, !state.isSaving, !state.isModerating else { return }
        guard interactor.isSignedIn else {
            return wireframe.showSignIn { [weak self] in self?.load() }
        }
        wireframe.chooseReportReason { [weak self] reason in
            guard let self, self.state.phase == .loaded, !self.state.isModerating else { return }
            self.state.isModerating = true
            self.state.notice = nil
            self.publish()
            self.moderationRequest.disposable = self.interactor.reportSharedDeck(self.link, reason: reason)
                .observe(on: self.scheduler)
                .subscribe(onSuccess: { [weak self] in
                    guard let self else { return }
                    self.state.isModerating = false
                    self.state.notice = Self.text("Report received. Thank you for helping keep the community safe.")
                    self.publish()
                }, onFailure: { [weak self] error in
                    guard let self else { return }
                    self.state.isModerating = false
                    self.state.notice = CardPresenter.message(for: error)
                    self.publish()
                })
        }
    }

    func reportCard(id: String) {
        guard state.phase == .loaded, !state.isSaving, !state.isModerating,
              UUID(uuidString: id) != nil else { return }
        guard interactor.isSignedIn else {
            return wireframe.showSignIn { [weak self] in self?.load() }
        }
        wireframe.chooseCardReportReason { [weak self] reason in
            guard let self, self.state.phase == .loaded, !self.state.isModerating else { return }
            self.state.isModerating = true
            self.state.notice = nil
            self.publish()
            self.moderationRequest.disposable = self.interactor.reportSharedCard(cardId: id, in: self.link, reason: reason)
                .observe(on: self.scheduler)
                .subscribe(onSuccess: { [weak self] in
                    guard let self else { return }
                    self.state.isModerating = false
                    self.state.notice = Self.text("Report received. Thank you for helping keep the community safe.")
                    self.publish()
                }, onFailure: { [weak self] error in
                    guard let self else { return }
                    self.state.isModerating = false
                    self.state.notice = CardPresenter.message(for: error)
                    self.publish()
                })
        }
    }

    func blockAuthor() {
        guard state.phase == .loaded, !state.isSaving, !state.isModerating else { return }
        guard interactor.isSignedIn else {
            return wireframe.showSignIn { [weak self] in self?.load() }
        }
        wireframe.confirmBlockAuthor { [weak self] in
            guard let self, self.state.phase == .loaded, !self.state.isModerating else { return }
            self.state.isModerating = true
            self.state.notice = nil
            self.publish()
            self.moderationRequest.disposable = self.interactor.blockSharedDeckAuthor(self.link)
                .observe(on: self.scheduler)
                .subscribe(onSuccess: { [weak self] in
                    guard let self else { return }
                    self.state.isModerating = false
                    self.state.phase = .authorBlocked
                    self.state.notice = nil
                    self.publish()
                }, onFailure: { [weak self] error in
                    guard let self else { return }
                    self.state.isModerating = false
                    self.state.notice = CardPresenter.message(for: error)
                    self.publish()
                })
        }
    }
}
