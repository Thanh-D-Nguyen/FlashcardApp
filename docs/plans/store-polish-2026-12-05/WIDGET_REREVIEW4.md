# Review độc lập vòng 5 của Widget

**CHƯA ĐẠT. P0 = 0. P1 = 1.** Commit `46d610e` giữ lời nhắc trong các ca nâng cấp trước 19:00 được thêm vào suite và giữ ca chống nhắc trùng 19:00 → 20:00 từ vòng trước. Hai ca đối kháng cho thấy cùng một quy tắc suy luận vẫn có thể làm mất hoặc tạo thêm lời nhắc trong ngày nâng cấp. Đối chiếu với [review vòng 4](WIDGET_REREVIEW3.md) và [review vòng 3](WIDGET_REREVIEW2.md).

## P1 — Mốc 19:00 suy luận sai lần giao của lịch lặp cũ

Ở lần khôi phục, khi giờ của lịch lặp khớp giờ đã lưu, coordinator ghi hôm nay là đã nhắc nếu hiện tại nằm trong khoảng từ 19:00 đến trước giờ lịch lặp. Quy tắc này dùng 19:00 làm dấu giao dù giờ mặc định trước Widget là 20:00 ở `061d0e6:FlashcardApp/Services/UserPreferences.swift` và Settings cũ cho chọn mọi giờ nguyên. Khi đã dọn thông báo, hai lịch sử “luôn dùng lịch 20:00” và “đã nhận lúc 19:00 rồi đổi sang 20:00” có cùng dữ liệu mà coordinator đọc lúc 19:30. Cả hai còn request lặp 20:00, giờ lưu 20:00, danh sách đã giao trống và chưa có lịch sử của coordinator mới. [Quy tắc migration](../../../FlashcardApp/Interactors/SettingInteractor.swift#L350-L357)

| Ca nâng cấp (giờ Tokyo) | Kết quả XCTest trên `46d610e` |
| --- | --- |
| Đã chọn 20:00 từ trước ngày nâng cấp. Nâng cấp lúc 19:30, chưa nhận lời nhắc nào hôm nay. | **Fail.** Request lặp bị gỡ và request định ngày hôm nay vắng mặt. Mong đợi đúng một request lúc 20:00. |
| Đã nhận và xóa lời nhắc 17:00, đổi giờ sang 18:00 trên bản cũ rồi nâng cấp lúc 17:30. | **Fail.** Request lặp bị gỡ và coordinator tạo thêm request một lần cho hôm nay lúc 18:00. Mong đợi hôm nay trống vì lời nhắc đã phát lúc 17:00. |
| Đã nhận và xóa lời nhắc 19:00, bản cũ vẫn giữ 19:00. Nâng cấp lúc 19:30 rồi đổi giờ và tắt/bật. | **Pass.** Hôm nay trống trong suốt ca, ngày mai có lịch theo giờ mới. |
| Đã nhận và xóa lời nhắc 19:00, đổi sang 20:00 trên bản cũ, nâng cấp lúc 19:30. | **Pass.** Không còn request hôm nay, cả sau tắt/bật. Ca bảo vệ của [vòng 3](WIDGET_REREVIEW2.md) vẫn đạt với đúng cặp giờ này. |
| Giờ cũ và giờ lưu đều là 19:00, nâng cấp lúc 12:00. | **Pass.** Có đúng một request một lần hôm nay lúc 19:00. Ca đổi giờ sau nâng cấp giữ đúng một request lúc 21:00. |

Hai ca fail chạy qua `restoreIfNeeded` với ngày 15/01/2027, lịch lặp có cùng ID như bản cũ, đồng hồ cố định và `UserDefaults` riêng cho mỗi ca. Ca 17:00 → 18:00 mô phỏng giao, xóa mục đã giao rồi thay request lặp cùng ID. Ca 20:00 giữ nguyên giờ ở trigger và preference. Patch tái lập ở `/tmp/fc-widget-independent-r5-adversarial.patch` và đã được gỡ khỏi worktree sau lượt chạy. [Các ca đối chứng trong suite](../../../FlashcardAppTests/WidgetSnapshotTests.swift#L387-L470)

## Kiểm tra hồi quy

| Phạm vi | Bằng chứng trên commit nguyên bản |
| --- | --- |
| Snapshot và xóa bộ thẻ | `StudySnapshotTests` 13/13, `StudySnapshotRefresherTests` 7/7, `StudyOverviewTests` 5/5. Khi xóa bộ đến hạn của khách hoặc tài khoản, snapshot về 0, widget nhận một lượt reload và callback khôi phục lịch đọc số 0. |
| Race khi đổi giờ, xóa thông báo và tắt/bật | `DailyStudyReminderReconciliationTests` 14/14, `DailyStudyReminderScheduleTests` 4/4. Restore chờ Settings ghi giờ mới và cả 14 trigger đều là 20:00. Các ca lịch định ngày sau khi xóa thông báo, tạo lại coordinator và tắt/bật đều đạt. |
| Deep link và App Intents | `StudyDeepLinkTests` 7/7, gồm định tuyến URL và intent từ điển, số thẻ trước/sau nửa đêm, lỗi khi thiếu snapshot hoặc snapshot đã cũ. App build có metadata App Intents. |
| vi, en, ja | `LocalizationTests` 10/10. Đọc bundle đã build và đối chiếu tập khóa của cả ba ngôn ngữ. Mỗi ngôn ngữ có 1.249 khóa app, 14 khóa Widget và 6 cụm từ App Shortcuts. |

## Kết quả chạy

Tự chạy `FlashcardApp-Local` với XcodeBuildMCP 2.7.0, signing mặc định và `-parallel-testing-enabled NO` trên Widget Lane iPhone 17, iOS 27.2 (24B114). Số liệu lấy từ `xcresulttool get test-results summary`.

- Toàn bộ target `FlashcardAppTests` nguyên bản đạt **1.686 pass / 1.695 tổng**, **0 fail**, **9 skip opt-in** (7 production contract, 1 backend sync, 1 review sync). Mẫu số gồm skip. Kết quả ở `/tmp/fc-widget-independent-r5-unit.xcresult`.
- Lượt `DailyStudyReminderReconciliationTests` với hai test đối kháng đạt **14 pass / 16 tổng**, **2 fail**, **0 skip**. Kết quả ở `/tmp/fc-widget-independent-r5-adversarial.xcresult`.
- XCUITest đạt **3/3**, kiểm tra URL ôn tập và URL từ điển lúc mở nguội và từ nền, cùng luồng mở bài ôn từ fixture chạm thông báo. Kết quả ở `/tmp/fc-widget-independent-r5-ui.xcresult`.
- Kiểm tra cấu hình bằng `bash scripts/tests/environment-validation.sh` đạt **26/26**.

Chưa xác minh iOS giao hoặc xóa thông báo theo thời gian thực, gọi intent qua Siri/Spotlight và backend thật. Các ca migration quan sát request trước và sau khôi phục qua stub Notification Center.
