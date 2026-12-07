//
//  KanjiCardItem.swift
//  FlashcardApp
//
//  Presentation entities for the illustrated thematic kanji grid (SPEC 4.4):
//  pure structs mapped from the groups DTOs, not Realm objects — the group
//  catalogue is remote and read-only, like the dictionary itself.
//

import Foundation

struct KanjiThemeGroup: Equatable {
    let id: String
    let slug: String
    /// Vietnamese group name ("Ăn uống").
    let titleVi: String
    let titleJa: String?
    /// The "Ngày N" pacing label of the grid.
    let dayIndex: Int
    var cards: [KanjiCardItem]

    init(_ dto: BJTKanjiGroupDTO) {
        id = dto.id
        slug = dto.slug
        titleVi = dto.titleVi
        titleJa = dto.titleJa
        dayIndex = dto.dayIndex
        cards = dto.members.sorted { $0.position < $1.position }.map(KanjiCardItem.init)
    }
}

struct KanjiCardItem: Equatable {
    let id: String
    let character: String
    let position: Int
    /// The single reading on the card face (SPEC 3.2).
    let reading: String
    /// Everyday Vietnamese gloss — the card's primary meaning.
    let glossVi: String?
    /// Sino-Vietnamese reading ("NOÃN"), the card's secondary line.
    let meaningVi: String?
    /// The resolved illustration to load, or `nil` when the kanji has none
    /// yet (or the backend sent an unusable value): the card then shows the
    /// typographic radical placeholder, never a broken image.
    let illustrationURL: URL?
    /// First component of the kanji, drawn large on the placeholder.
    let radical: String?

    init(_ dto: BJTKanjiCardDTO) {
        id = dto.id
        character = dto.character
        position = dto.position
        reading = Self.cardFaceReading(cardReading: dto.cardReading, kunyomi: dto.kunyomi, onyomi: dto.onyomi)
        glossVi = dto.glossVi
        meaningVi = dto.meaningVi
        illustrationURL = Self.validatedIllustrationURL(dto.illustrationUrl)
        radical = dto.radical
    }

    /// The entry the card opens: the existing kanji detail screen.
    var dictionaryItem: DictionaryItem {
        DictionaryItem(kind: .kanji, id: id, title: character,
                       reading: reading.isEmpty ? nil : reading,
                       meaning: glossVi ?? meaningVi)
    }

    /// Editorial `cardReading` when present, otherwise the first listed
    /// kun'yomi, then on'yomi — the same fallback the web card applies.
    static func cardFaceReading(cardReading: String?, kunyomi: String?, onyomi: String?) -> String {
        firstToken(cardReading) ?? firstToken(kunyomi) ?? firstToken(onyomi) ?? ""
    }

    private static func firstToken(_ value: String?) -> String? {
        guard let token = value?.split(whereSeparator: { $0.isWhitespace }).first, !token.isEmpty else { return nil }
        return String(token)
    }

    /// Only an absolute http(s) URL with a host may reach the image loader.
    static func validatedIllustrationURL(_ raw: String?) -> URL? {
        guard let raw, !raw.isEmpty, let url = URL(string: raw),
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              url.host != nil else { return nil }
        return url
    }
}

/// Real summary of the thematic kanji catalogue returned by `GET /content/kanji/groups`.
/// Returns `nil` when there are no non-empty groups so entry cards never fabricate counts.
struct KanjiThemeSummary: Equatable {
    let themeCount: Int
    let cardCount: Int
    let featuredCard: KanjiCardItem
    /// Up to `maxSamples` additional real characters from the loaded groups, spread across themes.
    let sampleCharacters: [String]

    init?(groups: [KanjiThemeGroup], maxSamples: Int = 4) {
        let nonEmpty = groups.filter { !$0.cards.isEmpty }
        let totalCards = nonEmpty.reduce(0) { $0 + $1.cards.count }
        guard let firstCard = nonEmpty.first?.cards.first, totalCards > 0 else { return nil }
        themeCount = nonEmpty.count
        cardCount = totalCards
        featuredCard = firstCard

        var samples: [String] = []
        var seen: Set<String> = [firstCard.character]
        let maxPerGroup = nonEmpty.map(\.cards.count).max() ?? 0
        for index in 0..<maxPerGroup where samples.count < maxSamples {
            for group in nonEmpty where index < group.cards.count {
                let character = group.cards[index].character
                guard !character.isEmpty, seen.insert(character).inserted else { continue }
                samples.append(character)
                if samples.count == maxSamples { break }
            }
        }
        sampleCharacters = samples
    }
}

/// Poster-card metadata carried from `KanjiBrowse` into `DictionaryEntry`, preserving fields
/// (`glossVi`, `cardReading`, `illustrationURL`, `radical`) that `GET /kanji/{id}` does not return.
struct KanjiPosterContext: Equatable {
    let reading: String?
    let glossVi: String?
    let meaningVi: String?
    let illustrationURL: URL?
    let radical: String?

    init(_ card: KanjiCardItem) {
        self.init(reading: card.reading, glossVi: card.glossVi, meaningVi: card.meaningVi,
                  illustrationURL: card.illustrationURL, radical: card.radical)
    }

    init(reading: String? = nil, glossVi: String? = nil, meaningVi: String? = nil,
         illustrationURL: URL? = nil, radical: String? = nil) {
        self.reading = Self.clean(reading)
        self.glossVi = Self.clean(glossVi)
        self.meaningVi = Self.clean(meaningVi)
        self.illustrationURL = illustrationURL
        self.radical = Self.clean(radical)
    }

    private static func clean(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }
}
