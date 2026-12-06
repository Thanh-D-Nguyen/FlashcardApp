# REVIEW-onboard — Kiểm định độc lập Lane ONBOARD (`council-onboarding-2026-12-07`)

- **Ngày:** 2026-12-07
- **Nhánh kiểm định:** `council-onboarding-2026-12-07` (`69eb45a`) so với `main` (`dd2c1c9`)
- **Đề bài đối chiếu:** `/tmp/prompt_flashcard_p70.txt`, `AGENTS.md`, `docs/plans/COUNCIL-CLAUDE.md`
- **Báo cáo lane đối chiếu:** `docs/plans/council-night-2026-12-07/ONBOARD_REPORT.md`
- **Simulator kiểm chứng độc lập:** `Widget Lane iPhone 17` (`15D3AC28-C218-4739-829C-F45D9B114D85`, iOS Simulator 27.2)
- **Phạm vi tác động của reviewer:** Không sửa bất kỳ file code/test nào (`0` production/test edits); chỉ ghi file review này.

## Kết luận

- **VERDICT:** `CHUA_DAT`
- **P0:** `0`
- **P1:** `3`
- **P2:** `3` (ghi chú cải thiện, không tự mình chặn merge)

Kiến trúc VIPER/UIKit của module `Onboarding`, phạm vi file chạm tới, việc giữ nguyên 5 tab, không thêm dependency hay `SwiftUI`, 51 khóa bản địa hóa `vi`/`en`/`ja` đầy đủ, cơ chế lưu lựa chọn vào `UserDefaultsPreferences` + `DayJourneyStore` + `TodayPreferences`, luồng Bỏ qua (Skip) ở mọi bước không hiện lại, và 4 ảnh chụp màn hình đều đạt chất lượng tốt. Tuy nhiên, kiểm chứng thực nghiệm trên bản cài mới thật (fresh install) trên Simulator phát hiện **3 lỗi `P1`** làm sai lệch trực tiếp mục tiêu kích hoạt D0, khả năng tiếp cận VoiceOver ở Bước 4, và làm gãy các bộ `FlashcardAppUITests` hiện có trên môi trường sạch.

---

## 1. Đối chiếu từng hạng mục đề bài & Quy tắc chung

| Hạng mục (`/tmp/prompt_flashcard_p70.txt` & `AGENTS.md`) | Trạng thái | Bằng chứng độc lập |
|---|---|---|
| 1a. Chỉ hiện lần đầu (`hasCompletedOnboarding` lưu local; người dùng cũ có dữ liệu học không hiện) | **ĐẠT** *(có ghi chú P2-03)* | `OnboardingInteractor.shouldShowOnboarding()` (`OnboardingInteractor.swift:110-118`) kiểm tra `preferences.hasCompletedOnboarding` và `RealmOnboardingStudyDataChecker.hasExistingStudyData` (`RDesk`, `RReviewAttempt`, `RReviewState`, `RLessonProgress`, `selectedOnboardingLevel`). Kiểm chứng thực tế trên Simulator và `OnboardingTests` (4 test gating). |
| 1b. Bước 1 mục tiêu (JLPT/BJT, sống/làm việc ở Nhật, du lịch — chọn 1); Bước 2 trình độ (N5–N1 / chưa biết) | **ĐẠT** | `OnboardingEntities.swift:21-144`, `OnboardingPresenter.swift:78-93, 185-192` khóa nút Tiếp tục tới khi chọn 1 mục tiêu/trình độ. Ảnh chụp `onboard-step1-goal.png`, `onboard-step2-level.png` và kiểm tra trực tiếp trên Simulator khớp đúng. |
| 1c. Bước 3 phút/ngày (`5`/`10`/`20`) + giờ nhắc (mặc định `19:00`, xin quyền SAU khi chọn giờ, từ chối vẫn đi tiếp) | **CHƯA ĐẠT (`P1-01`)** | Mặc định `19:00`, prompt hệ thống hiện đúng **sau** khi bấm Tiếp tục ở Bước 3, từ chối vẫn sang Bước 4. **Nhưng** do ghi `preferences.reminderHour` trước `captureLegacyStateIfNeeded()`, `DailyStudyReminder` nhận nhầm bản cài mới là bản nâng cấp legacy và chặn vĩnh viễn thông báo nhắc học ngay trong Ngày 0 (`D0`). Xem `P1-01`. |
| 1d. Bước 4 tóm tắt + nút bắt đầu học ngay dẫn vào phiên ôn/bài đầu tiên có thật (không bịa deck) | **ĐẠT về điều hướng, CHƯA ĐẠT VoiceOver (`P1-02`)** | Không tạo deck giả: ưu tiên `DeskManagement.shared.getAll().first(where: { !$0.cards.isEmpty })` → `BJTLessonAPI` bài đầu tiên của `J5`…`J1` → fallback `LessonListWireframe` của cấp độ tương ứng trên `todayNav` (`OnboardingWireframe.swift:26-45`). Tuy nhiên 4 dòng tóm tắt trong thẻ `onboarding_summary_card` bị mất hoàn toàn khỏi cây VoiceOver (`P1-02`). |
| 2. Lưu lựa chọn vào settings hiện có; giờ nhắc nối vào reminder hiện tại | **CHƯA ĐẠT (`P1-01`)** *(kèm `P2-01`)* | `UserDefaultsPreferences` lưu `studyGoal`, `studyLevel`, `dailyGoalMinutes`, `reminderHour`; `SettingPresenter` hiển thị và cho đổi lại qua `UIMenu` khi đã có lựa chọn. Phần nối `DailyStudyReminder` bị lỗi mất nhắc Ngày 0 (`P1-01`); nếu người dùng bấm Skip thì mục `Kế hoạch học` trong Cài đặt bị ẩn vĩnh viễn (`P2-01`). |
| 3. Skip rõ ràng ở mọi bước; hoàn thành/bỏ qua đều không hiện lại | **ĐẠT** | `onboarding_skip_button` hiển thị ở cả 4 bước (`OnboardingViewController.swift:101-112, 304`), `skip()` đặt `hasCompletedOnboarding = true`, hủy request bài học đang bay và vào thẳng Today mà không xin quyền thông báo (`OnboardingPresenter.swift:147-153`, phủ bởi `test_skip_atEveryStep_marksCompletedAndNeverShowsAgain`). |
| 4. VIPER/UIKit, giữ nguyên 5 tab, không SwiftUI, không thêm dependency, đủ `vi`/`en`/`ja`, Reduce Motion, Dynamic Type, VoiceOver | **CHƯA ĐẠT (`P1-02`)** *(kèm `P2-02`)* | VIPER tách bạch 5 file chuẩn; `0` `import SwiftUI`; `0` thay đổi SPM/framework; giữ nguyên 5 tab (`MainTab`); 51 khóa mới trong `Localizable.xcstrings` đủ `en`/`vi`/`ja` (`0` missing, `0` incomplete; `LocalizationTests` `12/12` pass); tôn trọng `UIAccessibility.isReduceMotionEnabled`. Dính `P1-02` (mất VoiceOver ở Bước 4) và `P2-02` (`topBar` cố định 44pt ở cỡ chữ AX cực đại). |
| 5. Phạm vi file tối thiểu & không làm gãy luồng hiện có | **CHƯA ĐẠT (`P1-03`)** | Diff chỉ chạm 19 file đúng phạm vi được giao (`3866` thêm / `33` xóa, không đụng module của lane khác). Tuy nhiên `StartUpInteractor.shouldShowOnboarding()` chặn cold-start trên Simulator sạch khiến các suite `FlashcardAppUITests` hiện có bị treo 40s chờ tab bar và fail (`P1-03`). |

---

## 2. Chi tiết các lỗi `P1` (Bắt buộc xử lý trước khi đạt)

### `P1-01` — Mất hoàn toàn thông báo nhắc học Ngày 0 (`D0`) trên mọi bản cài mới khi hoàn thành Bước 3
- **Vị trí:**
  - `FlashcardApp/Modules/Onboarding/OnboardingPresenter.swift:126-134`
  - `FlashcardApp/Modules/Onboarding/OnboardingInteractor.swift:60-68, 131-148`
  - Tương tác với `FlashcardApp/Interactors/SettingInteractor.swift:594-616, 773-778, 806-810`
- **Nguyên nhân gốc rễ:**
  Trên bản cài mới (fresh install), `StartUpWireframe` chuyển thẳng sang `OnboardingWireframe` trước khi `MainViewController` được khởi tạo, nên `StudySnapshotRefresher.shared.start()` (`MainViewController.swift:37`) và `DailyStudyReminder.shared.restoreIfNeeded()` **chưa từng chạy** (`com.flashcardapp.settings.reminderHistory` chưa tồn tại, `history.legacyChecked == false`).
  Khi người dùng nhấn **Tiếp tục** ở Bước 3:
  1. `OnboardingPresenter.continueFromCurrentStep()` gọi `interactor.saveSelections(...)` (`OnboardingInteractor.swift:132`) rồi `configureReminderAfterHourSelection(hour:)` (`OnboardingInteractor.swift:138`) — cả hai đều ghi `preferences.reminderHour` (`com.flashcardapp.settings.reminderHour`) vào `UserDefaults.standard` **trước khi** gọi `DailyStudyReminder.shared.captureLegacyStateIfNeeded()` (`OnboardingInteractor.swift:62`) và `DailyStudyReminder.shared.schedule(...)` (`OnboardingInteractor.swift:72`).
  2. Trong `captureLegacyStateIfNeeded()` (và cả trong `DailyStudyReminder.update(_:)` dòng `773-778`), vì `history.legacyChecked == false`, hàm `Self.hasLegacyNotificationState(in: defaults)` kiểm tra `defaults.object(forKey: UserDefaultsPreferences.Keys.reminderHour) != nil` → trả về **`true`**, nhận nhầm bản cài mới tinh là bản nâng cấp từ app cũ và gọi `history.markReminded(todayID, at: date, timeZoneID: ...)`.
  3. Hệ quả là `todayID` (ví dụ `com.flashcardapp.study.dailyReminder.2026-12-07`) bị ghi vào `reminded` kèm `tombstone` vĩnh viễn cho ngày hôm đó. Khi `DailyStudyReminder.schedule(hour:)` chạy ngay sau khi người dùng bấm **Allow**, `history.isBlocked(identifier: todayID, ...)` trả về `true` và **loại bỏ thông báo của Ngày 0** (chỉ đặt 13 thông báo từ Ngày +1 trở đi). Kể cả khi người dùng vào Cài đặt đổi sang giờ khác trong Ngày 0, `tombstone` vẫn chặn không cho bất kỳ nhắc học nào nổ trong Ngày 0.
  4. Lưu ý: `OnboardingTests` bỏ sót lỗi này vì dùng `StubOnboardingReminderService` thay vì kiểm thử tích hợp với `DailyStudyReminder` thật (trong khi `WidgetSnapshotTests.swift:1040` có invariant bắt buộc `"Fresh install must not skip day 0"`).
- **Bằng chứng thực nghiệm trên Simulator:**
  Gỡ sạch app (`xcrun simctl uninstall 15D3AC28-C218-4739-829C-F45D9B114D85 com.ds.FlashcardApp.dev`), cài mới `FlashcardApp.app`, chạy lúc `03:45 JST` ngày `2026-12-07` (trước mốc `19:00` hơn 15 tiếng), chọn Mục tiêu → `N4` → `10 phút` + `19:00` → nhấn `Tiếp tục` → nhấn `Allow` trên hộp thoại hệ thống. Đọc trực tiếp `Library/Preferences/com.ds.FlashcardApp.dev.plist`:
  ```text
  reminderHistory.legacyChecked: True
  reminderHistory.reminded: {'com.flashcardapp.study.dailyReminder.2026-12-07': datetime.datetime(2026, 12, 6, 18, 45, 25, 889516)}
  reminderHistory.tombstone: {'latestDate': datetime.datetime(2026, 12, 6, 18, 45, 25, 889516), 'latestTimeZones': ['Asia/Tokyo'], 'latestIdentifiers': ['com.flashcardapp.study.dailyReminder.2026-12-07'], 'deliveredCount': 1}
  reminderHistory.scheduled count: 13
  reminderHistory.scheduled first 3: ['com.flashcardapp.study.dailyReminder.2026-12-08', 'com.flashcardapp.study.dailyReminder.2026-12-09', 'com.flashcardapp.study.dailyReminder.2026-12-10']
  ```
- **Hướng khắc phục gợi ý:** Gọi `DailyStudyReminder.shared.captureLegacyStateIfNeeded()` **trước khi** ghi bất kỳ khóa notification/reminder nào (`reminderHour`, `notificationAuthStatus`, `isNotificationEnabled`) vào `UserDefaults` (tương tự thứ tự của `SettingPresenter.toggleNotification`), và bổ sung 1 integration test trong `OnboardingTests` chạy với `DailyStudyReminder` thật xác nhận `center.pending` có đủ 14 request tính cả `todayID`.

---

### `P1-02` — Toàn bộ 4 dòng tóm tắt lộ trình ở Bước 4 bị mất khỏi cây Accessibility / VoiceOver
- **Vị trí:** `FlashcardApp/Modules/Onboarding/OnboardingViewController.swift:649-687` (`makeHeroSummaryRow(symbol:label:value:)`)
- **Nguyên nhân gốc rễ:**
  `makeHeroSummaryRow` khởi tạo `let container = UIStackView()` rồi gán trực tiếp `container.isAccessibilityElement = true` và `container.accessibilityLabel = "\(label): \(value)"`, bên trong chứa `UIImageView` (`icon`) và một `UIStackView` con (`textStack` chứa hai `UILabel` `title` và `val`). Trong UIKit (`UIStackViewAccessibility` trên nền `CATransformLayer`), `UIStackView` có subview con không hoạt động như một phần tử lá VoiceOver chuẩn: nó vừa không phát ra `accessibilityLabel` của `container`, vừa ẩn luôn hai `UILabel` bên trong `textStack`, chỉ để lọt ra 4 mô tả SF Symbol thô của `UIImageView`.
- **Tác động:** Vi phạm quy tắc bắt buộc trong `/tmp/prompt_flashcard_p70.txt` (*"tôn trọng Reduce Motion + Dynamic Type + VoiceOver labels"*). Người dùng VoiceOver ở Bước 4 ("Lộ trình học đã sẵn sàng") không nghe được bất kỳ thông tin nào về Mục tiêu, Trình độ, Mục tiêu mỗi ngày hay Giờ nhắc.
- **Bằng chứng thực nghiệm trên Simulator:**
  Trích xuất cây phần tử Accessibility trực tiếp ở Bước 4 trên `15D3AC28-C218-4739-829C-F45D9B114D85` — bên trong `onboarding_summary_card` (`@e9`) chỉ có tiêu đề phụ `@e10` và 4 ảnh icon `@e11`–`@e14`, hoàn toàn không có text tóm tắt:
  ```text
  @e9  Other      id="onboarding_summary_card" at=24,304 size=354x237
  @e10 StaticText label="LỘ TRÌNH CỦA BẠN"
  @e11 Image      label="Bia ngắm với các vòng tròn đồng tâm" id="target"
  @e12 Image      label="biểu đồ cột" id="chart.bar.fill"
  @e13 Image      label="Hẹn giờ" id="timer"
  @e14 Image      label="thông báo" id="bell.fill"
  ```
- **Hướng khắc phục gợi ý:** Bọc hàng tóm tắt trong một `UIView` thường đặt `isAccessibilityElement = true` và `accessibilityLabel = "\(label): \(value)"` (hoặc tắt `icon.isAccessibilityElement = false` và để `UIView` wrapper làm accessibility element).

---

### `P1-03` — Onboarding chặn màn hình đầu làm gãy các bộ `FlashcardAppUITests` hiện có trên Simulator / bản cài sạch
- **Vị trí:** `FlashcardApp/Modules/StartUp/StartUpInteractor.swift:47-65`
- **Nguyên nhân gốc rễ:**
  Trong `#if DEBUG`, `StartUpInteractor.shouldShowOnboarding()` chỉ tự tắt onboarding khi có `-SkipOnboarding`, `-InitialTab`, `-OpenStudyReminder`, hoặc `-OpenDeepLink` (hoặc gián tiếp khi `-SeedCardsFixture` tạo `RDesk` trong Realm). Hàng loạt UI test hiện có — bao gồm toàn bộ `DiscoverUITests`, `DictionaryUITests`, `GoogleLoginUITests`, `ScenarioUITests`, và các test trong `FlashcardAppUITests` không truyền `-SeedCardsFixture`/`-InitialTab` (như `testLiveLevelsAndContentCanBeBrowsedWithoutLogin`, `testDayJourneyShowsWeekdayHolidayAndDoesNotStampForOpeningAPhraseLesson`, `testAnExampleLessonRunsFromTodayAndItsWordsAreSavedOnceOnly`) — chỉ truyền `-AppleLanguages`/`-AppleLocale` và kỳ vọng vào thẳng `MainTabbarController` (`tab_discover`, `tab_dictionary`, `tab_settings`, `today_screen`). Trên Simulator của tác giả lỗi này bị che khuất vì đã chạy tay hoàn tất onboarding từ trước (`com.flashcardapp.onboarding.completed = true` lưu lại trong sandbox).
- **Bằng chứng thực nghiệm trên Simulator:**
  Chạy `DiscoverUITests/test_tappingLevelsOpensTheLevels` ngay sau khi gỡ sạch app trên `15D3AC28-C218-4739-829C-F45D9B114D85`:
  ```text
  xcrun simctl uninstall 15D3AC28-C218-4739-829C-F45D9B114D85 com.ds.FlashcardApp.dev && \
  xcodebuild test -project "$PWD/FlashcardApp.xcodeproj" -scheme FlashcardApp-Local \
    -destination "id=15D3AC28-C218-4739-829C-F45D9B114D85" -derivedDataPath /tmp/dd-onboard \
    CODE_SIGNING_ALLOWED=NO -parallel-testing-enabled NO \
    -only-testing:FlashcardAppUITests/DiscoverUITests/test_tappingLevelsOpensTheLevels
  ```
  Kết quả: **FAIL** sau `53.764s` tại `FlashcardAppUITests/DiscoverUITests.swift:12` (`XCTAssertTrue failed - The tab bar appears`) do app dừng ở Bước 1 Onboarding.

---

## 3. Ghi chú `P2` (Không chặn đơn lẻ, nên cân nhắc xử lý cùng đợt sửa)

1. **`P2-01` — Bấm Skip (hoặc người dùng cũ nâng cấp) làm ẩn luôn mục `Kế hoạch học` trong Cài đặt (`SettingPresenter.swift:789-794`, `OnboardingPresenter.swift:147-153`):**
   `skip()` chỉ ghi `hasCompletedOnboarding = true` mà không ghi `studyGoal`/`studyLevel`/`dailyGoalMinutes`; trong khi `buildStudyPlanSection()` trả về `nil` nếu cả 3 giá trị đều `nil` (để giữ nguyên chỉ số section trong `SettingPresenterTests`). Kết quả là người dùng bấm **Bỏ qua** ở Bước 1–3 sẽ không bao giờ thấy lại Onboarding và cũng không thấy mục **Kế hoạch học** trong Cài đặt để thiết lập về sau (dù Bước 2 ghi *"Bạn có thể đổi bất cứ lúc nào trong Cài đặt"*).
2. **`P2-02` — Chiều cao `topBar` khóa cứng 44pt có thể cắt dọc nút `Bỏ qua` ở cỡ chữ Accessibility cực đại (`OnboardingViewController.swift:218-227`):**
   `backButton` neo cả `topAnchor` lẫn `bottomAnchor` vào `topBar` kèm `heightAnchor.constraint(equalToConstant: 44)`, khóa cứng chiều cao `topBar = 44pt` trong khi `skipButton` chỉ neo `centerYAnchor` và dùng font `.body` co giãn theo Dynamic Type (`AccessibilityXXXL`).
3. **`P2-03` — Nhận diện người dùng cũ chưa xét phiên đăng nhập/lịch sử tra cứu & lưu ý về ảnh Bước 4 (`OnboardingInteractor.swift:24-34`, `ONBOARD_REPORT.md:42-43`):**
   `hasExistingStudyData` kiểm tra đầy đủ 4 bảng Realm cục bộ và `selectedOnboardingLevel`, nhưng người dùng cũ đã đăng nhập chỉ ôn `/reviews/due` trên server hoặc chỉ có lịch sử tra từ điển (`DictionaryHistoryStore`) mà chưa tạo dữ liệu Realm cục bộ vẫn sẽ thấy onboarding 1 lần sau khi cập nhật. Ngoài ra, ảnh chụp `onboard-step4-summary.png` (`JLPT N5 · Everyday words · 8 thẻ sẵn sàng ôn tập`) thực tế được chụp với `-SeedCardsFixture` + `-ResetOnboarding`; trên bản cài mới thật (chưa có `RDesk`), Bước 4 hiển thị đúng `Bài học J4` và mở `LessonReaderWireframe` (khi online) hoặc `LessonListWireframe` (khi offline, đã kiểm chứng trực tiếp trên Simulator giữ nguyên 5 tab).

---

## 4. Tổng hợp bằng chứng kiểm chứng độc lập đã chạy

1. **Kiểm tra diff & phạm vi (`git diff main..HEAD`):**
   - `19` file thay đổi (`+3866` / `-33`), chỉ gồm `Modules/Onboarding/*` (5 file), `StartUp*` (3 file), `Setting*` (2 file), `UserPreferences.swift`, `Localizable.xcstrings`, `project.pbxproj`, `OnboardingTests.swift`, `ONBOARD_REPORT.md` và 4 file ảnh PNG trong `shots/`. Không đụng bất kỳ module nào của lane khác.
2. **Kiểm tra tự động `Localizable.xcstrings` & quy tắc kiến trúc:**
   - Tổng số khóa: `1,342` (tăng 51 khóa); quét toàn bộ chuỗi `NSLocalizedString` trong các file Swift thay đổi: `Missing: []`, `Incomplete: []` (đủ `en`, `vi`, `ja`).
   - Quét `import SwiftUI` trên các file app thay đổi: `0` kết quả.
3. **Chạy Focused XCTest trên Simulator (`15D3AC28-C218-4739-829C-F45D9B114D85`, `FlashcardApp-Local`, `CODE_SIGNING_ALLOWED=NO`):**
   - `OnboardingTests`: **14 / 14 passed**
   - `LocalizationTests`: **12 / 12 passed**
   - `SettingPresenterTests`: **46 / 46 passed**
   - `StartUpPresenterTests`: **8 / 8 passed**
   - `TodayPreferencesTests`: **5 / 5 passed**
   - `LaunchBackgroundTests` + `LaunchScreenStoryboardTests`: **2 / 2 passed**
   - `DailyStudyReminderScheduleTests` + `DailyStudyReminderReconciliationTests`: **52 / 52 passed**
   - **Tổng cộng Unit Tests đã chạy độc lập:** **139 / 139 passed (`0` failures)**.
4. **Kiểm thử tương tác thật trên bản cài sạch & XCUITest:**
   - Chạy tay luồng cài mới `com.ds.FlashcardApp.dev` qua 4 bước + cấp quyền thông báo hệ thống + mở màn `Bài học J4` trên tab Hôm nay (5 tab nguyên vẹn) + đọc `com.ds.FlashcardApp.dev.plist` xác nhận `P1-01` và đọc cây Accessibility xác nhận `P1-02`.
   - Chạy `FlashcardAppUITests/DiscoverUITests/test_tappingLevelsOpensTheLevels` trên bản cài sạch: **0 / 1 passed (`1` failure sau `53.764s`)**, xác nhận `P1-03`.
