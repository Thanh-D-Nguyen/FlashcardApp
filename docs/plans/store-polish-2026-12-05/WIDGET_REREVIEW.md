# Review độc lập vòng sửa Widget

Phạm vi là `710e130..f4316c9` trên nhánh `widget-store-2026-12-05`. Kiểm tra trên iPhone 17, iOS 27.2 (24B114), scheme `FlashcardApp-Local`, với signing mặc định của Simulator.

## Kết luận

**CHƯA ĐẠT. P0 = 0. P1 = 1.**

### P1 — Nâng cấp sau khi đã nhận nhắc có thể tạo lần nhắc thứ hai trong ngày

Dùng bản trước Widget có lịch lặp lúc 19:00. Sau khi thông báo hôm nay phát, xoá nó khỏi Trung tâm thông báo, rồi nâng cấp và mở bản sửa lúc 19:30. Chọn 20:00. Bản sửa đăng ký một request 20:00 cho **cùng ngày**. Tắt rồi bật lại cũng đăng ký request 20:00 hôm đó. Request ngày kế tiếp vẫn có giờ 20:00.

Tôi tái hiện cả hai lần thêm request bằng XCTest trên Simulator, dùng bộ nhớ riêng với lịch lặp cũ còn pending, thời điểm 19:30 và danh sách delivered rỗng để biểu diễn thông báo đã bị xoá. XCTest thất bại ở cả hai xác nhận rằng request hôm nay phải vắng mặt. Request ngày kế tiếp đúng 20:00. Bản trước Widget tạo lịch `repeats: true` với chính ID gốc. Khi nâng cấp, `fireComponents` bỏ qua trigger lặp, nên bước nhập request cũ không lưu lần nhắc đã qua. Lần đối soát gỡ lịch lặp và không để lại dấu ngày đã nhắc. Lịch sử lưu từ bản sửa chặn được ca thông thường. Lần chạy đầu sau nâng cấp thiếu lịch sử đó. [Lịch lặp trước Widget](#bằng-chứng-tái-lập), [nhập lịch cũ và lọc lịch hôm nay](../../../FlashcardApp/Interactors/SettingInteractor.swift#L317-L345)

## Đối chiếu ba lỗi cũ

| Tiêu chí | Kết quả |
| --- | --- |
| Xoá bộ đến hạn | Trong cả hai nhánh Realm, khách xoá hẳn và tài khoản có bộ đã đồng bộ ghi tombstone. Bài kiểm thử độc lập đi qua `DeskInteractor.deleteDesk`. Ngay khi hàm trả về, tệp JSON đã đổi, số hiển thị từ snapshot và số intent đọc từ một instance store mới chuyển **1 → 0**, và callback reload tăng đúng một lần. Sau đối soát, nội dung request hôm nay đổi sang số 0, với 14 request định ngày. XCTest dùng Realm in-memory, tệp JSON thật và stub cho WidgetKit và Notification Center. [Xoá bộ](../../../FlashcardApp/Storage/Managements/DeskManagement.swift#L293-L320), [ghi snapshot](../../../FlashcardApp/Services/StudySnapshotRefresher.swift#L103-L150), [intent](../../../FlashcardApp/Intents/StudyIntents.swift#L22-L37) |
| Đổi giờ trong lúc đối soát | Test của commit dừng lần `add` đầu khi Settings chọn 20:00 và preference vẫn là 19:00, đưa restore vào lúc đó, rồi thả `add`. Callback lưu 20:00 chạy trước khi restore hoàn tất và toàn bộ 14 trigger là 20:00. Tôi chạy thêm một test nối SettingPresenter với cùng coordinator. Dòng giờ trong Settings hiển thị 20:00, trùng với giờ của cả 14 request pending trong stub. Mã hiện tại đợi cả tác vụ và callback của lần trước rồi mới đọc preference cho restore. [Test](../../../FlashcardAppTests/WidgetSnapshotTests.swift#L305-L339), [hàng đợi](../../../FlashcardApp/Interactors/SettingInteractor.swift#L273-L284), [restore](../../../FlashcardApp/Interactors/SettingInteractor.swift#L409-L423) |
| Chống nhắc hai lần với lịch do bản sửa đã tạo | Test với clock và notification center giả lập cho lịch 19:00 biến mất khỏi cả pending và delivered, khởi tạo lại coordinator, đổi sang 20:00 rồi tắt/bật. Không có request mới hôm nay, ngày mai vẫn có. Các ca đổi múi giờ, lùi giờ địa phương, huỷ trước khi phát và giữ request đúng lúc đến hạn cũng đạt. Ca nâng cấp ở trên vẫn mở. [Bộ test](../../../FlashcardAppTests/WidgetSnapshotTests.swift#L370-L477) |

### Vì sao bài kiểm thử race phân biệt được mã cũ

Trong `710e130`, đường restore đọc 19:00 trong callback lấy quyền trước khi `update` vào hàng đợi. Khi giữ `add` của lượt Settings 20:00 như trong bài kiểm thử, callback lấy quyền có thể chạy trên main và tạo sẵn request 19:00. Khi nhả `add`, lượt Settings hoàn tất rồi lưu 20:00. Lượt restore đã đóng gói 19:00 thay các ID theo ngày bằng trigger cũ. Vì thế đối chiếu giờ pending với `[20]` sẽ thấy `[19]` ở thứ tự này. Bài kiểm thử tạo chồng lấn và xác nhận thứ tự của bản sửa. Thứ tự pre-fix được truy vết từ mã nguồn vì bản cũ gọi trực tiếp notification center, còn test dùng interface chỉ có từ `f4316c9`. [Settings hiện tại](../../../FlashcardApp/Modules/Setting/SettingPresenter.swift#L297-L325)

## Hồi quy và phạm vi bằng chứng

- **Deep link 3/3 XCUITest đạt.** Mở nguội `review/due` vào thẻ FSRS. Mở nguội `dictionary/search` chọn tab Từ điển và điền `水`. Cả hai URL giữ hành vi khi mở từ nền. Test thứ ba dùng fixture chạm thông báo lúc mở nguội.
- **Xoá qua giao diện khách.** XCUITest xác nhận Hôm nay có 4 thẻ đến hạn, xoá bộ fixture trong tab Thẻ và xác nhận bộ biến mất. Tệp App Group thật ngay trước và sau lượt kiểm tra ghi `dueToday` **4 → 0**, `dueTomorrow=0`, `reviewedToday=0`, `language=vi`. Ảnh Home Screen của Simulator sau lượt này cho thấy widget Medium hiển thị 0 ở số lớn và dòng đến hạn hôm nay. Widget provider đọc trực tiếp tệp này cho timeline. [Provider](../../../FlashcardWidget/StudyWidget.swift#L13-L32)
- Tệp build có extension và metadata App Intents. App và extension có cùng `AppGroupIdentifier` là `group.com.ds.FlashcardApp.dev`. Từ bundle đã build, ba ngôn ngữ có cùng 1.249 khóa app, 14 khóa widget (khớp toàn bộ catalog, gồm plural), và 6 cụm từ App Shortcuts. Các test snapshot/intent kiểm tra JSON, schema, 12 thẻ chuyển thành 17 qua nửa đêm và báo cần làm mới khi thiếu snapshot hoặc quá hạn.
- Logic đặt tối đa một request pending có ID theo ngày trong cửa sổ 14 ngày. Ca nâng cấp P1 vi phạm số lần nhắc **đã giao cộng pending trong cùng ngày**, dù danh sách pending chỉ có một request cho ngày đó.
- **Xoá qua giao diện tài khoản.** Backend thật ở cổng 18081 không chạy. Tôi dùng HTTP fixture chỉ lắng nghe trên loopback cho đăng nhập, lấy hồ sơ và đăng xuất. Lần đầu đăng nhập thành công. Tài khoản đầu nhận các bộ khách còn lại, khiến fixture bỏ qua bước tạo bộ đến hạn. Với tài khoản giả lập trống, XCUITest vào được tài khoản, mở bộ fixture rồi xoá qua giao diện. Tệp App Group chuyển **4 → 0** trước khi đăng xuất. XCTest Realm kiểm tra riêng nhánh ghi tombstone của bộ đã đồng bộ.
- **NOT VERIFIED — backend thật, Siri/Spotlight và giao thông báo theo thời gian thực.** Các ca giao/xoá thông báo dùng clock và stub ở ranh giới với iOS. Đã quan sát widget trên Home Screen sau khi xoá. Thời gian hệ thống đổi nội dung widget chưa được đo.

## Bằng chứng tái lập

- `git show 061d0e6:FlashcardApp/Interactors/SettingInteractor.swift` cho thấy ID và trigger lặp trước Widget. `git show 710e130:FlashcardApp/Interactors/SettingInteractor.swift` cho thấy vị trí đọc giờ cũ ngoài hàng đợi.
- Bộ unit đầy đủ lần đầu, khi Simulator đang lưu mode `quiz`, có **1.676 pass / 1.688 tổng**, 3 fail và 9 skip. Cả ba fail trong `StudyOverviewTests` dùng attempt `.remembered` (self-recall) nhưng đọc mode `quiz` từ preference toàn cục. Planner lọc theo kỹ năng recognition. Tôi dùng mode `flip` cho lượt chạy lại rồi trả preference của Simulator về `quiz`. [Mode của interactor](../../../FlashcardApp/Interactors/TodayInteractor.swift#L44-L60), [lọc kỹ năng](../../../FlashcardApp/Entities/TodayPlan.swift#L111-L122)
- Lượt chạy lại nguyên bộ unit tại `f4316c9`, dùng `flip`, có **1.679 pass / 1.688 tổng**, 0 fail và 9 skip opt-in (7 production contract, 1 backend sync và 1 review sync). Chạy qua XcodeBuildMCP 2.7.0, `-only-testing:FlashcardAppTests -parallel-testing-enabled NO`. Mẫu số gồm các ca skip. Kết quả `unit-flip.xcresult`.
- Lượt tập trung trong mode `flip` gồm 14 test gốc và đối kháng, với **13 pass và 1 fail**. Hai assertion của ca nâng cấp cho thấy trigger 20:00 cùng ngày ở cả lúc đổi giờ và lúc bật lại. Ca kiểm tra xoá bộ từ Realm qua JSON, intent và copy nhắc đạt. Các test tạm lưu trong `/tmp/fc-independent-widget.0QjY0V/adversarial.patch` và `guest-ui-settings.patch`.
- Thư mục `/tmp/fc-independent-widget.0QjY0V` chứa `unit.xcresult`, `unit-flip.xcresult`, `focused-flip.xcresult`, `deep-links.xcresult`, `guest-ui-settings.xcresult` và hai tệp `guest-app-group-{before,after}.json`. Ảnh widget Medium sau khi xoá nằm ở `widget-springboard.png`. Hai lượt UI tài khoản ghi ở `account-ui.xcresult` và `account-ui-clean.xcresult`, giá trị App Group theo thời gian nằm trong `account-snapshots-clean.log`. Script kiểm tra cấu hình môi trường đạt **26/26**. Commit review chỉ chứa tài liệu.
