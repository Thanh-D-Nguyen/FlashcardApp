# CLEAN_REVIEW — Independent Verification of `clean-store-2026-12-06`

Date: 2026-12-06 · Reviewer: Carbon (independent) · Worktree: `~/Documents/Develop/FlashcardApp-clean`
Branch: `clean-store-2026-12-06` · Reviewed tip: `abd0201` (code tip `4eceb2e`) · Base: `main@8084cc9`
Scope: Independent read-only verification of production code (`0` production edits) + `1` adversarial unit regression test added in `FlashcardAppTests/CardLibraryScopesTests.swift`.

## Verdict

**CHƯA ĐẠT.** `P0 = 0`, `P1 = 1` (plus `2` non-blocking `P2` notes).

Out of 13 code batches (`744cfe4`..`4eceb2e`) covering 48 CLEAN findings + 14 tracked junk files, every deletion, deduplication, asset/catalog prune, localization addition, Do-Not-Touch guardrail, and skipped-finding justification checked out cleanly — **except one P1 UI/accessibility state regression introduced in Batch 2C (`6248797`, `PERF-05`)** where `CardViewController.render(_:)` omits `scope != previousScope` from its diffed `tableView.reloadData()` condition, leaving the pinned `CardScopeHeaderView` (`My Decks` / `Review` / `Public` / `Recent`) visually and accessibly stuck on the previous scope whenever switching between two scopes that render identical row arrays (including every signed-out guest with zero local decks).

---

## 1. Per-Batch Audit of Deletions & Refactors (Mandate 1)

Checked every commit from `8084cc9..4eceb2e` individually (`git show <sha>`), cross-referencing removed symbols, files, assets, and localization keys against `FlashcardApp/`, `FlashcardAppTests/`, `FlashcardAppUITests/`, all 4 storyboards, `project.pbxproj`, `Info.plist`, `.xcconfig`, and unmerged sibling tips (`widget-store-2026-12-05@13c1682`, `store-privacy-2026-12-05@f7b4d9a`).

| Batch | Commit | IDs | Independent Verification |
| --- | --- | --- | --- |
| 1A | `744cfe4` | `DEAD-02`–`06`, `DEAD-09`, `UNUSED-02` (+14 junk) | **Verified.** Zero live callers at `8084cc9` for `CreateDeskEntity`, `BJTLifeFeedDTO.Headline`, `actionBag`, `widthConstraints`, `wantsMotion`, `Font.swift` (`sfProFont`/`SFProFontWeight`), `Image.swift` (`withBorder`), `StackView.swift` (`removeAllArrangedSubviews`), `Constants.mainView`, `UIViewController.presentWireframe`, 4 `CollectionView.swift` overloads, `UIView.equalSize`, 5 `AppImages` properties (`viFlag`/`jaFlag` kept), `CardEntity.setImageToImageView`, empty scene/app delegate stubs, and `Welcome/dot`, `icSearch`, `NoImage` imagesets. `pbxproj` has `0` dangling refs to deleted Swift files; `git ls-files` has `0` `.DS_Store`/`.pyc` files; `.gitignore` updated. |
| 1B-sync | `7925d1f` | `DEAD-07` | **Verified.** `didSyncData` / `didSyncRelay` had zero subscribers outside declaration and `SyncCoordinatorSpy`. All 4 `NotificationCenter.default.post(name: Self.didSyncNotification, object: self)` sites (`SyncCoordinator.swift:389,1358,1436,1453`) and observers (`CardPresenter.swift:214`, `TodayViewController.swift:66`) are intact. |
| 1B-tab | `b29deb4` | `DEAD-01`, `DEAD-08`, `DEAD-10`, `DUP-15` | **Verified.** `MainInteractor.swift` and `Enums.swift` (`MainTabbarName`, including dead `.desk`) deleted cleanly from tree and `pbxproj`. `MainTab` (`MainPresenter.swift:21-90`) preserves raw indices `0...4`, SF Symbols, localized titles, and legacy `tab_levels` identifier on `.today`. `HomeWireframe.swift` drops unused `tabBarItem` while keeping `"Levels"` title and navigation route from Today. No caller reads `UITabBarItem.tag` other than `MainTab` itself. |
| 1C | `ce36149` | `UNUSED-01`, `UNUSED-04` | **Verified.** All 20 deleted `.colorset` directories in `Assets.xcassets/Colors/` had zero Swift/IB/plist/symbol callers (`DesignSystem.swift` defines semantic colors programmatically). All 51 removed keys in `Localizable.xcstrings` (`1303 → 1252`) have `0` hits in `FlashcardApp/`, `FlashcardAppTests/`, `FlashcardAppUITests/`, storyboards, and unmerged `widget`/`store-privacy` diffs. `0` surviving catalog entries were altered; empty `""` entry preserved. |
| 1D | `1b493c3` | `DUP-07`, `DUP-08`, `DUP-11`, `DUP-12` | **Verified.** `BaseWireframe.presentActionSheet` preserves cancel action and iPad center popover anchor across `LifeLessonWireframe` and `MagazineArticleWireframe`. `CardSurfaceView.makeStackCard` preserves `Design.Radius.card`, `Design.Spacing.l` insets, custom spacing, and `ScenarioPlayViewController`'s tinted fill/border. `Design.Color.rgb` / `dynamic` matches exact RGB bit-shifts; `UIFont.withTraits` duplicates replaced by `Design.TextRole.weighted`. |
| 1F | `9a007ce` | `DUP-03`, `DUP-04`, `DUP-05` | **Verified.** `MailLoginWireframe.present(from:onFinish:)` replaces all 8 login presentation blocks identically (`.fullScreen`, single `viewController` read). `BJTSyncDate` (`BJTSyncAPI.swift:6-33`) uses `NSLock` around fractional + whole-second `ISO8601DateFormatter`s (`UTC` for format, offset-aware for parse). `BJTPublicGet` (`BJTMagazineAPI.swift:12-71`) preserves ephemeral cookie-less/cache-less session, URL validation, per-endpoint timeouts (`15s` default, `30s` for Daily Radar), Radar's `(cards, Data)` contract, error mapping, and `request.cancel()` on dispose. |
| 2B | `786903b` | `PERF-02`, `PERF-03`, `PERF-04` | **Verified (with P2-01 note).** `TodayInteractor.reloadSnapshot` computes `plan`, `deckChoices`, `studiedDaysInCurrentWeek`, and `weakSkill` in 1 `decks.getAll()` + 1 `schedules.attempts(answeredSince: min(recent, weekStart))` pass, with fallback reads preserved in `TodayPresenter.reload()`'s `catch` block. `TodayPresenter.publish`, `TodayViewController.render`, `TodayDateHeaderView.applyLayout`, and `TodayLifeHubView.configure` diff state cleanly without dropping 04:00 rollover, holiday badge, or completion animations. See **P2-01** on `PERF-04`. |
| 2C | `6248797` | `PERF-05`, `PERF-06`, `PERF-07` | **`PERF-06` & `PERF-07` verified; `PERF-05` has P1-01 regression.** `CardStudyPresenter.preloadCredits` safely reads immutable `CardImageStore` JSON files on `.utility` queue and merges into `creditCache` on main. `KanjiCardCell` applies `DownsamplingImageProcessor` (`scaleFactor(1)`, `.cacheOriginalImage`) matching `CardImageView`. `DictionaryViewController` and `DictionarySavedViewController` skip full `reloadData()` on footer-only transitions while still updating `tableFooterView`. **`CardViewController.render(_:)` omits `scope != previousScope` — see P1-01.** |
| 2D | `88026b0` | `PERF-08`, `PERF-09` | **Verified.** `DrumLinkTarget` weak proxy breaks the `LotoDrumView <-> CADisplayLink` retain cycle during spin and invalidates automatically if `drum` deallocates. `LotoMotionSampler` moves `CMMotionManager` updates onto a serial `.utility` `OperationQueue` synchronized with `NSLock`, and `LotoDrumView.step()` throttles instantaneous `UIPushBehavior` allocations to `>= 0.066s` (~15 Hz) while keeping Reduce Motion short-circuiting intact. |
| 3A | `6d9101c` | `UI-01`, `UI-02`, `UI-06` | **Verified.** `TodayDayLineView` and `TodayStationNodeView` scale fonts via `UIFontMetrics` / `Design.TextRole.weighted`, widen station nodes `82 → 116 pt` and update rail vertical offset on `UITraitPreferredContentSizeCategory`, announce localized VoiceOver `accessibilityValue` for all 4 station states (`CURRENT STATION`, `DONE · 済`, `CATCH UP`, `UPCOMING`), set `.selected` on the focused station, and re-resolve `CGColor` borders on Light/Dark changes (`observeAdaptiveBorder` unregisters prior tokens idempotently). |
| 3B | `dbce578` | `UNUSED-03`, `UI-03`–`05`, `UI-07` | **Verified.** Added 6 missing keys with complete VI/EN/JA translations and switched `KanjiBrowseViewController` loading copy to existing `"Loading…"` (preserving `"Spoken Content"` in `DictionaryEntryViewController`). `KanjiBrowseViewController` switches to 1 column + `68 pt` header and unlimited gloss/meaning lines at AX text sizes. Confirmed `BJTKanjiGroupDTO`/`BJTKanjiCardDTO` (`BJTDictionaryDTO.swift:224-271`) have only `titleVi`/`titleJa`/`glossVi`/`meaningVi` (no EN field); JA app language prioritizes `titleJa` and omits Vietnamese glosses from Japanese VoiceOver labels. `KanjiCardCell` uses `observeAdaptiveBorder`, and `DictionaryViewController` assigns `Voice search` label + `dictionary_voice` ID directly on `searchTextField.rightView`. |
| 3C | `e22255b` | `DUP-01`, `DUP-02`, `DUP-09`, `UI-08`, `UI-12` | **Verified.** `InlineErrorPanel` and `TablePaginationFooter` (`StateView.swift`) unify Today/Study/Review inline failure views and Dictionary/Saved pagination footers while keeping screen-specific retry/leave/skip semantics, `outcomeUnknown` warning copy, and all accessibility identifiers (`today_retry`, `study_retry_save`, `study_leave_unsaved`, `review_retry`, `review_skip`, `review_failure_message`, `dictionary_load_more_retry`, `saved_load_more_retry`). `Design.Button.rating` + `enableAdaptiveCornerStyle()` + `keyboardLayoutGuide` on `CardReviewViewController.bottomStack` match `CardStudyViewController`. |
| 3D | `4eceb2e` | `DUP-10`, `DUP-13`, `DUP-14`, `UI-09`–`11` | **Verified.** `BaseWireframe.dismissAndFinish` and `presentSystemSettings` deduplicate Dictionary Scan/Voice/Handwriting wireframes. `DiscoverTagFlow` delegates wrapping and Dynamic Type invalidation to `LotoFlowView`. `configureLessonTable` shares table + `StateView` setup across `LessonListViewController` and `LessonReaderViewController` without adding a base VC class. `DiscoverFeatureCard` adapts hero tile fill, border, and sphere alpha under `UITraitAccessibilityContrast == .high` / `isDarkerSystemColorsEnabled`. Sheet grabbers enabled on Voice and Deck Generator sheets while camera/handwriting remain full-screen. |

---

## 2. Do-Not-Touch Guardrails (Mandate 2)

Independently checked via `git diff 8084cc9..abd0201` and codebase grep:

- **Storyboards & Launch assets:** `LaunchScreen.storyboard`, `StartUp.storyboard` (`DUP-16`), `Main.storyboard`, `Setting.storyboard`, `LaunchBackground.colorset`, `AccentColor.colorset`, `AppIcon.appiconset` — **0 changes**.
- **Frameworks, Signing & Config:** `Package.resolved`, `FlashcardApp.entitlements`, `Info.plist`, `PrivacyInfo.xcprivacy`, `InfoPlist.xcstrings`, `Environments/*.xcconfig`, direct `Realm` + `RealmSwift` linkage in `project.pbxproj` — **0 changes**.
- **Architecture & UIKit:** `0` `import SwiftUI` occurrences across `FlashcardApp/`; VIPER boundaries and native 5-tab `UITabBarController` (`MainTab` raw values `0...4`, `tab_levels` identifier) preserved.
- **Realm, Sync & Study Semantics:** `RealmService.swift` (schema/migration/legacy table stubs), all 4 `SyncCoordinator.didSyncNotification` posts, `TodayDayJourney.swift` (`FixedDaypartProvider`, 04:00 business day, Japanese holiday logic), `DictionaryDeckWriter` / `LessonWordSaver` / `MagazineInteractor` persistence contracts, `HandwritingTemplates.bin`, `VN`/`JP` flags, `Google Logo`, and Loto probability warnings + Reduce Motion — **all preserved intact**.

---

## 3. PERF, UI & Localization Verification (Mandate 3)

- **Localization (`vi` / `en` / `ja`):**
  - `Localizable.xcstrings` parses cleanly with **1,258** keys (`1,303 - 51 + 6`).
  - Every non-empty key in `Localizable.xcstrings` (**1,257 / 1,257**) now has complete `en`, `vi`, and `ja` translations (`stringUnit` or plural `variations`); only the intentional empty `""` catalog stub is untranslated.
  - Automated scan of every `NSLocalizedString("...")` call across all `FlashcardApp/**/*.swift` files returned **0 missing keys** and **0 incomplete (`vi`/`en`/`ja`) keys**.
  - `LocalizationTests` passed **10 / 10** on Simulator (verifying compiled `.lproj` string tables, placeholder parity, Japanese script presence, and Vietnamese diacritics).
- **PERF / UI alignment:** All batches match `CLEAN_PLAN.md` intent except **P1-01** (`CardViewController` scope header reload in `PERF-05`) and minor **P2-01** (`PERF-04` cold/callback thread nuance).

---

## 4. Skipped & Stale Findings Verification (Mandate 4)

- **Stale findings:** `0` claimed stale — matches `CLEAN_PLAN.md` (`0` stale).
- **6 skipped CLEAN findings — all honestly justified with codebase evidence:**
  - `UNUSED-05` (`Realm` direct product in `project.pbxproj`) & `UNUSED-06` (empty `keychain-access-groups` in `FlashcardApp.entitlements`): Explicitly gated by `CLEAN_PLAN.md` Batch 1E & Do-Not-Touch until `STORE-PRIVACY` (SDK pin bump `STORE-01`) and `WIDGET` (App Group entitlement) merge and signed-device Keychain/archive checks run.
  - `DUP-06` (`DictionaryDeckWriter`, `LessonWordSaver`, `LifeLessonInteractor`, `MagazineInteractor`): Direct code inspection confirms four incompatible contracts — `dict:<deck>:<kind>:<entryID>` single-card save allowing kanji/word homographs (`DictionaryDeckWriter.swift:99-104`), `lesson:<deck>:<slug>:<front>` trimmed batch save refusing empty deck creation (`LessonWordSaver.swift:75-99`), and `LifeLessonInteractor` / `MagazineInteractor` returning existing + newly added `cardIDs` for immediate study sessions (`LifeLessonInteractor.swift:93-111`, `MagazineInteractor.swift:90-108`). `CLEAN_PLAN.md:158` explicitly instructs keeping separate code when contracts differ.
  - `DUP-16` (`LaunchScreen.storyboard` + `StartUp.storyboard`): Marked `OPEN · KEEP` in `CLEAN_PLAN.md:48,177`.
  - `PERF-01` (synchronous `RealmService` open/migration on launch) & `PERF-10` (merged Production `.xcarchive` + App Thinning Size Report): `CLEAN_PLAN.md` Batch 2A requires Instruments cold-start profiling on a large upgraded store before touching Realm thread affinity, and requires the post-merge signed Production archive (including Widget/Privacy/Icon lanes) for final byte accounting.
- **13 skipped STORE findings (`STORE-01`–`STORE-13`):** Properly assigned to `UGC backend + iOS UGC`, `STORE-PRIVACY + dependency release`, and `ASC / release` in `CLEAN_PLAN.md:166-173`.

---

## 5. Independent Build & Full Unit Suite Execution (Mandate 5)

Executed on **iPhone 17 Simulator · iOS 27.2 (`24B114`, UDID `AAEE78CE-966D-4502-B637-C4A5C83CDC36`)**:

1. **Production Release build:**
   ```sh
   xcodebuild build -project FlashcardApp.xcodeproj -scheme FlashcardApp-Production \
     -destination 'platform=iOS Simulator,id=AAEE78CE-966D-4502-B637-C4A5C83CDC36' CODE_SIGNING_ALLOWED=NO
   ```
   Result: **`** BUILD SUCCEEDED **`** (Release configuration).

2. **Full unit suite on `abd0201` (before adding adversarial repro test, `/tmp/clean_review_unit.xcresult`):**
   ```sh
   xcodebuild test -project FlashcardApp.xcodeproj -scheme FlashcardApp-Local \
     -destination 'platform=iOS Simulator,id=AAEE78CE-966D-4502-B637-C4A5C83CDC36' \
     -only-testing:FlashcardAppTests -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO \
     -resultBundlePath /tmp/clean_review_unit.xcresult
   ```
   `xcresulttool` summary: **1,659 passed, 2 expected failures (`XCTExpectFailure`), 14 skipped, 0 failed — 1,675 total.**
   *(The 14 skipped tests are the 5 signed-Keychain tests and 9 opt-in live-backend integration tests; the 2 expected failures are the known DJ P2 tests from `dab5f06`.)*

3. **Full unit suite with adversarial regression test (`CardLibraryScopesTests.swift`, `/tmp/clean_review_final.xcresult`):**
   `xcresulttool` summary: **1,659 passed, 2 expected failures, 14 skipped, 1 failed — 1,676 total** (`UNIT_TESTS=1659/1676`).

---

## Findings

### P1 (Blocking)

- **P1-01 · `PERF-05` (`6248797`) — `CardViewController.render(_:)` skips `tableView.reloadData()` on scope switches when row items match, leaving `CardScopeHeaderView` visually and accessibly stuck on the previous scope**
  - **Location:** `FlashcardApp/Modules/Card/Views/CardViewController.swift:140-199,334-339` and `FlashcardApp/Modules/Card/Views/CardLibraryViews.swift:158-215`.
  - **Root cause:** `render(_:)` overwrites `scope = state.scope` at line 141 without recording `previousScope`, then guards `tableView.reloadData()` at line 197 with:
    ```swift
    if sections != previousSections || accountFailure != previousAccountFailure || dueCount != previousDueCount {
        tableView.reloadData()
    }
    ```
    `CardScopeHeaderView` (section `0` header) is only configured inside `tableView(_:viewForHeaderInSection: 0)`, and `CardScopeBar` buttons do not self-select on tap — they rely on `configure(selected:dueCount:)` to update both the filled accent pill style and `chip.accessibilityTraits` (`.selected`).
  - **Impact:**
    1. **Signed-out (guest) users with 0 local decks (every fresh install):** Switching from `My Decks` (`.empty`) to `Review`, `Public`, or `Recent` (`.signInRequired`) keeps `sections == [Section(title: nil, items: [])]`, `accountFailure == nil`, and `dueCount == nil`. `stateView` switches to the sign-in prompt, but `tableView.reloadData()` does not run — `"My Decks"` stays highlighted and `.selected` while the active scope chip looks unselected and lacks `.selected`. This also breaks the existing XCUITest assertion in `FlashcardAppUITests.testCardsShowsFourSectionsAndOpensOnTheLibraryOnTheDevice` (`FlashcardAppUITests.swift:584-587`) on clean simulator state.
    2. **Signed-in users:** Switching between `Public` and `Recent` while loading (`6` `.skeleton(.deckRow)` rows on both), or switching between any two empty / failed / `0`-due (`"All caught up"`) scopes, likewise leaves the scope header stuck on the prior chip.
  - **Evidence / Repro:** Added `CardLibraryScopesTests.test_adversarial_switchingBetweenEmptyOrSignInRequiredScopesUpdatesSelectedScopeChip()` (`FlashcardAppTests/CardLibraryScopesTests.swift:304-345`), which fails deterministically on Simulator (`publicAfter.accessibilityTraits.contains(.selected) == false`, `mineAfter.accessibilityTraits.contains(.selected) == true`).
  - **Suggested fix:** Capture `let previousScope = scope` before assigning `scope = state.scope` and include `|| scope != previousScope` in the `tableView.reloadData()` condition (or update `(tableView.headerView(forSection: 0) as? CardScopeHeaderView)` directly when only `scope`/`dueCount` changed).

### P2 (Non-blocking)

- **P2-01 · `PERF-04` (`786903b`) — Radar disk save on network refresh and initial cold cache read still run on main thread**
  - **Location:** `FlashcardApp/Modules/Today/TodayRadar.swift:59-88`, `FlashcardApp/Networks/BJTClient/BJTMagazineAPI.swift:75-85`.
  - **Detail:** `CLEAN_REPORT.md` states `cache.save` was moved off main before `.observe(on: MainScheduler.instance)`. Because `BJTPublicGet.getData` invokes Alamofire's `request.responseData` with its default queue (`.main`), `BJTDailyRadarAPI.decode` and `.map { cache.save(...) }` still run on main when a network fetch finishes, and the first cold `cache.load()` + `decode` per launch still runs synchronously on main before `cachedSnapshot` serves subsequent refreshes from memory. Redundant repeat disk reads and double JSON decoding are eliminated and behavior is preserved.
- **P2-02 · Documentation (`CLEAN_REPORT.md:13,18-32`) — `XCTExpectFailure` count folded into passed count**
  - **Detail:** `CLEAN_REPORT.md` reports `1661/1675` passed, counting the 2 pre-existing `XCTExpectFailure` tests as passes (`xcresulttool` reports `1659` passed + `2` expected failures + `14` skipped = `1675` total on `abd0201`).

```text
VERDICT=CHƯA ĐẠT
P0=0
P1=1
UNIT_TESTS=1659/1676
```
