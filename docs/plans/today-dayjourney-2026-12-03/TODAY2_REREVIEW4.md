# Tái kiểm tra độc lập Day Journey vòng 4

## Trạng thái khi bắt đầu

**Worktree không sạch.** HEAD là `e5ed492` (commit vòng 4 duy nhất sau `23e0fde`), nhưng cây làm việc có sẵn hai XCTest đối kháng chưa commit (`TodayInteractorTests.swift`, `TodayPresenterTests.swift`) và một bản nháp chưa hoàn tất của tệp này, do một phiên reviewer trước để lại (bản nháp ghi nhầm "worktree sạch"). Tôi không dùng kết luận của bản nháp: tôi chạy lại toàn bộ, tự đánh giá mức độ của hai test đó, giữ chúng làm bằng chứng và viết lại biên bản này. Không có thay đổi production nào trong cây làm việc.

## 1. P1 vòng 3 (cache tĩnh / footer) — ĐÃ SỬA

- Không còn `static` nào giữ tiến độ: `DayJourneyAssembler.assemble` chỉ đọc `DayJourneyInput` (`TodayDayJourney.swift` không đổi kể từ `5e2e362`; cache tĩnh vòng 3 chỉ tồn tại trong cây bẩn và không được commit). Việc giữ tiến độ qua nửa đêm nằm trong `DayJourneyReviewProgress` (`Entities/TodayPlan.swift`), là thuộc tính **của từng instance** `TodayPresenter` và được reset khi đọc plan lỗi.
- Chạy theo nhiều thứ tự/cô lập, tất cả xanh:

| Lần chạy | Kết quả |
| --- | --- |
| Chỉ `test_roundTwoFooterUsesTheEstimateOfTheRemainingStation` | 1/1 |
| Celebration (ghi 5 lượt lưu) + hai test footer, `-test-iterations 5` | 15/15 |
| `TodayDayJourneyTests` cô lập, `-test-iterations 3` | 93/93 |
| Bộ lớp Today/Radar/Quest/Interactor/LifeLesson | 133/135 (2 đỏ = hai test đối kháng dưới đây, trước khi đánh dấu) |
| Full suite | xem §4 |

- Production: `reload()` luôn đọc plan mới từ `TodayInteractor` (Realm, cửa sổ 04:00); kết quả cũ chỉ được giữ khi owner, ngày học, deck, số thẻ, kỹ năng trùng **và** đã qua nửa đêm dương lịch **và** plan mới là `.nothingDue` với 0 lượt lưu. Hai đường rò còn lại được nêu ở §5 (P2).
- Lưu ý kiểm thử: commit vòng 4 sửa helper chung `input(...)` của `TodayDayJourneyTests` để đi qua `DayJourneyReviewProgress`. Thân test không đổi, nhưng test midnight gốc giờ phụ thuộc helper này. Đường production tương ứng được phủ riêng bởi `TodayPresenterTests.test_earnedReviewStaysInQuestAndJourneyUntilFourForTheSameOwner` (pass).

## 2. Phạm vi vòng 3

- **Radar theo ngày học 04:00** qua luồng thật (`TodayPresenter` → `TodayRadarLoader` → cache tệp → `questStore` → wireframe), đều pass: `test_thePickerRotatesAtFourInsteadOfCivilMidnight`, `test_openingRadarAfterMidnightCreditsOnlyTheActiveBusinessDay` (00:05), `test_roundTwoDateLineAndEveningStampKeepTheReadRadarUntilFour` (03:59/04:01), `test_questCompletionSurvivesMidnightAndResetsAtFourInPresenter`, `test_tappingRadarAtFourUsesTheNewCardEvenBeforeTheRefreshTimer`, `test_studyingRadarAtFourUsesTheNewCardEvenBeforeTheRefreshTimer`. Timer 04:00 của `TodayViewController` dùng `.autoupdatingCurrent`, cùng lịch với `SystemDaypartProvider` mà Presenter dùng ở production, nên mốc làm mới trùng mốc ngày học.
- **Hai test bắt buộc giữ nguyên** pass trong full suite và khi cô lập. SHA-256 thân hàm (trích từ dòng `func` tới ngoặc đóng) giống hệt ở `6b58d50`, `5e2e362`, `35d6e07`, `23e0fde`, `e5ed492`, và khớp giá trị vòng 3:

| Test | SHA-256 (16 ký tự đầu) |
| --- | --- |
| `test_adversarial_midnightKeepsSharedReviewStampUntilJourneyDayEnds` | `efca1f5f1e18285b` |
| `test_adversarial_historicalOneOffHolidaysInCabinetOfficeCalendar` | `5348b3cce762459e` |

## 3. Không hồi quy

- **Footer trung thực**: `test_adversarial_footerDoesNotPromiseTwoMinutesWhenOnlyLongerStationRemains`, `test_roundTwoFooterUsesTheEstimateOfTheRemainingStation` pass.
- **Dấu trạm sáng cả hai nhánh**: `test_suggestedMorningPhraseLessonStampsAfterPracticeWithALessonSlot`, `test_structuredLessonOnlyStampsOnceItsProgressShowsCompletion`, `LifeLessonPresenterTests.test_completionFiresOnceAfterPracticeAndNeverFromStoryOrPartialPractice` pass.
- **P0-01** (`test_adversarial_userWithZeroDueTwoCardDeckNeverShowsFabricatedFiveCardCount`, backlog/chọn bộ), **P0-02** (lỗi đọc → `.failed`, ẩn Day Journey), **P1-03** (ray trung tính, dấu `済`, banner cuối stack — không có thay đổi view nào ở `e5ed492`) đều giữ nguyên.
- **Lịch Nhật 2026–2027**: `test_adversarial_officialHolidayCalendarHasNoMissingOrExtraDatesIn2026And2027`, `test_holidayNamesMatchCabinetOfficeCalendar`, `test_sundayHolidayKeepsWeekendPresentationAndSubstituteShowsIdentity` pass. Đối chiếu riêng với CSV Nội các (log `/tmp/today2-rereview4-calendar.log`, 730/730 ngày khớp): `2026-05-06` và `2027-03-22` → `振替休日`, `2026-09-22` → `国民の休日`; bốn ngày lễ một lần (1959-04-10, 1989-02-24, 1990-11-12, 1993-06-09) trả đúng tên. `e5ed492` chỉ thêm `historicalHoliday` cho đúng bốn ngày đó.

## 4. Full suite

Scheme `FlashcardApp-Local`, iPhone 17, iOS 27.2 (24B114), UDID `AAEE78CE-966D-4502-B637-C4A5C83CDC36`, `-parallel-testing-enabled NO`, `CODE_SIGNING_ALLOWED=NO`, DerivedData sạch `/tmp/r4me-dd`. Số liệu từ `xcresulttool`.

| Lần chạy | Tổng | Pass | Fail | Skip | Expected failure |
| --- | --- | --- | --- | --- | --- |
| Trước khi đánh dấu P2 (`/tmp/r4me-full.xcresult`) | 1672 | 1656 | 2 (hai test đối kháng) | 14 | 0 |
| Sau khi đánh dấu P2 (`/tmp/r4me-full2.xcresult`) | 1672 | 1656 | 0 | 14 | 2 |

Toàn bộ test đã commit ở `e5ed492` (1670) không có fail. 14 test skip cần Keychain có ký (5) hoặc backend live (9).

## 5. Phát hiện mới — P2 (không chặn)

Hai test đối kháng được giữ, dùng `XCTExpectFailure` (strict) để suite xanh và tự báo đỏ khi lỗi được sửa — lúc đó hãy gỡ wrapper.

1. **Publish của thẻ phụ ở 04:00 dùng plan ngày học trước.** `lifeChanged()` → `publish(current)` dựng Day Journey của ngày mới bằng `plan` cũ và gán `lastJourneyDay` mới, nên `readCurrentRadar()` bỏ qua `reload()`. Test `test_aSideCardUpdateAtFourCannotCarryYesterdaysReviewIntoTheNewRadarDay`: 04:01 hiển thị 19 XP (kỳ vọng 0); sau khi mở Radar 34 XP và `workPM` vẫn `.done` (kỳ vọng 15). Slug Radar mới vẫn đúng. **Vì sao P2:** ở production timer 04:00 (cùng lịch) và `willEnterForeground`/`NSCalendarDayChanged` gọi `reload()` trên main run loop; callback thẻ phụ chỉ chen được trong khoảng giữa mốc 04:00:00 và lần fire của timer, rồi bị reload ghi đè ngay. Sửa gợi ý: trong `lifeChanged()`, nếu ngày học đã đổi thì `reload()` thay vì `publish`.
2. **Thay thẻ giữ nguyên số lượng qua nửa đêm phục hồi tiến độ đã bị loại.** `DayJourneyReviewProgress.Context` không chứa tập thẻ đã trả lời. Test `test_journeyDoesNotRestoreReviewProgressForACardReplacedOvernight` (Realm thật): ôn thẻ A lúc 23:59, thay A bằng C lúc 00:05 → Interactor trả `.nothingDue`/0 nhưng hiển thị `.doneToday`/1. **Vì sao P2:** cần sửa bộ thẻ trong cửa sổ 00:00–04:00 đúng kiểu giữ nguyên số thẻ; lượt ôn đó thực sự diễn ra trong ngày học, không có hành động nào bị chặn. Sửa gợi ý: thêm danh sách ID thẻ (hoặc version) vào `Context`.

## Kết luận

P1 vòng 3 đã được sửa đúng gốc và kiểm chứng độc lập với thứ tự chạy; phạm vi vòng 3 hoàn tất; không có hồi quy. Còn hai P2 có test ghi nhận.

VERDICT=ĐẠT
P0=0
P1=0
UNIT_TESTS=1656/1672
