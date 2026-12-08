//
//  RDesk.swift
//  FlashcardApp
//
//  Created by タイン・グエン on 2023/02/23.
//

import Foundation
import RealmSwift

class RDesk: Object {
    @Persisted(primaryKey: true) var id: String
    @Persisted var name: String
    @Persisted var desc: String
    @Persisted var sortingLanguage: Int
    @Persisted var imageNamed: String
    @Persisted var cards: List<RCard>

    @Persisted var date: Date

    // Schema 8 sync & multi-account isolation fields
    @Persisted(indexed: true) var ownerKey: String = ""
    @Persisted var serverDeckId: String?
    @Persisted var clientDeckKey: String = ""
    @Persisted var updatedAt: Date = Date()
    @Persisted var deletedAt: Date?
    @Persisted var lastSyncedServerUpdatedAt: Date?
    @Persisted var syncStateRaw: String = DeckSyncState.pending.rawValue
    @Persisted var visibility: String = "private"
}

extension RDesk {
    func toEntity() -> DeskEntity {
        let desk = DeskEntity()
        desk.id = id
        desk.clientDeckKey = clientDeckKey
        desk.name = name
        desk.description = desc
        desk.imageNamed = imageNamed
        desk.sortingLanguage = LanguageSortingType(rawValue: sortingLanguage) ?? .normal
        desk.cards = cards.filter { $0.deletedAt == nil }.map { $0.toEntity() }
        desk.date = date
        return desk
    }
}
