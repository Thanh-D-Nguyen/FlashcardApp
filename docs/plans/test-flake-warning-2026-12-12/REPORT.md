# Kiokoto · Test flake và warning

Ngày 2026-12-12 JST, lane (e), worktree `fc-flake`, base `58d9694` (= main = origin/main lúc bắt đầu, worktree sạch). Đã đọc `AGENTS.md`, `docs/ENGINEERING_GUARDRAILS.md`, báo cáo lane (d) và lane perf (không có ghi chú warning/flake cụ thể nào ngoài câu "cảnh báo có sẵn nằm ngoài phạm vi (e)").

Môi trường: Xcode CLI `xcodebuild`, scheme `FlashcardApp-Local`, iPhone 17 iOS 27.2 `AAEE78CE-966D-4502-B637-C4A5C83CDC36`, DerivedData riêng `/tmp/fc-flake-dd`, `CODE_SIGNING_ALLOWED=NO`, `-parallel-testing-enabled NO`. Mỗi lượt test là `test-without-building -only-testing:FlashcardAppTests` (toàn bộ unit suite), số liệu đọc bằng `xcresulttool get test-results summary`. Script, log, 18 result bundle: `/tmp/fc-flake-evidence/`.

## 1. Kiểm kê warning

Build sạch `build-for-testing` (app + widget + unit test + UI test, cả package SPM). Log: `build-clean.log` (trước), `build-final.log` (sau, buộc biên dịch lại toàn bộ Swift của dự án).

| Nhóm | Trước | Sau | Xử lý |
| --- | ---: | ---: | --- |
| App `FlashcardApp` | 0 | 0 | — |
| Widget `FlashcardWidget` | 0 | 0 | — |
| Package SPM (Realm, Rx, Alamofire, Google…) | 0 hiện ra | 0 | Xcode tắt warning của package phụ thuộc; không vá vendor. |
| Test: `UIWindow(frame:)` / `UIWindow()` deprecated iOS 26 | 10 | 10 | **Giữ** — xem dưới. |
| Test: `AVURLAsset.isPlayable` deprecated iOS 16 (`PronunciationPlayerTests.swift:171`) | 1 | 0 | Sửa: `try await asset.load(.isPlayable)`, test thành `@MainActor async`, `wait` → `await fulfillment`. |
| Test: kết quả `recordAnswer` không dùng (`TodayStreakStripTests.swift:115`) | 1 | 0 | Sửa: `_ =` như dòng gọi ngay trên. |
| Test: `var` không đổi (`WidgetSnapshotTests.swift:1702,2269,2285,2361`) | 4 | 0 | Sửa: `let`. Đã đọc ngữ cảnh: các test này cố ý giữ lịch Tokyo khi đối soát, không phải ý định đổi lịch bị bỏ sót. |
| UI test: `appintentsmetadataprocessor: Metadata extraction skipped` | 1 | 1 | **Giữ** — cảnh báo công cụ cho target `FlashcardAppUITests` không liên kết AppIntents; vô hại. |
| **Tổng warning Swift** | **16** | **10** | |

Lý do giữ 10 warning `UIWindow(frame:)`: chỉ nằm trong test (Magazine ×3, CardLibraryScopes ×2, CardStudy, DesignButtonState, DictionaryViewController, Discover, TodayDayJourney fallback). Mẫu thay thế có sẵn trong repo (`UIWindow(windowScene:)` từ `connectedScenes`) gắn cửa sổ vào scene thật của app host; phần lớn các site này `makeKeyAndVisible()` mà không ẩn lại, nên chuyển đổi sẽ đổi key window của app host cho các test sau — tức là **tạo** rủi ro phụ thuộc thứ tự để xoá một warning không che lỗi nào. Nếu một bản iOS sau ngừng hiển thị cửa sổ không scene, các test này sẽ fail rõ ràng chứ không xanh giả. Đề xuất làm riêng: helper chung tạo cửa sổ theo scene + ẩn/huỷ trong `tearDown`.

## 2. Quét dấu hiệu flake trong mã test

- `XCTExpectFailure`: 0 (đã kiểm cả repo).
- `XCTSkip`: 15 lượt skip mỗi lần chạy, đều có chủ đích: 6 Keychain (build không ký: `KeychainAuthTokenManagerTests` ×5, `ProEntitlementServiceTests.test_keychainEntitlementStoreSavesLoadsAndClears`), 9 opt-in backend live/production (`LiveProductionContractTests` ×7, `LiveBackendSyncP1Tests`, `LocalBackendReviewSyncTests`).
- Chờ cố định thời gian: `Task.sleep` (`PaywallPresenterTests` poll có điều kiện; `ProEntitlementServiceTests:241` 50 ms trước khi phát cập nhật), `DispatchQueue.main.asyncAfter` 0.1–0.3 s làm "settle" (`SyncAdversarialReviewTests`, `SyncCoordinatorTests` debounce, `OnboardingTests`, `CreateDeskPresenterTests`, `DeckGeneratorTests`, `LifeLessonTests`), `sleep(2)` ở `FlashcardAppUITests.swift:1344`. Đây là nghi vấn; **không sửa** vì không tái hiện được fail nào kể cả dưới tải 10 lõi (xem §3).
- `Date()` trực tiếp trong test: ~50 chỗ, chủ yếu làm mốc tương đối; múi giờ/lịch kiểm bằng chạy suite ở nhiều `TZ`.

## 3. Chạy lặp

Mỗi dòng là một lượt **toàn bộ** `FlashcardAppTests`. "Tải" = 10 tiến trình `yes > /dev/null` trên máy 10 lõi trong suốt lượt. `TZ` đặt qua `TEST_RUNNER_TZ` (mặc định máy: Asia/Tokyo).

| Lượt | Mã | TZ / tải | Tổng | Đạt | Lỗi | Bỏ qua | Lỗi dự kiến |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: |
| base1 | 58d9694 | JST | 1945 | 1930 | 0 | 15 | 0 |
| base2 | 58d9694 | JST | 1945 | 1930 | 0 | 15 | 0 |
| base3 | 58d9694 | JST | 1945 | 1930 | 0 | 15 | 0 |
| load1 | 58d9694 | JST + tải | 1945 | 1930 | 0 | 15 | 0 |
| load2 | 58d9694 | JST + tải | 1945 | 1930 | 0 | 15 | 0 |
| load3 | 58d9694 | JST + tải | 1945 | 1930 | 0 | 15 | 0 |
| tz-utc | 58d9694 | UTC | 1945 | 1930 | 0 | 15 | 0 |
| tz-la | 58d9694 | America/Los_Angeles | 1945 | 1928 | **2** | 15 | 0 |
| tz-kiritimati | 58d9694 | Pacific/Kiritimati (UTC+14) | 1945 | 1930 | 0 | 15 | 0 |
| tz-pagopago | 58d9694 | Pacific/Pago_Pago (UTC−11) | 1945 | 1928 | **2** | 15 | 0 |
| after1 | sửa | JST | 1946 | 1931 | 0 | 15 | 0 |
| after2 | sửa | JST | 1946 | 1931 | 0 | 15 | 0 |
| after3 | sửa | JST | 1946 | 1931 | 0 | 15 | 0 |
| after-tz-la | sửa | America/Los_Angeles | 1946 | 1931 | 0 | 15 | 0 |
| after-tz-pagopago | sửa | Pacific/Pago_Pago | 1946 | 1931 | 0 | 15 | 0 |
| after-tz-kiritimati | sửa | Pacific/Kiritimati | 1946 | 1931 | 0 | 15 | 0 |
| after-load | sửa | JST + tải | 1946 | 1931 | 0 | 15 | 0 |

Ngoài ra `focus-jst` (DataExport + Pronunciation + TodayStreakStrip): 31/31 đạt.

Kết luận: ở JST, kể cả dưới tải, suite ổn định 6/6 trước sửa — **không có flake theo thời gian/thứ tự tái hiện được**. Flake có bằng chứng duy nhất là **phụ thuộc múi giờ máy chạy**: 2 test fail ổn định ở mọi múi giờ phía tây khoảng UTC−07:36.

## 4. Sửa và bằng chứng

### 4.1 `DataExportPresenterTests` phụ thuộc múi giờ máy — commit `4021d33`

- RED: `tz-la` và `tz-pagopago` fail `test_anOpenRequestOffersOnlyToCheckAgain` ("Requested on Nov 10, 2026") và `test_aReadyCopyIsDownloadedAndHandedToTheShareSheet` ("…until Nov 17, 2026"); JST/UTC/UTC+14 đạt.
- Gốc: `DataExportPresenter.day(_:)` dùng `DateFormatter` với `TimeZone.current` (đúng cho người học: hiển thị ngày dân sự tại máy), còn test cứng hoá ngày cho mốc `2026-11-11T07:36Z` / `2026-11-18T07:00Z`.
- Sửa: presenter nhận thêm `timeZone: () -> TimeZone = { TimeZone.current }` (giống `now`/`locale` đã inject), gán cho formatter. Caller production (`DataExportViewController`) không đổi nên hành vi app giữ nguyên. Test ghim `Asia/Tokyo` (tài khoản fixture ở Nhật) và thêm `test_datesAreTheLearnersCalendarDay` kiểm cùng dữ liệu ở Los Angeles cho "Nov 10" / "Nov 17".
- GREEN: `after-tz-la`, `after-tz-pagopago`, `after-tz-kiritimati`, `after1–3`, `after-load` đều 0 lỗi. Không tăng timeout, không skip, không `XCTExpectFailure`.

### 4.2 Warning test target — commit `b651bf5`

6 warning ở §1 (deprecated `isPlayable`, kết quả không dùng, 4 `var`). Build sạch sau sửa: 16 → 10; các test liên quan đạt trong mọi lượt `after*`.

## 5. Gate cuối

| Kiểm | Kết quả |
| --- | --- |
| `build-for-testing` sau sửa (biên dịch lại toàn bộ Swift dự án) | SUCCEEDED, 10 warning Swift (đều đã giải thích) |
| Full `FlashcardAppTests`, 7 lượt sau sửa | mỗi lượt 1946 tổng / 1931 đạt / 0 lỗi / 15 bỏ qua / 0 lỗi dự kiến |
| `scripts/tests/environment-validation.sh` | 26/26 |
| `git diff --check` | sạch |

Diff mã + test: 5 tệp, +35/−14. Không đổi schema Realm, backend, dữ liệu, membership Xcode (không thêm tệp Swift).

## 6. Commits

- `4021d33` fix(tests): pin the data-export day to a time zone
- `b651bf5` chore(tests): clear six test-target compiler warnings
- commit tài liệu này

Repo có **0 workflow CI** (không có `.github/`, GitHub Actions API `total_count = 0`). Không có lượt CI nào.

## 7. NOT_VERIFIED

- **XCUITest (`FlashcardAppUITests`) không chạy lặp**: backend local `http://localhost:18081` tắt (`curl` → 000) và `docs/DEVELOPMENT.md` yêu cầu không chạy suite UI khi server tắt. `sleep(2)` ở `FlashcardAppUITests.swift:1344` là nghi vấn chưa có bằng chứng.
- **Flake hiếm**: 17 lượt full suite (≈33.000 lần chạy test) không tái hiện fail nào ngoài lỗi múi giờ; các chờ cố định 0.1–0.3 s ở §2 vẫn có thể fail trên máy chậm hơn mức tải đã thử.
- Không thử thứ tự chạy ngẫu nhiên (cần sửa scheme/test plan), ngôn ngữ/locale máy khác, chạy song song, iPhone thật.
- Package SPM: warning bị Xcode tắt nên không kiểm kê được từ build này.
- Không tự tuyên bố PASS tổng thể — coordinator kiểm chứng độc lập.
