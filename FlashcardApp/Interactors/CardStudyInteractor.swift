import Foundation

protocol CardStudyInteractorInterface: AnyObject {
    /// A value copy of the stored deck, or `nil` when it no longer exists.
    func deck(withId id: String) -> DeskEntity?
}

final class CardStudyInteractor: CardStudyInteractorInterface {
    private let repository: DeskRepositoryInterface

    init(repository: DeskRepositoryInterface = DeskManagement.shared) {
        self.repository = repository
    }

    func deck(withId id: String) -> DeskEntity? {
        repository.desk(withId: id)
    }
}

/// Each deck can retain one unfinished session per learner. Answers stay in Realm.
struct StudyCheckpoint: Codable, Equatable {
    let id: String
    let deckID: String
    var revision = UUID().uuidString
    let startedAt: Date
    let mode: String
    let cardIDs: [String]
    var remainingIDs: [String]
    let reportsDueCount: Bool

    func savedAttempts(in history: [ReviewAttempt]) -> [ReviewAttempt] {
        let cards = Set(cardIDs)
        return history.filter { $0.id.hasPrefix(id + "/") && cards.contains($0.cardID) }
    }

    func pendingIDs(cards: [StudyCard], saved: [ReviewAttempt]) -> [String] {
        let answered = Dictionary(grouping: saved, by: \.cardID)
        let versions = Dictionary(cards.map { ($0.id, $0.contentVersion) }, uniquingKeysWith: { first, _ in first })
        return remainingIDs.filter { id in
            guard let version = versions[id] else { return false }
            return answered[id]?.contains(where: { $0.contentVersion == version }) != true
        }
    }
}

final class StudyCheckpointStore {
    static let shared = StudyCheckpointStore()
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    private func key(_ owner: String) -> String { "com.flashcardapp.today.session.\(owner)" }

    private func stored(owner: String) -> [String: StudyCheckpoint] {
        guard let data = defaults.data(forKey: key(owner)) else { return [:] }
        return (try? JSONDecoder().decode([String: StudyCheckpoint].self, from: data)) ?? [:]
    }

    func active(owner: String, now: Date, calendar: Calendar) -> [StudyCheckpoint] {
        let studyDay = TodayBusinessDay.range(containing: now, calendar: calendar)
        return stored(owner: owner).values.filter { $0.startedAt <= now && studyDay.contains($0.startedAt) }
            .sorted { ($0.startedAt, $0.id) > ($1.startedAt, $1.id) }
    }

    func save(_ checkpoint: StudyCheckpoint, owner: String, replacing previous: StudyCheckpoint? = nil,
              now: Date = Date(), calendar: Calendar = .autoupdatingCurrent) {
        let studyDay = TodayBusinessDay.range(containing: now, calendar: calendar)
        guard studyDay.contains(checkpoint.startedAt) else { return }
        var checkpoints = stored(owner: owner).filter { studyDay.contains($0.value.startedAt) }
        if let previous, checkpoints[checkpoint.deckID] != previous { return }
        checkpoints[checkpoint.deckID] = checkpoint
        defaults.set(try? JSONEncoder().encode(checkpoints), forKey: key(owner))
    }

    func clear(_ checkpoint: StudyCheckpoint, owner: String) {
        var checkpoints = stored(owner: owner)
        guard checkpoints[checkpoint.deckID] == checkpoint else { return }
        checkpoints.removeValue(forKey: checkpoint.deckID)
        defaults.set(try? JSONEncoder().encode(checkpoints), forKey: key(owner))
    }

}

/// The system widget picker is opened by the learner. Show the invitation once per installation.
final class StudyWidgetInvitation {
    private let defaults: UserDefaults
    private let key = "com.flashcardapp.study.widgetInvitation"

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    func recordFinishedSession(id: String, saved: Int) -> Bool {
        guard saved > 0 else { return false }
        var sessions = defaults.stringArray(forKey: key) ?? []
        guard sessions.count < 2, !sessions.contains(id) else { return false }
        sessions.append(id)
        defaults.set(sessions, forKey: key)
        return sessions.count == 2
    }
}
