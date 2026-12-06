# Tái kiểm tra độc lập Day Journey

Bản được kiểm tra là `f48d718` trên nhánh `today-dayjourney-2026-12-03`. Tôi đối chiếu [review trước](TODAY2_REVIEW.md) với [ghi chú sửa lỗi](TODAY2_NOTES.md), kiểm tra luồng chạy hiện tại và chỉ bổ sung XCTest đối kháng.

## Năm phát hiện trước

| Mã | Kết quả | Bằng chứng |
| --- | --- | --- |
| P0-01 | **FIXED** | Trạm chiều tách chọn bộ và tạo bộ. Phiên tập hiển thị số ID thực tế, hoặc số thẻ của cả bộ khi hành động mở cả bộ. Backlog hiển thị số thẻ trong phiên trên tổng đến hạn. Ước lượng chỉ được tính khi có số thẻ dương. [TodayDayJourney.swift:421–450](../../../FlashcardApp/Modules/Today/TodayDayJourney.swift#L421-L450), [CardStudyPresenter.swift:222–249](../../../FlashcardApp/Modules/CardStudy/CardStudyPresenter.swift#L222-L249). |
| P0-02 | **FIXED** | Lỗi đọc kế hoạch dựng `.failed`. Presenter trả `dayJourney = nil` và controller ẩn Hero, Day Line, hành động trạm và footer. [TodayPresenter.swift:260–276](../../../FlashcardApp/Modules/Today/TodayPresenter.swift#L260-L276), [TodayPresenter.swift:303–330](../../../FlashcardApp/Modules/Today/TodayPresenter.swift#L303-L330), [TodayViewController.swift:158–197](../../../FlashcardApp/Modules/Today/TodayViewController.swift#L158-L197). |
| P1-01 | **NOT FIXED** | Khóa dấu cục bộ và ngày hiển thị cùng mốc 04:00. Trạm thức dậy vẫn khả dụng đến 08:30. Tuy nhiên Date Line vẫn hiển thị ngày cũ lúc 00:05 trong khi dữ liệu FSRS đã chuyển ngày. Trạm chiều mất dấu `済` và XP từ 19 về 0 trong fixture hai lượt đã lưu. Tiến độ bài có cấu trúc và dấu Radar cũng được lấy theo ngày lịch. [TodayDayJourney.swift:207–219](../../../FlashcardApp/Modules/Today/TodayDayJourney.swift#L207-L219), [TodayDayJourney.swift:255–279](../../../FlashcardApp/Modules/Today/TodayDayJourney.swift#L255-L279), [TodayDayJourney.swift:303–345](../../../FlashcardApp/Modules/Today/TodayDayJourney.swift#L303-L345), [TodayInteractor.swift:55–67](../../../FlashcardApp/Interactors/TodayInteractor.swift#L55-L67), [TodayLessonSlot.swift:56–62](../../../FlashcardApp/Interactors/TodayLessonSlot.swift#L56-L62), [TodayPresenter.swift:251–301](../../../FlashcardApp/Modules/Today/TodayPresenter.swift#L251-L301). |
| P1-02 | **REGRESSED** | Nút tự đóng dấu và pending stamp đã bỏ. Luồng thẻ ngắn gọi callback sau khi lưu, observer đồng bộ được gỡ khi rời Today, và bài có cấu trúc, ôn chính, Radar dùng bằng chứng của Quest. Radar giữ quy ước mở bài là đã đọc. Đối chiếu mã cho thấy hồi quy ở người mới: wireframe luôn cấp provider, provider trả `.start`, assembler vẫn đưa CTA thực hành bài có sẵn cho trạm sáng. Presenter truyền callback `nil` khi có bất kỳ slot nào nên làm hết bài do chính trạm đề xuất vẫn không được đóng dấu. `.finishedOpened` đi qua cùng nhánh. [TodayViewController.swift:37–66](../../../FlashcardApp/Modules/Today/TodayViewController.swift#L37-L66), [CardStudyPresenter.swift:272–283](../../../FlashcardApp/Modules/CardStudy/CardStudyPresenter.swift#L272-L283), [LifeLessonPresenter.swift:374–385](../../../FlashcardApp/Modules/LifeLesson/LifeLessonPresenter.swift#L374-L385), [TodayWireframe.swift:45–49](../../../FlashcardApp/Modules/Today/TodayWireframe.swift#L45-L49), [TodayLessonSlot.swift:38–53](../../../FlashcardApp/Interactors/TodayLessonSlot.swift#L38-L53), [TodayDayJourney.swift:405–413](../../../FlashcardApp/Modules/Today/TodayDayJourney.swift#L405-L413), [TodayPresenter.swift:670–688](../../../FlashcardApp/Modules/Today/TodayPresenter.swift#L670-L688). |
| P1-03 | **FIXED** | Ray dùng màu nền trung tính, trạm hoàn thành mới có dấu riêng, khối điều khiển bộ thẻ gọn nằm dưới Life Hub và banner là phần tử cuối của stack cuộn. [TodayDayJourneyView.swift:253–267](../../../FlashcardApp/Modules/Today/TodayDayJourneyView.swift#L253-L267), [TodayDayJourneyView.swift:408–432](../../../FlashcardApp/Modules/Today/TodayDayJourneyView.swift#L408-L432), [TodayViewController.swift:105–130](../../../FlashcardApp/Modules/Today/TodayViewController.swift#L105-L130). |

Hai test RED cũ được so trực tiếp theo từng thân hàm với commit `061d0e6`: `test_adversarial_userWithZeroDueTwoCardDeckNeverShowsFabricatedFiveCardCount` và `test_adversarial_failedProgressReadMustNotDisplayDayJourneyZeros`. Cả hai đều **PASS** trong lần chạy đầy đủ. [TodayDayJourneyTests.swift:556](../../../FlashcardAppTests/TodayDayJourneyTests.swift#L556), [TodayDayJourneyTests.swift:593](../../../FlashcardAppTests/TodayDayJourneyTests.swift#L593).

## P2 từ review trước

| Mục | Kết quả | Bằng chứng |
| --- | --- | --- |
| P2-01 — Câu chào và tên trạm trùng tiếng Nhật | **FIXED** | Ẩn câu chào phụ ở locale Nhật, loại nhãn trạm trùng ở node và thẻ hành động. [TodayDayJourney.swift:487–500](../../../FlashcardApp/Modules/Today/TodayDayJourney.swift#L487-L500), [TodayDayJourneyView.swift:408–410](../../../FlashcardApp/Modules/Today/TodayDayJourneyView.swift#L408-L410), [TodayDayJourneyView.swift:507–510](../../../FlashcardApp/Modules/Today/TodayDayJourneyView.swift#L507-L510). |
| P2-02 — Lựa chọn trạm cũ khi đồng hồ đổi | **FIXED** | Reset lựa chọn khi trạm thực tế, ngày Journey hoặc người dùng thay đổi. [TodayPresenter.swift:303–311](../../../FlashcardApp/Modules/Today/TodayPresenter.swift#L303-L311). |
| P2-03 — Padding và định dạng XP/% | **FIXED** | Capsule dùng inset 3×8 pt, XP và phần trăm dùng locale hiện hành. [TodayDayJourneyView.swift:3–15](../../../FlashcardApp/Modules/Today/TodayDayJourneyView.swift#L3-L15), [TodayDayJourneyView.swift:183–185](../../../FlashcardApp/Modules/Today/TodayDayJourneyView.swift#L183-L185), [TodayDayJourneyView.swift:564–575](../../../FlashcardApp/Modules/Today/TodayDayJourneyView.swift#L564-L575). |
| P2-04 — Nhắc giữ chuỗi đã được tính | **FIXED** | Lời nhắc chỉ xuất hiện khi có streak dương và `countsToday == false`. [TodayDayJourney.swift:524–530](../../../FlashcardApp/Modules/Today/TodayDayJourney.swift#L524-L530). |
| P2 — Cắt chữ ở mép tuyến ngang | **NOT FIXED** | Scroll view vẫn cắt ở viewport và không có chuyển tiếp ở mép. [TodayDayJourneyView.swift:253–257](../../../FlashcardApp/Modules/Today/TodayDayJourneyView.swift#L253-L257). |
| P2 — Bài sáng mùa đông dùng quanh năm | **NOT FIXED** | Fallback thức dậy luôn dùng lời chào trời lạnh và bài đi kèm vẫn dạy `今朝は冷えますね`. [TodayDayJourney.swift:372–380](../../../FlashcardApp/Modules/Today/TodayDayJourney.swift#L372-L380), [TodayDayJourney.swift:553–561](../../../FlashcardApp/Modules/Today/TodayDayJourney.swift#L553-L561). |
| P2 — Dọn khóa ngày cũ | **NOT FIXED** | Store ghi từng ngày và không có nhánh hết hạn. [TodayDayJourney.swift:196–231](../../../FlashcardApp/Modules/Today/TodayDayJourney.swift#L196-L231). |

## Ngày lễ Nhật Bản

Đối chiếu toàn bộ 730 ngày của 2026–2027 theo lịch Nội các Nhật. Bảng dưới liệt kê 35 ngày có tên trong lịch công bố. XCTest mới kiểm tra cả những ngày thường để phát hiện dương tính giả. Hai ngày nghỉ bù áp dụng Điều 3 khoản 2. Ngày 22/09/2026 ở giữa hai ngày lễ áp dụng khoản 3. Ngày Xuân phân và Thu phân dùng lịch công bố, cùng phần giải thích tiêu chí thiên văn của NAOJ. [Lịch và Luật Ngày lễ của Nội các Nhật](https://www8.cao.go.jp/chosei/shukujitsu/gaiyou.html) · [Giải thích Xuân phân và Thu phân của NAOJ](https://www.nao.ac.jp/faq/a0302.html).

| Nhóm | 2026 | 2027 |
| --- | --- | --- |
| Ngày cố định | 01/01, 11/02, 23/02, 29/04, 03–05/05, 11/08, 03/11, 23/11 | 01/01, 11/02, 23/02, 29/04, 03–05/05, 11/08, 03/11, 23/11 |
| Happy Monday | 12/01, 20/07, 21/09, 12/10 | 11/01, 19/07, 20/09, 11/10 |
| Xuân phân, Thu phân | 20/03, 23/09 | 21/03, 23/09 |
| 振替休日 | 06/05, sau chuỗi 03–05/05 | 22/03, ngay sau Chủ nhật 21/03 |
| 国民の休日 | 22/09 | Không có. 22/09 là ngày thường. |

- Chủ nhật 21/03 có `isHoliday == true` và tên `春分の日`. Assembler giữ nhịp cuối tuần, dùng tên trạm đi chơi và ẩn tên ngày lễ trong câu chào cùng huy hiệu theo quy ước ghi trong notes. Thứ Hai 22/03 giữ nhịp trạm ngày nghỉ, đưa `振替休日` vào lời chào và bật huy hiệu `祝`. Huy hiệu lấy tên ngày lễ làm nhãn trợ năng. Test assembler có cả hai ngày. [TodayDayJourney.swift:169–175](../../../FlashcardApp/Modules/Today/TodayDayJourney.swift#L169-L175), [TodayDayJourney.swift:301–345](../../../FlashcardApp/Modules/Today/TodayDayJourney.swift#L301-L345), [TodayDayJourney.swift:479–484](../../../FlashcardApp/Modules/Today/TodayDayJourney.swift#L479-L484), [TodayDayJourneyView.swift:239–247](../../../FlashcardApp/Modules/Today/TodayDayJourneyView.swift#L239-L247), [TodayDayJourneyView.swift:308–313](../../../FlashcardApp/Modules/Today/TodayDayJourneyView.swift#L308-L313), [TodayDayJourneyTests.swift:209](../../../FlashcardAppTests/TodayDayJourneyTests.swift#L209).
- **P2 mới, GAP lịch sử.** Engine có nhánh riêng cho lễ một lần năm 2019 nhưng trả `nil` cho 10/04/1959, 24/02/1989, 12/11/1990 và 09/06/1993. Cả bốn đều có trong CSV chính thức. Test đối kháng kiểm tra bốn ngày trong một case. Phạm vi lịch 2026–2027 không bị ảnh hưởng. [JapaneseCalendar.swift:133–181](../../../FlashcardApp/Commons/Utils/JapaneseCalendar.swift#L133-L181), [TodayDayJourneyTests.swift:176](../../../FlashcardAppTests/TodayDayJourneyTests.swift#L176), [CSV lịch Nội các Nhật 1955–2027](https://www8.cao.go.jp/chosei/shukujitsu/syukujitsu.csv).

## Kiểm tra số liệu

- **P0 mới — footer hứa “2 phút” khi trạm khả dụng duy nhất cần 10 phút.** Khi không còn trạm tương lai và không có nhắc streak, `buildFooter` luôn hiện “Complete a 2-minute station before sleep”. Với 7 trạm đã xong lúc 22:00 và bộ 30 thẻ còn lại ở trạm chiều, chính assembler trả 10 phút cho trạm đó. Footer vẫn bảo hoàn thành một trạm 2 phút. [TodayDayJourney.swift:435–450](../../../FlashcardApp/Modules/Today/TodayDayJourney.swift#L435-L450), [TodayDayJourney.swift:514–530](../../../FlashcardApp/Modules/Today/TodayDayJourney.swift#L514-L530), [TodayDayJourneyTests.swift:185](../../../FlashcardAppTests/TodayDayJourneyTests.swift#L185).
- **P2 mới — thanh footer có đoạn tô ở 0%.** Giá trị nhãn là 0% nhưng Auto Layout ép độ rộng màu ít nhất 2% bằng `max(0.02, ...)`. Thanh ray trung tính của P1-03 là phần tử khác. [TodayDayJourneyView.swift:554–568](../../../FlashcardApp/Modules/Today/TodayDayJourneyView.swift#L554-L568).
- Số thẻ trong phiên ngắn lấy từ danh sách ID, với `prefix(3)` và `prefix(5)` là giới hạn trên. Ước lượng thẻ giả định 20 giây mỗi thẻ, làm tròn lên phút và dùng với số lượng dương. Thời lượng tĩnh ở bài có sẵn khớp cấu hình bài. Thời lượng API và Radar tùy dữ liệu nguồn. `saved ?? 0` phục vụ phép cộng XP khi không có kế hoạch, còn màn lỗi đọc đã được chặn. XP áp dụng công thức thưởng 15 mỗi trạm và 2 mỗi lượt lưu. Lỗi ranh giới làm rơi phần XP có thật được tính ở P1-01. [TodayDayJourney.swift:329–332](../../../FlashcardApp/Modules/Today/TodayDayJourney.swift#L329-L332), [TodayDayJourney.swift:367–476](../../../FlashcardApp/Modules/Today/TodayDayJourney.swift#L367-L476), [TodayPlan.swift:27–44](../../../FlashcardApp/Entities/TodayPlan.swift#L27-L44), [LifeLessonDraft.swift:65–93](../../../FlashcardApp/Entities/LifeLessonDraft.swift#L65-L93).

## Kết quả chạy

- **XCTest đầy đủ** với scheme `FlashcardApp-Local` trên **iPhone 17, iOS 27.2 (24B114)**, ID `AAEE78CE-966D-4502-B637-C4A5C83CDC36`. XcodeBuildMCP chạy `-only-testing:FlashcardAppTests -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO`. Kết quả `xcresulttool` là **1644/1661 pass, 3 fail, 14 skip**, gồm **LocalizationTests 10/10 pass**. Bundle `/tmp/today2-rereview-unit.xcresult`.
- Ba test fail đều là test thêm trong đợt này. Footer báo 2 phút khi trạm còn lại cần 10 phút, bốn ngày lễ lịch sử trả `nil`, và dấu ôn chuyển từ `.done` sang `.missed`, mất 19 XP lúc 00:05. Test lịch chính thức 2026–2027 pass, cũng như test assembler Chủ nhật và thứ Hai nghỉ bù.
- Năm test skip thuộc Keychain khi build không ký. Chín test skip thuộc smoke test production hoặc đồng bộ live có điều kiện. **GAP** cho xác minh Keychain có ký và hợp đồng backend live trong lần chạy này.
- Kiểm tra cấu hình qua `sh scripts/tests/environment-validation.sh` đạt **26/26**.
- **XCUITest 3/3 pass** trên cùng simulator. Đã kiểm tra CTA đầu màn và thứ tự Life Hub → điều khiển bộ thẻ, Ngày Văn hóa cùng luồng mở bài rồi quay lại mà chưa đóng dấu, và đổi thời lượng, học, lưu thẻ rồi quay lại Today. Đã xem ảnh ngày thường và Ngày Văn hóa từ lần chạy này ở giao diện sáng, cỡ chữ mặc định. CTA hiện trọn trên màn đầu, ray trung tính, chữ ở hai mép ray vẫn bị cắt và huy hiệu `祝` cùng `文化の日` hiển thị. Bundle `/tmp/today2-rereview-ui.xcresult`.

Số ở verdict gồm một P0 mới, P1-01 còn sót và hồi quy thuộc P1-02. Các mục P2 và GAP lịch sử được theo dõi riêng.

```text
VERDICT=CHƯA ĐẠT
P0=1 P1=2
UNIT_TESTS=1644/1661
```
