import Alamofire
import Foundation
import RxSwift

/// The calls behind the website's flashcard library: the account's decks, the cards due for review, the rating of a card
/// and archiving one's own deck. Kept apart from `BJTLearnerAPIInterface` (generation, images) so each screen depends only
/// on what it uses.
protocol BJTFlashcardLibraryAPIInterface: AnyObject {
    /// The learner's own decks and all public decks. Read-only; safe to repeat.
    func libraryDecks(limit: Int) -> Single<[BJTDeckSummaryDTO]>
    /// Read-only; safe to repeat.
    func deck(id: String) -> Single<BJTRemoteDeckDTO>
    /// Cards whose review is due, oldest first. Read-only; safe to repeat.
    func dueCards(limit: Int) -> Single<[BJTDueCardDTO]>
    /// Records one review and reschedules the card. NOT idempotent: the server applies the rating every time it is received,
    /// so a caller never repeats it by itself; only the learner may choose to try again.
    func submitReview(userFlashcardId: String, rating: ReviewRating, elapsedMs: Int?) -> Single<Void>
    /// Wrong answers the server picked from the learner's other cards, for a multiple-choice question. Read-only; safe to repeat.
    func distractors(userFlashcardId: String, count: Int) -> Single<[String]>
    /// Hides one of the learner's own decks from every list. Safe to repeat.
    func archiveDeck(id: String) -> Single<Void>
    /// Submits a moderation report once; retries must be initiated by the learner.
    func reportDeck(id: String, reason: String) -> Single<Void>
    /// Submits a moderation report for one card variant inside a visible public deck.
    func reportCard(id: String, deckId: String, reason: String) -> Single<Void>
    /// Hides public decks from this author for the signed-in account.
    func blockDeckAuthor(id: String) -> Single<Void>
    /// Lists authors blocked by the signed-in account.
    func authorBlocks() -> Single<[BJTAuthorBlockDTO]>
    /// Removes a previously blocked author for the signed-in account (204 No Content, idempotent).
    func unblockAuthor(authorId: String) -> Single<Void>
}

extension BJTFlashcardLibraryAPIInterface {
    func reportCard(id: String, deckId: String, reason: String) -> Single<Void> { .error(LearnerAPIError.serviceUnavailable(nil)) }
    func authorBlocks() -> Single<[BJTAuthorBlockDTO]> { .just([]) }
    func unblockAuthor(authorId: String) -> Single<Void> { .error(LearnerAPIError.serviceUnavailable(nil)) }
}

extension BJTLearnerAPI: BJTFlashcardLibraryAPIInterface {
    /// The server clamps a limit above this to its default, which would silently return fewer or different rows.
    private static let maximumLimit = 200

    private static let maximumDistractors = 10

    private struct DistractorsResponse: Decodable { let items: [String]? }
    private struct ReviewBody: Encodable { let rating: String; let elapsedMs: Int? }
    private struct ReportBody: Encodable { let reason: String }
    private struct CardReportBody: Encodable { let reason: String; let deckId: String }
    private struct ModerationAck: Decodable { let success: Bool }

    func libraryDecks(limit: Int) -> Single<[BJTDeckSummaryDTO]> {
        guard (1...Self.maximumLimit).contains(limit) else { return .error(LearnerAPIError.invalidRequest(nil)) }
        return perform(["flashcards", "decks"], method: .get, body: Optional<ReviewBody>.none, query: ["limit": String(limit)])
    }

    func dueCards(limit: Int) -> Single<[BJTDueCardDTO]> {
        guard (1...Self.maximumLimit).contains(limit) else { return .error(LearnerAPIError.invalidRequest(nil)) }
        // The handler normalises "nothing due" to `[]`, but a `null` is tolerated: it means the same.
        let response: Single<[BJTDueCardDTO]?> = perform(["flashcards", "reviews", "due"], method: .get,
                                                         body: Optional<ReviewBody>.none, query: ["limit": String(limit)])
        return response.map { $0 ?? [] }
    }

    func submitReview(userFlashcardId: String, rating: ReviewRating, elapsedMs: Int?) -> Single<Void> {
        // The id becomes a path segment: accept only a UUID so nothing can alter the route.
        guard UUID(uuidString: userFlashcardId) != nil else { return .error(LearnerAPIError.invalidRequest(nil)) }
        let body = ReviewBody(rating: rating.rawValue, elapsedMs: elapsedMs.map { max($0, 0) })
        let response: Single<BJTReviewAckDTO> = perform(["flashcards", "reviews", userFlashcardId], method: .post, body: body)
        return response.map { ack in
            guard ack.success else { throw LearnerAPIError.invalidResponse }
        }
    }

    func distractors(userFlashcardId: String, count: Int) -> Single<[String]> {
        // The id becomes a path segment, and the server treats a missing or non-positive `n` as its own default: ask for a sane count.
        guard UUID(uuidString: userFlashcardId) != nil, (1...Self.maximumDistractors).contains(count) else {
            return .error(LearnerAPIError.invalidRequest(nil))
        }
        let response: Single<DistractorsResponse> = perform(["flashcards", "reviews", userFlashcardId, "distractors"], method: .get,
                                                           body: Optional<ReviewBody>.none, query: ["n": String(count)])
        return response.map { $0.items ?? [] }
    }

    func archiveDeck(id: String) -> Single<Void> {
        guard UUID(uuidString: id) != nil else { return .error(LearnerAPIError.invalidRequest(nil)) }
        let response: Single<BJTArchiveAckDTO> = perform(["flashcards", "decks", id, "archive"], method: .post, body: Optional<ReviewBody>.none)
        return response.map { ack in
            guard ack.archived else { throw LearnerAPIError.invalidResponse }
        }
    }

    func reportDeck(id: String, reason: String) -> Single<Void> {
        guard UUID(uuidString: id) != nil, ["spam", "abuse", "sexual", "other"].contains(reason) else {
            return .error(LearnerAPIError.invalidRequest(nil))
        }
        let response: Single<ModerationAck> = perform(["flashcards", "decks", id, "report"], method: .post, body: ReportBody(reason: reason))
        return response.map { ack in guard ack.success else { throw LearnerAPIError.invalidResponse } }
    }

    func reportCard(id: String, deckId: String, reason: String) -> Single<Void> {
        guard UUID(uuidString: id) != nil, UUID(uuidString: deckId) != nil,
              ["spam", "abuse", "sexual", "other"].contains(reason) else {
            return .error(LearnerAPIError.invalidRequest(nil))
        }
        let response: Single<ModerationAck> = perform(["flashcards", "cards", id, "report"], method: .post,
                                                      body: CardReportBody(reason: reason, deckId: deckId))
        return response.map { ack in guard ack.success else { throw LearnerAPIError.invalidResponse } }
    }

    func blockDeckAuthor(id: String) -> Single<Void> {
        guard UUID(uuidString: id) != nil else { return .error(LearnerAPIError.invalidRequest(nil)) }
        let response: Single<ModerationAck> = perform(["flashcards", "decks", id, "block-author"], method: .post, body: Optional<ReviewBody>.none)
        return response.map { ack in guard ack.success else { throw LearnerAPIError.invalidResponse } }
    }

    func authorBlocks() -> Single<[BJTAuthorBlockDTO]> {
        let response: Single<BJTAuthorBlocksResponseDTO> = perform(["flashcards", "author-blocks"], method: .get, body: Optional<ReviewBody>.none)
        return response.map(\.blocks)
    }

    func unblockAuthor(authorId: String) -> Single<Void> {
        guard UUID(uuidString: authorId) != nil else { return .error(LearnerAPIError.invalidRequest(nil)) }
        return performData(["flashcards", "author-blocks", authorId], method: .delete, body: Optional<ReviewBody>.none).map { _ in () }
    }
}
