import Foundation
import RxSwift

protocol HomeInteractorInterface: AnyObject {
    func listLevels() -> Single<[BJTLevelDTO]>
    func kanjiArt() -> Single<[KanjiCardItem]>
    func content(code: String, kind: HomeContentKind, offset: Int) -> Single<[HomeRow]>
}

struct J4KanjiStudyGroup {
    static let deckKey = "j4-kanji"
    static let cardKeyPrefix = "j4-kanji:"
    static let limit = 10

    let deckID: String
    let cardIDs: [String]
    let added: Int
    var alreadySaved: Int { cardIDs.count - added }

    static func save(_ rows: [HomeRow], decks: DeskRepositoryInterface = DeskManagement.shared,
                     cards: CardRepositoryInterface = CardManagement.shared) throws -> Self {
        let existing = decks.deskFromId(deckKey)
        let held = existing.map(activeCardIDs) ?? [:]
        var seen = Set<UUID>()
        var ids: [String] = []
        var additions: [CardEntity] = []
        for row in rows {
            guard let uuid = UUID(uuidString: row.id), let meaning = row.studyMeaning,
                  seen.insert(uuid).inserted else { continue }
            let id = cardKeyPrefix + uuid.uuidString.lowercased()
            ids.append(id)
            if held[id] == nil {
                let card = CardEntity()
                card.id = id
                card.frontText = row.title
                card.frontExtraText = row.reading ?? ""
                card.backText = meaning
                card.imageUrl = row.illustrationURL?.absoluteString ?? ""
                additions.append(card)
            }
            if ids.count == limit { break }
        }
        guard !ids.isEmpty else { throw AppError.invalidInput(NSLocalizedString("Select kanji with a meaning.", comment: "")) }
        if !additions.isEmpty {
            if let existing {
                try cards.add(additions, toDesk: existing.toEntity())
            } else {
                let deck = DeskEntity()
                deck.id = deckKey
                deck.name = NSLocalizedString("J4 Kanji", comment: "Local deck for kanji selected in J4")
                deck.cards = additions
                try decks.add(deck)
            }
        }
        guard let stored = decks.deskFromId(deckKey) else {
            throw AppError.entityNotFound(NSLocalizedString("deck", comment: ""))
        }
        let actualIDs = activeCardIDs(in: stored)
        let selected = ids.compactMap { actualIDs[$0] }
        guard selected.count == ids.count else {
            throw AppError.entityNotFound(NSLocalizedString("card", comment: ""))
        }
        return Self(deckID: stored.id, cardIDs: selected, added: additions.count)
    }

    private static func activeCardIDs(in deck: RDesk) -> [String: String] {
        var ids: [String: String] = [:]
        for card in deck.cards where card.deletedAt == nil {
            let key = card.clientCardKey.isEmpty ? card.id : card.clientCardKey
            ids[key] = card.id
        }
        return ids
    }
}

final class HomeInteractor: HomeInteractorInterface {
    private let api: BJTLevelAPI
    private let dictionary: BJTDictionaryAPIInterface

    init(api: BJTLevelAPI = .shared, dictionary: BJTDictionaryAPIInterface = BJTDictionaryAPI.shared) {
        self.api = api
        self.dictionary = dictionary
    }

    func kanjiArt() -> Single<[KanjiCardItem]> {
        dictionary.kanjiGroups().map { groups in
            groups.flatMap { $0.members.map(KanjiCardItem.init) }.filter { $0.illustrationURL != nil }
        }
    }

    func listLevels() -> Single<[BJTLevelDTO]> { api.list() }

    func content(code: String, kind: HomeContentKind, offset: Int) -> Single<[HomeRow]> {
        let baseURL = api.baseURL
        switch kind {
        case .vocabulary:
            return api.vocabulary(code: code, offset: offset).map { items in
                items.map { item in
                    let meanings = item.senses.compactMap(\.meaningVi)
                    let summary = item.shortMeaningVi.flatMap { $0.isEmpty ? nil : $0 } ?? meanings.first
                    let detail = ([item.reading, item.shortMeaningVi].compactMap { $0 } + meanings)
                        .filter { !$0.isEmpty }.joined(separator: "\n")
                    return HomeRow(id: item.id, title: item.headword,
                                   subtitle: [item.reading, summary].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "),
                                   detail: detail,
                                   reading: item.reading.flatMap { $0.isEmpty ? nil : $0 }, meaning: summary,
                                   explanations: meanings.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty },
                                   illustrationURL: APIContentMediaURL.resolve(item.imageUrl, apiBaseURL: baseURL),
                                   audioURL: APIContentMediaURL.resolve(item.audioUrl, apiBaseURL: baseURL))
                }
            }
        case .kanji:
            return api.kanji(code: code, offset: offset).map { items in
                items.map { item in
                    let readings = [item.onyomi, item.kunyomi].compactMap { $0 }.filter { !$0.isEmpty }
                    return HomeRow(id: item.id, title: item.character,
                                   subtitle: ([item.meaningVi].compactMap { $0 } + readings).joined(separator: " · "),
                                   detail: ([item.meaningVi].compactMap { $0 } + readings).joined(separator: "\n"),
                                   reading: readings.isEmpty ? nil : readings.joined(separator: " · "),
                                   meaning: item.meaningVi.flatMap { $0.isEmpty ? nil : $0 },
                                   isGlyph: true,
                                   onyomi: item.onyomi.flatMap { $0.isEmpty ? nil : $0 },
                                   kunyomi: item.kunyomi.flatMap { $0.isEmpty ? nil : $0 },
                                   illustrationURL: KanjiCardItem.validatedIllustrationURL(item.illustrationUrl),
                                   audioURL: APIContentMediaURL.resolve(item.audioUrl, apiBaseURL: baseURL))
                }
            }
        case .grammar:
            return api.grammar(code: code, offset: offset).map { items in
                items.map { item in
                    let explanations = item.details.compactMap(\.explanationVi)
                        .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                    return HomeRow(id: item.id, title: item.pattern, subtitle: item.meaningVi ?? "",
                                   detail: ([item.meaningVi].compactMap { $0 } + explanations)
                                       .filter { !$0.isEmpty }.joined(separator: "\n"),
                                   meaning: item.meaningVi.flatMap { $0.isEmpty ? nil : $0 },
                                   explanations: explanations,
                                   illustrationURL: APIContentMediaURL.resolve(item.imageUrl, apiBaseURL: baseURL),
                                   exampleIllustrationURL: APIContentMediaURL.resolve(item.exampleImageUrl, apiBaseURL: baseURL))
                }
            }
        }
    }
}
