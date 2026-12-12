//
//  DictionaryDeckWriter.swift
//  FlashcardApp
//
//  Saves a dictionary entry as a card in one of the learner's own decks. The learner always picks the deck (or asks for
//  the "Saved from dictionary" deck to be created): nothing is ever written to a deck on its own. Saving is idempotent: the
//  card has a fixed id, `dict:<deck>:<kind>:<entry id>`, and a word the deck already holds is not added again, so a double
//  tap or a repeat never duplicates it. Decks stay local; there is no deck sync with the server.
//

import Foundation

/// The content of a card made from an entry.
struct DictionaryCard: Equatable {
    let kind: DictionaryItemKind
    let entryID: String
    let front: String
    let frontExtra: String
    let back: String
    let backExtra: String
    let illustrationURL: URL?

    /// `nil` when the entry has no meaning to put on the back: a card must have both sides.
    init?(_ entry: EntryDetail) {
        switch entry {
        case .vocabulary(let detail):
            let meaning = detail.meanings.map(\.text).joined(separator: "; ")
            self.init(kind: .vocabulary, entryID: detail.id, front: detail.headword, frontExtra: detail.reading ?? "", back: meaning,
                      backExtra: detail.hanViet ?? "", illustrationURL: detail.illustrationURL)
        case .kanji(let detail):
            let readings = [detail.onyomi.joined(separator: " "), detail.kunyomi.joined(separator: " ")].filter { !$0.isEmpty }.joined(separator: " / ")
            self.init(kind: .kanji, entryID: detail.id, front: detail.character, frontExtra: readings, back: detail.meaning ?? "",
                      backExtra: detail.mnemonic.map(\.text).joined())
        case .grammar(let detail):
            self.init(kind: .grammar, entryID: detail.id, front: detail.pattern, frontExtra: detail.level ?? "", back: detail.meaning,
                      backExtra: detail.sections.compactMap(\.formation).first ?? "", illustrationURL: detail.illustrationURL)
        case .sentence(let detail):
            self.init(kind: .sentence, entryID: detail.id, front: detail.japanese, frontExtra: detail.reading ?? "", back: detail.translation ?? "", backExtra: "")
        }
        if front.isEmpty || back.isEmpty { return nil }
    }

    private init(kind: DictionaryItemKind, entryID: String, front: String, frontExtra: String, back: String, backExtra: String,
                 illustrationURL: URL? = nil) {
        self.kind = kind
        self.entryID = entryID
        self.front = front.trimmingCharacters(in: .whitespacesAndNewlines)
        self.frontExtra = frontExtra.trimmingCharacters(in: .whitespacesAndNewlines)
        self.back = back.trimmingCharacters(in: .whitespacesAndNewlines)
        self.backExtra = backExtra.trimmingCharacters(in: .whitespacesAndNewlines)
        self.illustrationURL = illustrationURL
    }
}

enum DictionaryDeckTarget: Equatable {
    case existing(deckID: String)
    case newDictionaryDeck
}

struct DictionaryBatchSaveOutcome {
    let deckID: String
    let deckName: String
    let added: Int
}

struct DictionarySaveOutcome: Equatable {
    let deckID: String
    let deckName: String
    /// The deck already held this word, so nothing was written.
    let wasAlreadyThere: Bool
}

protocol DictionaryDeckWriterInterface: AnyObject {
    func choices() -> [TodayDeckChoice]
    func dictionaryDeckExists() -> Bool
    func save(_ card: DictionaryCard, to target: DictionaryDeckTarget) throws -> DictionarySaveOutcome
}

final class DictionaryDeckWriter: DictionaryDeckWriterInterface {
    static let dictionaryDeckID = "dictionary-saved"

    private let decks: DeskRepositoryInterface
    private let cards: CardRepositoryInterface
    private let now: () -> Date

    init(decks: DeskRepositoryInterface = DeskManagement.shared, cards: CardRepositoryInterface = CardManagement.shared,
         now: @escaping () -> Date = Date.init) {
        self.decks = decks
        self.cards = cards
        self.now = now
    }

    func choices() -> [TodayDeckChoice] {
        decks.getAll().map { TodayDeckChoice(id: $0.id, name: $0.name, cardCount: $0.cards.count) }
    }

    func dictionaryDeckExists() -> Bool { decks.desk(withId: Self.dictionaryDeckID) != nil }

    func save(_ card: DictionaryCard, to target: DictionaryDeckTarget) throws -> DictionarySaveOutcome {
        let outcome = try save([card], to: target)
        return DictionarySaveOutcome(deckID: outcome.deckID, deckName: outcome.deckName, wasAlreadyThere: outcome.added == 0)
    }

    func save(_ selected: [DictionaryCard], to target: DictionaryDeckTarget) throws -> DictionaryBatchSaveOutcome {
        guard !selected.isEmpty else { throw LearnerAPIError.invalidRequest(nil) }
        let requestedDeckID: String
        switch target {
        case .existing(let id): requestedDeckID = id
        case .newDictionaryDeck: requestedDeckID = Self.dictionaryDeckID
        }
        let existing = decks.desk(withId: requestedDeckID)
        let deckID = existing?.id ?? requestedDeckID
        if existing == nil, case .existing = target { throw AppError.entityNotFound(NSLocalizedString("deck", comment: "")) }

        var knownIDs = Set(existing?.cards.flatMap { [$0.id, $0.clientCardKey].compactMap { $0 } } ?? [])
        let existingFronts = Set(existing?.cards.filter { !($0.clientCardKey ?? $0.id).hasPrefix("dict:") }.map(\.frontText) ?? [])
        let newCards = selected.compactMap { card -> CardEntity? in
            let sourceDeckID = target == .newDictionaryDeck || requestedDeckID == Self.dictionaryDeckID
                ? Self.dictionaryDeckID : deckID
            let cardID = "dict:\(sourceDeckID):\(card.kind.rawValue):\(card.entryID)"
            let equivalentID = "dict:\(deckID):\(card.kind.rawValue):\(card.entryID)"
            let systemID = "dict:\(Self.dictionaryDeckID):\(card.kind.rawValue):\(card.entryID)"
            guard !knownIDs.contains(equivalentID), !knownIDs.contains(systemID),
                  !existingFronts.contains(card.front), knownIDs.insert(cardID).inserted else { return nil }
            let entity = CardEntity()
            entity.id = cardID
            entity.frontText = card.front
            entity.frontExtraText = card.frontExtra
            entity.backText = card.back
            entity.backExtraText = card.backExtra
            entity.imageUrl = card.illustrationURL?.absoluteString ?? ""
            return entity
        }
        do {
            if let existing {
                if !newCards.isEmpty { try cards.add(newCards, toDesk: existing) }
                return DictionaryBatchSaveOutcome(deckID: deckID, deckName: existing.name, added: newCards.count)
            }
            let deck = DeskEntity()
            deck.id = deckID
            deck.name = NSLocalizedString("Saved from dictionary", comment: "Name of the deck that collects entries saved from the dictionary")
            deck.description = NSLocalizedString("Words, kanji and grammar saved from the dictionary.", comment: "Description of the dictionary deck")
            deck.cards = newCards
            deck.date = now()
            try decks.add(deck)
            return DictionaryBatchSaveOutcome(deckID: decks.desk(withId: requestedDeckID)?.id ?? deckID, deckName: deck.name, added: newCards.count)
        } catch let error as AppError {
            throw error
        } catch {
            throw AppError.databaseWriteFailed(error.localizedDescription)
        }
    }
}
