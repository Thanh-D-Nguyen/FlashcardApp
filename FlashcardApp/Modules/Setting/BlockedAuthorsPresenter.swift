import Foundation
import RxSwift

protocol AuthorBlocksInteractorInterface: AnyObject {
    func listBlockedAuthors() -> Single<[BlockedAuthor]>
    func unblock(authorId: String) -> Single<Void>
}

final class AuthorBlocksInteractor: AuthorBlocksInteractorInterface {
    private let api: BJTFlashcardLibraryAPIInterface
    private let auth: AuthSession
    private let notifications: NotificationCenter

    init(api: BJTFlashcardLibraryAPIInterface = BJTLearnerAPI.shared,
         auth: AuthSession = .shared,
         notifications: NotificationCenter = .default) {
        self.api = api
        self.auth = auth
        self.notifications = notifications
    }

    func listBlockedAuthors() -> Single<[BlockedAuthor]> {
        api.authorBlocks()
            .map { rows in
                rows.compactMap { row -> BlockedAuthor? in
                    guard UUID(uuidString: row.authorId) != nil else { return nil }
                    let trimmedName = row.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
                    return BlockedAuthor(
                        id: row.authorId,
                        displayName: trimmedName,
                        blockedAt: BJTSyncDate.parse(row.createdAt)
                    )
                }
            }
            .do(onError: signOutIfRejected)
    }

    func unblock(authorId: String) -> Single<Void> {
        api.unblockAuthor(authorId: authorId)
            .do(onSuccess: { [notifications] in
                notifications.post(name: .authorBlocksDidChange, object: nil)
            }, onError: signOutIfRejected)
    }

    private func signOutIfRejected(_ error: Error) {
        if case LearnerAPIError.signInRequired = error, auth.bearerToken != nil {
            _ = auth.refresh().subscribe()
        }
    }
}

struct BlockedAuthorsState: Equatable {
    enum Phase: Equatable {
        case loading
        case loaded([BlockedAuthor])
        case failed(String)
    }

    var phase: Phase = .loading
    var unblockingAuthorId: String?
    var notice: String?
}

protocol BlockedAuthorsViewInterface: AnyObject {
    func render(_ state: BlockedAuthorsState)
}

protocol BlockedAuthorsPresenterInterface: AnyObject {
    func viewDidLoad()
    func retry()
    func requestUnblock(authorId: String)
}

protocol BlockedAuthorsWireframeInterface: AnyObject {
    func confirmUnblock(authorName: String, onConfirm: @escaping () -> Void)
}

final class BlockedAuthorsPresenter: BlockedAuthorsPresenterInterface {
    private let interactor: AuthorBlocksInteractorInterface
    private let wireframe: BlockedAuthorsWireframeInterface
    private let loadRequest = SerialDisposable()
    private let unblockRequest = SerialDisposable()
    private let scheduler: ImmediateSchedulerType
    weak var view: BlockedAuthorsViewInterface?

    private(set) var state = BlockedAuthorsState()

    init(interactor: AuthorBlocksInteractorInterface = AuthorBlocksInteractor(),
         wireframe: BlockedAuthorsWireframeInterface,
         scheduler: ImmediateSchedulerType = MainScheduler.instance) {
        self.interactor = interactor
        self.wireframe = wireframe
        self.scheduler = scheduler
    }

    deinit {
        loadRequest.dispose()
        unblockRequest.dispose()
    }

    func viewDidLoad() {
        load()
    }

    func retry() {
        load()
    }

    func requestUnblock(authorId: String) {
        guard case .loaded(let authors) = state.phase,
              state.unblockingAuthorId == nil,
              let author = authors.first(where: { $0.id == authorId }) else { return }
        let displayName = author.displayName.isEmpty
            ? NSLocalizedString("Blocked author", comment: "Fallback name when a blocked author has no display name")
            : author.displayName
        wireframe.confirmUnblock(authorName: displayName) { [weak self] in
            guard let self, self.state.unblockingAuthorId == nil else { return }
            self.state.unblockingAuthorId = authorId
            self.state.notice = nil
            self.publish()
            self.unblockRequest.disposable = self.interactor.unblock(authorId: authorId)
                .observe(on: self.scheduler)
                .subscribe(onSuccess: { [weak self] in
                    guard let self else { return }
                    self.state.unblockingAuthorId = nil
                    if case .loaded(var current) = self.state.phase {
                        current.removeAll { $0.id == authorId }
                        self.state.phase = .loaded(current)
                    }
                    self.state.notice = NSLocalizedString("Author unblocked. Their public decks can appear again.", comment: "Confirmation after unblocking a deck author")
                    self.publish()
                }, onFailure: { [weak self] error in
                    guard let self else { return }
                    self.state.unblockingAuthorId = nil
                    self.state.notice = CardPresenter.message(for: error)
                    self.publish()
                })
        }
    }

    private func load() {
        state.phase = .loading
        state.notice = nil
        publish()
        loadRequest.disposable = interactor.listBlockedAuthors()
            .observe(on: self.scheduler)
            .subscribe(onSuccess: { [weak self] authors in
                guard let self else { return }
                self.state.phase = .loaded(authors)
                self.publish()
            }, onFailure: { [weak self] error in
                guard let self else { return }
                self.state.phase = .failed(CardPresenter.message(for: error))
                self.publish()
            })
    }

    private func publish() {
        view?.render(state)
    }
}
