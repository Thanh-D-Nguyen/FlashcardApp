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
