# Tái kiểm tra độc lập Day Journey vòng 2

Phạm vi kiểm tra là commit `5e2e362` trên nhánh `today-dayjourney-2026-12-03`, so với biên bản vòng 1 tại `6b58d50`. Tôi bổ sung hai XCTest đối kháng để kiểm tra fixture 5 phút và luồng Radar với bộ nạp thật. [Biên bản vòng 1](TODAY2_REREVIEW.md).

## P0 footer đã sửa

Fixture lúc 22:00 có 7 trạm hoàn thành, chỉ còn trạm ôn bộ thẻ `workPM` ở trạng thái có thể học bù. Với 30 thẻ và 15 thẻ, assembler tính lần lượt 10 và 5 phút, rồi dùng câu nhắc chung. Với 6 thẻ, assembler tính 2 phút và dùng câu nhắc 2 phút. Nhánh duy nhất dùng câu nhắc 2 phút kiểm tra có ít nhất một trạm chưa hoàn thành với thời lượng ước tính trong khoảng 1–2 phút. Các nhánh hoàn thành cả ngày, trạm kế tiếp và nhắc chuỗi trả về trước nhánh đó. [TodayDayJourney.swift](../../../FlashcardApp/Modules/Today/TodayDayJourney.swift#L513-L534) · [Fixture vòng 2](../../../FlashcardAppTests/TodayDayJourneyTests.swift#L209-L220).

Đã đọc trực tiếp hai khóa trong `Localizable.strings` của cả ba thư mục ngôn ngữ trong app đã build.

| Ngôn ngữ | 10 phút và 5 phút | 2 phút |
| --- | --- | --- |
| vi | Hoàn thành một trạm trước khi ngủ | Hoàn thành một trạm 2 phút trước khi ngủ |
| en | Complete a station before sleep | Complete a 2-minute station before sleep |
| ja | 寝る前にもう1つのステーションを完了しましょう | 寝る前に2分の駅をクリアしましょう |

## P1-01 còn lỗi ở Radar

**P1 — Trạm tối rơi dấu `済` và mất 15 XP khi Radar đổi bài lúc 00:00.** Bộ nạp production gọi `DailyRadarPicker` với giờ hiện tại. Picker chọn slug theo ngày lịch, trong khi Quest lưu slug đã đọc theo ngày học bắt đầu lúc 04:00. Khi app nạp lại từ cache có ít nhất hai bài hợp lệ, slug đang hiển thị đổi lúc 00:00. Presenter tra dấu bằng slug mới nên trạm tối mất dấu. Fixture cũ dùng Radar giả với slug cố định nên không tái hiện được điều kiện này. Cần đồng bộ ngày dùng để chọn bài Radar trên Today với ngày dùng để đọc và ghi dấu. [TodayRadar.swift](../../../FlashcardApp/Modules/Today/TodayRadar.swift#L49-L59) · [DailyRadar.swift](../../../FlashcardApp/Interactors/DailyRadar.swift#L100-L107) · [TodayQuest.swift](../../../FlashcardApp/Modules/Today/TodayQuest.swift#L45-L56) · [TodayPresenter.swift](../../../FlashcardApp/Modules/Today/TodayPresenter.swift#L285-L295).

Fixture đối kháng mới chạy qua `TodayPresenter`, `TodayRadarLoader`, cache tệp với hai bài chọn được, Realm chứa bài có cấu trúc đã hoàn thành, và hai store dấu thật dùng UserDefaults riêng. Lúc 22:00, trạm sáng, trạm tối và trạm trước khi ngủ đều hoàn thành, tổng cộng 45 XP. [Fixture Radar vòng 2](../../../FlashcardAppTests/TodayQuestTests.swift#L270).

| Giờ | Date Line, khóa dấu trạm cục bộ, bài có cấu trúc và dấu lưu cho slug Radar cũ | Radar hiển thị và trạng thái trạm tối | XP |
| --- | --- | --- | --- |
| 00:05 | Vẫn thuộc ngày học cũ | Slug mới, mất `済` | 30, kỳ vọng 45 |
| 03:59 | Vẫn thuộc ngày học cũ | Slug mới, vẫn thiếu `済` | 30, kỳ vọng 45 |
| 04:01 | Sang ngày học mới | Slug mới và trạm tối chưa hoàn thành | 0, đúng kỳ vọng |

Luồng FSRS với dữ liệu Realm thật qua `TodayInteractor` giữ trạng thái `.doneToday` trước 04:00 và đặt lại số lượt lưu tại 04:00. Test Presenter với Radar cố định cũng giữ tiến độ Quest, Date Line và 55 XP lúc 00:05 rồi đặt lại tại 04:00. Các kết quả này xác nhận phần cửa sổ ngày học đã sửa. [TodayInteractorTests.swift](../../../FlashcardAppTests/TodayInteractorTests.swift#L124) · [TodayQuestTests.swift](../../../FlashcardAppTests/TodayQuestTests.swift#L215).

## P1-02 dấu trạm sáng đã sửa

Test Presenter chạy cả `.start` và `.finishedOpened` với owner mới cho từng nhánh. Mở bài gợi ý rồi quay lại vẫn là `.current`. Sau callback hoàn thành, trạm là `.done` và báo `.workAM` vừa hoàn thành. Test riêng của `LifeLessonPresenter` chạy qua các bài tập và xác nhận callback chỉ gọi một lần sau phần luyện tập, khi chuyển sang bước lưu từ. Luồng wireframe thực truyền callback đến presenter bài học. [TodayDayJourneyTests.swift](../../../FlashcardAppTests/TodayDayJourneyTests.swift#L305) · [LifeLessonPresenterTests.swift](../../../FlashcardAppTests/LifeLessonPresenterTests.swift#L54) · [TodayWireframe.swift](../../../FlashcardApp/Modules/Today/TodayWireframe.swift#L130) · [LifeLessonWireframe.swift](../../../FlashcardApp/Modules/LifeLesson/LifeLessonWireframe.swift#L14).

## Hồi quy và các test vòng 1

| Mục | Bằng chứng kiểm tra |
| --- | --- |
| P0-01 | Test bộ hai thẻ không đến hạn xác nhận CTA và số thẻ từ dữ liệu thật. Test backlog và bộ chọn xác nhận số thẻ phiên ôn và tổng đến hạn. [TodayDayJourneyTests.swift](../../../FlashcardAppTests/TodayDayJourneyTests.swift#L329) · [Fixture hai thẻ](../../../FlashcardAppTests/TodayDayJourneyTests.swift#L593). |
| P0-02 | Test lỗi đọc vẫn cho trạng thái `.failed` và ẩn Day Journey. [TodayDayJourneyTests.swift](../../../FlashcardAppTests/TodayDayJourneyTests.swift#L630). |
| P1-03 | Ray vẫn dùng màu nền trung tính, dấu riêng chỉ hiện ở node hoàn thành, khối điều khiển bộ thẻ nằm sau Life Hub và banner ở cuối stack. [TodayDayJourneyView.swift](../../../FlashcardApp/Modules/Today/TodayDayJourneyView.swift#L253) · [Dấu node](../../../FlashcardApp/Modules/Today/TodayDayJourneyView.swift#L407) · [TodayViewController.swift](../../../FlashcardApp/Modules/Today/TodayViewController.swift#L121). |
| P2-01 | Test lời chào tiếng Nhật xác nhận ẩn dòng phụ. Node và thẻ hành động vẫn loại nhãn trùng. [TodayDayJourneyTests.swift](../../../FlashcardAppTests/TodayDayJourneyTests.swift#L711) · [TodayDayJourneyView.swift](../../../FlashcardApp/Modules/Today/TodayDayJourneyView.swift#L407) · [Thẻ hành động](../../../FlashcardApp/Modules/Today/TodayDayJourneyView.swift#L507). |
| P2-02 | Test đổi giờ khi Today đang hiện xác nhận lựa chọn trạm cũ được xóa. Presenter cũng xóa lựa chọn khi đổi ngày học hoặc owner. [TodayDayJourneyTests.swift](../../../FlashcardAppTests/TodayDayJourneyTests.swift#L654) · [TodayPresenter.swift](../../../FlashcardApp/Modules/Today/TodayPresenter.swift#L303). |
| P2-03 | Đối chiếu mã thấy capsule vẫn dùng inset 3×8 pt và XP/phần trăm vẫn định dạng theo locale hiện hành. [TodayDayJourneyView.swift](../../../FlashcardApp/Modules/Today/TodayDayJourneyView.swift#L3) · [XP](../../../FlashcardApp/Modules/Today/TodayDayJourneyView.swift#L183) · [Phần trăm](../../../FlashcardApp/Modules/Today/TodayDayJourneyView.swift#L564). |
| P2-04 | Test chuỗi đã tính xác nhận footer không nhắc giữ chuỗi. [TodayDayJourneyTests.swift](../../../FlashcardAppTests/TodayDayJourneyTests.swift#L711). |
| Lịch Nhật | Test xác nhận `振替休日` ngày 06/05/2026 và 22/03/2027, cùng `国民の休日` ngày 22/09/2026. Test đối chiếu đủ 730 ngày 2026–2027 và test hiển thị Chủ nhật/nghỉ bù cũng chạy. Engine lịch giữ nguyên giữa hai vòng. [TodayDayJourneyTests.swift](../../../FlashcardAppTests/TodayDayJourneyTests.swift#L137) · [Lịch Nội các Nhật](https://www8.cao.go.jp/chosei/shukujitsu/gaiyou.html). |

Đã chạy `git log -- FlashcardAppTests/TodayDayJourneyTests.swift`, đọc diff `6b58d50..5e2e362` và so từng định nghĩa hàm giữa hai commit với cây làm việc. Thân cả ba test từng đỏ ở vòng 1 giống hệt từng byte. Tệp có thêm test trạm sáng và thay đổi stub ở vòng 2, cùng fixture footer của reviewer.

| Test vòng 1 | Kết quả |
| --- | --- |
| `test_adversarial_footerDoesNotPromiseTwoMinutesWhenOnlyLongerStationRemains` | PASS. |
| `test_adversarial_midnightKeepsSharedReviewStampUntilJourneyDayEnds` | FAIL. Fixture truyền `.nothingDue` và 0 lượt lưu sau nửa đêm, nên assembler trả `.missed` và 0 XP thay vì `.done` và 19 XP. Luồng FSRS thật đã sửa nơi tạo plan. Test nguyên trạng vẫn đỏ vì nó tự truyền plan đã bị đặt lại. |
| `test_adversarial_historicalOneOffHolidaysInCabinetOfficeCalendar` | FAIL. Bốn ngày 10/04/1959, 24/02/1989, 12/11/1990 và 09/06/1993 vẫn trả `nil`. Đây là GAP lịch sử P2 từ vòng 1. |

## Kết quả chạy

- **XCTest đầy đủ** chạy trên **iPhone 17, iOS 27.2 (24B114)**, ID `AAEE78CE-966D-4502-B637-C4A5C83CDC36`. XcodeBuildMCP dùng scheme `FlashcardApp-Local` với `-only-testing:FlashcardAppTests -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO`. Xác minh bằng `xcresulttool`, kết quả **1647/1664 pass, 3 fail, 14 skip**, gồm **LocalizationTests 10/10 pass**. Tổng gồm các test skip và hai fixture vòng 2. Ba test fail là test Radar mới và hai test nguyên trạng ghi ở trên. Bundle `/tmp/today2-rereview2-unit-final.xcresult`.
- Lần chạy đầu dừng ở lỗi thứ tự tham số Swift trong fixture Radar mới. Đã sửa fixture trước lần chạy đầy đủ dùng để tính kết quả.
- 14 test skip gồm 5 test Keychain khi build không ký và 9 test production/sync cần cấu hình live. Các hợp đồng live và Keychain có ký nằm ngoài bằng chứng lần chạy này. `sh scripts/tests/environment-validation.sh` pass **26/26**.
- **XCUITest 3/3 pass** trên cùng simulator. Đã chạy CTA và thứ tự Life Hub → điều khiển bộ thẻ, ngày Văn hóa và việc chỉ mở bài chưa đóng dấu, cùng luồng đổi thời lượng, học, lưu và quay về Today. Hai ảnh từ lần chạy cho thấy giao diện sáng, CTA hiện trọn trên màn đầu, ray trung tính và huy hiệu `祝` kèm `文化の日` ở fixture ngày lễ. Chữ sát mép ray vẫn bị cắt như vòng 1. Bundle `/tmp/today2-rereview2-ui.xcresult`.

Verdict tính một P1 còn tái hiện qua luồng Radar thật. Hai test vòng 1 vẫn đỏ nguyên trạng cũng khiến điều kiện bộ test xanh chưa đạt.

```text
VERDICT=CHƯA ĐẠT
P0=0
P1=1
UNIT_TESTS=1647/1664
```
