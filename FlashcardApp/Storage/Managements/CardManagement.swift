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
        guard let realmDesk = desks.deskFromId(desk.id) else {
            throw AppError.entityNotFound(NSLocalizedString("deck", comment: ""))
        }
        let realm = RealmService.shared.realm!
        let owner = realmDesk.ownerKey
        let timestamp = now()
        try realm.write {
            let rCard = makeCard(card, owner: owner, timestamp: timestamp, realm: realm)
            realmDesk.cards.append(rCard)
            realmDesk.updatedAt = timestamp
            realmDesk.syncStateRaw = DeckSyncState.pending.rawValue
            if !owner.isEmpty { realm.enqueueDeckUpsert(ownerKey: owner, entityId: realmDesk.id, now: timestamp) }
        }
        DeskManagement.notifyLocalMutation(ownerKey: owner)
    }

    func add(_ cards: [CardEntity], toDesk desk: DeskEntity) throws {
        guard let realmDesk = desks.deskFromId(desk.id) else {
            throw AppError.entityNotFound(NSLocalizedString("deck", comment: ""))
        }
        let realm = RealmService.shared.realm!
        // Realm raises an uncatchable exception for a duplicate primary key, so ids are checked first.
        let collidingWithSameOwner = cards.contains { card in
            guard let existing = realm.object(ofType: RCard.self, forPrimaryKey: card.id) else { return false }
            return existing.ownerKey == realmDesk.ownerKey
        }
        guard Set(cards.map(\.id)).count == cards.count, !collidingWithSameOwner else {
            throw AppError.invalidInput(NSLocalizedString("A card in this deck already belongs to another deck.", comment: ""))
        }
        let owner = realmDesk.ownerKey
        let timestamp = now()
        try realm.write {
            let objects = cards.map { makeCard($0, owner: owner, timestamp: timestamp, realm: realm) }
            realmDesk.cards.append(objectsIn: objects)
            realmDesk.updatedAt = timestamp
            realmDesk.syncStateRaw = DeckSyncState.pending.rawValue
            if !owner.isEmpty { realm.enqueueDeckUpsert(ownerKey: owner, entityId: realmDesk.id, now: timestamp) }
        }
        DeskManagement.notifyLocalMutation(ownerKey: owner)
    }

    private func makeCard(_ card: CardEntity, owner: String, timestamp: Date, realm: Realm) -> RCard {
        let rCard = card.toRealm()
        let systemKey = DeskManagement.systemCardKey(for: card.id)
        if let existing = realm.object(ofType: RCard.self, forPrimaryKey: card.id), existing.ownerKey != owner {
            rCard.id = UUID().uuidString
        }
        rCard.ownerKey = owner
        rCard.clientCardKey = systemKey
        rCard.updatedAt = timestamp
        rCard.deletedAt = nil
        return rCard
    }
}
