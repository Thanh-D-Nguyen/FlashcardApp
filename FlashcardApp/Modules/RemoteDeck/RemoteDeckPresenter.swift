//
//  RemoteDeckPresenter.swift
//  FlashcardApp
//
//  One deck of the account (the learner's own or a public one): its cards, and what can be done with it here.
//  Studying happens on the device, so "Study" first saves a copy (with the server's own ids, so saving again
//  finds the first copy). Archiving hides the learner's own deck on the server; a copy on the device stays.
//

import Foundation
import RxSwift

struct RemoteDeckState: Equatable {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed(String)
        case signInRequired
    }

    enum Busy: Equatable {
        case saving
        case archiving
        case moderating
        case sharing
        case syncing
    }

    var phase: Phase = .loading
    var title = ""
    var details = ""
    var visibility: ServerDeckVisibility = .private
    var isOwned = false
    var cards: [ServerDeckCard] = []
    var isOnDevice = false
    /// The learner's own deck has a share link that works now.
    var isShared = false
    /// Self-ratings made on this device's copy that are not on the account yet. 0 hides the action (also when the server cannot
    /// take them safely).
    var deviceRatingsToSend = 0
    var busy: Busy?
    /// A save or archive that failed, shown beside the actions.
    var notice: String?

    var canStudy: Bool { phase == .loaded && !cards.isEmpty && busy == nil }
}

protocol RemoteDeckViewInterface: AnyObject {
    func render(_ state: RemoteDeckState)
}

protocol RemoteDeckPresenterInterface: AnyObject {
    func viewDidLoad()
    func viewWillAppear()
    func retry()
    func signIn()
    func study()
    func saveToDevice()
    func archive()
    func report()
    func reportCard(at index: Int)
    func blockAuthor()
    /// The learner's own deck: get its link and offer it (share sheet).
    func shareLink()
    /// The learner's own deck: revoke its link for everyone (after a confirmation).
    func stopSharing()
    /// Sends this device's self-ratings of the deck to the account (servers with an idempotent batch only).
    func sendDeviceRatings()
}

final class RemoteDeckPresenter {
    fileprivate let deckId: String
    private let interactor: CardLibraryServerInteractorInterface
    fileprivate let wireframe: RemoteDeckWireframeInterface
    weak var view: RemoteDeckViewInterface?

    fileprivate var state = RemoteDeckState()
    private var detail: ServerDeckDetail?
    private let request = SerialDisposable()
    private let onAuthorBlocked: () -> Void
    /// Separate from `request`: sharing never cancels a load or a save, and the other way round.
    fileprivate let shareRequest = SerialDisposable()

    fileprivate let sharing: DeckSharingInteractorInterface
    fileprivate let reviewSync: ReviewSyncInteractorInterface
    fileprivate let syncRequest = SerialDisposable()
    fileprivate let scheduler: ImmediateSchedulerType

    init(deckId: String, interactor: CardLibraryServerInteractorInterface, wireframe: RemoteDeckWireframeInterface,
         sharing: DeckSharingInteractorInterface = DeckSharingInteractor(),
         reviewSync: ReviewSyncInteractorInterface = ReviewSyncInteractor(),
         onAuthorBlocked: @escaping () -> Void = {},
         scheduler: ImmediateSchedulerType = MainScheduler.instance) {
        self.onAuthorBlocked = onAuthorBlocked
        self.reviewSync = reviewSync
        self.sharing = sharing
        self.deckId = deckId
        self.interactor = interactor
        self.wireframe = wireframe
        self.scheduler = scheduler
    }

    deinit {
        request.dispose()
        shareRequest.dispose()
        syncRequest.dispose()
    }

    private func load() {
        guard interactor.isSignedIn else {
            state.phase = .signInRequired
            return publish()
        }
        state.phase = .loading
        publish()
        request.disposable = interactor.detail(deckId: deckId)
            .observe(on: self.scheduler)
            .subscribe(onSuccess: { [weak self] detail in
                guard let self else { return }
                self.detail = detail
                self.state.phase = .loaded
                self.state.title = detail.deck.title
                self.state.details = detail.deck.details
                self.state.visibility = detail.deck.visibility
                self.state.isOwned = detail.deck.isOwned
                self.state.isShared = detail.deck.isOwned && detail.isShared
                self.state.cards = detail.cards
                self.state.isOnDevice = self.interactor.hasDeviceCopy(deckId: detail.deck.id)
                self.publish()
                self.offerDeviceRatings()
            }, onFailure: { [weak self] error in
                guard let self else { return }
                if case LearnerAPIError.signInRequired = error { self.state.phase = .signInRequired } else {
                    self.state.phase = .failed(CardPresenter.message(for: error))
                }
                self.publish()
            })
    }

    fileprivate func publish() { view?.render(state) }

    /// Saves the copy on the device when there is none, then (for a new copy) stores its pictures beside it. `done` receives
    /// whether a copy exists. Pictures are best effort: a picture that cannot be fetched never prevents the copy.
    private func ensureDeviceCopy(then done: @escaping (Bool) -> Void) {
        guard let detail else { return done(false) }
        let outcome: DeckImportOutcome
        do {
            outcome = try interactor.saveToDevice(detail)
        } catch {
            state.notice = CardPresenter.message(for: error)
            return done(false)
        }
        state.isOnDevice = true
        guard case .imported = outcome, detail.cards.contains(where: { $0.picture != nil }) else { return done(true) }
        state.busy = .saving
        publish()
        request.disposable = interactor.copyPictures(of: detail)
            .observe(on: self.scheduler)
            .subscribe(onSuccess: { _ in done(true) }, onFailure: { _ in done(true) })
    }
}

extension RemoteDeckPresenter: RemoteDeckPresenterInterface {
    func viewDidLoad() { load() }

    func viewWillAppear() {
        // Returning from studying or editing: the copy may have been deleted from the library since.
        guard let detail, state.busy == nil else { return }
        let onDevice = interactor.hasDeviceCopy(deckId: detail.deck.id)
        if onDevice != state.isOnDevice {
            state.isOnDevice = onDevice
            publish()
        }
    }

    func retry() { load() }

    func signIn() {
        wireframe.showSignIn { [weak self] in self?.load() }
    }

    func study() {
        guard state.canStudy, let detail else { return }
        state.notice = nil
        ensureDeviceCopy { [weak self] saved in
            guard let self else { return }
            self.state.busy = nil
            self.publish()
            if saved { self.wireframe.showStudy(deckId: detail.deck.id) }
        }
    }

    func saveToDevice() {
        guard state.phase == .loaded, state.busy == nil, !state.isOnDevice else { return }
        state.notice = nil
        state.busy = .saving
        publish()
        ensureDeviceCopy { [weak self] _ in
            self?.state.busy = nil
            self?.publish()
        }
    }

    func archive() {
        guard state.phase == .loaded, state.isOwned, state.busy == nil else { return }
        let name = state.title
        wireframe.confirmArchive(deckName: name) { [weak self] in
            guard let self, self.state.busy == nil else { return }
            self.state.busy = .archiving
            self.state.notice = nil
            self.publish()
            self.request.disposable = self.interactor.archive(deckId: self.deckId)
                .observe(on: self.scheduler)
                .subscribe(onSuccess: { [weak self] in
                    guard let self else { return }
                    self.state.busy = nil
                    self.wireframe.leave()
                }, onFailure: { [weak self] error in
                    guard let self else { return }
                    self.state.busy = nil
                    self.state.notice = CardPresenter.message(for: error)
                    self.publish()
                })
        }
    }

    func report() {
        guard state.phase == .loaded, !state.isOwned, state.visibility == .public, state.busy == nil else { return }
        wireframe.chooseReportReason { [weak self] reason in
            guard let self, self.state.phase == .loaded, self.state.busy == nil else { return }
            self.state.busy = .moderating
            self.state.notice = nil
            self.publish()
            self.request.disposable = self.interactor.report(deckId: self.deckId, reason: reason)
                .observe(on: self.scheduler)
                .subscribe(onSuccess: { [weak self] in
                    guard let self else { return }
                    self.state.busy = nil
                    self.state.notice = NSLocalizedString("Report received. Thank you for helping keep the community safe.", comment: "")
                    self.publish()
                }, onFailure: { [weak self] error in
                    guard let self else { return }
                    self.state.busy = nil
                    self.state.notice = CardPresenter.message(for: error)
                    self.publish()
                })
        }
    }

    func reportCard(at index: Int) {
        guard state.phase == .loaded, !state.isOwned, state.visibility == .public, state.busy == nil,
              state.cards.indices.contains(index), let variantId = state.cards[index].variantId,
              UUID(uuidString: variantId) != nil else { return }
        wireframe.chooseCardReportReason { [weak self] reason in
            guard let self, self.state.phase == .loaded, self.state.busy == nil else { return }
            self.state.busy = .moderating
            self.state.notice = nil
            self.publish()
            self.request.disposable = self.interactor.reportCard(cardId: variantId, deckId: self.deckId, reason: reason)
                .observe(on: self.scheduler)
                .subscribe(onSuccess: { [weak self] in
                    guard let self else { return }
                    self.state.busy = nil
                    self.state.notice = NSLocalizedString("Report received. Thank you for helping keep the community safe.", comment: "")
                    self.publish()
                }, onFailure: { [weak self] error in
                    guard let self else { return }
                    self.state.busy = nil
                    self.state.notice = CardPresenter.message(for: error)
                    self.publish()
                })
        }
    }

    func blockAuthor() {
        guard state.phase == .loaded, !state.isOwned, state.visibility == .public, state.busy == nil else { return }
        wireframe.confirmBlockAuthor { [weak self] in
            guard let self, self.state.phase == .loaded, self.state.busy == nil else { return }
            self.state.busy = .moderating
            self.state.notice = nil
            self.publish()
            self.request.disposable = self.interactor.blockAuthor(deckId: self.deckId)
                .observe(on: self.scheduler)
                .subscribe(onSuccess: { [weak self] in
                    guard let self else { return }
                    self.state.busy = nil
                    self.onAuthorBlocked()
                    self.wireframe.leave()
                }, onFailure: { [weak self] error in
                    guard let self else { return }
                    self.state.busy = nil
                    self.state.notice = CardPresenter.message(for: error)
                    self.publish()
                })
        }
    }
}

extension RemoteDeckPresenter {
    /// Asking for the link is safe to repeat (the server returns the same token), so a tap simply asks again.
    func shareLink() {
        guard state.phase == .loaded, state.isOwned, state.busy == nil, let accountId = interactor.accountId else { return }
        wireframe.requestSharingTerms { [weak self] in
            guard let self, self.interactor.accountId == accountId else { return }
            self.createShareLink()
        }
    }

    private func createShareLink() {
        guard state.phase == .loaded, state.isOwned, state.busy == nil else { return }
        state.busy = .sharing
        state.notice = nil
        publish()
        shareRequest.disposable = sharing.shareLink(deckId: deckId, termsAccepted: true)
            .observe(on: self.scheduler)
            .subscribe(onSuccess: { [weak self] url in
                guard let self else { return }
                self.state.busy = nil
                self.state.isShared = true
                self.publish()
                self.wireframe.shareLink(url)
            }, onFailure: { [weak self] error in
                guard let self else { return }
                self.state.busy = nil
                self.state.notice = CardPresenter.message(for: error)
                self.publish()
            })
    }

    func stopSharing() {
        guard state.phase == .loaded, state.isOwned, state.isShared, state.busy == nil else { return }
        wireframe.confirmStopSharing { [weak self] in
            guard let self, self.state.busy == nil else { return }
            self.state.busy = .sharing
            self.state.notice = nil
            self.publish()
            self.shareRequest.disposable = self.sharing.stopSharing(deckId: self.deckId)
                .observe(on: self.scheduler)
                .subscribe(onSuccess: { [weak self] in
                    guard let self else { return }
                    self.state.busy = nil
                    self.state.isShared = false
                    self.publish()
                }, onFailure: { [weak self] error in
                    guard let self else { return }
                    self.state.busy = nil
                    self.state.notice = CardPresenter.message(for: error)
                    self.publish()
                })
        }
    }
}

extension RemoteDeckPresenter {
    /// Asks the server once whether it can take device ratings safely; offers them only then.
    fileprivate func offerDeviceRatings() {
        guard state.isOnDevice, reviewSync.pendingCount(deckId: deckId) > 0 else { return }
        syncRequest.disposable = reviewSync.isSupported()
            .observe(on: self.scheduler)
            .subscribe(onSuccess: { [weak self] supported in
                guard let self, supported else { return }
                self.state.deviceRatingsToSend = self.reviewSync.pendingCount(deckId: self.deckId)
                self.publish()
            }, onFailure: { _ in })
    }

    func sendDeviceRatings() {
        guard state.phase == .loaded, state.deviceRatingsToSend > 0, state.busy == nil else { return }
        state.busy = .syncing
        state.notice = nil
        publish()
        syncRequest.disposable = reviewSync.send(deckId: deckId)
            .observe(on: self.scheduler)
            .subscribe(onSuccess: { [weak self] report in
                guard let self else { return }
                self.state.busy = nil
                self.state.deviceRatingsToSend = self.reviewSync.pendingCount(deckId: self.deckId)
                self.state.notice = String(format: NSLocalizedString("Sent to your account: %1$lld added, %2$lld already there, %3$lld kept as on the account (it had a newer review).", comment: "Remote deck: device ratings sync report"),
                                           report.applied, report.alreadyThere, report.superseded)
                self.publish()
            }, onFailure: { [weak self] error in
                guard let self else { return }
                self.state.busy = nil
                self.state.notice = CardPresenter.message(for: error)
                self.publish()
            })
    }
}
