//
//  CardExamplesInteractor.swift
//  FlashcardApp
//
//  Loads linked dictionary examples or looks sentences up through public search. Search answers are kept in
//  memory for the session so flipping back and forth, or revisiting a card, does not ask the server again.
//  Cancelling the subscription cancels the request. Nothing is saved on the card.
//

import Foundation
import RxSwift

struct StudyIllustration: Equatable {
    let url: URL
    let title: String
}

struct StudyExampleContent: Equatable {
    let examples: [CardExample]
    var illustration: StudyIllustration? = nil
    var searchUnavailable = false
}

protocol CardExamplesInteractorInterface: AnyObject {
    func examples(for term: String, cardReading: String) -> Single<[CardExample]>
    func studyContent(for card: StudyCard, term: String?) -> Single<StudyExampleContent>
}

protocol SentenceSearchInterface: AnyObject {
    func sentences(containing text: String, limit: Int) -> Single<[BJTSearchResultDTO]>
}

extension BJTSearchAPI: SentenceSearchInterface {
    func sentences(containing text: String, limit: Int) -> Single<[BJTSearchResultDTO]> {
        search(q: text, scope: .sentence, limit: limit)
    }
}

final class CardExamplesInteractor: CardExamplesInteractorInterface {
    static let cacheCapacity = 60

    private let search: SentenceSearchInterface
    private let dictionary: BJTDictionaryAPIInterface
    /// Main thread only: lookups are started and delivered there.
    private var cache: [String: [CardExample]] = [:]
    private var cacheOrder: [String] = []

    init(search: SentenceSearchInterface = BJTSearchAPI.shared, dictionary: BJTDictionaryAPIInterface = BJTDictionaryAPI.shared) {
        self.search = search
        self.dictionary = dictionary
    }

    func examples(for term: String, cardReading: String) -> Single<[CardExample]> {
        let key = "\(term)|\(cardReading)"
        if let cached = cache[key] { return .just(cached) }
        return search.sentences(containing: term, limit: CardExampleLookup.candidateLimit)
            .map { CardExampleLookup.examples(from: $0, term: term, cardReading: cardReading) }
            .observe(on: MainScheduler.instance)
            .do(onSuccess: { [weak self] in self?.remember($0, for: key) })
    }

    func studyContent(for card: StudyCard, term: String?) -> Single<StudyExampleContent> {
        let faces = [card.front, card.back].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        switch card.dictionarySource {
        case .vocabulary(let id):
            return dictionary.lexeme(id: id)
                .map { dto -> VocabularyDetail? in
                    faces.contains(dto.headword.trimmingCharacters(in: .whitespacesAndNewlines)) ? DictionaryEntryMapper.vocabulary(dto) : nil
                }
                .catch { error in term == nil ? .error(error) : .just(nil) }
                .flatMap { [self] detail in
                    let picture = detail.flatMap { word in
                        card.imageReference.isEmpty ? word.illustrationURL.map { StudyIllustration(url: $0, title: word.headword) } : nil
                    }
                    return searchContent(term: term, reading: card.reading, linked: detail?.linkedExamples ?? [], illustration: picture)
                }
        case .grammar(let id):
            return dictionary.grammar(id: id)
                .map { dto -> GrammarDetail? in
                    faces.contains(dto.pattern.trimmingCharacters(in: .whitespacesAndNewlines)) ? DictionaryEntryMapper.grammar(dto) : nil
                }
                .catch { error in term == nil ? .error(error) : .just(nil) }
                .flatMap { [self] detail in
                    let picture = detail.flatMap { grammar in
                        let url = grammar.exampleIllustrationURL ?? (card.imageReference.isEmpty ? grammar.illustrationURL : nil)
                        return url.map { StudyIllustration(url: $0, title: grammar.pattern) }
                    }
                    return searchContent(term: detail?.exampleTerm ?? term, reading: "", illustration: picture)
                }
        case nil:
            return searchContent(term: term, reading: card.reading)
        }
    }

    private func searchContent(term: String?, reading: String, linked: [CardExample] = [],
                               illustration: StudyIllustration? = nil) -> Single<StudyExampleContent> {
        guard let term else { return .just(StudyExampleContent(examples: linked, illustration: illustration)) }
        return examples(for: term, cardReading: reading)
            .map { found in
                let linkedByID = Dictionary(uniqueKeysWithValues: linked.map { ($0.id, $0) })
                let searchIDs = Set(found.map(\.id))
                let enriched = found.map { example in
                    var merged = example
                    merged.illustrationURL = example.illustrationURL ?? linkedByID[example.id]?.illustrationURL
                    return merged
                }
                return StudyExampleContent(examples: enriched + linked.filter { !searchIDs.contains($0.id) }, illustration: illustration)
            }
            .catch { error in
                guard illustration != nil || !linked.isEmpty else { return .error(error) }
                return .just(StudyExampleContent(examples: linked, illustration: illustration, searchUnavailable: true))
            }
    }

    private func remember(_ examples: [CardExample], for key: String) {
        if cache.updateValue(examples, forKey: key) == nil { cacheOrder.append(key) }
        while cacheOrder.count > Self.cacheCapacity { cache[cacheOrder.removeFirst()] = nil }
    }
}
