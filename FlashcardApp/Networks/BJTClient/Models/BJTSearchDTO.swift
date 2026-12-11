import Foundation

struct BJTSearchResultDTO: Codable, Equatable {
    let id: String
    let kind: String
    let title: String
    let description: String?
    let reading: String?
    let jlptLevel: String?
    /// Hosted TTS clip of an example sentence's kana reading (`kind == "example"` only), when published.
    var audioUrl: String? = nil
    /// Optional illustration published for an example sentence.
    var imageUrl: String? = nil
}
