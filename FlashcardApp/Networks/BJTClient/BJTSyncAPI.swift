import Alamofire
import Foundation
import RxSwift

/// RFC 3339 date formatting and parsing shared by all P1 sync payloads.
enum BJTSyncDate {
    private static let lock = NSLock()
    private static let fractionalFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }()
    private static let wholeSecondFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }()

    static func format(_ date: Date) -> String {
        lock.lock()
        defer { lock.unlock() }
        return fractionalFormatter.string(from: date)
    }

    static func parse(_ string: String?) -> Date? {
        guard let string, !string.isEmpty else { return nil }
        lock.lock()
        defer { lock.unlock() }
        return fractionalFormatter.date(from: string) ?? wholeSecondFormatter.date(from: string)
    }
}

// MARK: - Deck Sync DTOs (C.2.2 b & c)

struct BJTSyncCardUpsertInput: Encodable, Equatable {
    let deckCardId: String
    let clientCardKey: String?
    let frontText: String
    let backText: String
    let reading: String?
    let note: String?
    let position: Int
    let primaryImageAssetId: String?
    let updatedAt: String
    let deletedAt: String?
}

struct BJTSyncDeckUpsertRequest: Encodable, Equatable {
    let clientMutationId: String
    let clientDeckKey: String?
    let titleVi: String
    let descriptionVi: String?
    let direction: String
    let visibility: String
    let updatedAt: String
    let deletedAt: String?
    let baseServerUpdatedAt: String?
    let cards: [BJTSyncCardUpsertInput]
}

struct BJTSyncCardImageDTO: Decodable, Equatable {
    let assetId: String
    let mimeType: String?
    let readUrl: String?
}

struct BJTSyncCardSnapshotDTO: Decodable, Equatable {
    let deckCardId: String
    let cardId: String?
    let clientCardKey: String?
    let position: Int
    let frontText: String
    let backText: String
    let reading: String?
    let note: String?
    let primaryImage: BJTSyncCardImageDTO?
    let updatedAt: String
    let deletedAt: String?

    init(deckCardId: String,
         cardId: String? = nil,
         clientCardKey: String? = nil,
         position: Int,
         frontText: String,
         backText: String,
         reading: String? = nil,
         note: String? = nil,
         primaryImage: BJTSyncCardImageDTO? = nil,
         updatedAt: String,
         deletedAt: String? = nil) {
        self.deckCardId = deckCardId
        self.cardId = cardId
        self.clientCardKey = clientCardKey
        self.position = position
        self.frontText = frontText
        self.backText = backText
        self.reading = reading
        self.note = note
        self.primaryImage = primaryImage
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }
}

struct BJTSyncDeckSnapshotDTO: Decodable, Equatable {
    let id: String
    let clientDeckKey: String?
    let titleVi: String
    let descriptionVi: String?
    let direction: String?
    let visibility: String?
    let status: String?
    let updatedAt: String
    let deletedAt: String?
    let cards: [BJTSyncCardSnapshotDTO]

    private enum CodingKeys: String, CodingKey {
        case id, serverDeckId, clientDeckKey, titleVi, descriptionVi, direction, visibility, status
        case updatedAt, serverUpdatedAt, deletedAt, cards
    }

    init(id: String,
         clientDeckKey: String? = nil,
         titleVi: String,
         descriptionVi: String? = nil,
         direction: String? = "jp_to_vn",
         visibility: String? = "private",
         status: String? = "active",
         updatedAt: String,
         deletedAt: String? = nil,
         cards: [BJTSyncCardSnapshotDTO]) {
        self.id = id
        self.clientDeckKey = clientDeckKey
        self.titleVi = titleVi
        self.descriptionVi = descriptionVi
        self.direction = direction
        self.visibility = visibility
        self.status = status
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
        self.cards = cards
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let decodedId = try container.decodeIfPresent(String.self, forKey: .id) {
            id = decodedId
        } else {
            id = try container.decode(String.self, forKey: .serverDeckId)
        }
        clientDeckKey = try container.decodeIfPresent(String.self, forKey: .clientDeckKey)
        titleVi = try container.decodeIfPresent(String.self, forKey: .titleVi) ?? ""
        descriptionVi = try container.decodeIfPresent(String.self, forKey: .descriptionVi)
        direction = try container.decodeIfPresent(String.self, forKey: .direction)
        visibility = try container.decodeIfPresent(String.self, forKey: .visibility)
        status = try container.decodeIfPresent(String.self, forKey: .status)
        if let decodedUpdated = try container.decodeIfPresent(String.self, forKey: .updatedAt) {
            updatedAt = decodedUpdated
        } else {
            updatedAt = try container.decode(String.self, forKey: .serverUpdatedAt)
        }
        deletedAt = try container.decodeIfPresent(String.self, forKey: .deletedAt)
        cards = try container.decodeIfPresent([BJTSyncCardSnapshotDTO].self, forKey: .cards) ?? []
    }
}

struct BJTSyncDeckChangesResponseDTO: Decodable, Equatable {
    let decks: [BJTSyncDeckSnapshotDTO]
    let nextCursor: String
    let hasMore: Bool
}

// MARK: - Review Attempts Sync DTOs (C.2.2 d)

struct BJTSyncReviewAttemptInput: Encodable, Equatable {
    let clientMutationId: String
    let deckCardId: String
    let result: String
    let hints: [String]
    let contentVersion: String
    let elapsedMs: Int?
    let answeredAt: String
}

struct BJTSyncReviewAttemptResultDTO: Decodable, Equatable {
    let clientMutationId: String
    let ok: Bool
    let status: String?
    let serverSeq: Int64?
    let error: String?
}

struct BJTSyncReviewAttemptPullDTO: Decodable, Equatable {
    let serverSeq: Int64
    let clientMutationId: String
    let deckId: String?
    let deckCardId: String
    let clientDeckKey: String?
    let clientCardKey: String?
    let skill: String?
    let result: String
    let hints: [String]
    let contentVersion: String
    let elapsedMs: Int?
    let answeredAt: String

    private enum CodingKeys: String, CodingKey {
        case serverSeq, clientMutationId, deckId, deckCardId, clientDeckKey, clientCardKey
        case skill, result, hints, contentVersion, elapsedMs, answeredAt
    }

    init(serverSeq: Int64,
         clientMutationId: String,
         deckId: String? = nil,
         deckCardId: String,
         clientDeckKey: String? = nil,
         clientCardKey: String? = nil,
         skill: String? = nil,
         result: String,
         hints: [String] = [],
         contentVersion: String,
         elapsedMs: Int? = nil,
         answeredAt: String) {
        self.serverSeq = serverSeq
        self.clientMutationId = clientMutationId
        self.deckId = deckId
        self.deckCardId = deckCardId
        self.clientDeckKey = clientDeckKey
        self.clientCardKey = clientCardKey
        self.skill = skill
        self.result = result
        self.hints = hints
        self.contentVersion = contentVersion
        self.elapsedMs = elapsedMs
        self.answeredAt = answeredAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        serverSeq = try container.decode(Int64.self, forKey: .serverSeq)
        clientMutationId = try container.decode(String.self, forKey: .clientMutationId)
        deckId = try container.decodeIfPresent(String.self, forKey: .deckId)
        deckCardId = try container.decode(String.self, forKey: .deckCardId)
        clientDeckKey = try container.decodeIfPresent(String.self, forKey: .clientDeckKey)
        clientCardKey = try container.decodeIfPresent(String.self, forKey: .clientCardKey)
        skill = try container.decodeIfPresent(String.self, forKey: .skill)
        result = try container.decode(String.self, forKey: .result)
        hints = try container.decodeIfPresent([String].self, forKey: .hints) ?? []
        contentVersion = try container.decode(String.self, forKey: .contentVersion)
        elapsedMs = try container.decodeIfPresent(Int.self, forKey: .elapsedMs)
        answeredAt = try container.decode(String.self, forKey: .answeredAt)
    }
}

struct BJTSyncReviewAttemptsPullResponseDTO: Decodable, Equatable {
    let items: [BJTSyncReviewAttemptPullDTO]
    let lastSeq: Int64
    let hasMore: Bool
}

// MARK: - API Interface

protocol BJTSyncAPIInterface: AnyObject {
    func syncCapabilities() -> Single<BJTReviewSyncCapabilitiesDTO>
    func upsertDeck(deckId: String, payload: BJTSyncDeckUpsertRequest) -> Single<BJTSyncDeckSnapshotDTO>
    func pullDeckChanges(cursor: String, limit: Int) -> Single<BJTSyncDeckChangesResponseDTO>
    func pushReviewAttempts(_ items: [BJTSyncReviewAttemptInput]) -> Single<[BJTSyncReviewAttemptResultDTO]>
    func pullReviewAttempts(afterSeq: Int64, limit: Int) -> Single<BJTSyncReviewAttemptsPullResponseDTO>
}

extension BJTLearnerAPI: BJTSyncAPIInterface {
    private struct SyncNoBody: Encodable {}
    private struct AttemptsBatchBody: Encodable { let items: [BJTSyncReviewAttemptInput] }
    private struct AttemptsBatchResponse: Decodable { let results: [BJTSyncReviewAttemptResultDTO] }

    func syncCapabilities() -> Single<BJTReviewSyncCapabilitiesDTO> {
        reviewSyncCapabilities()
    }

    func upsertDeck(deckId: String, payload: BJTSyncDeckUpsertRequest) -> Single<BJTSyncDeckSnapshotDTO> {
        guard UUID(uuidString: deckId) != nil else { return .error(LearnerAPIError.invalidRequest(nil)) }
        return perform(["flashcards", "sync", "decks", deckId], method: .put, body: payload)
    }

    func pullDeckChanges(cursor: String, limit: Int) -> Single<BJTSyncDeckChangesResponseDTO> {
        let clampedLimit = max(1, min(limit, 200))
        return perform(["flashcards", "sync", "changes"], method: .get, body: Optional<SyncNoBody>.none,
                       query: ["cursor": cursor, "limit": String(clampedLimit)])
    }

    func pushReviewAttempts(_ items: [BJTSyncReviewAttemptInput]) -> Single<[BJTSyncReviewAttemptResultDTO]> {
        guard (1...100).contains(items.count) else { return .error(LearnerAPIError.invalidRequest(nil)) }
        let response: Single<AttemptsBatchResponse> = perform(["flashcards", "reviews", "attempts:batch"],
                                                              method: .post, body: AttemptsBatchBody(items: items))
        return response.map(\.results)
    }

    func pullReviewAttempts(afterSeq: Int64, limit: Int) -> Single<BJTSyncReviewAttemptsPullResponseDTO> {
        let clampedLimit = max(1, min(limit, 500))
        return perform(["flashcards", "reviews", "attempts"], method: .get, body: Optional<SyncNoBody>.none,
                       query: ["afterSeq": String(max(0, afterSeq)), "limit": String(clampedLimit)])
    }
}
