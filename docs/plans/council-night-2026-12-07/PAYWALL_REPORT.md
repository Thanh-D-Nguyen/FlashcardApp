# Lane PAYWALL — Kiokoto Pro (StoreKit 2) + Paywall + Gating

**Ngày:** 2026-12-07 · **Nhánh:** `council-paywall-2026-12-07` · **Mô hình:** Phương án A (Hội đồng)

## 1. Đã làm gì

### 1.1 StoreKit 2 Service & Entitlement an toàn
- [ProEntitlementService.swift](../../../FlashcardApp/Services/ProEntitlementService.swift):
  - Product IDs cố định: `com.ds.FlashcardApp.pro.monthly` và `com.ds.FlashcardApp.pro.yearly`.
  - Hỗ trợ `loadProducts()`, `purchase(productID:)`, `restorePurchases()` (`AppStore.sync()` + đọc `Transaction.currentEntitlements`), `refreshEntitlements()`, và listener `Transaction.updates` khởi chạy ở [AppDelegate.swift](../../../FlashcardApp/AppDelegate.swift) (bỏ qua khi chạy `XCTest`).
  - Xác minh chữ ký StoreKit (`VerificationResult`), tự gọi `transaction.finish()` cho giao dịch hợp lệ; xử lý đầy đủ `.userCancelled`, `.pending` (Ask to Buy), `.verificationFailed`, lỗi mạng/store, và trường hợp sản phẩm chưa tạo trên App Store Connect (trả mảng rỗng, không crash).
  - Lưu snapshot `ProEntitlement` an toàn trong **Keychain** (`KeychainProEntitlementStore`, `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, tự kiểm tra `expirationDate` để không giữ Pro khi đã hết hạn).
  - **Không hardcode giá:** toàn bộ giá hiển thị (`displayPrice`), chu kỳ thanh toán và ưu đãi dùng thử (`introductoryOffer`) lấy trực tiếp từ StoreKit 2 `Product`.
  - Tách giao diện `ProStoreClientProtocol` + `ProEntitlementStoring` để unit test mock sạch ở tầng service.

### 1.2 Gating & Đếm lượt theo ngày local
- [ProUsageGate.swift](../../../FlashcardApp/Services/ProUsageGate.swift):
  - `ProDailyUsageCounter`: đếm chung lượt **scan / voice / handwriting** theo ngày lịch local (`Calendar.autoupdatingCurrent`, khóa `yyyy-MM-dd`), giới hạn miễn phí **5 lượt/ngày**, tự reset sang ngày mới; Pro không giới hạn và không trừ bộ đếm.
  - `ProFeatureGate`:
    - `canReviewFlashcards == true` và `canSearchDictionary == true` luôn bật (bất biến: **ôn tập FSRS và tra từ điển cơ bản miễn phí mãi mãi**).
    - `requiresPro(lessonLevelCode:)`: `J5` miễn phí mãi mãi; `J4`, `J3`, `J2`, `J1`, `J1+` yêu cầu Pro; mã lạ mặc định không khóa.
    - `shouldShowAds == !isPro`.

### 1.3 Màn Paywall VIPER (UIKit)
- [PaywallInteractor.swift](../../../FlashcardApp/Interactors/PaywallInteractor.swift)
- [PaywallPresenter.swift](../../../FlashcardApp/Modules/Paywall/PaywallPresenter.swift)
- [PaywallViewController.swift](../../../FlashcardApp/Modules/Paywall/PaywallViewController.swift)
- [PaywallWireframe.swift](../../../FlashcardApp/Modules/Paywall/PaywallWireframe.swift)
- Thiết kế theo `DesignSystem` (UIKit, không SwiftUI, không thêm dependency):
  - Nút đóng `xmark` rõ ràng trên thanh điều hướng (`paywall_close`), không dark pattern.
  - Hiển thị 5 lợi ích Pro (vi/en/ja) + dòng cam kết ôn tập FSRS & tra từ điển cơ bản miễn phí mãi mãi.
  - Khi StoreKit trả về sản phẩm: gói năm nổi bật và được chọn mặc định (chỉ hiện `%` tiết kiệm tính từ giá thật của StoreKit nếu có đủ cả 2 gói).
  - Khi sản phẩm chưa có trên ASC (`products.isEmpty`): hiển thị trạng thái **"Kiokoto Pro sắp ra mắt"** lịch sự, không giá giả, không crash, vẫn có nút kiểm tra lại và **Khôi phục giao dịch mua**.
  - Khi đã là Pro: hiển thị trạng thái đang kích hoạt + nút **Quản lý gói đăng ký** (`AppStore.showManageSubscriptions`).
  - Có rõ đoạn thông báo tự gia hạn + hủy bất cứ lúc nào trong Cài đặt App Store, nút **Restore Purchases**, link **Terms of Use** (`https://kiokoto.com/<lang>/terms`) và **Privacy Policy** (`https://kiokoto.com/<lang>/privacy`) mở qua `SFSafariViewController` đúng URL hiện có của app.
  - Hỗ trợ Dynamic Type, Reduce Motion (`UIAccessibility.isReduceMotionEnabled`), VoiceOver labels/traits/announcements.

### 1.4 Điểm nối tối thiểu vào app hiện tại
- **Settings** ([SettingPresenter.swift](../../../FlashcardApp/Modules/Setting/SettingPresenter.swift), [SettingWireframe.swift](../../../FlashcardApp/Modules/Setting/SettingWireframe.swift)): thêm mục **Kiokoto Pro** (`id: "kiokoto_pro"`) trong section đầu (dưới tài khoản), cập nhật trạng thái `Upgrade` / `Active` theo `ProEntitlementService.stateDidChange`, chạm mở Paywall.
- **Ads** ([AdsService.swift](../../../FlashcardApp/Services/AdsService.swift)): khi `isPro == true`, `canLoadAds` và `privacyOptionsRequired` trả `false`, bỏ qua `prepare(from:)`, lắng nghe `ProEntitlementService.stateDidChange` để phát `AdsService.stateDidChange` giúp mọi `AdsBannerView` hiện có tự ẩn và thu chiều cao về `0` ngay lập tức (không cần đụng `TodayViewController` hay `HomeViewController`).
- **Scan / Voice / Handwriting** ([DictionaryPresenter.swift](../../../FlashcardApp/Modules/Dictionary/DictionaryPresenter.swift), [DictionaryWireframe.swift](../../../FlashcardApp/Modules/Dictionary/DictionaryWireframe.swift), [DictionaryScanPresenter.swift](../../../FlashcardApp/Modules/DictionaryScan/DictionaryScanPresenter.swift), [DictionaryScanWireframe.swift](../../../FlashcardApp/Modules/DictionaryScan/DictionaryScanWireframe.swift)): đếm 5 lượt miễn phí/ngày dùng chung; lượt thứ 6 mở Paywall kèm banner ngữ cảnh.
- **Bài học J4+** ([LessonListPresenter.swift](../../../FlashcardApp/Modules/LessonList/LessonListPresenter.swift), [LessonListViewController.swift](../../../FlashcardApp/Modules/LessonList/LessonListViewController.swift), [LessonListWireframe.swift](../../../FlashcardApp/Modules/LessonList/LessonListWireframe.swift)): xác định cấp độ từ dữ liệu thật `levelCode` (`BJTLessonAPI.levelCodes`); `J5` mở bình thường, `J4`→`J1` hiển thị biểu tượng khóa và mở Paywall khi chạm nếu chưa Pro, tự mở khóa ngay khi lên Pro.
- **Bản địa hóa** ([Localizable.xcstrings](../../../FlashcardApp/Resources/Localizable.xcstrings)): bổ sung 52 chuỗi mới đầy đủ `en` / `vi` / `ja`.
- **Target membership** ([project.pbxproj](../../../FlashcardApp.xcodeproj/project.pbxproj)): thêm 6 file app vào target `FlashcardApp` và 3 file test vào target `FlashcardAppTests`, đã chạy `plutil -lint` OK.

## 2. Cấu hình cần tạo trên App Store Connect (Owner thực hiện)

Tạo **1 Subscription Group** (ví dụ: `Kiokoto Pro`) trên App Store Connect với đúng 2 Auto-Renewable Subscription Product IDs:

| Product ID | Chu kỳ | Giá đề xuất VN | Dùng thử (Intro Offer) | Ghi chú |
|---|---|---|---|---|
| `com.ds.FlashcardApp.pro.monthly` | 1 tháng | **79.000 ₫ / tháng** | Không bắt buộc (hoặc 7 ngày) | Gói phụ |
| `com.ds.FlashcardApp.pro.yearly` | 1 năm | **499.000 ₫ / năm** | **Free trial 7 ngày** | Gói đẩy chính (được highlight mặc định trên Paywall) |

App không hardcode bất kỳ mức giá hay số ngày trial nào — ngay khi 2 sản phẩm trên được tạo và khả dụng trong Sandbox/ASC, Paywall sẽ tự hiển thị đúng `displayPrice` và badge dùng thử theo cấu hình trên ASC.

## 3. Kết quả build & test thật (Simulator)

- **Lệnh đã chạy:**
  ```bash
  xcodebuild test \
    -project FlashcardApp.xcodeproj \
    -scheme FlashcardApp-Local \
    -destination 'id=B62FF190-C72B-45A1-B608-A2D6F7ED5D3E' \
    -only-testing:FlashcardAppTests/ProEntitlementServiceTests \
    -only-testing:FlashcardAppTests/ProUsageGateTests \
    -only-testing:FlashcardAppTests/PaywallPresenterTests \
    -only-testing:FlashcardAppTests/LocalizationTests \
    -only-testing:FlashcardAppTests/AdsServiceTests \
    -only-testing:FlashcardAppTests/SettingPresenterTests \
    -only-testing:FlashcardAppTests/DictionaryPresenterTests \
    -only-testing:FlashcardAppTests/DictionaryScanPresenterTests \
    -only-testing:FlashcardAppTests/LessonListPresenterTests
  ```
- **Thiết bị Simulator:** `iPhone 17e` (`B62FF190-C72B-45A1-B608-A2D6F7ED5D3E`)
- **Kết quả:** `** TEST SUCCEEDED **` — **128/128 test case PASS, 0 FAIL, 0 compiler warning** trên các file mới/đã sửa:
  - `ProEntitlementServiceTests`: 11/11 passed (load products, empty ASC, purchase success/cancel/pending/unverified, restore active/empty, `Transaction.updates` grant & revoke, Keychain round-trip & expiry).
  - `ProUsageGateTests`: 7/7 passed (5 lượt/ngày dùng chung scan/voice/handwriting, chặn lượt 6, reset qua nửa đêm local, Pro không giới hạn, J5 free vs J4–J1+ Pro, FSRS & tra từ điển luôn mở, `AdsService` + `AdsBannerView` ẩn và thu chiều cao về 0 khi Pro).
  - `PaywallPresenterTests`: 11/11 passed (yearly mặc định + tính `%` tiết kiệm thật từ giá StoreKit, trạng thái coming soon không giá giả, retry khi lỗi, purchase/restore flows, active Pro, context banners, Settings row, Dictionary 6th turn, ScanAnother, LessonList J5 vs J4, và render/accessibility check trên `PaywallViewController`).
  - `LocalizationTests`: 12/12 passed (kiểm tra đủ khóa en/vi/ja, placeholder, tiếng Nhật có kana/kanji, tiếng Việt giữ dấu).
  - Các suite hồi quy liên quan: `AdsServiceTests` (3/3), `SettingPresenterTests` (46/46), `DictionaryPresenterTests` (21/21), `DictionaryScanPresenterTests` (8/8), `LessonListPresenterTests` (9/9).

## 4. GAP / NOT_VERIFIED (trung thực)

- **StoreKit 2 Sandbox & ASC thật — NOT VERIFIED:** Chưa có 2 sản phẩm trên App Store Connect nên chưa thể thực hiện giao dịch Sandbox thật hoặc kiểm thử `AppStore.sync()` / `AppStore.showManageSubscriptions` với Apple server. Hiện tại mới verify bằng mock `ProStoreClientProtocol` ở tầng service và kiểm tra nhánh trả rỗng (`comingSoon`).
- **Xác minh phía server (App Store Server API / Notifications V2) & đồng bộ Pro với website — GAP:** Quyền Pro hiện xác minh cục bộ qua StoreKit 2 JWS + lưu cache Keychain trên thiết bị iOS; chưa có endpoint backend Go để đồng bộ entitlement giữa iOS và website (cần triển khai ở đợt backend riêng theo khuyến nghị hội đồng).
- **Gating LifeLesson / Scenario nâng cao — GAP:** DTO hiện tại (`LifeLesson`, `BJTScenarioSummaryDTO`) không có trường cấp độ hay cờ free/advanced từ backend nên không tự bịa heuristic phía iOS; giữ mở toàn bộ cho đến khi backend gắn nhãn thật.
- **Thống kê nâng cao & Streak Freeze — GAP:** Đã niêm yết quyền lợi trên Paywall theo Phương án A, nhưng bản thân màn thống kê nâng cao và cơ chế streak freeze thuộc backlog/lane khác, chưa nằm trong phạm vi lane này.
- **Kiểm tra thủ công trên thiết bị thật / ảnh chụp ma trận Dynamic Type & VoiceOver — NOT VERIFIED:** Đã kiểm tra cấu trúc view/accessibility bằng unit test trên Simulator; chưa kiểm tra thủ công bằng VoiceOver trên máy thật hay giao dịch Sandbox với Apple ID thật.
