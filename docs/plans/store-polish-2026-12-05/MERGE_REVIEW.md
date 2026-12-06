# MERGE_REVIEW — independent check of the store-polish consolidation merge

Date: 2026-12-06 · Reviewed HEAD: `a23d019` (MERGE_REPORT on top of merge `6de5a66`) · Base: `f128562`
Scope: read-only verification; no production code changed, no tests added (no merge regression needed a repro).

## Verdict

**ĐẠT.** P0 = 0, P1 = 0. Two documentation nits (P2) in MERGE_REPORT, listed below; they do not affect the merged code.

## 1. Ancestry

`git merge-base --is-ancestor <tip> HEAD`:

| Tip | Branch | Ancestor of HEAD |
|-----|--------|------------------|
| `dab5f06` | today-dayjourney-2026-12-03 | yes |
| `6a72448` | glass-store-2026-12-05 | yes |
| `d5fb4ed` | ugc-store-2026-12-05 | yes |
| `1137e20` | audit-store-2026-12-05 | yes |
| `48c22e6` | widget-store-2026-12-05 | **no** (correct) |
| `670ef32` | store-privacy-2026-12-05 | **no** (correct) |

`git log --graph` shows four `--no-ff` merge commits `61e8224 → ca0bb94 → d9ba2e5 → 6de5a66`, then `a23d019`.

## 2. Conflict markers and localization

- `git grep -nE '^(<<<<<<<|>>>>>>>|=======$)' HEAD` → no matches.
- `Localizable.xcstrings` parses as JSON: 1303 keys. 121 keys are new since `f128562`; all 121 have vi/en/ja.
- Per lane, keys added relative to `f128562` (lost from HEAD / incomplete in HEAD): DJ `dab5f06` 112 (0/0),
  GLASS `6a72448` 74 (0/0), UGC `d5fb4ed` 83 (0/0). Sample keys present: DJ `%1$lld min · %2$lld FSRS cards due`,
  UGC `Terms of Use`, `Report this deck`, `Report received. Thank you for helping keep the community safe.`
- One key's value differs from the GLASS/UGC tips: `Morning study` (branch vi `Học sáng cuối tuần`, HEAD vi `Học buổi sáng`).
  Both lanes forked from DJ commit `061d0e6`; DJ later corrected the value in `f48d718`. HEAD carries the DJ fix,
  which is the right result, not a regression.
- Keys without a full vi/en/ja set: 16 in HEAD, the same 16 on `f128562` (set difference empty).

## 3. Features survived

- **Day Journey + holidays:** `Commons/Utils/JapaneseCalendar.swift`, `Modules/Today/TodayDayJourney*.swift`.
  Every Today file, `TodayInteractor.swift`, its tests and the DJ docs are byte-identical to `dab5f06`.
- **Tab-bar minimize:** `MainTabbarController.swift:30` sets `tabBarMinimizeBehavior`; `MainTabbarControllerTests` present and passing.
- **UGC report/block:** `RemoteDeckPresenter.swift:225` (`chooseReportReason`) and `:248` (`confirmBlockAuthor`);
  wireframe at `RemoteDeckWireframe.swift:52/67`; `CardWireframe.showRemoteDeck(deckId:onAuthorBlocked:)`; `ContentTermsViewController.swift`.
- **AUDIT.md:** `docs/plans/store-polish-2026-12-05/AUDIT.md` tracked.
- **Integrity of the merge:**
  - 68 files touched by only one lane: HEAD content is identical to that lane's tip.
  - Files touched by more than one lane (`CardPresenter`, `CardWireframe`, `CardStudyWireframe`, `CardPresenterTests`,
    `project.pbxproj`, `FlashcardAppUITests`): `git diff 061d0e6 <tip> -- f | git apply -R --check` passes for both GLASS and UGC,
    so every hunk from each lane is present in HEAD.
  - Each Swift file added since `f128562` is referenced in `project.pbxproj`.

## 4. Unit suite (re-run independently)

```
xcodebuild test -project FlashcardApp.xcodeproj -scheme FlashcardApp-Local \
  -destination 'platform=iOS Simulator,id=AAEE78CE-966D-4502-B637-C4A5C83CDC36' \
  -only-testing:FlashcardAppTests -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO \
  -resultBundlePath /tmp/mv.xcresult
```

iPhone 17 / iOS 27.2. Exit code 0, `** TEST SUCCEEDED **`, `Executed 1675 tests, with 14 tests skipped and 0 failures (0 unexpected)`.

`xcresulttool` breakdown: **1659 passed, 2 expected failures, 14 skipped, 0 failed, 1675 total.**

The two expected failures are `XCTExpectFailure` tests that document known P2s:
- `TodayInteractorTests.test_journeyDoesNotRestoreReviewProgressForACardReplacedOvernight`
- `TodayPresenterRadarTests.test_aSideCardUpdateAtFourCannotCarryYesterdaysReviewIntoTheNewRadarDay`

Both were added in DJ commit `dab5f06` and are described in `TODAY2_REREVIEW4.md` §5. The test files are identical to `dab5f06`.
They were already known before the merge and were not caused by it.

Swift Testing: none. UI tests: not run (outside the unit gate, as in MERGE_REPORT).

## 5. Working tree and push

- `git status`: only `.DS_Store`, `FlashcardApp/.DS_Store`, `skills-lock.json` modified, plus untracked tool dirs
  (`.agents/skills/design-taste-frontend/`, `.claude/skills/design-taste-frontend`, `.continue/`, `.hermes/`, `skills/`).
  These are known local churn, not merge output.
- After `git fetch`, `HEAD == origin/main == a23d019`, so the push state matches the report.

## Findings

| Sev | Finding |
|-----|---------|
| P2 (doc) | MERGE_REPORT says "1661 passed / 1675". The real figure is 1659 passed + 2 expected failures; the report counted the two `XCTExpectFailure` tests as passes. The gate result (0 unexpected failures) is unchanged. |
| P2 (doc) | MERGE_REPORT says 15 keys lack vi/en/ja. The count is 16 because it includes the empty key `""`. The base comparison is the same, so the conclusion still holds. |

No P0/P1. No merge regression found.
