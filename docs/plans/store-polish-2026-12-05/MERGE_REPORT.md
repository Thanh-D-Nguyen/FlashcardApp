# MERGE_REPORT — store-polish 2026-12-05

Date: 2026-12-06 · Base: `main` @ `f128562` · Strategy: `git merge --no-ff` (merge commits only; no rebase/squash/edits)

## Per-branch result

| # | Branch | Tip | Merge commit | Result |
|---|--------|-----|--------------|--------|
| 1 | `today-dayjourney-2026-12-03` | `dab5f06` | `61e8224` | Clean (auto-merge, 0 conflicts) |
| 2 | `glass-store-2026-12-05` | `6a72448` | `ca0bb94` | Clean (auto-merge, 0 conflicts) |
| 3 | `ugc-store-2026-12-05` | `d5fb4ed` | `d9ba2e5` | Clean (auto-merge, 0 conflicts) |
| 4 | `audit-store-2026-12-05` | `1137e20` | `6de5a66` | Clean (docs only) |

Not merged (by instruction): `widget-store-2026-12-05`, `store-privacy-2026-12-05`.

## Conflicts

None. Files touched by more than one branch (`project.pbxproj`, `Localizable.xcstrings`,
`CardPresenter.swift`, `CardWireframe.swift`, `CardStudyWireframe.swift`, `CardPresenterTests.swift`,
`FlashcardAppUITests.swift`) were auto-merged by git without conflict markers; no manual resolution.

`Localizable.xcstrings` post-merge check: valid JSON, 1303 keys. 15 keys lack a full vi/en/ja set,
identical to the 15 already lacking it on `f128562` — no merged key introduced a missing localization.

## Verification

Command: `xcodebuild test -project FlashcardApp.xcodeproj -scheme FlashcardApp-Local
-destination 'platform=iOS Simulator,id=AAEE78CE-966D-4502-B637-C4A5C83CDC36' (iPhone 17 / iOS 27.2)
-only-testing:FlashcardAppTests -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO`

- Build: succeeded (`** TEST SUCCEEDED **`).
- XCTest: **1675 executed, 14 skipped, 0 failures** → 1661 passed / 1675.
- Swift Testing: no `import Testing` suites in `FlashcardAppTests`; no Swift Testing run line emitted (0 tests).
- UI tests (`FlashcardAppUITests`) not run — out of scope for the unit-suite gate.

## Final state

- Final merged HEAD before this report: `6de5a66`. This report is committed on top of it.
- Push: `origin main` (fast-forward, no force) after green suite — see commit log / final line.

---

# MERGE-2 — STORE-PRIVACY into main (2026-12-06)

- Base: `main` @ `8084cc9` (DJFIX+GLASS+UGC+AUDIT already merged and pushed).
- Merged: `store-privacy-2026-12-05` @ `f7b4d9a` (review ĐẠT, P0=0 P1=0), `--no-ff` merge commit `1b40807`.
- Not merged: `widget-store-2026-12-05` (fix round in progress).
- Merge base `061d0e6`. Branch touched 6 files (`Info.plist`, `InfoPlist.xcstrings`, `PrivacyInfo.xcprivacy`,
  `LocalizationTests.swift`, two docs); none overlap files changed on main since the merge base →
  merge completed with **no conflicts**, no manual resolution. `Localizable.xcstrings` not touched.
- Post-merge static checks: `InfoPlist.xcstrings` / `Localizable.xcstrings` valid JSON;
  `plutil -lint` OK for `Info.plist` and `PrivacyInfo.xcprivacy`; `PrivacyInfo.xcprivacy` present in the pbxproj.

## Verification

Command: `xcodebuild test -project FlashcardApp.xcodeproj -scheme FlashcardApp-Local
-destination 'platform=iOS Simulator,id=AAEE78CE-966D-4502-B637-C4A5C83CDC36' (iPhone 17 / iOS 27.2)
-only-testing:FlashcardAppTests -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO`

- Build: succeeded (`** TEST SUCCEEDED **`).
- XCTest: **1677 executed, 14 skipped, 0 failures** → 1663 passed / 1677 (+2 vs MERGE-1: the branch's new
  `LocalizationTests.test_everyPermissionPromptHasAPurposeInAllThreeLanguages` and
  `test_privacyManifestDeclaresTrackingCollectedDataAndRequiredReasons`, both passed).
- UI tests not run — out of scope for the unit-suite gate.
- Push: `origin main` fast-forward, no force, after green suite.
