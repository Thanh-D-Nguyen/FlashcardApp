# Liquid Glass · iOS 26+

Base `061d0e6`. Lane `glass-store-2026-12-05`.

## Bề mặt

| Bề mặt | Thay đổi |
| --- | --- |
| Navigation bar, tab bar và toolbar | Rà Swift, storyboard, XIB và cấu hình Info.plist. Base đã dùng `BaseNavigationController` và `UITabBarController` với appearance mặc định. Tìm kiếm chỉ thấy `UIBarAppearance` trong một chú thích. Không có `UIDesignRequiresCompatibility` hay nền toolbar cần gỡ. |
| Hôm nay và Cài đặt | Đặt `.never` khi chọn tab. Giữ bố cục và hành vi Day Journey. |
| Từ điển, Thẻ và Khám phá | Đặt `.onScrollDown` khi chọn tab. Khai báo scroll view chính cho cạnh dưới và để UIKit cập nhật inset theo safe area. |
| Học và ôn tập | `.prominentGlass()` cho nút hành động chính dưới cùng. Nút trước/sau của Học đã dùng `.glass()`. Thẻ, ví dụ, đáp án và các nút đánh giá vẫn dùng bề mặt nội dung. |
| Thanh điều khiển bàn phím khi soạn thẻ | Nút thêm thẻ dùng `.prominentGlass()`. Nút sang ô kế và ẩn bàn phím dùng `.glass()`. Nền của `UIInputView` do hệ thống cung cấp. |
| Zoom UIKit | Quét chữ lấy nguồn từ nút Quét, trình chọn cách tạo bộ lấy nguồn từ nút + trên thanh điều hướng, và trình chọn kiểu thẻ lấy nguồn từ nút Tùy chọn học. SDK 27.2 khai báo `preferredTransition` từ iOS 18 và biến thể nguồn `UIBarButtonItem` từ iOS 26. [UIKit headers và hướng dẫn WWDC25](https://developer.apple.com/videos/play/wwdc2025/284/?time=827) |
| Các trình bày khác | Giữ trình vẽ chữ toàn màn hình để tránh đưa thao tác kéo để đóng vào vùng viết. Tìm bằng giọng nói mở từ nút microphone nội bộ của `UISearchBar`, không có API công khai trả về view của nút đó. Các chuỗi trình bày tiếp sau khi sheet hoặc menu nội dung đã đóng dùng chuyển cảnh mặc định. |
| Custom glass | Không có mini-player, thanh học tiếp hay bottom accessory nổi cần `UIGlassContainerEffect`. |
| Icon | `Assets.xcassets/AppIcon.appiconset` chỉ khai báo `FlashcardLogo.png`, một PNG RGB 1024 × 1024. Icon Composer nhiều lớp là công việc thiết kế riêng. |

## Kiểm chứng

- Xcode 27.2 (27B48), iPhone 17 Simulator, iOS 27.2. Scheme `FlashcardApp-Local`.
- Bộ kiểm tra cấu hình môi trường đạt 26/26.
- Ở bước RED, test tab mới ghi nhận `.automatic` ở cả năm tab. Hai test Day Journey cũng thất bại trong lần chạy base, trước khi bật thu gọn theo tab.
- **GAP · Backend kiểm thử.** Đã chạy quy trình local chính thức. Khi Go API phục vụ qua cổng 18081, `/health/ready` báo sẵn sàng, `/api/search` trả HTTP 404 và `/api/levels` báo 0 mục ở cả sáu cấp độ. Vì vậy giao diện danh sách kết quả Từ điển có dữ liệu thật và các luồng cần nội dung cấp độ chưa được xác minh.
- **GAP · Day Journey.** Hai lỗi base đã tái hiện là hiển thị 0 XP khi đọc tiến độ thất bại và gợi ý ôn 5 thẻ khi bộ chỉ có 2 thẻ, 0 thẻ đến hạn. Các test tương ứng là `test_adversarial_failedProgressReadMustNotDisplayDayJourneyZeros` và `test_adversarial_userWithZeroDueTwoCardDeckNeverShowsFabricatedFiveCardCount`. Đây là phần nội bộ Today ngoài phạm vi lane.
- iPhone 17 dùng chung đã bị một tiến trình XCUITest khác điều khiển trong lúc chụp. Ảnh bị lẫn được loại khỏi bộ bàn giao. Xác minh tiếp theo dùng một iPhone 17 Simulator riêng với cùng runtime 27.2.
- Build và build-for-testing thành công. `plutil -lint` qua sau khi thêm test vào target. Diff production 15 tệp, 88 dòng thêm và 27 dòng xóa.
- Đã xem tám ảnh sáng/tối trong [shots-glass](shots-glass/), giao diện tiếng Việt, cỡ chữ hệ thống `Large` mặc định. Tab bar đủ năm mục, các biểu tượng ở thanh Từ điển đọc được ở cả hai giao diện. Đã quan sát Khám phá thu tab bar về một biểu tượng khi vuốt lên và mở lại khi vuốt xuống. Thẻ dùng bộ mẫu DEBUG trên simulator; chúng nằm trên thanh tab. Hôm nay dùng cờ DEBUG `-disableAds` khi chụp lại Dark để quan sát trọn CTA.
- GREEN cho test `MainTabbarControllerTests.testBehaviorFollowsSelectedTab`. Target XCTest đầy đủ có 1.632 đạt, 14 bỏ qua, 2 lỗi Day Journey đã tái hiện trên base.
- Đã bật Increase Contrast trong cài đặt hệ thống và xem [Hôm nay](shots-glass/today-increased-contrast.png) và [Từ điển](shots-glass/dictionary-increased-contrast.png) ở Dark Mode. Nhãn tab, nút điều hướng và CTA hiện rõ.
- XCUITest 4/4 đạt trên Simulator riêng. Đã mở và đóng Quét chữ, mở Loto từ Khám phá, soạn thẻ với thanh điều khiển trên bàn phím, và mở trình chọn cách tạo bộ từ nút + rồi quay về thư viện sau khi kiểm tra trình tạo tự động.
- Kết quả `.xcresult` của lần chạy cuối có 1.636 đạt, 2 lỗi base và 14 bỏ qua. Phạm vi gồm toàn bộ target `FlashcardAppTests` và bốn XCUITest nêu trên. Chưa có lần chạy xanh của toàn bộ suite vì hai lỗi base và dữ liệu backend local còn thiếu.
- `xccov` ghi nhận 22/22 dòng thực thi của riêng `MainTabbarController.swift`.
- Reduce Transparency đã được bật trong simulator riêng bằng lệnh chẩn đoán tạm ngoài repo sau khi thao tác với công tắc Settings không lưu trạng thái. Đọc lại bằng `UIAccessibilityIsReduceTransparencyEnabled()` xác nhận thiết lập đã bật. Đã xem [Hôm nay](shots-glass/today-reduced-transparency.png) và [Từ điển](shots-glass/dictionary-reduced-transparency.png) ở Dark Mode. Nền thanh tab đậm hơn, nhãn, biểu tượng và CTA vẫn đọc được. Đã trả simulator về cấu hình mặc định.
- Cách tính `GLASS_DONE` gồm bảy mục kỹ thuật, một cổng full suite xanh và một cổng commit/push. Cổng full suite còn GAP.
