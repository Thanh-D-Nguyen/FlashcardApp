# UGC safety and account deletion

## Recon before implementation

Base `061d0e6`, clean worktree. Backend source inspected in `~/Documents/Projects/nihongo-bjt` (main at `2be093b3`, with unrelated in-progress edits). The configured local API at `localhost:18081` refused the initial connection.

| Requirement | Decision and evidence |
| --- | --- |
| Report a public deck | IMPLEMENT / verify existing. The public-library detail overflow already presents four reasons, submits once through `CardLibraryServerInteractor`, and shows acknowledgement. Go registers `POST /api/flashcards/decks/{deckId}/report` in `internal/httpserver/server.go`. `ReportDeck` accepts only `spam`, `abuse`, `sexual`, `other`, writes `ops.deck_report` for public decks, and acknowledges duplicates. Wrong content can be submitted under Other. |
| Report a card or link-only deck | P0 GAP. No client or Go learner route takes a card ID for reports. The existing report SQL only accepts active public decks belonging to someone else. `GET /api/public/decks/{token}` supplies title, counts and sample text, with no deck/card identifier for moderation. The admin handlers list and resolve deck reports and can take down the deck, but are outside the learner contract. |
| Block author | Existing server block retained. `POST /api/flashcards/decks/{deckId}/block-author` resolves the author from a public deck and writes `ops.deck_author_block`. `ListDecks` and `GetDeck` exclude all of that author's public decks for that account. Card tab public/recent search consumes the same library response. Discover itself lists Loto, Magazine and BJT levels and contains no shared-deck feed. |
| Manage blocks, cover share previews | P0 GAP. No learner list/unblock route. `redactForeignDeck` explicitly strips owner ID from foreign list/detail payloads and no author-name snapshot is exposed. The anonymous token preview contains no owner identity, and clone is a separate route. Realm cannot enforce an author-level filter against those payloads or undo a server block. A deck-ID list would hide individual decks only. Request stable moderation identity and list/unblock support, plus authenticated preview/clone filtering. |
| Terms and contact | IMPLEMENT CLIENT-ONLY. Settings currently opens localized website Terms and Feedback pages. The manual upload creates a private account deck. The publication path that actually exposes content is owner-only Share link on remote detail, using `POST /api/flashcards/decks/{id}/share`. It currently has no consent step. Add bundled terms and acceptance to Share link and make terms/contact reachable from Settings. No support mailbox was found in the app or feedback page source. Use `support@kiokoto.com` pending owner confirmation. Preserve the existing feedback page as a support channel. |
| Proactive filtering | P0 GAP. Terms, reports and takedown exist at different stages. The inspected share path creates a token without content review and the backend create path accepts public visibility. The detail query suppresses some media based on rights status, but no objectionable-content screening was verified for deck titles, cards or shared previews. A consent checkbox alone cannot provide that screening. |
| Account deletion | IMPLEMENT / verify existing. Signed-in Settings has a destructive entry and confirmation. `SettingInteractor` calls `AuthSession.deleteAccount`, which calls authenticated `POST /api/auth/delete` and needs `200 {"ok":true}` before clearing the session. Settings then purges local account data. Go `deleteAccountHandler` calls `deleteUserProfile` (real profile DELETE, session/credential cascades). Verify whether account-linked learning/media data is removed too, since the handler itself does not explicitly remove it. |

The independent review is assigned to a separate Codex session by the lane brief.

## Endpoint inventory and observed behavior

| Surface | Contract and evidence |
| --- | --- |
| Public library | Authenticated `GET /api/flashcards/decks` and `GET /api/flashcards/decks/{id}`. Live list and detail returned 200 for a foreign deck with no usable owner ID or author name. |
| Deck report | Authenticated `POST /api/flashcards/decks/{id}/report` with `{"reason":"spam|abuse|sexual|other"}`. All four individual codes returned 200 with `success:true` against the isolated Go backend. |
| Report operations | Admin-only `GET /api/admin/flashcards/reports` and `POST /api/admin/flashcards/reports/{id}/review`. Source includes a remove action. Response times and on-call moderation operations were not measured. |
| Block | Authenticated `POST /api/flashcards/decks/{id}/block-author` returned 200 with `success:true`. Two public decks from the same author disappeared from the caller's list and both details returned 404. The account block is stored in PostgreSQL. |
| Link sharing | Authenticated `POST /api/flashcards/decks/{id}/share` creates the link and `DELETE` on the same path revokes it. After a server block, anonymous `GET /api/public/decks/{token}` still returned 200 and authenticated `POST /api/flashcards/decks/clone/{token}` returned 201 to the blocker. Existing saved copies have their own ownership. |
| Account deletion | Authenticated `POST /api/auth/delete` on a disposable account returned 200 with `{"ok":true}`. The same bearer then received 401 from `GET /api/auth/me`. A different account still received 200 for the deleted account's public deck, created before deletion. This reproduces incomplete cleanup in the tested backend. |

The iOS sharing flow requires explicit consent every time Share link is invoked, including for an existing link. Acceptance is scoped to the current account and is checked before the existing API call. Terms are bundled in the English, Vietnamese and Japanese catalog and link to the existing website Terms of Service from Settings. Contact shows the fallback email and retains the existing website feedback route, which returned HTTP 200. The owner still needs to confirm that the mailbox accepts and receives mail.

The Card library discards its old server snapshot after a successful author block. A failed reload cannot repopulate the old public results. This uses the existing backend author filter and preserves learner-owned local copies.

## Release blockers

- **P0 GAP — Card and link-only reports.** Add a learner-facing report route that identifies the affected card or shared deck. A public deck report is available today.
- **P0 GAP — Author block management, Realm and link coverage.** The backend must expose stable moderation identities and display names or provide an authoritative blocked-list API, support unblocking, and enforce blocks when reading or cloning shared links. A client-side table populated with deck IDs would give incorrect author-level behavior. No block-list screenshot or Realm persistence test exists for this gap.
- **P0 GAP — Objectionable content filtering before publication.** Terms consent and post-publication takedown are implemented at different stages. The backend needs a publication filter that covers deck text and media.
- **P0 GAP — Full account data deletion.** The in-app action reaches real profile deletion and invalidates the session. Server cleanup must remove associated public content and verify disposal of other account-linked data. The iOS confirmation now explains the removal of local data tied to the account.

## Verification

- Backend: the Go HTTP handler suite ran eight passing moderation and account-deletion tests against disposable PostgreSQL and Redis. Live API calls on a separate disposable instance reproduced the public-library filter, link bypass and incomplete account cleanup above.
- Environment validator: 26 cases passed.
- The original iPhone 17 was also being used by the Day Journey worktree with the same bundle ID. Runs on that shared device saw runner termination and unexpected app state. Verification moved to a dedicated iPhone 17 Simulator on iOS 27.2 (24B114).
- RED on the dedicated Simulator: the sharing test against the old presenter failed both assertions. It made the share request before acceptance and showed zero consent prompts.
- GREEN for the sharing consent, account-switch and block-cache regressions in `RemoteDeckPresenterTests` and `CardLibraryScopesTests`. `LocalizationTests` passed. The production diff covers nine files (+373/−14 lines), including the explicit app target registration and the three-language catalog.
- The complete `FlashcardAppTests` target ran on the dedicated Simulator. It recorded 1,637 passed, 3 failed, and 9 skipped. The two Day Journey failures (`test_adversarial_failedProgressReadMustNotDisplayDayJourneyZeros` and `test_adversarial_userWithZeroDueTwoCardDeckNeverShowsFabricatedFiveCardCount`) are documented at the lane base in [TODAY2_REVIEW.md](../today-dayjourney-2026-12-03/TODAY2_REVIEW.md). The offline logout warning assertion in `SyncAdversarialReviewTests.test_05_offlineLogoutWithPendingOutboxWarnsPreservesUnsyncedAndRestoresFullHistoryOnRelogin` expected one warning for two pending changes and observed none in this run. That assertion passed on its own against the pre-change artifact and in the final focused run. The green full-suite gate remains unmet.
- The final focused run passed 56 tests with no skips. An earlier targeted rerun after the signed-in UI test saw asynchronous loading states and a crash in an existing test indexing an empty result. Clearing only the dedicated Simulator’s fixture credentials before rerunning removed that interference.
- Both lane XCUITests passed on the dedicated Simulator with default text size, light appearance, and English UI. The Settings terms test opens and reads the bundled policy. The live deck test opens and cancels both moderation dialogs, reads the policy from the share flow, checks that consent enables sharing, and confirms toggling consent off disables sharing. The test disables ads using the existing launch argument to keep the flow deterministic. The moderation mutations and share API were exercised separately on disposable Go fixtures. Other UI suites and production opt-in cases were outside this verification run.
- Rendered simulator screenshots: [report picker](shots-ugc/report-sheet.png), [block confirmation](shots-ugc/block-confirmation.png), [terms screen](shots-ugc/terms-screen.png), [sharing consent](shots-ugc/sharing-consent.png). Settings blocked-list evidence is unavailable because the author management contract is a P0 GAP.

## Lane status

| Deliverable | Status |
| --- | --- |
| Public deck reporting | DONE |
| Card and link-only deck reporting | GAP P0 |
| Block and hide in the signed-in public library | DONE |
| Block list, unblock, Realm persistence and shared-link coverage | GAP P0 |
| Bundled terms, explicit sharing consent and Settings contact | DONE |
| Objectionable-content filtering before publication | GAP P0 |
| Complete account deletion | GAP P0 |

```text
UGC_DONE=3/7
GAP_COUNT=4
```
