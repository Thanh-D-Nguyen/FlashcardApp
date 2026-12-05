# Review độc lập vòng 3 của Widget

Phạm vi là `945658f` trên `widget-store-2026-12-05`, đối chiếu với `f4316c9` và lịch lặp trước Widget tại `061d0e6`. Kiểm tra với `FlashcardApp-Local` trên Widget Lane iPhone 17, iOS 27.2 (24B114), dùng signing mặc định của Simulator.

## Kết luận

**CHƯA ĐẠT. P0 = 0. P1 = 1.** Hai ca nâng cấp của vòng trước đạt với giờ lịch cũ còn nguyên. Lịch lặp cũ từng được thay sau lần giao trong ngày vẫn có thể dẫn đến lần nhắc thứ hai sau nâng cấp.

### P1 — Đổi giờ trên bản cũ làm mất dấu lần nhắc đã giao trong ngày

1. Trên `061d0e6`, thông báo 19:00 đã phát. Người dùng xoá thông báo, đổi giờ sang 20:00 ngay trên bản cũ và nâng cấp lúc 19:30.
2. Bản cũ dùng cùng ID (`com.flashcardapp.study.dailyReminder`) cho mọi giờ và lưu giờ chọn sau khi `add` hoàn tất. Header `UNUserNotificationCenter.h` của SDK xác nhận thao tác `add` thay request pending có cùng ID. Lúc nâng cấp, request lặp pending chứa 20:00, `delivered` trống và chưa có lịch sử do bản mới ghi.
3. `legacyOccurrence` dựng mốc hôm nay từ 20:00. `History.advance` thấy mốc còn ở tương lai. Khi xác nhận đã gỡ request lặp, coordinator xoá mốc đó rồi thêm request định ngày 20:00 cùng ngày. Test đối kháng `test_reviewLegacyDeliveryDismissedBeforeUserChangesHourInOldApp` dựng đúng trạng thái giao và xoá rồi thay request theo ID. Assert vắng request hôm nay thất bại. XCTest ghi ID `com.flashcardapp.study.dailyReminder.2027-01-15` với trigger một lần lúc 20:00. [Dựng mốc legacy](../../../FlashcardApp/Interactors/SettingInteractor.swift#L327-L358), [xác nhận gỡ và thêm](../../../FlashcardApp/Interactors/SettingInteractor.swift#L379-L422)

Ca lùi đồng hồ từ 19:00 về 18:30 sau khi xoá thông báo cũng thêm lại lịch 19:00 trong cùng ngày. Dữ liệu còn lại khi nâng cấp trùng với ca chưa giao sau khi đổi giờ hoặc lùi đồng hồ. Nếu yêu cầu bao phủ hai lịch sử này, cần dấu giao bền vững từ phiên bản trước hoặc một quyết định sản phẩm về cách xử lý khi hệ thống thiếu bằng chứng.

Ca sát giờ có chiều ngược lại. Test đối kháng gỡ lịch lặp thành công lúc 18:59:59, rồi cho phản hồi truy vấn pending về lúc 19:00:01. Vòng 3 giả định đã giao và bỏ lịch 20:00. Tôi ghi nhận đây là giới hạn của cách ưu tiên tránh trùng tại thời điểm chuyển lịch, cùng nhóm suy luận về lần giao legacy.

## Hai ca nâng cấp được yêu cầu

| Ca | Kết quả trên `945658f` |
| --- | --- |
| Lịch lặp 19:00 đã phát, đã xoá thông báo, nâng cấp lúc 19:30 rồi đổi giờ sang 20:00 | Test dựng request lặp cùng ID, `delivered` rỗng và `UserDefaults` mới. Migration gỡ lịch lặp. Đổi giờ và tắt/bật với coordinator tạo lại đều giữ hôm nay trống. Ngày mai có lịch 20:00. |
| Nâng cấp lúc 12:00 với lịch lặp cũ 19:00 và giờ chọn 20:00 | Lịch lặp biến mất, có một request định ngày hôm nay lúc 20:00 và tổng cộng 14 request. Tại 19:30, đổi giờ sang 21:00 vẫn giữ đúng một request cho hôm nay. |

Hai test trên chạy trong bộ unit, cùng các ca vượt mốc giờ trong lúc gỡ và có dấu giao trong `delivered` dù request legacy đã biến mất. [Fixture và assertions](../../../FlashcardAppTests/WidgetSnapshotTests.swift#L373-L451)

Ca sau khi đã giao phân biệt được bản trước sửa theo truy vết nguồn. Tại `f4316c9`, `fireComponents` trả `nil` cho trigger lặp, khiến lần restore đầu gỡ ID gốc mà không ghi mốc hôm nay. Khi giờ đổi sang 20:00, `requests` tạo ID ngày hôm nay và `eligible` giữ ID đó vì `history.reminded` trống. Assert sau đổi giờ và sau tắt/bật sẽ thấy request đang pending. Ca trước giờ giao kiểm tra hồi quy giữ lịch hợp lệ. Đối chiếu dùng `git show f4316c9:FlashcardApp/Interactors/SettingInteractor.swift` và bản `061d0e6` để xác minh định dạng trigger cũ. [Truy vết vòng trước](WIDGET_REREVIEW.md)

## Hồi quy kiểm tra lại

| Phạm vi | Bằng chứng |
| --- | --- |
| Xoá bộ thẻ của khách và tài khoản | Unit có sẵn đi qua `DeskInteractor.deleteDesk` với Realm in-memory. Nhánh tài khoản có `serverDeckId` ghi tombstone. Ngay khi xoá trả về, snapshot về 0, reload tăng một lần và callback khôi phục lịch nhận số 0. Lượt tập trung còn xác nhận số trong tệp JSON và số intent đọc từ một instance store mới đều chuyển 1 → 0, nội dung request hôm nay đổi sang số 0, và tổng cộng vẫn có 14 request. |
| Restore chen vào thao tác đổi giờ | Unit giữ callback `add` trong lúc giờ lưu vẫn 19:00, đưa restore vào hàng đợi rồi thả callback. Callback ghi 20:00 hoàn tất trước restore và cả 14 trigger đều có giờ 20:00. |
| Xoá thông báo, tắt/bật và một lịch mỗi ngày | Các unit với lịch định ngày kiểm tra thông báo đã dismiss và biến mất khỏi pending và delivered, coordinator được tạo lại, đổi giờ, tắt/bật, huỷ trước khi phát và giữ request đã đến hạn. Test lịch xác nhận ID theo ngày duy nhất. Giới hạn về lần đã giao cộng request pending của lịch legacy nằm ở P1. |
| Deep link | Lượt XCUITest riêng kiểm tra URL review mở thẻ FSRS, URL từ điển chọn tab và điền `水` khi mở nguội và quay lại từ nền. Ca tap thông báo lúc mở nguội dùng launch fixture. |
| Intent count | Unit kiểm tra 12 thẻ hôm nay, 17 thẻ sau nửa đêm và lỗi khi thiếu snapshot hoặc đã cũ. App bundle có metadata App Intents. App và widget extension cùng dùng App Group `group.com.ds.FlashcardApp.dev`. |
| vi / en / ja | Đọc `.strings` và `.stringsdict` trong bundle đã build. Ba ngôn ngữ có cùng 1.249 khóa app, gồm cả 9 khóa thay đổi thuộc đợt Widget. Mỗi ngôn ngữ có đủ 14 khóa widget và 6 cụm từ App Shortcuts theo catalog. |

## Kết quả chạy

- Lượt nguyên bộ trên Simulator đang lưu `quiz` có **1.680 pass / 1.692 tổng**, 3 fail trong `StudyOverviewTests`, 9 skip. Ba ca dùng đáp án `.remembered` thuộc self-recall và đọc mode từ preference toàn cục. Lượt với `flip` dùng cùng commit và cùng Simulator. Preference được trả về `quiz` sau kiểm tra.
- Lượt nguyên bộ với `flip` có **1.683 pass / 1.692 tổng**, **0 fail**, **9 skip opt-in** (7 production contract, 1 backend sync, 1 review sync). Hai lượt chạy bằng XcodeBuildMCP 2.7.0 `simulator test` với `-only-testing:FlashcardAppTests -parallel-testing-enabled NO`. Mẫu số tính cả skip. Kết quả tại `/tmp/fc-widget-rereview2-unit.xcresult` và `/tmp/fc-widget-rereview2-unit-flip.xcresult`.
- Lượt XCUITest trên build nguyên bản có **3 pass / 3 tổng**, **0 fail**, **0 skip**. Kết quả tại `/tmp/fc-widget-rereview2-ui.xcresult`.
- Lượt tập trung gồm **12 pass / 15 tổng**, **3 fail**, **0 skip**. Ca JSON/intent/copy của khách và tài khoản đạt. Ba test legacy đối kháng tái hiện đổi giờ trên bản cũ, lùi đồng hồ và phản hồi xác nhận gỡ lịch đến muộn. Kết quả tại `/tmp/fc-widget-rereview2-focused.xcresult`. Patch tái lập XCTest ở `/tmp/fc-widget-rereview2-adversarial.patch`. Commit review chứa tài liệu.
- `bash scripts/tests/environment-validation.sh` đạt **26/26**.
- NOT VERIFIED — Hệ thống giao hoặc xoá thông báo theo thời gian thực, Siri/Spotlight và backend thật. Stub của các ca legacy cho phép kiểm soát clock và lịch hệ thống. Bài kiểm thử xoá thẻ vòng này chạy Realm in-memory với JSON thật ở lượt tập trung.
