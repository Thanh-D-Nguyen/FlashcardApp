# Review độc lập vòng 6 của Widget

**CHƯA ĐẠT. P0 = 0, P1 = 2.** Phạm vi xác minh là nhánh `widget-store-2026-12-05` tại `a609107`. Commit này ghi [review vòng 5](WIDGET_REREVIEW4.md), và `46d610e` là thay đổi production mới nhất của nhánh. Tại thời điểm review, local và origin đều chưa có commit sửa vòng 6. Các kết quả dưới đây áp dụng cho HEAD đã nêu.

## P1 — Gỡ lịch cũ trước khi có lời nhắc thay thế cho hôm nay

Nâng cấp lúc 18:00, lịch lặp cũ vẫn còn lần 19:00 hôm nay. Nếu giờ đã chọn là 17:00 hoặc 18:00, bộ tạo request bắt đầu từ ngày mai vì chỉ lấy giờ chọn nằm sau hiện tại. Coordinator vẫn gỡ lịch lặp 19:00, nên hôm nay có 0 lời nhắc. Ca này tái lập được với lịch sử trống và đồng hồ đứng yên, trước cả mốc mà coordinator có thể suy luận nhắc đã giao. Khi chưa có lần giao hôm nay, yêu cầu là giữ một lần nhắc hôm nay ở thời điểm tương lai. [Tạo request theo giờ chọn](../../../FlashcardApp/Interactors/SettingInteractor.swift#L228-L237) · [Gỡ lịch lặp](../../../FlashcardApp/Interactors/SettingInteractor.swift#L371-L389)

## P1 — Suy luận lần giao từ giờ của trigger lặp làm mất hoặc trùng lời nhắc

Đúng 19:00, `History.advance` đánh dấu hôm nay đã nhắc vì điều kiện `fire <= date`. Nếu migration gỡ trigger cũ trước khi lần 19:00 được giao, coordinator vẫn chặn request hôm nay. Ca chọn 20:00 thất bại dù còn một giờ đã chọn hợp lệ trong tương lai. [Cập nhật lịch sử](../../../FlashcardApp/Interactors/SettingInteractor.swift#L193-L207) · [Lọc ngày đã nhắc](../../../FlashcardApp/Interactors/SettingInteractor.swift#L343-L372)

Hai ca thất bại từ vòng 5 vẫn tái lập. Với lịch 20:00 đã chọn từ trước và nâng cấp lúc 19:30 trước lần giao đầu tiên trong ngày, quy tắc 19:00 chặn request hôm nay. Với lịch 17:00 đã giao rồi bị xóa khỏi Notification Center, người dùng đổi giờ thành 18:00 trên bản cũ và nâng cấp lúc 17:30, coordinator lại tạo request 18:00, nâng tổng số lần nhắc hôm nay lên 2. Mỗi lịch sử này có một ca đối chứng với cùng giờ nâng cấp, request lặp, preference và danh sách đã giao trống. Bản cũ mặc định 20:00 và cho chọn mọi giờ nguyên. [Quy tắc 19:00](../../../FlashcardApp/Interactors/SettingInteractor.swift#L348-L357) · [Hành vi bản cũ](WIDGET_NOTES.md#thông-báo-trước-và-sau)

## Ma trận XCTest

Giờ địa phương Tokyo, ngày 15/01/2027. Mỗi ca chạy `restoreIfNeeded` hai lần với coordinator mới và cùng `UserDefaults`. Số trong bảng là tổng số lần đã giao theo fixture và request còn chờ trong ngày nâng cấp, kỳ vọng đúng 1. Trường hợp đúng 19:00 mô phỏng riêng hai thứ tự, giao trước khi gỡ và gỡ trước khi giao.

| Lúc nâng cấp so với lịch lặp 19:00 | Giờ chọn trước lúc nâng cấp | Giờ chọn đúng lúc nâng cấp | Giờ chọn sau lúc nâng cấp |
| --- | --- | --- | --- |
| Trước, 18:00 | 17:00 → **0, fail** | 18:00 → **0, fail** | 20:00 → **1, pass** |
| Đúng, 19:00, đã giao | 18:00 → **1, pass** | 19:00 → **1, pass** | 20:00 → **1, pass** |
| Đúng, 19:00, gỡ trước khi giao | 18:00 → **0, fail** | 19:00 → **0, fail** | 20:00 → **0, fail** |
| Sau, 20:00, đã giao lúc 19:00 rồi người dùng xóa thông báo | 19:00 → **1, pass** | 20:00 → **1, pass** | 21:00 → **1, pass** |

| Ca đối chứng với danh sách đã giao trống | Tổng số lời nhắc hôm nay |
| --- | --- |
| 19:30, luôn dùng 20:00 | **0, fail** |
| 19:30, đã nhận lúc 19:00 rồi xóa và đổi sang 20:00 | **1, pass** |
| 17:30, luôn dùng 18:00 | **1, pass** |
| 17:30, đã nhận lúc 17:00 rồi xóa và đổi sang 18:00 | **2, fail** |

Các ca đều gỡ được trigger lặp, có đúng một request vào giờ đã chọn trong mỗi ngày từ ngày mai đến ngày thứ 13 tính từ ngày nâng cấp, và mọi trigger còn chờ đều nằm sau lúc khôi phục. Tổng cộng **9/16** ca đối kháng đạt. Chạy cùng 14 ca reconciliation có sẵn cho kết quả **23/30 pass**, **7 fail**, **0 skip**. Patch tạm ở `/tmp/fc-widget-r6-independent-matrix.patch` và đã gỡ khỏi worktree sau lượt chạy.

## Kiểm tra hồi quy

Tự chạy `FlashcardApp-Local` bằng XcodeBuildMCP 2.7.0 trên Widget Lane iPhone 17, iOS 27.2 (24B114), signing mặc định, tắt parallel testing. Số liệu lấy từ các gói `.xcresult`.

| Phạm vi | Kết quả |
| --- | --- |
| Toàn bộ `FlashcardAppTests` tại HEAD | **1.686 pass / 1.695 tổng**, **0 fail**, **9 skip opt-in** (7 production contract, 1 backend sync, 1 review sync). Mẫu số gồm test bị skip. |
| Snapshot, widget reload, xóa bộ thẻ | `StudySnapshotTests` 13/13, `StudySnapshotRefresherTests` 7/7, `StudyOverviewTests` 5/5. |
| Nhắc học, thay giờ, bật/tắt | `DailyStudyReminderReconciliationTests` 14/14, `DailyStudyReminderScheduleTests` 4/4 trong suite tại HEAD. |
| URL, intent, ngôn ngữ | `StudyDeepLinkTests` 7/7, `LocalizationTests` 10/10. |
| Cấu hình | `sh scripts/tests/environment-validation.sh` 26/26. |
| XCUITest chọn lọc | **3/3**. Mở từ điển bằng URL lúc mở nguội, mở ôn qua URL lúc mở nguội và từ nền, mở ôn qua fixture mô phỏng chạm thông báo. |

Trong phạm vi các lượt chạy trên, ngoài hai lỗi migration, không phát hiện hồi quy. Các gói kết quả là `/tmp/fc-widget-r6-independent-unit.xcresult`, `/tmp/fc-widget-r6-independent-matrix.xcresult` và `/tmp/fc-widget-r6-independent-ui.xcresult`.

Không thay đổi mã production. Chưa xác minh việc iOS giao hoặc xóa banner theo thời gian thực, Siri/Spotlight, backend thật và toàn bộ UI suite. Giới hạn cửa sổ lịch 14 ngày khi app không mở lại đã được ghi trong [tài liệu widget](WIDGET_NOTES.md#thông-báo-trước-và-sau).
