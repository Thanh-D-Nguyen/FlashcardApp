# TODAY-ENRICH · 08/12/2026

Today giữ hero ôn tập làm CTA chính, tiếp theo là mục tiêu ngày và rail Hành trình. Ba khối dưới rail chỉ xuất hiện khi có dữ liệu tương ứng.

| Khối | Dữ liệu và hành vi |
| --- | --- |
| Từ của ngày | Chọn một thẻ có nội dung Nhật từ bộ đã chọn hoặc các bộ lưu trên máy. Cùng ngày học 04:00 và cùng tập thẻ thì tải lại vẫn chọn cùng từ. Chạm để xem hai mặt, phần ghi thêm và ảnh gốc nếu có, không ghi lượt ôn. |
| Tuần này | Bảy ngày từ thứ Hai đến Chủ nhật theo lịch máy. Dấu đã học lấy từ lượt ôn, câu trả lời đầu tiên của bài và mốc hoàn tất bài đã ghi trong Realm. Dải tự ẩn nếu tuần này chưa có hoạt động ghi nhận. Streak tài khoản hiện ở mục tiêu ngày. |
| Học tiếp | Dùng bài có câu trả lời đã lưu và chưa hoàn tất, xếp theo thời điểm bắt đầu gần nhất mà Realm lưu. Hàng mở lại bài qua luồng Lesson Reader hiện có. Khi hàng này xuất hiện, hero dẫn tới tác vụ khác. Phiên luyện bộ thẻ chỉ giữ vị trí trong bộ nhớ, nên không có mục tiếp tục cho phiên đã thoát. |

Phần hiển thị là UIKit, điều phối qua Presenter, truy xuất dữ liệu qua Interactor và điều hướng qua Wireframe. Điều hướng mới theo Reduce Motion. Chuỗi giao diện dùng NSLocalizedString và đủ vi/en/ja.

## Kiểm chứng trên Simulator

Dùng scheme FlashcardApp (Debug), iPhone 17, iOS 27.2, chữ hệ thống mặc định và giao diện sáng tiếng Việt.

- Build Simulator thành công bằng XcodeBuildMCP. File UIKit mới có mặt trong Sources của app target.
- RED ở mã gốc bc69c60. XCTest Realm tái hiện việc tính một lượt ôn trong tương lai cùng ngày vào tuần hiện tại. XCUITest với app gốc tạo bộ, lưu lượt ôn, chụp ảnh rồi dừng ở assertion vì hàng Từ của ngày chưa tồn tại.
- Lượt cuối chạy 89 XCTest và XCUITest theo phạm vi lane. 88 test pass, một expected failure có sẵn TODAY2_REREVIEW4, không có lỗi bất ngờ. XCUITest xác nhận dấu đã học, chạm từ để mở đúng thẻ và quay về hero. Luồng ôn tập và đổi thời lượng hiện có cũng pass trong lượt kiểm tra trước khi chỉnh khoảng đệm cuối.
- Line coverage của lượt cuối đạt 94,1% (223/237) cho TodayInteractor.swift và 81,7% (300/367) cho TodayStreak.swift.
- Review độc lập kiểm tra VIPER, nguồn dữ liệu, trạng thái rỗng, localization và target membership. Đã xử lý constraint khi ẩn hàng, điều kiện chọn bộ trong UI test và Reduce Motion khi mở bài học.
- NOT VERIFIED cho mở lại một bài từ backend qua Simulator, vì máy không chạy dịch vụ ở localhost:18081. XCTest kiểm tra chọn bài dở và việc Presenter gửi đúng slug tới Wireframe. Luồng ảnh đính kèm dùng CardImageView hiện có và được kiểm tra ở tầng dữ liệu.

[Ảnh trước](before.png) · [Ảnh sau](after.png)

Ảnh được xuất nguyên từ XCUITest sau một lượt ôn đã lưu trong Realm. Cả hai lần dùng bộ thẻ do test nhập qua trình soạn và tắt quảng cáo để thấy rõ bố cục. Kịch bản không có bài đang dở, nên hàng Học tiếp tự ẩn.

Mép dưới khối cuối ở khoảng 77% chiều cao ảnh trước và 88% ảnh sau, đo từ mép trên của ảnh 1206 × 2622. Hai khối có dữ liệu đều hiện trọn phía trên thanh tab ngay khi trở về Hôm nay, không cần cuộn.
