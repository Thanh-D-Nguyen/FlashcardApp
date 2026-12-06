# Review độc lập · Liquid Glass

Đối chiếu `061d0e6` với `9d699b0` trên `glass-store-2026-12-05`. **Kết luận · Chưa đạt.** Review chưa phát hiện P0/P1 do diff Liquid Glass. Hai lỗi Day Journey tái hiện từ base, và dữ liệu backend local chưa đủ để xác minh các luồng UI phụ thuộc kết quả tìm kiếm và cấp độ.

## Phạm vi Liquid Glass

- **Đạt · Glass chỉ ở lớp điều khiển.** Tôi dò các lời gọi `UIGlassEffect`, `.glass()`, `.prominentGlass()` và cả các nơi gọi `controlPrimary`. Nút chính của Học và nút “Hiện đáp án” của Ôn tập nằm trong thanh điều khiển cố định dưới vùng cuộn chứa thẻ. Nút trước/sau có glass từ base. Các lời gọi còn lại nằm trong thanh phụ kiện bàn phím của trình soạn. Thẻ, hàng danh sách, ô đáp án và trạm Day Journey không nhận cấu hình glass. Diff không thêm quảng cáo ở Học hay Ôn tập. [Học](../../../FlashcardApp/Modules/CardStudy/Views/CardStudyViewController.swift#L48), [Ôn tập](../../../FlashcardApp/Modules/CardReview/Views/CardReviewViewController.swift#L82), [thanh bàn phím](../../../FlashcardApp/Modules/CreateDesk/Views/EditorAccessoryView.swift#L31)
- **Đạt · Thanh hệ thống dùng appearance mặc định.** Tôi dò cấu hình build, mã Swift, storyboard và XIB ở cả hai mốc. Không có cấu hình appearance tùy chỉnh hoặc nhánh điều kiện để bỏ qua cấu hình đó. Base đã dùng appearance mặc định. Chuỗi `UIDesignRequiresCompatibility` chỉ xuất hiện trong ghi chú của lane. Khóa vắng mặt trong `Info.plist` của app Local đã build. [BaseNavigationController](../../../FlashcardApp/Commons/BaseNavigationController.swift), [GLASS_NOTES](GLASS_NOTES.md)
- **Đạt · Ảnh trợ năng đã được xem.** Có đủ bốn ảnh Dark Mode cho hai cài đặt trên Hôm nay và Từ điển. Tôi đọc được các nhãn tab, phân biệt mục đã chọn, nhận diện các nút công cụ Từ điển và đọc được CTA của Hôm nay trong cả hai bộ. Tôi xem ảnh của lane để đánh giá độ rõ. Việc xác nhận trạng thái cài đặt lúc chụp dựa trên ghi chú của người chụp. [Increase Contrast · Hôm nay](shots-glass/today-increased-contrast.png), [Increase Contrast · Từ điển](shots-glass/dictionary-increased-contrast.png), [Reduce Transparency · Hôm nay](shots-glass/today-reduced-transparency.png), [Reduce Transparency · Từ điển](shots-glass/dictionary-reduced-transparency.png)
- **Đạt · Phụ thuộc và bản địa hóa.** `Package.resolved`, khai báo package trong Xcode và `Localizable.xcstrings` giống base. Các nút được chuyển sang glass dùng khóa bản địa hóa hiện có. `plutil -lint` và `git diff --check` đều đạt. Script kiểm tra cấu hình môi trường đạt 26/26.

## Thanh tab và vùng cuộn

`MainTabbarController` áp dụng `.onScrollDown` cho Từ điển, Thẻ và Khám phá, và `.never` cho Hôm nay và Cài đặt. Chính sách được cập nhật khi người dùng chọn tab và khi app đổi lựa chọn bằng mã. Ba tab thu gọn đăng ký scroll view chính ở cạnh dưới, ghim vùng cuộn tới đáy view và dùng inset tự động của UIKit. Hôm nay dùng inset tự động cùng inset bổ sung theo chiều cao quảng cáo. Cài đặt giữ bảng phủ chiều cao của view và dùng inset tự động. [Chính sách](../../../FlashcardApp/Modules/Main/MainTabbarController.swift#L15), [Từ điển](../../../FlashcardApp/Modules/Dictionary/DictionaryViewController.swift#L67), [Thẻ](../../../FlashcardApp/Modules/Card/Views/CardViewController.swift#L112), [Khám phá](../../../FlashcardApp/Modules/Discover/DiscoverViewController.swift#L103), [Hôm nay](../../../FlashcardApp/Modules/Today/TodayViewController.swift#L120), [Cài đặt](../../../FlashcardApp/Modules/Setting/Setting.storyboard#L30)

Tôi xem tám ảnh sáng/tối của lane và kiểm tra trực tiếp bản Local bằng tiếng Việt, Light Mode, cỡ chữ mặc định. Các ảnh tĩnh ở đầu danh sách cho thấy trạng thái thanh tab mở rộng. Để kiểm tra phần cuối, tôi cuộn Hôm nay tới “Học theo cấp độ” và khối tổng kết, cả hai hiện trên thanh tab đủ năm mục. Ở Khám phá, thanh tab thu về một nút sau khi vuốt lên. Hàng cuối “Trình độ BJT” vẫn đọc được và là mục có thể chạm. Chạm biểu tượng thu gọn mở lại đủ năm tab. [Ảnh bàn giao](shots-glass/)

Trong Cài đặt, tôi cuộn tới “Báo cáo quảng cáo” và hàng cuối “Về Flashcard”, cả hai hiện trên thanh tab. Với Thẻ, tôi mở bộ mẫu cuối “Vietnamese to Japanese” rồi chạm “Hiện đáp án” để lật sang tiếng Nhật. Tôi chạy thêm ở cỡ chữ trợ năng lớn nhất để ba bộ mẫu tạo thành danh sách cuộn được. Thanh tab thu về một nút và bộ cuối xuất hiện với mô tả, số thẻ phía trên nút nổi. **GAP · Từ điển.** Màn đầu và luồng chữ viết tay mở được. Backend chặn kiểm chứng thu gọn khi cuộn một danh sách kết quả có dữ liệu thật và khả năng chạm hàng cuối.

## Kiểm thử độc lập

Xcode 27.2 build và test scheme `FlashcardApp-Local` trên iPhone 17 / iOS 27.2, UDID `29D08734-11CA-4305-82CA-7891EA9584BC`, với ký mã tắt và các bài chạy tuần tự. XcodeBuildMCP chạy `build-for-testing` thành công. Số liệu đọc theo từng target từ `xcresulttool` trên bundle `/tmp/flashcard-glass-independent-review/full.xcresult`. Mẫu số gồm các bài bị bỏ qua.

| Phạm vi | Đạt / Tổng | Lỗi | Bỏ qua |
| --- | ---: | ---: | ---: |
| Toàn bộ `FlashcardAppTests` | 1632 / 1648 | 2 | 14 |
| `LocalizationTests` trong số trên | 10 / 10 | 0 | 0 |
| `MainTabbarControllerTests` trong số trên | 1 / 1 | 0 | 0 |
| `FlashcardAppUITests` ở lần chạy bị dừng | 1 / 3 ghi kết quả | 2 | 0 |
| XCUITest tập trung chạy lại | 4 / 4 | 0 | 0 |

- **GAP · Day Journey.** Hai test đỏ tái hiện đúng lỗi được ghi tại base. `test_adversarial_failedProgressReadMustNotDisplayDayJourneyZeros` bắt việc hiện tiến độ 0 khi đọc thất bại. `test_adversarial_userWithZeroDueTwoCardDeckNeverShowsFabricatedFiveCardCount` bắt việc gợi ý ôn 5 thẻ cho bộ có 2 thẻ và 0 đến hạn. Đây là hai lỗi P0 trong review Day Journey tại base và vẫn là cản trở phát hành. Số P0/P1 của báo cáo này chỉ tính lỗi quy cho diff Liquid Glass. [Review Day Journey](../today-dayjourney-2026-12-03/TODAY2_REVIEW.md)
- **GAP · XCUITest và dữ liệu backend.** Readiness có lúc trả 200, nhưng GET `/api/search` với tham số của app trả 404, và cả sáu cấp độ có 0 mục. Khởi động lại stack local không khôi phục dữ liệu hoặc endpoint. Test thêm mục từ vào bộ thẻ thất bại khi không có hàng kết quả để mở. Test chữ viết tay đạt. Tôi dừng lượt UI ở test lỗi mạng/thử lại sau khi xác nhận trở ngại backend. Bundle đánh dấu test đang chạy khi dừng là lỗi. Phần UI phụ thuộc backend và kết quả xanh toàn bộ suite vì vậy chưa được xác minh.

Bốn XCUITest chạy riêng từ cùng bản build đều đạt. Chúng mở Quét chữ và Loto, kiểm tra thanh công cụ nằm trên bàn phím khi soạn thẻ, và mở trình chọn cách tạo bộ rồi vào trình tạo tự động. Kết quả nằm trong `/tmp/flashcard-glass-independent-review/focused-ui.xcresult`.

```text
VERDICT=CHƯA ĐẠT
P0=0 P1=0
UNIT_TESTS=1632/1648
```
