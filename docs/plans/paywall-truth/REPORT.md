# PAYWALL-TRUTH

Ngày 08/12/2026 · nhánh `paywall-truth`

## Quyết định

Gỡ Streak Freeze và Thống kê học tập nâng cao (gồm dự báo trí nhớ) theo mục #2 của audit `/tmp/COUNCIL20_CLAUDE.md`. Mốc tối đa một ngày công khó đáp ứng cho cả hai quyền lợi. Today đọc chuỗi học từ API tài khoản. Cơ chế giữ chuỗi mỗi tháng cần ghi nhận nhất quán giữa các thiết bị, kể cả khi ứng dụng chạy lại hoặc được gỡ cài đặt. Lịch FSRS cục bộ có ngày đến hạn từng thẻ trong `RReviewState`. Để biến dữ liệu đó thành quyền lợi Pro cần thêm màn dự báo, kiểm tra quyền và giải thích phạm vi dữ liệu trên máy.

## Thay đổi

- [PaywallPresenter.swift](../../../FlashcardApp/Modules/Paywall/PaywallPresenter.swift) hiển thị ba quyền lợi có cơ chế Pro hiện hành. Danh sách gồm bài học J4–J1, bỏ giới hạn lượt tra bằng ảnh/giọng nói/viết tay và ẩn quảng cáo banner.
- Thu hẹp mô tả bài học về lộ trình J4–J1. Audit cũng ghi nhận lời hứa về tình huống đời sống và công sở nâng cao chưa có cơ chế mở khóa tương ứng. Màn Thẻ đã có lối vào thẻ hay sai ngoài paywall.
- [Localizable.xcstrings](../../../FlashcardApp/Resources/Localizable.xcstrings) cập nhật đủ vi/en/ja cho tiêu đề và mô tả bài học, đồng thời xóa bốn khóa của hai quyền lợi đã gỡ.
- [PaywallPresenterTests.swift](../../../FlashcardAppTests/PaywallPresenterTests.swift) kiểm tra danh sách quyền lợi và mô tả bài học trong trạng thái mà view nhận khi mở paywall. Thay đổi dùng các file đã thuộc target ứng dụng và XCTest.

## Kiểm chứng

- `sh scripts/tests/environment-validation.sh` chạy và đạt 26 ca.
- XcodeBuildMCP CLI, scheme `FlashcardApp-Local`, iPhone 18 Pro, iOS 27.2, ID `73D57382-1E38-49AC-B05E-99DF952FEE53`, `CODE_SIGNING_ALLOWED=NO`. Dùng cùng một simulator cho mọi lượt.
- RED trước khi sửa presenter và catalog. `simulator test` với `-only-testing:FlashcardAppTests/PaywallPresenterTests/test_paywallAdvertisesOnlyAvailableProBenefits` chạy đúng một test và thất bại ở hai kỳ vọng. Presenter trả năm quyền lợi và mô tả tình huống nâng cao.
- GREEN sau khi sửa. `simulator test` với `-parallel-testing-enabled NO` chạy năm bộ XCTest `PaywallPresenterTests`, `LocalizationTests`, `ProUsageGateTests`, `ProEntitlementServiceTests` và `AdsServiceTests`. Kết quả 44 đạt, 0 lỗi, 1 bỏ qua. Ca `test_keychainEntitlementStoreSavesLoadsAndClears` tự bỏ qua vì Keychain trả `-34018` trên bản không ký. Test hồi quy mới đạt. Không đo coverage vì thay đổi chỉ áp dụng cho nội dung hiển thị.
- `simulator build-and-run` build, cài và mở thành công app `com.ds.FlashcardApp.dev`. Đối chiếu trực tiếp `Localizable.strings` trong app đã build. Cả vi/en/ja đều có đủ sáu chuỗi của ba quyền lợi hiện hành và đã bỏ sáu khóa cũ.
- Kiểm tra giao diện tiếng Việt ở chế độ sáng và cỡ chữ mặc định. Mở Cài đặt → Nâng cấp Kiokoto Pro bằng UI automation. Ảnh chụp từ app hiển thị đủ ba quyền lợi, mô tả J4–J1 mới và trạng thái «Kiokoto Pro sắp ra mắt». Nút Đóng đưa về Cài đặt. Ảnh lưu tại `/tmp/flashcard-paywall-truth-vi.jpg`.
- Log CLI cục bộ tại `/tmp/flashcard-paywall-truth-red.log`, `/tmp/flashcard-paywall-truth-green.log` và `/tmp/flashcard-paywall-truth-build.log`. Mỗi log test trỏ tới bundle `.xcresult` tương ứng.

## Phạm vi kiểm chứng phát hành

**NOT VERIFIED** cho Keychain trên bản ký và mua/khôi phục thuê bao thật với sản phẩm phân phối. Trạng thái StoreKit quan sát được trên bundle Local là «Kiokoto Pro sắp ra mắt». Kết quả của lane xác nhận nội dung paywall và build simulator.
