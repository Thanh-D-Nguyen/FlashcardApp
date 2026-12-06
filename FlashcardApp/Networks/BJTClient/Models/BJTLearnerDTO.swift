import Foundation

// Shapes verified against the Go handlers in `apps/api-go/internal/httpserver/handler_flashcard_deck.go`
// and `flashcarddeck/store.go` (JSON tags), not against the checked-in OpenAPI file, whose responses are empty.

/// `POST /api/flashcards/decks/generate/preview` → `{ "availableCount": n }`.
struct BJTGenerationPreviewDTO: Decodable, Equatable {
    let availableCount: Int
}

/// `POST /api/flashcards/decks/generate` → the created deck row. It carries no cards.
struct BJTGeneratedDeckDTO: Decodable, Equatable {
    let id: String
    let titleVi: String
    let cardCount: Int
}

/// The picture of a card (`primaryImage`), from `GET /api/flashcards/decks/{id}` and `GET /api/flashcards/reviews/due`.
/// `readUrl` is an https provider address (Unsplash hotlink), `/api/media/{id}/stream` (cleared copy) or
/// `/api/media/{id}/private-preview` (the owner's copy awaiting a rights review; needs the session).
/// The credit fields describe a picture chosen from a provider and are absent for the learner's own uploads.
struct BJTCardImageDTO: Decodable, Equatable {
    let assetId: String
    let mimeType: String?
    let readUrl: String?
    var provider: String? = nil
    var sourceUrl: String? = nil
    var author: String? = nil
    var authorUrl: String? = nil
    var license: String? = nil
    var licenseUrl: String? = nil
}

/// `GET /api/flashcards/decks/{deckId}` → the deck with its cards in position order.
struct BJTRemoteDeckDTO: Decodable, Equatable {
    struct Entry: Decodable, Equatable {
        struct Card: Decodable, Equatable {
            let id: String
            let frontText: String
            let backText: String
            let reading: String?
            let sourceId: String
            let sourceType: String
            var primaryImage: BJTCardImageDTO? = nil
        }

        /// The `deck_card` row id: unique to this deck, so it is safe as a local card key.
        let id: String
        let position: Int
        let card: Card
    }

    let id: String
    let titleVi: String
    let cards: [Entry]
    // Present in the Go response; only the library detail screen reads them. `nil` owner means the deck is not the learner's.
    var titleJa: String? = nil
    var descriptionVi: String? = nil
    var descriptionJa: String? = nil
    var visibility: String? = nil
    var ownerUserId: String? = nil
    /// The owner's share token (the server clears it on decks of others); its presence means the deck is being shared.
    var shareToken: String? = nil
}

/// One row of `GET /api/flashcards/decks`: the learner's own decks and every public deck. The server clears
/// `ownerUserId` (and `shareToken`) on decks that are not the caller's, so a nil owner means "someone else's".
struct BJTDeckSummaryDTO: Decodable, Equatable {
    let id: String
    let ownerUserId: String?
    let titleVi: String
    let titleJa: String?
    let descriptionVi: String?
    let descriptionJa: String?
    let visibility: String
    let status: String
    let cardCount: Int
    let createdAt: String?
    let updatedAt: String?
}

/// One entry of `GET /api/flashcards/reviews/due`. `id` is the learner's scheduling row (`user_flashcard`), which the rating is posted to.
struct BJTDueCardDTO: Decodable, Equatable {
    struct Content: Decodable, Equatable {
        let id: String
        let frontText: String
        let backText: String
        let reading: String?
    }

    let id: String
    let cardId: String
    let state: String
    let intervalDays: Int
    let lapses: Int
    let leeched: Bool
    let card: Content
    var primaryImage: BJTCardImageDTO? = nil
}

/// `POST /api/flashcards/reviews/{id}` → `{ "success": true }`.
struct BJTReviewAckDTO: Decodable, Equatable {
    let success: Bool
}

/// `POST /api/flashcards/decks/{id}/archive` → `{ "archived": true }`.
struct BJTArchiveAckDTO: Decodable, Equatable {
    let archived: Bool
}

/// `POST /api/media/search-images` → `{ "results": [...] }`. Each result carries a short-lived signed `handle` (valid 15 minutes,
/// bound to the account) plus the attribution the picture's licence asks for; the handle is what `image-selections` consumes.
struct BJTImageSearchResponseDTO: Decodable, Equatable {
    let results: [BJTImageResultDTO]
}

struct BJTImageResultDTO: Decodable, Equatable {
    let handle: String
    let provider: String
    let url: String
    let sourceUrl: String
    let author: String
    let authorUrl: String?
    let license: String
    let licenseUrl: String?
}

/// `POST /api/media/image-selections` → `201 { "assetId": "…", "status": "pending_review" }`.
struct BJTImageSelectionDTO: Decodable, Equatable {
    let assetId: String
    let status: String
}

/// `POST /api/media/presign-upload` → `201`. The upload goes to `uploadUrl` (always `/api/media/upload/{assetId}`) with the
/// one-time `uploadToken` in `X-Media-Upload-Token`; the token expires after 15 minutes.
struct BJTPresignedUploadDTO: Decodable, Equatable {
    let assetId: String
    let uploadUrl: String
    let uploadToken: String
}

/// `POST /api/media/complete-upload` → `{ "url": "/api/media/{id}/stream", "status": "completed" }`.
struct BJTCompletedUploadDTO: Decodable, Equatable {
    let status: String
}

/// One row of `GET /api/flashcards/author-blocks` (`{"blocks":[...]}`).
struct BJTAuthorBlockDTO: Decodable, Equatable {
    let authorId: String
    let displayName: String
    let createdAt: String
}

/// `GET /api/flashcards/author-blocks` → `{ "blocks": [...] }`.
struct BJTAuthorBlocksResponseDTO: Decodable, Equatable {
    let blocks: [BJTAuthorBlockDTO]
}

/// `{ "error": "message", "code": "optional_code" }`, written by Go handlers and guards.
struct BJTErrorBodyDTO: Decodable {
    let error: String?
    let code: String?
}
