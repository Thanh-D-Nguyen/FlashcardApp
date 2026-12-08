//
//  DeskManagement.swift
//  FlashcardApp
//
//  Created by タイン・グエン on 2023/02/23.
//

import Foundation
import RealmSwift

/// Realm-backed deck repository. All access happens on the thread that owns `RealmService.shared.realm`
/// (the main thread); callers receive value copies (`DeskEntity`), never live Realm objects.
/// Reads and writes are scoped to `ownerKey` (the signed-in account UUID, or `""` for Guest) and hide tombstoned decks.
class DeskManagement: DeskRepositoryInterface {
    static let shared = DeskManagement()
    static let didDeleteDeck = Notification.Name("DeskManagement.didDeleteDeck")

    static let systemDeckKeys: Set<String> = ["dictionary-saved", "lesson-words", "magazine", "life-learning", "j4-kanji"]
    static let systemCardPrefixes: [String] = ["dict:", "lesson:", "magazine:", "life:", "j4-kanji:"]

    /// Hook invoked on the main thread after a signed-in account mutates a deck or card locally.
    static var onLocalMutation: ((String) -> Void)?

    private var realm: Realm { RealmService.shared.realm }
    private let ownerKeyProvider: () -> String
    private let now: () -> Date
    var instanceMutationHandler: ((String) -> Void)?

    init(ownerKey: @escaping () -> String = { AuthSession.shared.currentUser?.id ?? "" },
         now: @escaping () -> Date = Date.init) {
        self.ownerKeyProvider = ownerKey
        self.now = now
    }

    var currentOwnerKey: String { ownerKeyProvider() }

    static func systemDeckKey(for id: String) -> String {
        systemDeckKeys.contains(id) ? id : ""
    }

    static func systemCardKey(for id: String) -> String {
        systemCardPrefixes.contains(where: { id.hasPrefix($0) }) ? id : ""
    }

    static func notifyLocalMutation(ownerKey: String) {
        guard !ownerKey.isEmpty else { return }
        onLocalMutation?(ownerKey)
    }

    private func notifyMutation(_ owner: String) {
        guard !owner.isEmpty else { return }
        instanceMutationHandler?(owner)
        Self.onLocalMutation?(owner)
    }

    func getAll() -> [DeskEntity] {
        let owner = currentOwnerKey
        let desks = realm.objects(RDesk.self).filter("ownerKey == %@ AND deletedAt == nil", owner)
        return Array(desks).map { $0.toEntity() }.sorted { $0.date > $1.date }
    }

    func deskFromId(_ id: String) -> RDesk? {
        let owner = currentOwnerKey
        if let direct = realm.object(ofType: RDesk.self, forPrimaryKey: id),
           direct.ownerKey == owner, direct.deletedAt == nil {
            return direct
        }
        // Fallback for system decks stored under a UUID primary key when another account/guest already occupied the literal id.
        return realm.objects(RDesk.self)
            .filter("ownerKey == %@ AND clientDeckKey == %@ AND deletedAt == nil", owner, id)
            .first
    }

    func desk(withId id: String) -> DeskEntity? {
        deskFromId(id)?.toEntity()
    }

    /// Looks up an active local deck linked to a given server deck UUID for the current owner.
    func desk(withServerDeckId serverDeckId: String) -> DeskEntity? {
        let owner = currentOwnerKey
        if let direct = deskFromId(serverDeckId) { return direct.toEntity() }
        return realm.objects(RDesk.self)
            .filter("ownerKey == %@ AND deletedAt == nil AND (serverDeckId ==[c] %@ OR id ==[c] %@)", owner, serverDeckId, serverDeckId)
            .first?.toEntity()
    }

    /// Realm raises an uncatchable exception on a duplicate primary key, so ids are checked first. A card id must also
    /// not be in use by another deck: saving would otherwise silently move that card out of its deck.
    private func validateIdentity(of desk: DeskEntity, allowedOwner ownerId: String?) throws {
        for card in desk.cards {
            if let existing = realm.object(ofType: RCard.self, forPrimaryKey: card.id),
               !existing.assignee.contains(where: { $0.id == ownerId }) {
                throw AppError.invalidInput(NSLocalizedString("A card in this deck already belongs to another deck.", comment: ""))
            }
        }
    }

    func add(_ desk: DeskEntity) throws {
        let owner = currentOwnerKey
        guard deskFromId(desk.id) == nil else {
            throw AppError.invalidInput(NSLocalizedString("This deck already exists.", comment: ""))
        }

        let existingAtPK = realm.object(ofType: RDesk.self, forPrimaryKey: desk.id)
        let isResurrectingOwnTombstone = existingAtPK != nil && existingAtPK?.ownerKey == owner && existingAtPK?.deletedAt != nil
        let isCrossOwnerSystemCollision = existingAtPK != nil && existingAtPK?.ownerKey != owner && Self.systemDeckKeys.contains(desk.id)

        if existingAtPK != nil && !isResurrectingOwnTombstone && !isCrossOwnerSystemCollision {
            throw AppError.invalidInput(NSLocalizedString("This deck already exists.", comment: ""))
        }

        if !isCrossOwnerSystemCollision {
            try validateIdentity(of: desk, allowedOwner: isResurrectingOwnTombstone ? desk.id : nil)
        }

        let timestamp = now()
        try realm.write {
            if isResurrectingOwnTombstone, let managed = existingAtPK {
                let incomingIds = Set(desk.cards.map(\.id))
                let oldCards = Array(managed.cards)
                var keptTombstones: [RCard] = []
                var hardDeleteCards: [RCard] = []
                for old in oldCards where !old.isInvalidated && !incomingIds.contains(old.id) {
                    if !owner.isEmpty && (managed.serverDeckId != nil || old.serverDeckCardId != nil) {
                        old.deletedAt = timestamp
                        old.updatedAt = timestamp
                        keptTombstones.append(old)
                    } else {
                        hardDeleteCards.append(old)
                    }
                }

                managed.name = desk.name
                managed.desc = desk.description
                managed.imageNamed = desk.imageNamed
                managed.sortingLanguage = desk.sortingLanguage.rawValue
                managed.date = desk.date
                managed.deletedAt = nil
                managed.updatedAt = timestamp
                managed.syncStateRaw = DeckSyncState.pending.rawValue
                managed.visibility = managed.visibility.isEmpty ? "private" : managed.visibility

                var activeCards: [RCard] = []
                for card in desk.cards {
                    if let existingCard = realm.object(ofType: RCard.self, forPrimaryKey: card.id), existingCard.ownerKey == owner {
                        let imageChanged = existingCard.imageUrl != card.imageUrl
                        existingCard.frontText = card.frontText
                        existingCard.frontExtraText = card.frontExtraText
                        existingCard.backText = card.backText
                        existingCard.backExtraText = card.backExtraText
                        existingCard.imageUrl = card.imageUrl
                        existingCard.videoUrl = card.videoUrl
                        if imageChanged { existingCard.uploadedImageAssetId = nil }
                        if existingCard.clientCardKey.isEmpty {
                            existingCard.clientCardKey = Self.systemCardKey(for: existingCard.id)
                        }
                        existingCard.updatedAt = timestamp
                        existingCard.deletedAt = nil
                        activeCards.append(existingCard)
                    } else {
                        let rCard = makeNewCard(card, owner: owner, timestamp: timestamp, avoidCollision: true)
                        realm.add(rCard)
                        activeCards.append(rCard)
                    }
                }
                managed.cards.removeAll()
                managed.cards.append(objectsIn: activeCards)
                managed.cards.append(objectsIn: keptTombstones)
                if !hardDeleteCards.isEmpty {
                    let orphaned = hardDeleteCards.filter { !$0.isInvalidated && $0.assignee.isEmpty }
                    realm.deleteExamples(forCards: orphaned.map(\.id))
                    realm.deleteReviewHistory(forCards: orphaned.map(\.id))
                    realm.delete(orphaned)
                }
                if !owner.isEmpty { realm.enqueueDeckUpsert(ownerKey: owner, entityId: managed.id, now: timestamp) }
                return
            }

            let rDesk = RDesk()
            rDesk.id = isCrossOwnerSystemCollision ? UUID().uuidString : desk.id
            rDesk.name = desk.name
            rDesk.desc = desk.description
            rDesk.imageNamed = desk.imageNamed
            rDesk.sortingLanguage = desk.sortingLanguage.rawValue
            rDesk.date = desk.date
            rDesk.ownerKey = owner
            rDesk.clientDeckKey = Self.systemDeckKey(for: desk.id)
            rDesk.updatedAt = timestamp
            rDesk.deletedAt = nil
            rDesk.syncStateRaw = DeckSyncState.pending.rawValue
            rDesk.visibility = "private"

            for card in desk.cards {
                let rCard = makeNewCard(card, owner: owner, timestamp: timestamp, avoidCollision: isCrossOwnerSystemCollision)
                rDesk.cards.append(rCard)
            }
            realm.add(rDesk)
            if !owner.isEmpty { realm.enqueueDeckUpsert(ownerKey: owner, entityId: rDesk.id, now: timestamp) }
        }
        notifyMutation(owner)
    }

    /// Replaces the deck's fields and card list in one transaction. The creation date and identity are kept;
    /// cards dropped from an unsynced/guest deck are hard-deleted, while cards dropped from a synced deck become tombstones
    /// until the server confirms deletion.
    func update(_ desk: DeskEntity) throws {
        let owner = currentOwnerKey
        guard let managed = deskFromId(desk.id) else {
            throw AppError.entityNotFound(NSLocalizedString("deck", comment: ""))
        }
        try validateIdentity(of: desk, allowedOwner: managed.id)

        let timestamp = now()
        try realm.write {
            let previousActive = Array(managed.cards.filter { $0.deletedAt == nil })
            let previousTombstones = Array(managed.cards.filter { $0.deletedAt != nil })

            managed.name = desk.name
            managed.desc = desk.description
            managed.imageNamed = desk.imageNamed
            managed.sortingLanguage = desk.sortingLanguage.rawValue

            var updatedActive: [RCard] = []
            updatedActive.reserveCapacity(desk.cards.count)
            for (index, card) in desk.cards.enumerated() {
                if let existing = realm.object(ofType: RCard.self, forPrimaryKey: card.id) {
                    let imageChanged = existing.imageUrl != card.imageUrl
                    let textChanged = existing.frontText != card.frontText
                        || existing.frontExtraText != card.frontExtraText
                        || existing.backText != card.backText
                        || existing.backExtraText != card.backExtraText
                        || imageChanged
                        || existing.videoUrl != card.videoUrl
                        || existing.deletedAt != nil
                    let orderChanged = previousActive.firstIndex(where: { $0.id == existing.id }) != index

                    existing.frontText = card.frontText
                    existing.frontExtraText = card.frontExtraText
                    existing.backText = card.backText
                    existing.backExtraText = card.backExtraText
                    existing.imageUrl = card.imageUrl
                    existing.videoUrl = card.videoUrl
                    if imageChanged { existing.uploadedImageAssetId = nil }
                    existing.ownerKey = owner
                    existing.deletedAt = nil
                    if existing.clientCardKey.isEmpty {
                        existing.clientCardKey = Self.systemCardKey(for: existing.id)
                    }
                    if textChanged || orderChanged {
                        existing.updatedAt = timestamp
                    }
                    updatedActive.append(existing)
                } else {
                    let created = makeNewCard(card, owner: owner, timestamp: timestamp, avoidCollision: false)
                    realm.add(created)
                    updatedActive.append(created)
                }
            }

            let activeIDs = Set(updatedActive.map(\.id))
            let dropped = previousActive.filter { !$0.isInvalidated && !activeIDs.contains($0.id) }
            var keptTombstones = previousTombstones.filter { !$0.isInvalidated && !activeIDs.contains($0.id) }
            var hardDeleteCards: [RCard] = []

            for card in dropped {
                if !owner.isEmpty && (managed.serverDeckId != nil || card.serverDeckCardId != nil) {
                    card.deletedAt = timestamp
                    card.updatedAt = timestamp
                    keptTombstones.append(card)
                } else {
                    hardDeleteCards.append(card)
                }
            }

            managed.cards.removeAll()
            managed.cards.append(objectsIn: updatedActive)
            managed.cards.append(objectsIn: keptTombstones)

            if !hardDeleteCards.isEmpty {
                let orphaned = hardDeleteCards.filter { !$0.isInvalidated && $0.assignee.isEmpty }
                realm.deleteExamples(forCards: orphaned.map(\.id))
                realm.deleteReviewHistory(forCards: orphaned.map(\.id))
                realm.delete(orphaned)
            }

            managed.updatedAt = timestamp
            managed.syncStateRaw = DeckSyncState.pending.rawValue
            if !owner.isEmpty { realm.enqueueDeckUpsert(ownerKey: owner, entityId: managed.id, now: timestamp) }
        }
        notifyMutation(owner)
    }

    func delete(_ desk: DeskEntity) throws {
        let owner = currentOwnerKey
        guard let managed = deskFromId(desk.id) else {
            throw AppError.entityNotFound(NSLocalizedString("deck", comment: ""))
        }

        let timestamp = now()
        try realm.write {
            if !owner.isEmpty && managed.serverDeckId != nil {
                // Soft-delete synced deck as a tombstone until the server confirms archival.
                managed.deletedAt = timestamp
                managed.updatedAt = timestamp
                managed.syncStateRaw = DeckSyncState.pending.rawValue
                realm.enqueueDeckUpsert(ownerKey: owner, entityId: managed.id, now: timestamp)
                return
            }

            if !owner.isEmpty {
                realm.removeDeckUpsert(ownerKey: owner, entityId: managed.id)
            }
            let cards = Array(managed.cards)
            realm.delete(managed)
            let dropped = cards.filter { !$0.isInvalidated && $0.assignee.isEmpty }
            realm.deleteExamples(forCards: dropped.map(\.id))
            realm.deleteReviewHistory(forCards: dropped.map(\.id))
            realm.delete(dropped)
        }
        NotificationCenter.default.post(name: Self.didDeleteDeck, object: nil)
        notifyMutation(owner)
    }

    private func makeNewCard(_ card: CardEntity, owner: String, timestamp: Date, avoidCollision: Bool) -> RCard {
        let rCard = card.toRealm()
        let systemKey = Self.systemCardKey(for: card.id)
        if avoidCollision, realm.object(ofType: RCard.self, forPrimaryKey: card.id) != nil {
            rCard.id = UUID().uuidString
        }
        rCard.ownerKey = owner
        rCard.clientCardKey = systemKey
        rCard.updatedAt = timestamp
        rCard.deletedAt = nil
        return rCard
    }
}
