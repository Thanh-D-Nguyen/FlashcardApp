# CLEAN_REPORT — store-polish 2026-12-05

Date: 2026-12-06 · Branch: `clean-store-2026-12-06` · Base: `main@8084cc9` (DJFIX + GLASS + UGC + AUDIT merged).

## Summary

- **CLEAN-assigned findings (DEAD / UNUSED / DUP / PERF / UI):** **48 done**, **6 skipped** (2 deferred for post-merge/signing prerequisites, 2 deferred for Instruments/release archive, 1 conditional refactor kept separate by contract, 1 explicit `KEEP`), **0 stale** — **48/54**.
- **STORE findings (`STORE-01`–`STORE-13`):** **13 skipped** (owned by UGC, STORE-PRIVACY, and ASC/release lanes per `CLEAN_PLAN.md`).
- **Tracked junk cleanup (outside 67 totals):** 14 tracked junk files (11 `.DS_Store`, 3 `.pyc`) removed and `.gitignore` updated in Batch 1A.
- **Guardrails verified:** VIPER/UIKit + 5 tabs preserved; `0` SwiftUI imports in `FlashcardApp/`; `0` dependency changes (`Package.resolved` untouched); all new/updated visible strings localized in VI/EN/JA (`LocalizationTests` green); Reduce Motion respected; all do-not-touch items preserved (`LaunchScreen`, `StartUp`, `LaunchBackground`, `AccentColor`, `AppIcon`, `tab_levels`, `MainTab` raw indices `0...4`, `didSyncNotification` posts, Realm migration/stubs, `FixedDaypartProvider`, 04:00 business day, Loto probability warnings).
- **Test gate:** Full unit suite executed after every code batch on iPhone 17 / iOS 27.2 Simulator (`AAEE78CE-966D-4502-B637-C4A5C83CDC36`):
  - Command: `xcodebuild test -project FlashcardApp.xcodeproj -scheme FlashcardApp-Local -destination 'platform=iOS Simulator,id=AAEE78CE-966D-4502-B637-C4A5C83CDC36' -only-testing:FlashcardAppTests -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO`
  - Result after final code batch (`4eceb2e`): **1675 total — 1659 passed, 2 expected failures (`XCTExpectFailure`), 14 skipped, 0 failures**.
  - Result after P1-01 fix round (+2 scope-header regression tests): **1677 total — 1661 passed, 2 expected failures (`XCTExpectFailure`), 14 skipped, 0 failures**.
- **Production build check:** `xcodebuild build -project FlashcardApp.xcodeproj -scheme FlashcardApp-Production -destination 'platform=iOS Simulator,id=AAEE78CE-966D-4502-B637-C4A5C83CDC36' CODE_SIGNING_ALLOWED=NO` → `** BUILD SUCCEEDED **` (Release configuration).

## Batches Committed

| Batch | Commit | Finding IDs | Unit Suite |
| --- | --- | --- | --- |
| 1A · Dead code, unused imagesets & junk | `744cfe4` | DEAD-02–06, DEAD-09, UNUSED-02 (+ 14 junk files) | 1659 pass, 2 xfail, 14 skip / 1675 (0 fail) |
| 1B-sync · Sync dead relay | `7925d1f` | DEAD-07 | 1659 pass, 2 xfail, 14 skip / 1675 (0 fail) |
| 1B-tab · Main & tab dedupe | `b29deb4` | DEAD-01, DEAD-08, DEAD-10, DUP-15 | 1659 pass, 2 xfail, 14 skip / 1675 (0 fail) |
| 1C · Asset & localization catalog | `ce36149` | UNUSED-01, UNUSED-04 | 1659 pass, 2 xfail, 14 skip / 1675 (0 fail) |
| 1D · Local dedupe | `1b493c3` | DUP-07, DUP-08, DUP-11, DUP-12 | 1659 pass, 2 xfail, 14 skip / 1675 (0 fail) |
| 1F · Conditional dedupe (login / BJTClient) | `9a007ce` | DUP-03, DUP-04, DUP-05 | 1659 pass, 2 xfail, 14 skip / 1675 (0 fail) |
| 2B · Today Realm, render & Radar | `786903b` | PERF-02, PERF-03, PERF-04 | 1659 pass, 2 xfail, 14 skip / 1675 (0 fail) |
| 2C · Lists, attribution & Kanji images | `6248797` | PERF-05, PERF-06, PERF-07 | 1659 pass, 2 xfail, 14 skip / 1675 (0 fail) |
| 2D · Loto spin & motion sampling | `88026b0` | PERF-08, PERF-09 | 1659 pass, 2 xfail, 14 skip / 1675 (0 fail) |
| 3A · Day Journey a11y & traits | `6d9101c` | UI-01, UI-02, UI-06 | 1659 pass, 2 xfail, 14 skip / 1675 (0 fail) |
| 3B · Kanji, voice & missing l10n | `dbce578` | UNUSED-03, UI-03, UI-04, UI-05, UI-07 | 1659 pass, 2 xfail, 14 skip / 1675 (0 fail) |
| 3C · Inline errors, footers & rating | `e22255b` | DUP-01, DUP-02, DUP-09, UI-08, UI-12 | 1659 pass, 2 xfail, 14 skip / 1675 (0 fail) |
| 3D · Navigation, flow & chrome | `4eceb2e` | DUP-10, DUP-13, DUP-14, UI-09, UI-10, UI-11 | 1659 pass, 2 xfail, 14 skip / 1675 (0 fail) |

## Per-Finding Status (67 IDs)

### DEAD (10/10 done)

| ID | Status | Evidence |
| --- | --- | --- |
| DEAD-01 | done | `b29deb4` — Deleted empty `FlashcardApp/Interactors/MainInteractor.swift` and removed it from `project.pbxproj`; removed unused `MainWireframeInterface` and unread `interactor`/`wireframe` dependencies from `MainPresenter` / `MainWireframe`. |
| DEAD-02 | done | `744cfe4` — Removed unused `CreateDeskEntity` (`Entities/DeskEntity.swift`) and `BJTLifeFeedDTO.Headline` (`Networks/BJTClient/Models/BJTLifeFeedDTO.swift`). |
| DEAD-03 | done | `744cfe4` — Removed unread private properties `actionBag` (`DictionaryEntryPresenter.swift`), `widthConstraints` (`CardLibraryViews.swift`), and `wantsMotion` (`LifeSceneView.swift`). |
| DEAD-04 | done | `744cfe4` — Deleted empty-after-removal `Commons/Extensions/{Font,Image,StackView}.swift` (and pbxproj refs); removed unused `Constants.mainView` (`Constants.swift`) and `UIViewController.presentWireframe` (`BaseWireframe.swift`). |
| DEAD-05 | done | `744cfe4` — Removed unused overloads `registerHeaderFooter`, `registerHeaderFooterNib`, `registerClass`, `dequeueReusableView` (`CollectionView.swift`) and `equalSize(to:)` (`View.swift`). |
| DEAD-06 | done | `744cfe4` — Removed unused properties `upImage`, `downImage`, `gridImage`, `listImage`, `noImage` (`AppImages.swift`, preserving `viFlag`/`jaFlag`) and unused `CardEntity.setImageToImageView` (`CardEntity.swift`). |
| DEAD-07 | done | `7925d1f` — Removed unused `didSyncData` / `didSyncRelay` from `SyncCoordinating`, `SyncCoordinator.swift`, and `SyncCoordinatorSpy` (`SyncAccountLifecycleTests.swift`), keeping all four `didSyncNotification` posts intact. |
| DEAD-08 | done | `b29deb4` — Deleted `Commons/Utils/Enums.swift` (and pbxproj refs), removing dead `MainTabbarName.desk` case as part of `MainTab` unification. |
| DEAD-09 | done | `744cfe4` — Removed empty template lifecycle callbacks `sceneDidDisconnect` / `sceneDidEnterBackground` (`SceneDelegate.swift`) and `application(_:didDiscardSceneSessions:)` (`AppDelegate.swift`); updated stale bundled-DB comment in `StartUpInteractor.swift`. |
| DEAD-10 | done | `b29deb4` — Removed unused `controller.tabBarItem = MainTabbarName.home.tabBarItem` from `HomeWireframe.swift` while preserving `controller.title` ("Levels") and Levels route. |

### UNUSED (4/6 done, 2 skipped)

| ID | Status | Evidence |
| --- | --- | --- |
| UNUSED-01 | done | `ce36149` — Verified zero Swift/IB/config references and removed all 20 unused `.colorset` directories in `Assets.xcassets/Colors/`, keeping `LaunchBackground.colorset`, `AccentColor`, and `AppIcon`. |
| UNUSED-02 | done | `744cfe4` — Verified zero live callers and removed `Assets.xcassets/Images/Welcome/` (`dot.imageset`), `icSearch.imageset`, and `NoImage.imageset`, preserving flags (`VN`/`JP`) and `Google Logo`. |
| UNUSED-03 | done | `dbce578` — Added complete VI/EN/JA translations to `Localizable.xcstrings` for 6 missing keys (`Kanji by theme`, `No kanji groups yet`, `Day %lld`, `%lld characters`, `Illustration coming soon`, `Download a Japanese voice in Settings ▸ Accessibility ▸ Read & Speak ▸ Voices.`); updated `KanjiBrowseViewController.swift` to reuse existing `"Loading…"` key. Verified by `LocalizationTests`. |
| UNUSED-04 | done | `ce36149` — Re-verified all 51 candidate keys against Swift/IB/plist literals and dynamic lookup sites; removed all 51 unused keys from `Localizable.xcstrings` (1303 → 1252, then 1258 after UNUSED-03), preserving the empty `""` catalog entry. Verified by `LocalizationTests`. |
| UNUSED-05 | skipped | Deferred per `CLEAN_PLAN.md` Batch 1E & Do-Not-Touch: removing direct `Realm` product dependency in `project.pbxproj` must follow STORE-PRIVACY/dependency upgrade (STORE-01) and WIDGET merges, with Production archive link verification. |
| UNUSED-06 | skipped | Deferred per `CLEAN_PLAN.md` Batch 1E: `FlashcardApp.entitlements` has pending WIDGET merge (App Group) and requires signed-device upgrade verification to prove Keychain session continuity before removing empty `keychain-access-groups`. |

### DUP (14/16 done, 2 skipped)

| ID | Status | Evidence |
| --- | --- | --- |
| DUP-01 | done | `e22255b` — Added shared `InlineErrorPanel` in `Commons/Views/StateView.swift` and migrated `TodayFailureView`, `StudySaveFailureView`, and `ReviewFailureView` onto it while preserving each screen's inline layout, retry/leave/skip semantics, and accessibility IDs. |
| DUP-02 | done | `e22255b` — Added shared `TablePaginationFooter` in `Commons/Views/StateView.swift` and migrated `DictionaryViewController.footerView()` and `DictionarySavedViewController.footer(for:)` onto it, preserving `dictionary_load_more_retry` and `saved_load_more_retry` IDs. |
| DUP-03 | done | `9a007ce` — Added `MailLoginWireframe.present(from:onFinish:)` and replaced all 8 duplicated full-screen login presentation blocks across `CardWireframe`, `RemoteDeckWireframe` (×2), `DictionaryEntryWireframe`, `DictionarySavedWireframe`, `PictureSearchWireframe`, `DeckGeneratorWireframe`, and `ScenarioWireframe`. |
| DUP-04 | done | `9a007ce` — Consolidated RFC 3339 date parsing/encoding onto thread-safe cached `BJTSyncDate` in `ServerDeck.date(from:)`, `LifeLessonInteractor.parseDate(_:)`, `DataExportPresenter.parse(_:)`, and `BJTReviewSyncItem.timestamp(_:)`. |
| DUP-05 | done | `9a007ce` — Added shared `BJTPublicGet` (`makeEphemeralSession`, `makeURL`, `get`, `getData`) in `BJTMagazineAPI.swift` and migrated `BJTMagazineAPI`, `BJTLifeFeedAPI`, `BJTLifeLessonAPI`, and `BJTDailyRadarAPI` onto it, preserving per-endpoint timeouts (15s/30s), Radar's raw `Data` return, error mapping, and Rx cancellation. |
| DUP-06 | skipped | Kept separate per `CLEAN_PLAN.md` conditional rule: `DictionaryDeckWriter`, `LessonWordSaver`, `LifeLessonInteractor`, and `MagazineInteractor` each have distinct stable-ID schemes, deck lookup/creation contracts, and duplicate-detection rules; abstracting across them would add high-risk indirection over Realm persistence. |
| DUP-07 | done | `1b493c3` — Added `BaseWireframe.presentActionSheet(title:message:actions:)` (cancel + iPad popover anchor) and used it in `LifeLessonWireframe.showDeckChooser` and `MagazineArticleWireframe.showDeckChooser`. |
| DUP-08 | done | `1b493c3` — Added `CardSurfaceView.makeStackCard(_:spacing:insets:background:borderColor:)` and used it in `LifeLessonViewController.card`, `ScenarioPlayViewController.card`, and `MagazineArticleViews.card`. |
| DUP-09 | done | `e22255b` — Added `Design.Button.rating(title:symbol:traits:)`, `Design.Button.largeActionHeight`, and `Design.Button.studyCardMinimumHeight` in `DesignSystem.swift`; reused across `StudyRatingView`, `CardReviewViewController`, and `CardStudyViewController`. |
| DUP-10 | done | `4eceb2e` — Added `BaseWireframe.dismissAndFinish(with:completion:)` and `BaseWireframe.presentSystemSettings()`; reused in `DictionaryScanWireframe`, `DictionaryVoiceWireframe`, and `DictionaryHandwritingWireframe`. |
| DUP-11 | done | `1b493c3` — Exposed `Design.Color.rgb(_:)` and `Design.Color.dynamic(light:dark:)` in `DesignSystem.swift`; removed local hex helpers in `LifeSceneView.swift`, `LotoAppearance.swift`, and `MailLoginViewController.swift`; deduplicated `yamanoteGreen`/`hankoRed` inside `TodayDayJourneyView.swift`. |
| DUP-12 | done | `1b493c3` — Removed duplicate `private extension UIFont { withTraits }` in `KanjiBrowseViewController.swift` and `KanjiCardCell.swift`, switching both callers to `Design.TextRole.weighted`. |
| DUP-13 | done | `4eceb2e` — Enhanced `LotoFlowView` (`LotoAppearance.swift`) with width clamping and Dynamic Type trait invalidation, and reimplemented `DiscoverTagFlow` (`DiscoverViewController.swift`) on top of `LotoFlowView`. |
| DUP-14 | done | `4eceb2e` — Extracted shared `configureLessonTable(...)` protocol-extension helper (`LessonListViewController.swift`) used by both `LessonListViewController` and `LessonReaderViewController`, keeping delegates, headers, audio, and lifecycles separate without a new base controller class. |
| DUP-15 | done | `b29deb4` — Merged all 5-tab metadata (`title`, `image`, `selectedImage`, `accessibilityIdentifier`, `tabBarItem`) into `MainTab` (`MainPresenter.swift`), preserving raw indices `0...4` and `tab_levels` ID, and updated all 5 tab wireframes + `DiscoverPresenterTests`. |
| DUP-16 | skipped | Explicit `OPEN · KEEP` per `CLEAN_PLAN.md` Do-Not-Touch list (`LaunchScreen.storyboard` required by iOS launch; `StartUp.storyboard` hosts loading/retry controller). |

### PERF (8/10 done, 2 skipped)

| ID | Status | Evidence |
| --- | --- | --- |
| PERF-01 | skipped | Deferred per `CLEAN_PLAN.md` Batch 2A: moving Realm open/migration/compact off main carries high migration/thread-affinity risk and requires an Instruments cold-launch trace on a large upgraded store before altering `StartUpInteractor`/`RealmService`. |
| PERF-02 | done | `786903b` — Added `TodayInteractorInterface.reloadSnapshot(ownerKey:now:)` (with backward-compatible default implementation) and implemented single-pass Realm reads in `TodayInteractor` (1 `decks.getAll()` instead of 2; 1 `schedules.attempts(...)` query instead of 3), used by `TodayPresenter.reload()`. |
| PERF-03 | done | `786903b` — Added state equality guard in `TodayPresenter.publish(_:)`, per-section diffing in `TodayViewController.render(_:)`, `lastIsAX` layout guard in `TodayDateHeaderView.applyLayout()`, and `lastSection` guard in `TodayLifeHubView.configure(_:)` to eliminate redundant stack rebuilds on side-card updates. |
| PERF-04 | done | `786903b` — Added in-memory decoded card snapshot caching in `TodayRadarLoader` (skipping repeat disk I/O and JSON decode while fresh while still re-picking for 04:00 rollover and language changes), persisted `cache.save` in the Rx `.map` stage before `.observe(on: MainScheduler.instance)`, and reused `answer.cards` directly instead of re-decoding `answer.data` (note: Alamofire's default `.responseData` callback and initial cold `cache.load()` remain on main; left unchanged per P2-01 to preserve synchronous cache/test thread contracts). |
| PERF-05 | done | `6248797` + P1-01 fix — Made `CardViewController` table snapshot (`TableSnapshot(scope:sections:accountFailure:dueCount:)`) `Equatable` so `tableView.reloadData()` is skipped when nothing rendered by the table changed, while always updating `CardScopeHeaderView` when `scope` changes even across identical row arrays; skipped full `tableView.reloadData()` in `DictionaryViewController` and `DictionarySavedViewController` when only pagination footer state changes. |
| PERF-06 | done | `6248797` — Added background `DispatchQueue.global(qos: .utility)` attribution preloading (`preloadCredits(for:)`) in `CardStudyPresenter.load()` so card flipping hits `creditCache` without synchronous main-thread JSON reads. |
| PERF-07 | done | `6248797` — Applied `DownsamplingImageProcessor` sized to `illustrationBox` pixel dimensions (with `.scaleFactor(1)`, `.cacheOriginalImage`) in `KanjiCardCell.configure(_:)`, matching `CardImageView`. |
| PERF-08 | done | `88026b0` — Introduced weak `DrumLinkTarget` proxy for `CADisplayLink` in `LotoLabView.swift` (matching `StrokeOrderView.LinkTarget`), preventing target retention during spin while preserving `stopSpinning()` and `deinit` invalidation. |
| PERF-09 | done | `88026b0` — Moved `LotoMotionSampler` accelerometer callbacks off `.main` onto a dedicated serial `.utility` `OperationQueue` with `NSLock`-guarded sample storage; throttled instantaneous `UIPushBehavior` nudges in `LotoDrumView.step()` to ~15 Hz (`>= 0.066s`). |
| PERF-10 | skipped | Deferred per `CLEAN_PLAN.md` Batch 2A: final `.app` binary size breakdown and App Thinning Size Report require the signed Production release archive after WIDGET, STORE-PRIVACY, and Icon lanes are merged. |

### UI (12/12 done)

| ID | Status | Evidence |
| --- | --- | --- |
| UI-01 | done | `6d9101c` — Updated `TodayDayLineView` and `TodayStationNodeView` (`TodayDayJourneyView.swift`) to semantic Dynamic Type fonts (`Design.TextRole.weighted`), adaptive node width (`82` → `116` pt at accessibility sizes), and dynamic rail vertical offset via `UITraitPreferredContentSizeCategory`. |
| UI-02 | done | `6d9101c` — Added localized VoiceOver `accessibilityValue` for all four station states (`CURRENT STATION`, `DONE · 済`, `CATCH UP`, `UPCOMING`) and `.selected` trait on focused `TodayStationNodeView` (preserving duplicate-JA filtering). |
| UI-03 | done | `dbce578` — Added `UITraitPreferredContentSizeCategory` layout invalidation in `KanjiBrowseViewController`: switches to 1 full-width column (`max(width * 0.85, 280)`) and taller adaptive headers (`68` pt) at AX sizes; lifted gloss/meaning line limits at AX sizes in `KanjiCardCell`. |
| UI-04 | done | `dbce578` — Verified `BJTKanjiGroupDTO`/`BJTKanjiCardDTO` expose only `titleVi`/`titleJa`/`glossVi`/`meaningVi` (no EN contract field, no fake EN added); updated `KanjiGroupHeaderView` to prioritize `titleJa` when `AppLanguage.current == .japanese` and kept Japanese VoiceOver labels in `KanjiCardCell` in Japanese without mixing Vietnamese glosses. |
| UI-05 | done | `dbce578` — Replaced static setup-time `CGColor` border in `KanjiCardCell` with `contentView.observeAdaptiveBorder { Design.Color.border }` so chrome border adapts live on Light/Dark transitions while retaining the intentional light poster face (SPEC 2.3). |
| UI-06 | done | `6d9101c` — Added `UITraitUserInterfaceStyle` observation in `TodayStationNodeView` (`applyBorderColors()`) and switched `TodayStationActionCardView.configure(_:)` to `observeAdaptiveBorder` so station/card borders re-resolve live on Light/Dark switches. |
| UI-07 | done | `dbce578` — Set `accessibilityLabel = NSLocalizedString("Voice search", comment: "")` and `accessibilityIdentifier = "dictionary_voice"` directly on `search.searchBar.searchTextField.rightView` in `DictionaryViewController.viewDidLayoutSubviews()` in addition to the bookmark icon image label. |
| UI-08 | done | `e22255b` — Switched Study/Review rating buttons to `Design.Button.rating` (adaptive corner style via `Design.Button.cornerStyle(for:)` + `enableAdaptiveCornerStyle()`) and pinned `CardReviewViewController.bottomStack` to `view.keyboardLayoutGuide.topAnchor` so rating controls stay usable when a keyboard is open. |
| UI-09 | done | `4eceb2e` — Standardized Discover hero tile fill on `Design.Color.heroChipFill` and added `UITraitAccessibilityContrast` / `isDarkerSystemColorsEnabled` adaptation in `DiscoverFeatureCard.applyHeroContrast()` (stronger tile contrast, crisp border, dimmed ambient spheres). |
| UI-10 | done | `4eceb2e` — Standardized `prefersGrabberVisible = true` across sheet presentations (`DictionaryWireframe.showVoice()` and `NewDeckFlow.presentGenerator(...)`), keeping full-screen handwriting pad and camera/scan flows unchanged. |
| UI-11 | done | Verified native `UITabBarController` renderer, GLASS per-tab `tabBarMinimizeBehavior`, 5 routes, and `tab_levels` ID in `MainTabbarController.swift` / `MainPresenter.swift` (`b29deb4`); no chrome regressions. iPad visual screenshot check remains part of release QA. |
| UI-12 | done | `e22255b` — Unified inline error/retry presentation across Today, Study, and Review via `InlineErrorPanel` in `StateView.swift` alongside shared `TablePaginationFooter`, preserving local content usability when remote calls fail. |

### STORE (13/13 skipped — owned by other lanes)

| ID | Status | Evidence |
| --- | --- | --- |
| STORE-01 | skipped | Other lane (`STORE-PRIVACY + dependency release`). |
| STORE-02 | skipped | Other lane (`STORE-PRIVACY + dependency release`). |
| STORE-03 | skipped | Other lane (`UGC backend + iOS UGC`). |
| STORE-04 | skipped | Other lane (`UGC backend + iOS UGC`). |
| STORE-05 | skipped | Other lane (`UGC backend + iOS UGC`). |
| STORE-06 | skipped | Other lane (`STORE-PRIVACY` — already FIXED on privacy tip). |
| STORE-07 | skipped | Other lane (`STORE-PRIVACY` — already FIXED on privacy tip). |
| STORE-08 | skipped | Other lane (`STORE-PRIVACY + dependency release`). |
| STORE-09 | skipped | Other lane (`ASC / release`). |
| STORE-10 | skipped | Other lane (`ASC / release`). |
| STORE-11 | skipped | Other lane (`STORE-PRIVACY + dependency release`). |
| STORE-12 | skipped | Other lane (`STORE-PRIVACY + dependency release`). |
| STORE-13 | skipped | Other lane (`ASC / release`). |
