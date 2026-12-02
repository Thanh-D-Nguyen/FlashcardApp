import XCTest
import RealmSwift
@testable import FlashcardApp

/// Repository behaviour against a real (in-memory) Realm: the persistence contract behind the Cards tab.
final class DeskManagementTests: XCTestCase {
    private var repository: DeskManagement!
    private var realm: Realm!

    override func setUpWithError() throws {
        let configuration = Realm.Configuration(inMemoryIdentifier: "desk-management-\(UUID().uuidString)",
                                                objectTypes: RealmService.storedTypes)
        realm = try Realm(configuration: configuration)
        RealmService.shared.realm = realm
        repository = DeskManagement()
    }

    override func tearDownWithError() throws {
        repository = nil
        realm = nil
        RealmService.shared.realm = nil
    }

    private func makeCard(_ id: String, front: String, back: String) -> CardEntity {
        let card = CardEntity()
        card.id = id
        card.frontText = front
        card.backText = back
        return card
    }

    private func makeDesk(id: String = "desk-1", cards: [CardEntity]) -> DeskEntity {
        let desk = DeskEntity()
        desk.id = id
        desk.name = "JLPT N5"
        desk.description = "Basics"
        desk.cards = cards
        return desk
    }

    func test_addPersistsTheCardDirection() throws {
        let desk = makeDesk(cards: [makeCard("a", front: "犬", back: "chó")])
        desk.sortingLanguage = .opposite
        try repository.add(desk)

        XCTAssertEqual(repository.getAll().first?.sortingLanguage, .opposite)
    }

    func test_addKeepsReadingNoteAndImageReferenceOfEveryCard() throws {
        let card = makeCard("a", front: "会議", back: "cuộc họp")
        card.frontExtraText = "かいぎ"
        card.backExtraText = "formal"
        card.imageUrl = "local-image:abc.jpg"
        try repository.add(makeDesk(cards: [card]))

        let stored = try XCTUnwrap(repository.getAll().first?.cards.first)
        XCTAssertEqual(stored.frontExtraText, "かいぎ")
        XCTAssertEqual(stored.backExtraText, "formal")
        XCTAssertEqual(stored.imageUrl, "local-image:abc.jpg")
    }

    func test_deleteRemovesTheDeckAndItsCards() throws {
        try repository.add(makeDesk(id: "keep", cards: [makeCard("k1", front: "a", back: "b")]))
        try repository.add(makeDesk(id: "gone", cards: [makeCard("g1", front: "c", back: "d"), makeCard("g2", front: "e", back: "f")]))

        try repository.delete(try XCTUnwrap(repository.getAll().first { $0.id == "gone" }))

        XCTAssertEqual(repository.getAll().map(\.id), ["keep"])
        XCTAssertEqual(realm.objects(RCard.self).map(\.id), ["k1"], "Cards of a deleted deck must not stay behind")
    }

    private func saveAttempt(_ id: String, card: String, owner: String = "", version: String = "v1") throws {
        try RealmReviewHistoryStore().save(ReviewAttempt(id: id, cardID: card, result: .correct, hints: [], contentVersion: version,
                                                         answeredAt: Date(timeIntervalSince1970: 1_700_000_000)), ownerKey: owner)
    }

    func test_deletingADeckDeletesTheReviewHistoryOfItsCardsForEveryLearnerButNotOfOtherDecks() throws {
        try repository.add(makeDesk(id: "keep", cards: [makeCard("k1", front: "a", back: "b")]))
        try repository.add(makeDesk(id: "gone", cards: [makeCard("g1", front: "c", back: "d")]))
        try saveAttempt("r/0", card: "g1", owner: "")
        try saveAttempt("r/1", card: "g1", owner: "account")
        try saveAttempt("r/2", card: "k1", owner: "account")

        try repository.delete(try XCTUnwrap(repository.getAll().first { $0.id == "gone" }))

        XCTAssertEqual(realm.objects(RReviewAttempt.self).map(\.cardId), ["k1"], "No review history is left for a deleted card")
        XCTAssertEqual(Set(realm.objects(RReviewState.self).map(\.cardId)), ["k1"], "Nor a schedule")
    }

    func test_droppingACardFromADeckDeletesItsReviewHistory() throws {
        try repository.add(makeDesk(cards: [makeCard("a", front: "1", back: "1"), makeCard("b", front: "2", back: "2")]))
        try saveAttempt("r/0", card: "a")
        try saveAttempt("r/1", card: "b")
        let edited = try XCTUnwrap(repository.getAll().first)
        edited.cards = edited.cards.filter { $0.id != "b" }
        try repository.update(edited)

        XCTAssertEqual(realm.objects(RReviewAttempt.self).map(\.cardId), ["a"])
        XCTAssertEqual(realm.objects(RReviewState.self).map(\.cardId), ["a"])
    }

    func test_editingACardKeepsItsReviewHistoryWithTheWordingItWasAnsweredAgainst() throws {
        try repository.add(makeDesk(cards: [makeCard("a", front: "犬", back: "chó")]))
        try saveAttempt("r/0", card: "a", version: "old-wording")
        let edited = try XCTUnwrap(repository.getAll().first)
        edited.cards[0].backText = "con chó"
        try repository.update(edited)

        let kept = try XCTUnwrap(realm.objects(RReviewAttempt.self).first)
        XCTAssertEqual(kept.cardId, "a")
        XCTAssertEqual(kept.contentVersion, "old-wording")
        XCTAssertEqual(realm.objects(RReviewState.self).first?.cardId, "a", "The schedule stays too, until the next answer replaces it")
    }

    func test_deleteOfAnUnknownDeckThrowsInsteadOfCrashing() {
        XCTAssertThrowsError(try repository.delete(makeDesk(id: "missing", cards: [])))
    }

    func test_updateRemovesCardsDroppedFromTheDeck() throws {
        try repository.add(makeDesk(cards: [makeCard("a", front: "1", back: "1"),
                                            makeCard("b", front: "2", back: "2"),
                                            makeCard("c", front: "3", back: "3")]))
        let edited = try XCTUnwrap(repository.getAll().first)
        edited.cards = edited.cards.filter { $0.id != "b" }
        try repository.update(edited)

        XCTAssertEqual(repository.getAll().first?.cards.map(\.id), ["a", "c"])
        XCTAssertEqual(Set(realm.objects(RCard.self).map(\.id)), ["a", "c"], "A removed card must not remain as an orphan")
    }

    func test_updateKeepsIdentityDateAndPersistsNewOrder() throws {
        try repository.add(makeDesk(cards: [makeCard("a", front: "1", back: "1"), makeCard("b", front: "2", back: "2")]))
        let original = try XCTUnwrap(repository.getAll().first)
        let edited = try XCTUnwrap(repository.getAll().first)   // a separate copy: DeskEntity is a class
        edited.name = "Renamed"
        edited.sortingLanguage = .opposite
        edited.cards = original.cards.reversed()
        try repository.update(edited)

        let stored = try XCTUnwrap(repository.getAll().first)
        XCTAssertEqual(repository.getAll().count, 1)
        XCTAssertEqual(stored.id, original.id)
        XCTAssertEqual(stored.date, original.date)
        XCTAssertEqual(stored.name, "Renamed")
        XCTAssertEqual(stored.sortingLanguage, .opposite)
        XCTAssertEqual(stored.cards.map(\.id), ["b", "a"])
    }

    func test_updateOfADeckDeletedMeanwhileThrowsInsteadOfResurrectingIt() throws {
        let desk = makeDesk(cards: [makeCard("a", front: "1", back: "1")])
        try repository.add(desk)
        try repository.delete(try XCTUnwrap(repository.getAll().first))

        XCTAssertThrowsError(try repository.update(desk))
        XCTAssertTrue(repository.getAll().isEmpty)
    }

    func test_deskLookupByIdReturnsAnIndependentCopy() throws {
        try repository.add(makeDesk(cards: [makeCard("a", front: "1", back: "1")]))
        XCTAssertEqual(repository.desk(withId: "desk-1")?.cards.map(\.id), ["a"])
        XCTAssertNil(repository.desk(withId: "nope"))
    }

    func test_decksAreIsolatedByOwnerKeyAndDefaultToPrivateVisibility() throws {
        var currentOwner = "user-a"
        let scoped = DeskManagement(ownerKey: { currentOwner })
        try scoped.add(makeDesk(id: "deck-a", cards: [makeCard("ca", front: "犬", back: "chó")]))

        let storedA = try XCTUnwrap(realm.object(ofType: RDesk.self, forPrimaryKey: "deck-a"))
        XCTAssertEqual(storedA.ownerKey, "user-a")
        XCTAssertEqual(storedA.visibility, "private")
        XCTAssertEqual(storedA.cards.first?.ownerKey, "user-a")
        XCTAssertEqual(realm.objects(RSyncOutbox.self).filter("ownerKey == 'user-a'").count, 1)

        currentOwner = "user-b"
        XCTAssertTrue(scoped.getAll().isEmpty, "Account B must not see Account A's decks")
        XCTAssertNil(scoped.desk(withId: "deck-a"))

        try scoped.add(makeDesk(id: "deck-b", cards: [makeCard("cb", front: "猫", back: "mèo")]))
        XCTAssertEqual(scoped.getAll().map(\.id), ["deck-b"])

        currentOwner = ""
        XCTAssertTrue(scoped.getAll().isEmpty, "Guest must not see signed-in accounts' decks")
        try scoped.add(makeDesk(id: "guest-deck", cards: [makeCard("cg", front: "鳥", back: "chim")]))
        XCTAssertEqual(realm.objects(RSyncOutbox.self).filter("ownerKey == ''").count, 0, "Guest edits never enqueue sync outbox")
    }

    func test_updatingASyncedDeckPreservesServerMetadataAndTombstonesDroppedCards() throws {
        let scoped = DeskManagement(ownerKey: { "user-a" })
        try scoped.add(makeDesk(id: "deck-s", cards: [makeCard("c1", front: "犬", back: "chó"), makeCard("c2", front: "猫", back: "mèo")]))

        try realm.write {
            let rDeck = realm.object(ofType: RDesk.self, forPrimaryKey: "deck-s")!
            rDeck.serverDeckId = "11111111-1111-4111-8111-111111111111"
            rDeck.syncStateRaw = DeckSyncState.synced.rawValue
            rDeck.cards[0].serverDeckCardId = "22222222-2222-4222-8222-222222222221"
            rDeck.cards[0].uploadedImageAssetId = "asset-1"
            rDeck.cards[1].serverDeckCardId = "22222222-2222-4222-8222-222222222222"
            realm.delete(realm.objects(RSyncOutbox.self))
        }

        let edited = try XCTUnwrap(scoped.desk(withId: "deck-s"))
        edited.cards[0].backText = "con chó"
        edited.cards = [edited.cards[0]]
        try scoped.update(edited)

        // Repeated edits coalesce into a single outbox row.
        edited.name = "Renamed"
        try scoped.update(edited)

        XCTAssertEqual(scoped.desk(withId: "deck-s")?.cards.map(\.id), ["c1"], "Tombstoned card is hidden from callers")
        let keptCard = try XCTUnwrap(realm.object(ofType: RCard.self, forPrimaryKey: "c1"))
        XCTAssertEqual(keptCard.serverDeckCardId, "22222222-2222-4222-8222-222222222221")
        XCTAssertEqual(keptCard.uploadedImageAssetId, "asset-1", "Unchanged image keeps its uploaded asset id")
        let droppedCard = try XCTUnwrap(realm.object(ofType: RCard.self, forPrimaryKey: "c2"))
        XCTAssertNotNil(droppedCard.deletedAt, "Synced card dropped from deck becomes a tombstone")
        XCTAssertEqual(realm.objects(RSyncOutbox.self).count, 1, "Multiple edits coalesce into one outbox entry")

        // Deleting a synced deck turns it into a tombstone hidden from getAll() and enqueued for sync.
        try scoped.delete(try XCTUnwrap(scoped.desk(withId: "deck-s")))
        XCTAssertTrue(scoped.getAll().isEmpty)
        XCTAssertNil(scoped.desk(withId: "deck-s"))
        XCTAssertNotNil(realm.object(ofType: RDesk.self, forPrimaryKey: "deck-s")?.deletedAt)
        XCTAssertEqual(realm.objects(RSyncOutbox.self).count, 1)
    }
}
