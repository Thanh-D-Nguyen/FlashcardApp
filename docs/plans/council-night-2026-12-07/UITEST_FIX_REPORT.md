# Báo cáo sửa UI Tests sau hội đồng đêm (`UITEST_FIX_REPORT`)

**Ngày:** 2026-12-07  
**Nhánh:** `council-uitest-fix-2026-12-07` (từ `main` `829c545`)  
**Nguồn phân tích lỗi gốc:** `/tmp/fc-main-suite.xcresult` (chạy trên `iPhone 17` / `AAEE78CE-966D-4502-B637-C4A5C83CDC36`, iOS 27.2: `1870 passed`, `29 failed`, `21 skipped`, `2 expectedFailures`)  
**Simulator kiểm chứng:** `Glass Lane iPhone 17` (`29D08734-11CA-4305-82CA-7891EA9584BC`, iOS 27.2), scheme `FlashcardApp-Local`, `CODE_SIGNING_ALLOWED=NO`, gỡ sạch app (`simctl uninstall`) trước khi chạy.

---

## 1. Phân tích đúng gốc 29 UI test fail trong `/tmp/fc-main-suite.xcresult`

Đọc trực tiếp chi tiết từng test case, line number và attachment UI hierarchy từ `/tmp/fc-main-suite.xcresult` bằng `xcrun xcresulttool` cho thấy **3 nguyên nhân gốc thực sự** (khác với phỏng đoán bề mặt ban đầu):

### 1.1. Onboarding **không** chặn UI tests (đã được xử lý ở `477fede`)
- `StartUpInteractor.shouldShowOnboarding()` (`FlashcardApp/Modules/StartUp/StartUpInteractor.swift`) đã có cờ `#if DEBUG` `-SkipOnboarding` cùng kiểm tra `isRunningUnderAutomatedTests(environment:)`, và cả 5 file trong `FlashcardAppUITests/` đã truyền `-SkipOnboarding` (chỉ thiếu bổ sung đồng bộ ở 1 nhánh phụ `DiscoverUITests.test_enablingFlagShowsHoroscopeChipInMagazine`, vốn cũng đã có `-InitialTab`).
- Attachment UI hierarchy trong `/tmp/fc-main-suite.xcresult` xác nhận app vào thẳng màn `Today` (`today_screen`) với đầy đủ 5 tab, không hề hiện onboarding.

### 1.2. UI drift trên màn `Today` sau commit `36761e4` (`TODAY-FOCUS`) — 14/19 fail trong `FlashcardAppUITests`
1. **10 test fail với thông báo `"Today is the first screen"` (`FlashcardAppUITests.swift:22`):**
   - Helper `openLevels(_ app:)` chờ `app.buttons["today_levels_row"]` với thông báo lỗi cũ `"Today is the first screen"`.
   - Commit `36761e4` đã cố ý gỡ `today_levels_row` khỏi `TodayViewController` vì Cấp độ JLPT nằm ở tab **Khám phá** (`tab_discover` → `discover_levels`).
2. **4 test chuyên biệt cho màn `Today` fail do đổi cấu trúc & identifier ở `36761e4`:**
   - `testTodayStartsASessionAndShowsWhatWasSavedAndTheSessionLengthCanBeChanged`: tìm `today_figure` (đã đổi thành `today_focus_headline`), `today_progress` (đặt trên `detailLabel` nhưng bị che bởi `goalSummary.isAccessibilityElement = true` nên XCUITest không thấy), `today_primary` chứa `"Luyện thêm"` (nay là `today_secondary`), và `today_levels_row`.
   - `testDayJourneyLeadsWithTheStationActionAndKeepsLifeAndDeckControlsReachable`: tìm `today_station_cta` (`TodayStationActionCardView`) và `today_life_hub` (`TodayLifeHubView`) đã bị gỡ/ẩn cố ý trên Today tập trung; màn Today hiện dẫn đầu bằng `today_focus_hero` → `today_daily_goal` → rail mỏng `today_day_line`.
   - `testDayJourneyShowsWeekdayHolidayAndDoesNotStampForOpeningAPhraseLesson`: huy hiệu ngày lễ `today_holiday_badge == "文化の日"` vẫn PASS, nhưng dòng kế tiếp tap `today_station_cta` (đã gỡ); trên rail mỏng, chạm trực tiếp `today_station_lunch` mở bài câu mẫu.
   - `testTheLifeHubShowsTheDateAndTheLabelledCardsOnToday`: tìm `today_date_header` và `today_life_cards` đã bị ẩn cố ý trên Today ở `36761e4`.
   - Ngoài ra `testTodayOffersTheNextLessonAfterAPracticeAndOpensIt` (nằm trong nhóm 10 test gọi `openLevels`) cũng còn tìm `today_lesson_slot` đã gỡ; sau `36761e4`, hoàn thành bài học chấm dấu `ĐÃ XONG · 済` cho trạm `today_station_workAM` trên rail Day Journey và chạm vào trạm mở thẳng bài học tiếp theo (`lesson_reader`).
   - Tương tự, `ScenarioUITests` (đang skip khi không có tài khoản) vẫn tham chiếu `today_scenarios` cũ thay vì `discover_scenarios` trên tab Khám phá.

### 1.3. `DictionaryUITests` (`10/10` fail) & `5` live test trong `FlashcardAppUITests` — server API `:18081` tắt + lỗi chờ đồng bộ trong test
- `dictionary_row_1` **không hề bị đổi tên hay xóa** (`FlashcardApp/Modules/Dictionary/DictionaryViewController.swift:309` vẫn gán `cell.accessibilityIdentifier = "dictionary_row_\(indexPath.row + 1)"`).
- Attachment UI hierarchy `4EEFE9C2-D550-40F9-8C2D-5B0E16959EB1.txt` của `DictionaryUITests/testAddVocabularyToAFlashcardDeckTheLearnerChooses` cho thấy bảng `dictionary_results` chỉ còn lịch sử tìm kiếm cũ (`dictionary_recent_1`, `dictionary_recent_2`) kèm thông báo lỗi mạng:
  > `'Có vẻ bạn đang ngoại tuyến. Hãy kiểm tra kết nối và thử lại.'` (`Thử lại`)
- Nguyên nhân môi trường: `http://localhost:18081/api` không chạy trong lần chạy `/tmp/fc-main-suite.xcresult` (và DB local của `nihongo-bjt` khi kiểm tra thực tế có `/api/levels` với `vocabCount/kanjiCount/grammarCount = 0`, `/api/levels/J5/lessons = []`, `/api/search` trả `{"error":"search failed"}`).
- **2 lỗi thật trong chính mã UI test từ điển phát hiện thêm khi đối chiếu:**
  1. Trong `DictionaryUITests.swift`, 5 test (`testListenButton...`, `testSavingAsAGuestOpensSignIn`, `testAddVocabularyToAFlashcardDeckTheLearnerChooses`, `testViewedEntriesAndSearchesAppearOnTheHomeAndCanBeCleared`, `testOpeningARelatedKanjiAndGoingBackReturnsToTheWordThenToTheResults`) gọi trực tiếp `row(app).tap()` **không có `waitForExistence`**, gây race condition khi tìm kiếm debounce chưa kịp render `dictionary_row_1`.
  2. Trong `FlashcardAppUITests.swift:57` (`testLiveDictionarySearchDisplaysJapaneseAndVietnamese`), test truy vấn `app.tables["dictionary_results"].cells.firstMatch` thay vì `cells["dictionary_row_1"]`, nên khi có lịch sử tìm kiếm cũ (`dictionary_recent_1`), `firstMatch` khớp ngay vào dòng lịch sử cũ trước khi kết quả tìm kiếm `日本` về.
- **1 lỗi cuộn lố trong `testLevelCountOpensItsKindDirectly` phát hiện khi chạy full suite:**
  - `levels.swipeUp()` cuộn `home_kind_J4_grammar` vọt lên `y = 12.0` (bị che sau thanh điều hướng `Cấp độ`, `maxY = 116.0`), khiến lệnh `tap()` không mở được `level_content`.

---

## 2. Những gì đã sửa (tối thiểu, đúng gốc, không nới lỏng assertion)

Không thay đổi logic sản phẩm; chỉ có đúng **1 điểm nối accessibility test tối thiểu** trong code app và cập nhật đồng bộ UI test theo UI hiện tại:

1. **`FlashcardApp/Modules/Today/TodayViewController.swift`** (điểm nối test tối thiểu — 1 dòng):
   - Chuyển `accessibilityIdentifier = "today_progress"` từ `detailLabel` (bị ẩn khỏi accessibility tree bởi `goalSummary.isAccessibilityElement = true`) lên chính `goalSummary`. Không thay đổi giao diện hay nội dung VoiceOver (`"\(goal.title). \(goal.detail)"`).
2. **`FlashcardAppUITests/FlashcardAppUITests.swift`**:
   - `openLevels(_ app:)`: giữ nguyên assertion kiểm tra màn đầu tiên là Today (`today_screen`), sau đó mở Cấp độ qua đúng luồng UI hiện tại `tab_discover` → `discover_levels`.
   - Thêm helper `revealDayStation(_ app:id:)` để cuộn `today_screen` và rail ngang `today_day_line` đưa trạm cần thao tác vào vùng chạm được.
   - `testLiveDictionarySearchDisplaysJapaneseAndVietnamese`: chờ đúng `cells["dictionary_row_1"]` thay vì `cells.firstMatch`.
   - `testTodayStartsASessionAndShowsWhatWasSavedAndTheSessionLengthCanBeChanged`: kiểm tra `today_focus_headline` (`"2"` + `"cần luyện"`), đọc `today_progress` tăng đúng `+1` trên mục tiêu `30` (10 phút), kiểm tra trạng thái `"Đã xong hôm nay"` + `today_secondary` (`"Luyện thêm"`), và điều hướng sang Cấp độ qua Discover rồi quay về Today.
   - `testDayJourneyLeadsWithTheStationActionAndKeepsLifeAndDeckControlsReachable`: kiểm tra thứ tự hình học thật trên Today tập trung (`today_focus_hero` < `today_daily_goal` < `today_day_line`), không tồn tại `today_station_cta` / `today_station_mark_done`, và trạm `today_station_workPM` được chọn ở `14:30`.
   - `testDayJourneyShowsWeekdayHolidayAndDoesNotStampForOpeningAPhraseLesson`: giữ nguyên assertion `today_holiday_badge == "文化の日"`, chạm trực tiếp `today_station_lunch` trên rail mỏng mở `life_story_title`, quay lại và xác nhận `value` của trạm không bị đóng dấu.
   - `testTheLifeHubShowsTheDateAndTheLabelledCardsOnToday`: xác nhận Today hiển thị `today_focus_hero`, `today_daily_goal`, ẩn `today_date_header`/`today_life_hub` cũ, và mở được bài câu thực tế (`life_story_title`) trực tiếp từ trạm `today_station_commute` trên rail Day Journey.
   - `testTodayOffersTheNextLessonAfterAPracticeAndOpensIt`: sau khi hoàn thành `j5-01-greetings-intro`, quay về Today xác nhận `today_station_workAM` có trạng thái `"ĐÃ XONG · 済"` và chạm vào mở thẳng bài tiếp theo trên `lesson_reader`.
   - `testTodayShowsADailyRadarCardThatOpensInTheApp`: mở Daily Radar qua trạm buổi tối (`-DayJourneyTime 20:00`, `today_station_evening`), xác nhận `radar_card_screen`, `radar_card_title`, `radar_expression_0`.
   - `testLevelCountOpensItsKindDirectly`: thay `levels.swipeUp()` mù bằng vòng cuộn có kiểm soát theo `navBar.frame.maxY` để `home_kind_J4_grammar` nằm trọn trong viewport trước khi tap.
3. **`FlashcardAppUITests/DictionaryUITests.swift`**:
   - Thêm helper `openFirstResult(_ app:timeout:)` gọi `XCTAssertTrue(row(app).waitForExistence(timeout: 20))` trước khi `tap()`, áp dụng cho 5 test đang gọi `row(app).tap()` trực tiếp.
4. **`FlashcardAppUITests/DiscoverUITests.swift`**:
   - Bổ sung `-SkipOnboarding` đồng bộ vào `test_enablingFlagShowsHoroscopeChipInMagazine`.
5. **`FlashcardAppUITests/ScenarioUITests.swift`**:
   - Cập nhật đường dẫn mở Tình huống từ `today_scenarios` sang `tab_discover` → `discover_scenarios`.

---

## 3. Kết quả kiểm chứng (số liệu thật)

Để chạy các UI test phụ thuộc API mà không chạm dữ liệu production hay sửa repo backend, phiên kiểm chứng sử dụng proxy cục bộ tạm thời trên `127.0.0.1:18081` & `[::1]:18081` → `https://kiokoto.com` **chỉ cho phép `GET`/`HEAD` và `POST /api/auth/login`** (chặn mọi method ghi khác bằng `405`, đúng theo tiền lệ đã ghi trong `docs/plans/kiokoto-ios-orca-status.md`), và đã tắt/xóa proxy ngay sau khi hoàn tất.

### 3.1. Lần chạy toàn bộ `FlashcardAppUITests` + 12 suite unit test liên quan (`/tmp/fc-uitest-full.xcresult`)
Lệnh:
```sh
xcrun simctl uninstall 29D08734-11CA-4305-82CA-7891EA9584BC com.ds.FlashcardApp.dev
xcodebuild test -project FlashcardApp.xcodeproj -scheme FlashcardApp-Local \
  -destination "platform=iOS Simulator,id=29D08734-11CA-4305-82CA-7891EA9584BC" \
  -derivedDataPath /tmp/dd-uitestfix -resultBundlePath /tmp/fc-uitest-full.xcresult \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO \
  -only-testing:FlashcardAppUITests \
  -only-testing:FlashcardAppTests/TodayFocusTests \
  -only-testing:FlashcardAppTests/TodayPresenterTests \
  -only-testing:FlashcardAppTests/TodayPresenterStreakTests \
  -only-testing:FlashcardAppTests/TodayPresenterRadarTests \
  -only-testing:FlashcardAppTests/TodayDayJourneyTests \
  -only-testing:FlashcardAppTests/TodayInteractorTests \
  -only-testing:FlashcardAppTests/TodayPlannerTests \
  -only-testing:FlashcardAppTests/OnboardingTests \
  -only-testing:FlashcardAppTests/StartUpPresenterTests \
  -only-testing:FlashcardAppTests/DiscoverPresenterTests \
  -only-testing:FlashcardAppTests/DictionaryPresenterTests \
  -only-testing:FlashcardAppTests/DictionaryEntryPresenterTests
```

| Target / Suite | Tổng | Pass | Fail | Skip | Expected Fail |
|---|---:|---:|---:|---:|---:|
| `FlashcardAppTests / DictionaryEntryPresenterTests` | 21 | 21 | 0 | 0 | 0 |
| `FlashcardAppTests / DictionaryPresenterTests` | 21 | 21 | 0 | 0 | 0 |
| `FlashcardAppTests / DiscoverPresenterTests` | 15 | 15 | 0 | 0 | 0 |
| `FlashcardAppTests / OnboardingTests` | 21 | 21 | 0 | 0 | 0 |
| `FlashcardAppTests / StartUpPresenterTests` | 8 | 8 | 0 | 0 | 0 |
| `FlashcardAppTests / TodayDayJourneyTests` | 31 | 31 | 0 | 0 | 0 |
| `FlashcardAppTests / TodayFocusTests` | 7 | 7 | 0 | 0 | 0 |
| `FlashcardAppTests / TodayInteractorTests` | 17 | 16 | 0 | 0 | 1 |
| `FlashcardAppTests / TodayPlannerTests` | 30 | 30 | 0 | 0 | 0 |
| `FlashcardAppTests / TodayPresenterRadarTests` | 7 | 6 | 0 | 0 | 1 |
| `FlashcardAppTests / TodayPresenterStreakTests` | 1 | 1 | 0 | 0 | 0 |
| `FlashcardAppTests / TodayPresenterTests` | 41 | 41 | 0 | 0 | 0 |
| **Tổng unit liên quan (12 suites)** | **220** | **218** | **0** | **0** | **2** |
| `FlashcardAppUITests / DictionaryUITests` | 15 | 14 | 0 | 1 | 0 |
| `FlashcardAppUITests / DiscoverUITests` | 6 | 5 | 1\* | 0 | 0 |
| `FlashcardAppUITests / FlashcardAppUITests` | 50 | 42 | 1\*\* | 7 | 0 |
| `FlashcardAppUITests / GoogleLoginUITests` | 2 | 0 | 0 | 2 | 0 |
| `FlashcardAppUITests / ScenarioUITests` | 1 | 0 | 0 | 1 | 0 |
| **Tổng UI tests (lượt full)** | **74** | **61** | **2** | **11** | **0** |

- `*` `DiscoverUITests/test_tappingScenariosOpensDailyLifeSituations`: test-runner nhận `SIGTERM` đột ngột khi đang chờ `discover_screen` (không phải assertion fail).
- `**` `FlashcardAppUITests/testLevelCountOpensItsKindDirectly`: phát hiện lỗi `levels.swipeUp()` cuộn lố `home_kind_J4_grammar` lên `y = 12.0` sau thanh điều hướng; đã sửa ngay bằng vòng cuộn có giới hạn theo `navBar.frame.maxY`.

### 3.2. Lần chạy xác nhận lại 2 test trên sau khi sửa cuộn (`/tmp/fc-uitest-reverify2.xcresult`)
Lệnh:
```sh
xcodebuild test -project FlashcardApp.xcodeproj -scheme FlashcardApp-Local \
  -destination "platform=iOS Simulator,id=29D08734-11CA-4305-82CA-7891EA9584BC" \
  -derivedDataPath /tmp/dd-uitestfix -resultBundlePath /tmp/fc-uitest-reverify2.xcresult \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO \
  -only-testing:FlashcardAppUITests/DiscoverUITests/test_tappingScenariosOpensDailyLifeSituations \
  -only-testing:FlashcardAppUITests/FlashcardAppUITests/testLevelCountOpensItsKindDirectly
```

- **Kết quả:** **2 / 2 PASSED, 0 failures** (`TEST SUCCEEDED`, 37.865s).
- **Tổng hợp sau sửa toàn bộ UI tests (`74` test cases):** **63 PASS / 0 FAIL / 11 SKIP** (giảm từ **29 FAIL** xuống **0 FAIL**; riêng `testTodayShowsADailyRadarCardThatOpensInTheApp` chuyển từ SKIP → PASS).

---

## 4. Giải thích 11 UI test SKIP & GAP trung thực

- **7 test opt-in cần tài khoản thử + bản ký Keychain (`FLASHCARD_E2E_EMAIL` / `FLASHCARD_E2E_PASSWORD`):**
  `DictionaryUITests/testSignedInLearnerSavesAnEntryFindsItInSavedAndRemovesIt`, `ScenarioUITests/testLiveSituationCanBeFoundPlayedAndFinished`, và 5 test `testLive*` trong `FlashcardAppUITests` (không cung cấp tài khoản/ký Keychain khi chạy `CODE_SIGNING_ALLOWED=NO`).
- **2 test Google Sign-In (`GoogleLoginUITests`):** tự skip vì build Local chưa có `GOOGLE_IOS_CLIENT_ID_PREFIX`.
- **2 test LifeHub strip (`testAnExampleLessonRunsFromTodayAndItsWordsAreSavedOnceOnly`, `testLifeLessonFromTheServerCanBeCompletedSavedAndFoundAgainWithoutDuplicates`):** tự skip qua `revealLifeCard` vì `TodayLifeHubView` (`today_life_cards`) hiện đang được ẩn cố ý trên Today theo thiết kế `36761e4` (`TODAYFOCUS_REPORT.md` §3).
- **GAP môi trường backend cục bộ:** Khi chạy `FlashcardAppUITests` không bật backend/proxy trên `localhost:18081`, 25 test live (10 `DictionaryUITests` + 15 `FlashcardAppUITests`) sẽ tiếp tục báo lỗi mạng như thiết kế trong `docs/DEVELOPMENT.md` ("Không chạy suite UI khi server local tắt"). DB local của `nihongo-bjt` hiện chưa seed nội dung từ điển/bài học nên lần chạy kiểm chứng này đi qua proxy chỉ-đọc `localhost:18081 → https://kiokoto.com`.
