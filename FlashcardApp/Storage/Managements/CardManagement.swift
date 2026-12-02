//
//  CardManagement.swift
//  FlashcardApp
//
//  Created by タイン・グエン on 2023/02/23.
//

import Foundation
import RealmSwift

class CardManagement: CardRepositoryInterface {
    static let shared = CardManagement()

    private let desks: DeskManagement
    private let now: () -> Date

    init(desks: DeskManagement = .shared, now: @escaping () -> Date = Date.init) {
        self.desks = desks
        self.now = now
    }

    func add(_ card: CardEntity, toDesk desk: DeskEntity) throws {
        try add([card], toDesk: desk)
    }

    func add(_ cards: [CardEntity], toDesk desk: DeskEntity) throws {
        guard let realmDesk = desks.deskFromId(desk.id) else {
            throw AppError.entityNotFound(NSLocalizedString("deck", comment: ""))
        }
        let realm = RealmService.shared.realm!
        // Realm raises an uncatchable exception for a duplicate primary key, so ids are checked first.
        // A tombstoned card in this same deck (or unassigned) may be resurrected in place rather than colliding.
        let collidingWithSameOwner = cards.contains { card in
            guard let existing = realm.object(ofType: RCard.self, forPrimaryKey: card.id) else { return false }
            guard existing.ownerKey == realmDesk.ownerKey else { return false }
            if existing.deletedAt != nil && (existing.assignee.isEmpty || existing.assignee.contains(where: { $0.id == realmDesk.id })) {
                return false
            }
            return true
        }
        guard Set(cards.map(\.id)).count == cards.count, !collidingWithSameOwner else {
            throw AppError.invalidInput(NSLocalizedString("A card in this deck already belongs to another deck.", comment: ""))
        }
        let owner = realmDesk.ownerKey
        let timestamp = now()
        try realm.write {
            for card in cards {
                let rCard = upsertOrMakeCard(card, owner: owner, timestamp: timestamp, in: realmDesk, realm: realm)
                if let idx = realmDesk.cards.firstIndex(of: rCard) {
                    realmDesk.cards.remove(at: idx)
                }
                if let firstTombstone = realmDesk.cards.firstIndex(where: { $0.deletedAt != nil }) {
                    realmDesk.cards.insert(rCard, at: firstTombstone)
                } else {
                    realmDesk.cards.append(rCard)
                }
            }
            realmDesk.updatedAt = timestamp
            realmDesk.syncStateRaw = DeckSyncState.pending.rawValue
            if !owner.isEmpty { realm.enqueueDeckUpsert(ownerKey: owner, entityId: realmDesk.id, now: timestamp) }
        }
        DeskManagement.notifyLocalMutation(ownerKey: owner)
    }

    private func upsertOrMakeCard(_ card: CardEntity, owner: String, timestamp: Date, in realmDesk: RDesk, realm: Realm) -> RCard {
        let systemKey = DeskManagement.systemCardKey(for: card.id)
        if let existing = realm.object(ofType: RCard.self, forPrimaryKey: card.id) {
            if existing.ownerKey == owner {
                let imageChanged = existing.imageUrl != card.imageUrl
                existing.frontText = card.frontText
                existing.frontExtraText = card.frontExtraText
                existing.backText = card.backText
                existing.backExtraText = card.backExtraText
                existing.imageUrl = card.imageUrl
                existing.videoUrl = card.videoUrl
                if imageChanged { existing.uploadedImageAssetId = nil }
                if existing.clientCardKey.isEmpty { existing.clientCardKey = systemKey }
                existing.updatedAt = timestamp
                existing.deletedAt = nil
                return existing
            }
            let rCard = card.toRealm()
            rCard.id = UUID().uuidString
            rCard.ownerKey = owner
            rCard.clientCardKey = systemKey
            rCard.updatedAt = timestamp
            rCard.deletedAt = nil
            realm.add(rCard)
            return rCard
        }
        let rCard = card.toRealm()
        rCard.ownerKey = owner
        rCard.clientCardKey = systemKey
        rCard.updatedAt = timestamp
        rCard.deletedAt = nil
        realm.add(rCard)
        return rCard
    }
}
