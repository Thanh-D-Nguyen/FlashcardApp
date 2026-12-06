# Independent Review — Lane UITEST-FIX (`council-uitest-fix-2026-12-07`)

- **Ngày kiểm toán:** 2026-12-07 (JST)
- **Vai trò:** Independent Reviewer (`0` file mã nguồn hoặc test bị sửa đổi)
- **Worktree:** `/Users/thanhnguyen/Documents/Develop/FlashcardApp-uitestfix`
- **Nhánh & Commit kiểm toán:** `council-uitest-fix-2026-12-07` · commit `4437299` (`test(ui): align Today, Discover, and Dictionary UI tests with post-council UI`) so với `main` @ `829c545` (`6` file thay đổi, `+284 / -78`, trong đó code/test là `5` file `+141 / -78`)
- **Đề bài & Tài liệu đối chiếu:** `/tmp/prompt_flashcard_p75.txt`, [UITEST_FIX_REPORT.md](UITEST_FIX_REPORT.md), [AGENTS.md](../../../AGENTS.md), [DEVELOPMENT.md](../../DEVELOPMENT.md)
- **Simulator kiểm chứng độc lập:** `iPhone 17` (`AAEE78CE-966D-4502-B637-C4A5C83CDC36`, iOS 27.2 — đúng cùng Simulator đã ghi nhận 29 lỗi trong `/tmp/fc-main-suite.xcresult`)
- **VERDICT:** **`DAT`**
- **Counts:** **`P0 = 0`** · **`P1 = 0`** · **`P2 = 3`** (ghi chú kỹ thuật không chặn merge)

---

## 1. Bảng Đối Chiếu Toàn Bộ Yêu Cầu Đề Bài & Quy Tắc Dự Án

| # | Hạng mục yêu cầu (`/tmp/prompt_flashcard_p75.txt` & `AGENTS.md`) | Kết quả | Bằng chứng kiểm chứng độc lập |
| --- | --- | --- | --- |
| **1** | **Đọc chi tiết 29 UI test fail trong `/tmp/fc-main-suite.xcresult` và chẩn đoán đúng gốc** (`19 FlashcardAppUITests + 10 DictionaryUITests`) | **ĐẠT (`0 P0`, `0 P1`)** | Reviewer đã trích xuất trực tiếp `testFailures` từ `/tmp/fc-main-suite.xcresult` bằng `xcrun xcresulttool`: khớp chính xác `19` fail ở `FlashcardAppUITests` (`10` fail `"Today is the first screen"` do `openLevels` tìm `today_levels_row` đã gỡ ở `36761e4` + `4` fail do đổi cấu trúc/ID màn Today ở `36761e4` + `5` fail live test do `:18081` tắt & `cells.firstMatch` khớp nhầm lịch sử) và `10` fail ở `DictionaryUITests` (`:18081` tắt + `row(app).tap()` thiếu `waitForExistence` khi còn `dictionary_recent_*`). Chẩn đoán trong `UITEST_FIX_REPORT.md` hoàn toàn trung thực, chính xác tới từng test và dòng lệnh. |
| **2** | **Xử lý trạng thái Onboarding trong UI test setup** (launch argument / `UserDefaults` theo cơ chế app hỗ trợ) | **ĐẠT (`0 P0`, `0 P1`)** | `StartUpInteractor.shouldShowOnboarding()` (`FlashcardApp/Modules/StartUp/StartUpInteractor.swift:66-90`) đã hỗ trợ `#if DEBUG` `-SkipOnboarding` + `isRunningUnderAutomatedTests(environment:)` (phủ bởi `OnboardingTests/test_startUpInteractor_skipsOnboardingUnderAutomatedTestsUnlessExplicitlyRequested`). Cả 5 file trong `FlashcardAppUITests/` đều truyền `-SkipOnboarding`; commit `4437299` bổ sung nốt `-SkipOnboarding` vào nhánh phụ duy nhất còn thiếu là `DiscoverUITests.test_enablingFlagShowsHoroscopeChipInMagazine` (`DiscoverUITests.swift:66`). |
| **3** | **Cập nhật kỳ vọng Today / Discover / Dictionary theo UI hiện tại, tuyệt đối không nới lỏng assertion thành vô nghĩa** | **ĐẠT (`0 P0`, `0 P1`)** | Rà soát từng hunk trong toàn bộ `git diff main...HEAD`: **0 assertion rỗng/vô nghĩa (non-vacuous 100%)**. Mọi test được sửa đều giữ hoặc làm chặt hơn điều kiện kiểm chứng trạng thái thực (chi tiết từng test tại Mục 2). Đáng chú ý, `testTodayShowsADailyRadarCardThatOpensInTheApp` vốn đang bị `SKIP` ngầm trên `main` (do tìm `today_radar_card` đã xóa trước `XCTSkipUnless`) nay chạy **PASS thật** qua trạm `today_station_evening` và kiểm tra `radar_card_screen`, `radar_card_title`, `radar_expression_0`. |
| **4** | **Không sửa logic sản phẩm trừ điểm nối test tối thiểu** | **ĐẠT (`0 P0`, `0 P1`)** | Trong toàn bộ `FlashcardApp/`, diff chỉ dời đúng **1 dòng** `accessibilityIdentifier = "today_progress"` từ `detailLabel` (bị che khuất khỏi cây XCUITest vì `goalSummary.isAccessibilityElement = true`) lên chính `goalSummary` tại `FlashcardApp/Modules/Today/TodayViewController.swift:510`. Không đổi giao diện, không đổi `accessibilityLabel` VoiceOver (`"\(goal.title). \(goal.detail)"`), không chạm logic nghiệp vụ, `Localizable.xcstrings` hay `project.pbxproj`. |
| **5** | **Chạy lại toàn bộ UI tests + unit liên quan với số liệu thật và báo cáo trung thực** | **ĐẠT (`0 P0`, `0 P1`)** | Reviewer đã biên dịch độc lập vào `/tmp/dd-review-uitestfix` và chạy lại từ đầu trên `iPhone 17` (`AAEE78CE-966D-4502-B637-C4A5C83CDC36`, gỡ sạch app trước khi chạy UI tests): **13 suite unit test = `230 PASS / 0 FAIL / 0 SKIP / 2 Expected Failure`**; **toàn bộ `FlashcardAppUITests` (`74` tests) = `63 PASS / 0 FAIL / 11 SKIP` ngay trong 1 lượt chạy liên tục duy nhất** (không cần chạy lại bất kỳ test nào). Toàn bộ `29/29` test từng fail trên `main 829c545` đều **PASS**. |

---

## 2. Kiểm Toán Tính Không-Rỗng (Non-Vacuousness) Của Từng Assertion Trong Diff

Reviewer đã đối chiếu từng thay đổi trong `git diff main...HEAD` với mã nguồn View/Presenter thật để xác minh không có bất kỳ assertion nào bị nới lỏng thành luôn đúng (vacuous):

1. **`TodayViewController.swift:490-511` + `FlashcardAppUITests.swift:1297-1336` (`testTodayStartsASessionAndShowsWhatWasSavedAndTheSessionLengthCanBeChanged`):**
   - Kiểm tra tên bộ thẻ vừa tạo trên chip `today_deck_row.label.hasSuffix(name)`.
   - Kiểm tra headline Hero tập trung `today_focus_headline` chứa cả `"2"` và `"cần luyện"` (khớp nhánh `.practice` tại `TodayPresenter.swift:598`).
   - Đổi thời lượng phiên sang `"10 phút"` → kiểm tra `today_time_row.label.contains("10")`.
   - Đọc số thẻ đã ôn trước phiên (`reviewedBefore`) từ `today_progress` (`goalSummary.accessibilityLabel == "Mục tiêu ngày. X/30 thẻ đã ôn"`), vào phiên lật thẻ, chấm `study_rate_remembered`, chờ `study_save_status`, quay lại Today và kiểm tra:
     - `progress.label.contains("\(reviewedBefore + 1)/30")` — chứng minh đồng thời cả mục tiêu 10 phút (`30` thẻ) lẫn đúng `+1` lượt ôn vừa lưu vào Realm (nếu lưu thất bại hoặc parse sai nhãn rỗng thì chuỗi `"1/30"` / `"\(reviewedBefore + 1)/30"` đều fail).
     - `XCTAssertEqual(app.staticTexts["today_focus_headline"].label, "Đã xong hôm nay")` và `today_secondary.label.contains("Luyện thêm")`.
     - Điều hướng sang `home_levels` qua Discover rồi quay về Today.
   - **Đánh giá:** Chặt chẽ, kiểm chứng dữ liệu Realm và trạng thái UI thật, không vacuous.

2. **`FlashcardAppUITests.swift:20-32` (`openLevels(_:)`):**
   - Giữ nguyên kiểm chứng màn đầu tiên khi mở app là Today (`XCTAssertTrue(today.waitForExistence(timeout: 40), "Today is the first screen")`), sau đó kiểm tra từng bước điều hướng thật `tab_discover` → `discover_screen` → `discover_levels` → `tap()`, và cả 10 test gọi hàm này đều kiểm tra tiếp `home_levels` / `home_start` / `home_row_J5` / `level_content`.
   - **Đánh giá:** Không vacuous; kiểm chứng đúng luồng kiến trúc sau hội đồng đêm.

3. **`FlashcardAppUITests.swift:80-97` (`testLiveDictionarySearchDisplaysJapaneseAndVietnamese`) & `DictionaryUITests.swift:42-46, 173, 191, 214, 265, 353, 380` (`openFirstResult`):**
   - Trong `FlashcardAppUITests`: đổi từ `cells.firstMatch` (dễ khớp nhầm dòng lịch sử `dictionary_recent_1` / `dictionary_viewed_1`) sang đúng định danh kết quả API `cells["dictionary_row_1"]` (`DictionaryViewController.swift:309`), kết hợp `XCTAssertTrue(result.label.contains("日本"))` và mở `entry_title`.
   - Trong `DictionaryUITests`: thay `row(app).tap()` trần bằng `openFirstResult(app)` có `XCTAssertTrue(first.waitForExistence(timeout: 20), ...)` truyền đúng `file`/`line` của test gọi, giữ nguyên toàn bộ chuỗi assertion phía sau (`entry_meaning_1` chứa `"ăn"`, `entry_kanji_食` → `"THỰC"`, `website_login_button`, lịch sử `dictionary_viewed_1` / `dictionary_recent_1` và xóa lịch sử).
   - **Đánh giá:** Chặt hơn code trên `main`, loại bỏ race condition mà không bỏ bớt bất kỳ kiểm chứng nghiệp vụ nào.

4. **Các kịch bản Day Journey & Today tập trung (`FlashcardAppUITests.swift:352-411, 1692-1748`):**
   - `testTodayOffersTheNextLessonAfterAPracticeAndOpensIt`: sau khi hoàn thành các hoạt động của `j5-01-greetings-intro`, quay về Today kiểm tra `XCTAssertEqual(morningStation.value as? String, "ĐÃ XONG · 済")` (chỉ phát ra khi `item.status == .done` tại `TodayDayJourneyView.swift:529`), chạm `today_station_workAM` và xác nhận mở `lesson_reader` + `lesson_reader_title`.
   - `testDayJourneyLeadsWithTheStationActionAndKeepsLifeAndDeckControlsReachable`: kiểm tra `today_primary.isHittable`, vắng mặt `today_station_cta` và `today_station_mark_done`, bất biến thứ tự hình học `hero.frame.minY < goal.frame.minY < rail.frame.minY`, và `workPM.isSelected == true` tại mốc `14:30` (`[.button, .selected]` chỉ gắn cho đúng 1 trạm đang focus tại `TodayDayJourneyView.swift:524`).
   - `testDayJourneyShowsWeekdayHolidayAndDoesNotStampForOpeningAPhraseLesson`: kiểm tra `today_holiday_badge.label == "文化の日"`, chạm trực tiếp `today_station_lunch` mở `life_story_title`, quay lại và kiểm tra `value` của `today_station_lunch` giữ nguyên `stateBefore` (không bị đóng dấu `済` chỉ vì mở xem).
   - `testTheLifeHubShowsTheDateAndTheLabelledCardsOnToday`: kiểm tra sự hiện diện của `today_focus_hero`, `today_primary`, `today_daily_goal`, sự vắng mặt của `today_date_header` và `today_life_hub`, đồng thời kiểm tra trạm `today_station_commute` chạm được và mở `life_story_title`.
   - `testTodayShowsADailyRadarCardThatOpensInTheApp`: mở Radar qua `today_station_evening` ở mốc `20:00`, xác nhận `radar_card_screen`, `radar_card_title`, `radar_expression_0`.
   - **Đánh giá:** Toàn bộ đều kiểm tra thuộc tính/trạng thái đặc thù, không vacuous.

5. **`FlashcardAppUITests.swift:414-434` (`testLevelCountOpensItsKindDirectly`) & `ScenarioUITests.swift:34-45` (`openScenariosCard`):**
   - `testLevelCountOpensItsKindDirectly`: cuộn có kiểm soát theo `grammar.frame.minY >= navBottom` để tránh cuộn lố dưới `UINavigationBar`, rồi kiểm tra `grammar.isHittable`, mở `level_content` và kiểm tra segment `"Ngữ pháp"` đang `isSelected`.
   - `ScenarioUITests`: chuyển đường dẫn vào Tình huống sang `tab_discover` → `discover_screen` → `discover_scenarios`, giữ nguyên toàn bộ kịch bản tìm kiếm `"cat toc"`, chọn câu trả lời, nhận phản hồi và tổng kết.
   - **Đánh giá:** Chuẩn xác, không vacuous.

---

## 3. Bằng Chứng Thực Thi Kiểm Thử Độc Lập

Để kiểm chứng các luồng live API mà không chạm dữ liệu từ xa, reviewer đã dựng proxy tạm thời chỉ-đọc (`GET`/`HEAD` và `POST /api/auth/login` phục vụ `testLiveLoginRejectsWrongPassword` với email ngẫu nhiên không tồn tại; chặn mọi `PUT`/`POST`/`PATCH`/`DELETE` khác bằng `405`) trên `localhost:18081` → `https://kiokoto.com`, gỡ sạch `com.ds.FlashcardApp.dev` trên `iPhone 17` (`AAEE78CE-966D-4502-B637-C4A5C83CDC36`), biên dịch vào `/tmp/dd-review-uitestfix`, và tắt hoàn toàn proxy ngay sau khi chạy xong (`lsof -i :18081` trống).

### 3.1. Environment Validation & 13 Suite Unit Test Liên Quan (`/tmp/fc-review-unit.xcresult`)
- `sh scripts/tests/environment-validation.sh`: **PASS (`26/26` cases)**.
- `xcodebuildmcp simulator test` trên 13 suite (`TodayFocusTests`: 7, `TodayPresenterTests`: 41, `TodayPresenterStreakTests`: 1, `TodayPresenterRadarTests`: 6 pass + 1 expected fail, `TodayDayJourneyTests`: 31, `TodayInteractorTests`: 16 pass + 1 expected fail, `TodayPlannerTests`: 30, `OnboardingTests`: 21, `StartUpPresenterTests`: 8, `DiscoverPresenterTests`: 15, `DictionaryPresenterTests`: 21, `DictionaryEntryPresenterTests`: 21, `LocalizationTests`: 12):
  - **Kết quả:** **`230` passed, `0` failed, `0` skipped, `2` expected failures** (`143.7s`, **0 compiler warning** trên tất cả các file trong diff).

### 3.2. Toàn Bộ Target `FlashcardAppUITests` — 74 UI Tests (`/tmp/fc-review-uitests.xcresult`)

| Suite | Tổng | Pass | Fail | Skip | Ghi chú |
| --- | ---: | ---: | ---: | ---: | --- |
| `DictionaryUITests` | 15 | **14** | **0** | 1 | `10/10` test từng fail ở `/tmp/fc-main-suite.xcresult` đều PASS; 1 skip là `testSignedInLearnerSavesAnEntryFindsItInSavedAndRemovesIt` (cần `FLASHCARD_E2E_EMAIL`). |
| `DiscoverUITests` | 6 | **6** | **0** | 0 | Cả `6/6` PASS ngay lượt đầu (gồm cả `test_tappingScenariosOpensDailyLifeSituations` và `test_enablingFlagShowsHoroscopeChipInMagazine`). |
| `FlashcardAppUITests` | 50 | **43** | **0** | 7 | `19/19` test từng fail ở `/tmp/fc-main-suite.xcresult` đều PASS (gồm cả `testLevelCountOpensItsKindDirectly`); `testTodayShowsADailyRadarCardThatOpensInTheApp` chuyển từ SKIP → **PASS** (`15s`). |
| `GoogleLoginUITests` | 2 | **0** | **0** | 2 | Tự skip đúng thiết kế khi build Local không truyền `GOOGLE_IOS_CLIENT_ID_PREFIX`. |
| `ScenarioUITests` | 1 | **0** | **0** | 1 | Tự skip đúng thiết kế khi không truyền `FLASHCARD_E2E_EMAIL` / Keychain. |
| **Tổng cộng** | **74** | **63** | **0** | **11** | **Giảm từ `29 FAIL` trên `main 829c545` xuống `0 FAIL` trong 1 lượt chạy sạch duy nhất (`1931.3s`).** |

11 test `SKIP` đều có lý do hợp lệ và trung thực: 7 test E2E cần tài khoản thử + bản build có ký Keychain (`FLASHCARD_E2E_EMAIL`), 2 test Google OAuth cần `GOOGLE_IOS_CLIENT_ID_PREFIX`, và 2 test dải thẻ `today_life_cards` (`testAnExampleLessonRunsFromTodayAndItsWordsAreSavedOnceOnly`, `testLifeLessonFromTheServerCanBeCompletedSavedAndFoundAgainWithoutDuplicates`) vốn đã tự skip từ `main` do `TodayLifeHubView` đang được ẩn cố ý trên Today theo `TODAYFOCUS_REPORT.md` §3.

---

## 4. Phát Hiện `P0` / `P1` & Ghi Chú Cải Thiện Không Chặn (`P2`)

### `P0` (Chặn merge / vi phạm yêu cầu cốt lõi hoặc làm rỗng assertion)
- **Không có (`0 P0`).**

### `P1` (Lỗi hành vi, test giả/che giấu lỗi nghiêm trọng, hoặc vi phạm phạm vi)
- **Không có (`0 P1`).**

### `P2` (Ghi chú kỹ thuật không chặn merge cho các vòng dọn dẹp tiếp theo)

1. **`[P2-01]` Thay `RunLoop.current.run(until: +3s)` bằng điều kiện chờ trạng thái hoặc tách rõ lỗi mạng với lỗi điều hướng trong `testTodayShowsADailyRadarCardThatOpensInTheApp` (`FlashcardAppUITests.swift:404-406`):**
   - Hiện tại test đợi cố định 3 giây cho request bất đồng bộ `GET /daily-radar/cards?limit=20` trước khi chạm `today_station_evening`, rồi dùng `try XCTSkipUnless(app.scrollViews["radar_card_screen"].waitForExistence(timeout: 10), ...)` (giữ cùng cơ chế skip khi offline như `main`). Nếu mạng phản hồi chậm > 3 giây khiến trạm buổi tối mở bài câu mẫu dự phòng (`life_story_title`), test sẽ rơi vào `SKIP` thay vì thử lại hoặc báo lỗi. Về sau có thể gắn một `accessibilityValue`/hint hoặc chờ tín hiệu tải xong trước khi tap.
2. **`[P2-02]` Siết thêm kiểm tra tiêu đề bài kế tiếp trong `testTodayOffersTheNextLessonAfterAPracticeAndOpensIt` (`FlashcardAppUITests.swift:388-390`):**
   - Test đã kiểm tra chặt con dấu `"ĐÃ XONG · 済"` trên `today_station_workAM` và xác nhận chạm vào mở `lesson_reader` + `lesson_reader_title`. Có thể bổ sung thêm `XCTAssertNotEqual(titleElement.label, firstLessonTitle)` ở đợt sau để khẳng định rõ ở tầng UI rằng bài mở ra là bài tiếp theo chứ không phải bài vừa học xong.
3. **`[P2-03]` Hai test LifeHub cũ chờ hết timeout 40 giây trước khi `XCTSkip` (`FlashcardAppUITests.swift:1630-1633, 1750-1796`):**
   - `testAnExampleLessonRunsFromTodayAndItsWordsAreSavedOnceOnly` và `testLifeLessonFromTheServerCanBeCompletedSavedAndFoundAgainWithoutDuplicates` vẫn gọi `revealLifeCard` chờ `today_life_cards` suốt `40s` mỗi test (`~92s` tổng thời gian chạy bộ UI test) trước khi skip. Khi thiết kế xong vị trí cố định cho `LifeHub` trên Discover (hoặc chuyển 2 test này sang mở qua các trạm trên rail Day Journey), nên cập nhật để vừa khôi phục độ phủ E2E lưu từ LifeLesson vừa tiết kiệm ~1,5 phút mỗi lần chạy full suite.

---

```text
VERDICT: DAT
P0: 0
P1: 0
P2: 3
```
