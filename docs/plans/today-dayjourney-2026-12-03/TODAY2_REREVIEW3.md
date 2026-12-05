# Tái kiểm tra độc lập Day Journey vòng 3

## Phạm vi

Đối chiếu với [biên bản vòng 2](TODAY2_REREVIEW2.md) tại `35d6e07`. Khi bắt đầu, HEAD vẫn ở commit này. Bảy tệp production và `TodayPresenterTests.swift` chứa bản sửa vòng 3 trong cây làm việc. SHA-256 của `git diff --binary -- FlashcardApp FlashcardAppTests/TodayPresenterTests.swift` là `a8eb078e40406ae633b93e591f98c6cf47e893cfa791f408fe4f9abef2eb4cad`. Tôi bổ sung một XCTest Radar và commit test cùng biên bản này. Các thay đổi production thuộc về bản sửa đang được rà soát.

## P1 mới · trạng thái assembler làm test footer phụ thuộc thứ tự chạy

`test_roundTwoFooterUsesTheEstimateOfTheRemainingStation` đỏ khi chạy toàn bộ suite. Fixture lúc 22:00 có 7 trạm đã hoàn thành và còn trạm `workPM` cho các ca 10, 5 và 2 phút. Lần chạy đầy đủ nhận danh sách trạm còn lại rỗng và footer báo `8/8 stations · +130 XP`. Test đã xanh ở vòng 2. [Fixture footer](../../../FlashcardAppTests/TodayDayJourneyTests.swift#L209).

`DayJourneyAssembler.assemble(_:)` dùng một `static let standaloneReviewProgress` và owner rỗng cho mọi lượt gọi. Test ăn mừng hoàn thành cả ngày ghi 5 lượt lưu cho bộ thẻ `d1` lúc 21:30 cùng ngày học. Khi fixture footer truyền `.nothingDue` cho `d1` lúc 22:00, assembler dùng lại dữ liệu đó, đóng dấu `workPM` và cộng 10 XP ngoài 120 XP của 8 trạm. UserDefaults riêng của mỗi fixture không cô lập được cache tĩnh này. [Cache assembler](../../../FlashcardApp/Modules/Today/TodayDayJourney.swift#L295) · [Lời gọi dùng owner rỗng](../../../FlashcardApp/Modules/Today/TodayDayJourney.swift#L335) · [Fixture 5 lượt lưu](../../../FlashcardAppTests/TodayDayJourneyTests.swift#L126).

TodayPresenter gọi overload nhận plan rõ ràng và có cache theo instance và owner. Phạm vi P1 đã tái hiện là lỗi cô lập trạng thái của assembler và bộ kiểm tra hồi quy. Bằng chứng hiện có xác nhận lỗi ở fixture footer, chưa ghi nhận hiện tượng 130 XP trên màn Today. [Luồng Presenter](../../../FlashcardApp/Modules/Today/TodayPresenter.swift#L259).

## Radar và dấu ôn tập

Test Radar vòng 2 qua `TodayPresenter`, `TodayRadarLoader`, cache tệp, dữ liệu bài đã hoàn thành trong Realm và các store dấu thật đã pass. Ở 00:05 và 03:59, Date Line, slug, dấu `済` và 45 XP giữ nguyên. Tại 04:01, ngày và slug đổi, dấu cũ hết hiệu lực và XP về 0. [Fixture Radar vòng 2](../../../FlashcardAppTests/TodayQuestTests.swift#L268).

Test bổ sung dùng payload hai bài vào loader production, cache tệp và store UserDefaults riêng. Test đi qua `openRadar()` và kiểm tra wireframe nhận lệnh mở cùng các trường tiến độ mà view nhận từ Presenter. [Fixture mở Radar sau nửa đêm](../../../FlashcardAppTests/TodayQuestTests.swift#L318).

| Giờ | Dấu Radar | Trạm Day Journey | XP | Quest |
| --- | --- | --- | --- | --- |
| 00:05, sau khi mở bài | Slug và khóa dấu thuộc ngày học cũ | 1/8, 13% | 15 | 1/1 |
| 03:59 | Giữ dấu của bài cũ | 1/8, 13% | 15 | 1/1 |
| 04:01, trước khi mở bài mới | Slug đổi, dấu cũ hết hiệu lực | 0/8, 0% | 0 | 0/1 |
| 04:01, sau khi mở bài mới | Dấu mới thuộc ngày học mới | 1/8, 13% | 15 | 1/1 |

Cả hai test được yêu cầu giữ nguyên đều **PASS**. Tôi đối chiếu từng định nghĩa hàm theo byte từ commit thêm test `6b58d50` qua `5e2e362`, `35d6e07` và cây dùng để chạy suite. [Hai test gốc](../../../FlashcardAppTests/TodayDayJourneyTests.swift#L176).

| Test | SHA-256 của định nghĩa hàm |
| --- | --- |
| `test_adversarial_midnightKeepsSharedReviewStampUntilJourneyDayEnds` | `efca1f5f1e18285b6e1f49d041f52b60dcf4336fdbfaad1f8447b392867a2a5d` |
| `test_adversarial_historicalOneOffHolidaysInCabinetOfficeCalendar` | `5348b3cce762459ea5a6629a6cbba781ccd82e34aa2e97c97b6cc65392e4f57e` |

Test midnight gốc kiểm tra `.nothingDue` lúc 00:05 vẫn giữ `.done` và XP từ hai lượt đã lưu. Test Presenter vòng 3 xác nhận cụ thể Quest đã hoàn thành, dấu `workPM` và **19 XP** ở 03:59 trên cùng owner, đặt lại về 0 khi đổi owner hoặc sang 04:00. Test `TodayInteractor` chạy với Realm xác nhận cửa sổ tính lượt lưu thực tế bắt đầu lúc 04:00. [Test Presenter](../../../FlashcardAppTests/TodayPresenterTests.swift#L151) · [Test Interactor](../../../FlashcardAppTests/TodayInteractorTests.swift#L124).

## Lịch Nhật

Tôi chạy hàm `JapaneseCalendar.holidayName` trong một chương trình Swift riêng, dùng tài nguyên tiếng Nhật lấy từ app simulator đã build. Bốn giá trị trả về khớp chính xác CSV Nội các Nhật. Đối chiếu tiếp cả 730 ngày 2026–2027 với mã vòng 2 và CSV, gồm cả những ngày thường. Kết quả hai vòng giống nhau từng ngày. CSV ghi các ngày nghỉ phát sinh là `休日`. Bảng HTML của Nội các phân biệt ngày nghỉ bù theo khoản 2 và ngày nghỉ xen giữa hai ngày lễ theo khoản 3. [CSV Nội các Nhật](https://www8.cao.go.jp/chosei/shukujitsu/syukujitsu.csv) · [Lịch và căn cứ pháp lý](https://www8.cao.go.jp/chosei/shukujitsu/gaiyou.html).

| Ngày | Giá trị trả về |
| --- | --- |
| 1959-04-10 | 結婚の儀 |
| 1989-02-24 | 大喪の礼 |
| 1990-11-12 | 即位礼正殿の儀 |
| 1993-06-09 | 結婚の儀 |
| 2026-05-06 | 振替休日 |
| 2026-09-22 | 国民の休日 |
| 2027-03-22 | 振替休日 |

## Các hồi quy còn lại

- **Footer**. Test gốc 10 phút pass trong suite đầy đủ. Hai khóa cho lời nhắc chung và lời nhắc 2 phút cũng hiện đúng trong cả ba tệp `Localizable.strings` của app đã build. Test ba mốc 10/5/2 phút vẫn đỏ trong suite đầy đủ do cache tĩnh nêu trên. [Test gốc và test ba mốc](../../../FlashcardAppTests/TodayDayJourneyTests.swift#L185).
- **Dấu trạm sáng**. Fixture Presenter pass cho cả `.start` và `.finishedOpened`. Mở rồi quay về giữ `.current`, hoàn thành luyện tập chuyển sang `.done`. Test LifeLesson xác nhận callback chỉ chạy một lần sau khi hoàn tất bài tập. [Test hai nhánh](../../../FlashcardAppTests/TodayDayJourneyTests.swift#L305) · [Test callback](../../../FlashcardAppTests/LifeLessonPresenterTests.swift#L54).
- **P0-01**. Test bộ hai thẻ, backlog và bộ chọn pass. Số thẻ và thời lượng dùng dữ liệu của bộ hoặc của phiên ôn thực tế. [Test bộ hai thẻ](../../../FlashcardAppTests/TodayDayJourneyTests.swift#L593) · [Test backlog](../../../FlashcardAppTests/TodayDayJourneyTests.swift#L329).
- **P0-02**. Test lỗi đọc tiến độ pass, xác nhận trạng thái `.failed` và Day Journey ẩn. [Test lỗi đọc](../../../FlashcardAppTests/TodayDayJourneyTests.swift#L630).
- **P1-03**. Đối chiếu mã xác nhận ray trung tính, dấu `済` chỉ hiện ở trạm hoàn thành và banner ở cuối stack. [Ray](../../../FlashcardApp/Modules/Today/TodayDayJourneyView.swift#L259) · [Dấu trạm](../../../FlashcardApp/Modules/Today/TodayDayJourneyView.swift#L412) · [Thứ tự stack](../../../FlashcardApp/Modules/Today/TodayViewController.swift#L121).

## Các lần chạy trên simulator

Cả hai lần chạy dùng scheme `FlashcardApp-Local`, iPhone 17, iOS 27.2 (24B114), UDID `AAEE78CE-966D-4502-B637-C4A5C83CDC36`. Số liệu đọc từ `xcresulttool`. Mẫu số gồm cả các test skip, theo cách đếm của vòng 2.

| Lần chạy `FlashcardAppTests` | Pass / Tổng | Fail | Skip | Result bundle |
| --- | --- | --- | --- | --- |
| Trước khi thêm fixture Radar | 1650 / 1665 | 1 | 14 | `/tmp/today2-rereview3-unit.xcresult` |
| Sau khi thêm fixture Radar | 1651 / 1666 | 1 | 14 | `/tmp/today2-rereview3-unit-final.xcresult` |

Cả hai lần chạy chỉ đỏ test footer vòng 2. Trong lần chạy cuối, `LocalizationTests` pass 10/10. 14 test skip gồm 5 test Keychain cần build có ký và 9 test cần cấu hình tích hợp live. Bộ kiểm tra biến môi trường pass 26/26.

```sh
xcodebuildmcp simulator test --project-path "$PWD/FlashcardApp.xcodeproj" \
  --scheme FlashcardApp-Local --simulator-id AAEE78CE-966D-4502-B637-C4A5C83CDC36 \
  --extra-args CODE_SIGNING_ALLOWED=NO -only-testing:FlashcardAppTests \
  -parallel-testing-enabled NO -resultBundlePath /tmp/today2-rereview3-unit-final.xcresult
```

Lần chạy chọn lọc trên cùng simulator pass **4/4**. Trong target unit chỉ chọn test footer 10/5/2 phút và test đó pass. Ba XCUITest còn lại pass các luồng CTA ở màn đầu và Life Hub đứng trước điều khiển bộ thẻ, hiển thị ngày Văn hóa và mở bài chưa đóng dấu, đổi thời lượng rồi học và lưu. Ảnh từ lần chạy xác nhận CTA hiện trọn và ray trung tính. Hai node nằm sát mép vùng cuộn vẫn bị cắt như vòng 2. Bundle `/tmp/today2-rereview3-focused.xcresult`.

Lần chạy tối thiểu chỉ chọn test hoàn thành 8 trạm và test footer, cùng một tiến trình XCTest. Test hoàn thành 8 trạm pass. Test footer lại trả `8/8 stations · +130 XP` và fail. Hai lần chạy chọn lọc xác nhận lỗi phụ thuộc trạng thái từ lượt gọi trước. Bundle `/tmp/today2-rereview3-footer-pair.xcresult`.

## Verdict

Radar, dấu ôn tập và lịch Nhật đạt kiểm tra vòng 3. Hồi quy trạng thái dùng chung làm test footer đỏ trong cả hai lần chạy đầy đủ và trong cặp test tối thiểu, nên bộ kiểm tra hồi quy chưa đạt.

```text
VERDICT=CHƯA ĐẠT
P0=0
P1=1
UNIT_TESTS=1651/1666
```
