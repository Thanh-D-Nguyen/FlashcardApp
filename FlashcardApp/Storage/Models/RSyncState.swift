import Foundation
import RealmSwift

/// Sync status of a locally stored deck (`RDesk.syncStateRaw`).
enum DeckSyncState: String, Equatable {
    case synced
    case pending
    case failed
}

/// Kind of queued local mutation awaiting upload (`RSyncOutbox.kind`).
enum SyncOutboxKind: String, Equatable {
    case deckUpsert
    case reviewAttempts
    case lessonProgress
}

/// Persistent outbox of local mutations waiting to be pushed to the server.
/// Coalesced per `(ownerKey, kind, entityId)` so repeated offline edits to one deck produce a single upsert.
final class RSyncOutbox: Object {
    @Persisted(primaryKey: true) var mutationId: String
    @Persisted(indexed: true) var ownerKey: String
    @Persisted var kind: String
    @Persisted(indexed: true) var entityId: String
    @Persisted var createdAt: Date
    @Persisted var attempts: Int = 0
    @Persisted(indexed: true) var nextRetryAt: Date
    @Persisted var lastError: String?
    @Persisted var isPermanentFailure: Bool = false
}

/// Per-account sync watermark cursor and device-level last-signed-in metadata.
final class RSyncCursor: Object {
    /// Reserved row key for device-scoped metadata (such as `lastKnownSignedInUserId`) that survives account logout cleanup.
    static let deviceMetadataKey = "__device__"

    @Persisted(primaryKey: true) var ownerKey: String
    @Persisted var deckCursor: String = ""
    @Persisted var lastAttemptServerSeq: Int64 = 0
    @Persisted var lessonsHydratedAt: Date?
    @Persisted var lastSuccessfulSyncAt: Date?
    /// Stored on the `deviceMetadataKey` row to tell apart first-time sign-in vs switching accounts on a shared device.
    @Persisted var lastKnownSignedInUserId: String?
}

extension Realm {
    /// Enqueues or coalesces a deck upsert mutation for `ownerKey`. Call inside an active Realm write transaction.
    /// A new local edit replaces any previous outbox row with a fresh `mutationId` while keeping one coalesced row per deck,
    /// so a strict `clientMutationId`-deduplicating server never mistakes a new edit for a retry of an earlier payload.
    func enqueueDeckUpsert(ownerKey: String, entityId: String, now: Date = Date()) {
        guard !ownerKey.isEmpty, !entityId.isEmpty else { return }
        let existing = objects(RSyncOutbox.self)
            .filter("ownerKey == %@ AND kind == %@ AND entityId == %@", ownerKey, SyncOutboxKind.deckUpsert.rawValue, entityId)
        var preservedCreatedAt = now
        if let first = existing.first {
            preservedCreatedAt = first.createdAt
            delete(existing)
        }
        let item = RSyncOutbox()
        item.mutationId = UUID().uuidString
        item.ownerKey = ownerKey
        item.kind = SyncOutboxKind.deckUpsert.rawValue
        item.entityId = entityId
        item.createdAt = preservedCreatedAt
        item.attempts = 0
        item.nextRetryAt = now
        add(item)
    }

    /// Removes any queued deck upsert mutation for `(ownerKey, entityId)`. Call inside an active Realm write transaction.
    func removeDeckUpsert(ownerKey: String, entityId: String) {
        let items = objects(RSyncOutbox.self)
            .filter("ownerKey == %@ AND kind == %@ AND entityId == %@", ownerKey, SyncOutboxKind.deckUpsert.rawValue, entityId)
        if !items.isEmpty { delete(items) }
    }
}
