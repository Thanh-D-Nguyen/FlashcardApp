# CLEAN_REREVIEW — Independent Re-Verification of `clean-store-2026-12-06`

Date: 2026-12-06 · Reviewer: Carbon (independent) · Worktree: `~/Documents/Develop/FlashcardApp-clean`
Branch: `clean-store-2026-12-06` · Reviewed fix commit: `e8d1e70` · Prior review: `9078fa1` (`CLEAN_REVIEW.md`) · Base: `main@8084cc9`
Scope: Independent verification of the `P1-01` (`PERF-05`) fix, adversarial scope-switching reproduction (including rapid switching), regression-test non-vacuity, dead-code/duplication check, and exact full test suite execution (`0` production or test files modified).

## Verdict

**ĐẠT.** `P0 = 0`, `P1 = 0` (`1` carry-over non-blocking `P2-01` from Round 1, accurately documented in `CLEAN_REPORT.md:91`; Round 1 `P2-02` resolved).

Commit `e8d1e70` (`fix(clean): include scope in CardViewController table snapshot diff (P1-01, P2-02)`) resolves `P1-01` at the root cause without introducing dead code or duplication, preserves the Round 1 adversarial test byte-for-byte, adds a real non-vacuous regression test for identical loaded and skeleton rows, and passes both an expanded adversarial rapid-switching probe and the full `FlashcardAppTests` unit suite with exact count parity (`1,661` passed, `2` expected failures, `14` skipped, `0` failed out of `1,677` total).

---

## 1. P1-01 Fix & Adversarial Scope-Switch Verification (incl. Rapid Switching)

### Code Audit (`CardViewController.swift`)
- **Mechanism (`FlashcardApp/Modules/Card/Views/CardViewController.swift:29-34,44,202-206`):**
  `CardViewController` replaces the three loose comparison locals (`previousSections`, `previousAccountFailure`, `previousDueCount`) with `private struct TableSnapshot: Equatable { var scope: CardLibraryScope; var sections: [Section]; var accountFailure: String?; var dueCount: Int? }` and `private var renderedSnapshot: TableSnapshot?`.
- **Completeness of diff key:** Every state input read by `UITableViewDataSource` / `UITableViewDelegate` (`sections` for section titles and row `Item`s, `scope` for section-0 `CardScopeHeaderView` selection and `SkeletonCell` announcement, `dueCount` for the `Review` chip badge, and `accountFailure` for section-1 `CardSectionHeaderView`) is part of `TableSnapshot`.
  - Whenever `scope` changes — even when `sections`, `accountFailure`, and `dueCount` are identical — `snapshot != renderedSnapshot` evaluates to `true`, updating `renderedSnapshot` and calling `tableView.reloadData()`, which reconfigures section `0`'s `CardScopeHeaderView` (`CardScopeBar.configure(selected:dueCount:)`).
  - Redundant `reloadData()` calls on identical consecutive renders (e.g., `CardPresenter.selectScope(_:)` calling `reload()` followed immediately by `loadServerData()` calling `reload()` with unchanged cached/guest state) remain suppressed because `snapshot == renderedSnapshot`.

### Independent Adversarial Reproduction (Simulator `iPhone 17` · iOS `27.2`)
Constructed and executed a dedicated multi-vector harness (`test_adversarial_rapidScopeSwitchingAndIdenticalRowVectors`, `-test-iterations 3`, `/tmp/clean_rereview_adv_pass.xcresult` vs `/tmp/clean_rereview_adv_fail.xcresult`) asserting directly against `tableView.headerView(forSection: 0) as? CardScopeHeaderView`, verifying `visibleHeaders.count == 1`, and checking `.selected` accessibility traits, `Design.Color.accent` / `Design.Color.surface` backgrounds, and `Review` due-count badge labels across all four `CardLibraryScope` chips:

| Adversarial Vector | Scenario Exercised | Result on `e8d1e70` | Cross-Check on Pre-Fix `9078fa1` |
| --- | --- | --- | --- |
| **A1 · Rapid guest bursts (no layout)** | Signed-out (`0` rows across `.empty` and `.signInRequired`): synchronous 7-step burst `[.publicDecks, .recent, .review, .mine, .review, .publicDecks, .recent]` and 4-step round-trip `[.mine, .publicDecks, .review, .recent]` without intermediate `layoutIfNeeded()`. | **PASS (3/3)** | Fails (`mine` stuck `.selected`) |
| **A2 · Rapid loading bursts (no layout)** | Signed-in in-flight (`Single.never()`, `isLoading == true` so `scrollToTop()` is deferred; identical `6` `.skeleton(.deckRow)` rows on `Public` & `Recent`): rapid bursts and `.recent -> .publicDecks -> .recent` round-trip without intermediate layout. | **PASS (3/3)** | Fails (`publicDecks` / `recent` stuck) |
| **A3 & D · Identical loaded rows + scroll** | `20` identical non-empty public decks across `Public` and `Recent` (`dueBadge = 7`), scrolled to `contentOffset.y = 420` before switching `Public -> Recent`. Verifies pinned header updates and `needsScrollToTop` resets offset to top. | **PASS (3/3)** | Fails (`publicDecks` stuck `.selected`) |
| **B · Rapid UI taps mid-cross-dissolve** | `12` live `UIButton.sendActions(for: .primaryActionTriggered)` taps spaced `20 ms` apart on `RunLoop.main` — interrupting `CardScopeBar`'s `0.2 s` `UIView.transition(... .transitionCrossDissolve)` mid-animation — plus `250 ms` post-settle check. | **PASS (3/3)** | Fails across rapid switches |
| **C1 · Identical `0`-row search & `0`-due** | Query `"zzz"` producing `.noMatches("zzz")` (`0` rows) on `My decks`, `Public`, and `Recent` alongside `0`-due `Review` (`"All caught up"`, `0` rows). | **PASS (3/3)** | Fails (`0`-row switches skipped) |
| **C2 · Identical `0`-row network errors** | `LearnerAPIError.offline` across `Review`, `Public`, and `Recent` (all rendering `0` rows + `StateView` error). | **PASS (3/3)** | Fails (`0`-row switches skipped) |
| **E · Pre-`viewDidLoad` sync notification** | Posts `SyncCoordinator.didSyncNotification` after `CardPresenter` / `CardViewController` wiring while `isViewLoaded == false` (`CardWireframe.init` startup lifecycle), then mounts view and switches scopes across `0` rows. | **PASS (3/3)** | Fails on subsequent `0`-row switch |

*(Overall adversarial probe: **3 / 3 iterations passed (`0` failures)** on `e8d1e70`; **failed immediately with `68` assertion failures** when `CardViewController.swift` was reverted to `9078fa1`; working tree restored clean afterward.)*

---

## 2. Regression Test Reality & Integrity Verification

1. **Round 1 adversarial test preserved untouched:**
   - `CardLibraryScopesTests.test_adversarial_switchingBetweenEmptyOrSignInRequiredScopesUpdatesSelectedScopeChip` (`FlashcardAppTests/CardLibraryScopesTests.swift:304-345`) has identical body `SHA-256` prefix `4c80ffa491089e17` at both `9078fa1` and `e8d1e70`.
2. **New regression test covers real identical-row shapes:**
   - `CardLibraryScopesTests.test_switchingScopesWithIdenticalRowsOrSkeletonsUpdatesScopeHeader` (`FlashcardAppTests/CardLibraryScopesTests.swift:348-416`) mounts a real `CardViewController` inside a `BaseNavigationController` + `UIWindow` and verifies:
     - **Case 1 (Identical non-empty remote rows):** Two unowned public decks (`["new", "old"]`) yield identical `[RemoteDeckRowModel]` sections on both `.publicDecks` and `.recent` (`dueCount == 0`, `accountFailure == nil`); asserts both `.selected` accessibility traits and `configuration?.baseBackgroundColor` (`Design.Color.accent` vs `Design.Color.surface`) move from `Public` to `Recent`.
     - **Case 2 (Identical skeleton rows while loading):** Switches account to `"account-2"` with `Single.never()` so `.recent` and `.publicDecks` both render `6` `.skeleton(.deckRow, 0..<6)` items; asserts selection trait and pill color move from `Recent` to `Public`.
3. **Empirical non-vacuity proof (`/tmp/clean_rereview_nonvacuous.xcresult`):**
   - Temporarily checking out `9078fa1 -- FlashcardApp/Modules/Card/Views/CardViewController.swift` and running `CardLibraryScopesTests` fails deterministically with **`10` assertion failures across both regression tests** (`2` failures in `test_adversarial_switchingBetweenEmptyOrSignInRequiredScopesUpdatesSelectedScopeChip` at lines `341, 343`; `8` failures in `test_switchingScopesWithIdenticalRowsOrSkeletonsUpdatesScopeHeader` at lines `390, 392, 394, 395, 411, 413, 414, 415`).
   - Restoring `e8d1e70` passes **`26 / 26`** tests in `CardLibraryScopesTests` (`/tmp/clean_rereview_scopes_head.xcresult`).

---

## 3. Duplication & Dead-Code Check on `e8d1e70`

- **Production code (`FlashcardApp/Modules/Card/Views/CardViewController.swift`, `+12 / -5` lines):**
  - Removed the three superseded local variables (`previousSections`, `previousAccountFailure`, `previousDueCount`).
  - Added only `TableSnapshot: Equatable` and `renderedSnapshot: TableSnapshot?`; every field of `TableSnapshot` participates in synthesized equality and every stored property touched in `e8d1e70` has live readers. Zero new dead code or duplicated logic.
- **Test code (`FlashcardAppTests/CardLibraryScopesTests.swift`, `+71` lines):**
  - Keeps `9078fa1`'s reviewer test unmodified and adds one focused `@MainActor` test covering the loaded-row and skeleton-row cases.
- **Report accuracy (`docs/plans/store-polish-2026-12-05/CLEAN_REPORT.md`):**
  - Resolves Round 1 `P2-02` by reporting `1659 pass, 2 xfail, 14 skip / 1675` per batch and `1661 pass, 2 xfail, 14 skip / 1677` post-fix, and documents Round 1 `P2-01` under `PERF-04` (`CLEAN_REPORT.md:91`).

---

## 4. Exact Full Test Suite & Build Verification

Executed on **iPhone 17 Simulator · iOS 27.2 (`24B114`, UDID `AAEE78CE-966D-4502-B637-C4A5C83CDC36`)** at clean `HEAD` (`e8d1e7007f57d43f7ceeb9e556b881c4dae3aedc`):

1. **Full unit test suite (`/tmp/clean_rereview_full_unit.xcresult`):**
   ```sh
   xcodebuild test -project FlashcardApp.xcodeproj -scheme FlashcardApp-Local \
     -destination 'platform=iOS Simulator,id=AAEE78CE-966D-4502-B637-C4A5C83CDC36' \
     -only-testing:FlashcardAppTests -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO \
     -resultBundlePath /tmp/clean_rereview_full_unit.xcresult
   ```
   Exact `xcrun xcresulttool get test-results summary` counts:
   - **Total tests:** `1,677`
   - **Passed:** `1,661`
   - **Expected failures (`XCTExpectFailure`):** `2` (pre-existing Day Journey P2 tests from `dab5f06`)
   - **Skipped (`XCTSkip`):** `14` (`5` signed-Keychain tests + `9` opt-in live-backend integration tests)
   - **Failed:** `0`
   - Exact match with `CLEAN_REPORT.md:14` (`1661 + 2 + 14 + 0 = 1677`).

2. **Production Release build:**
   ```sh
   xcodebuild build -project FlashcardApp.xcodeproj -scheme FlashcardApp-Production \
     -destination 'platform=iOS Simulator,id=AAEE78CE-966D-4502-B637-C4A5C83CDC36' CODE_SIGNING_ALLOWED=NO
   ```
   Result: **`** BUILD SUCCEEDED **`** (Release configuration).

---

## Remaining Notes

- **P0:** None (`0`).
- **P1:** None (`0`). `P1-01` is resolved and verified.
- **P2 (non-blocking, carry-over):** `P2-01` from `CLEAN_REVIEW.md` (`TodayRadarLoader` network `.responseData` callback and first cold disk read per launch running on main while eliminating repeat disk I/O and double decode) remains intentionally unchanged to preserve synchronous cache/test contracts, and is now accurately documented in `CLEAN_REPORT.md:91`. `P2-02` is closed.

```text
VERDICT=ĐẠT
P0=0
P1=0
UNIT_TESTS=1661/1677
```
