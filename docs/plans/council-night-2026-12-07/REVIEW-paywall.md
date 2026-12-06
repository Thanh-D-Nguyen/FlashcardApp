# Review độc lập (Lượt 2) — Lane PAYWALL (`council-paywall-2026-12-07`)

- **Ngày review:** 2026-12-07
- **Nhánh được kiểm:** `council-paywall-2026-12-07` (`4ac2165`) so với `main` (`dd2c1c9`)
- **Tài liệu đối chiếu:** `/tmp/prompt_flashcard_p69.txt`, [PAYWALL_REPORT.md](PAYWALL_REPORT.md), [COUNCIL-CLAUDE.md](../COUNCIL-CLAUDE.md), [AGENTS.md](../../../AGENTS.md)
- **VERDICT:** **DAT** (`P0: 0`, `P1: 3`)

---

## 1. Tóm tắt kết luận

Nhánh `council-paywall-2026-12-07` đáp ứng đầy đủ và trung thực các yêu cầu trong brief gốc (`/tmp/prompt_flashcard_p69.txt`) cũng như các quy tắc kiến trúc của dự án:
- Tích hợp StoreKit 2 sạch qua `ProEntitlementService`, lưu cache quyền lợi trong Keychain có kiểm tra hạn sử dụng (`isActive(at:)`), lắng nghe `Transaction.updates` khi khởi chạy app (tự bỏ qua khi chạy `XCTest`), không hardcode bất kỳ mức giá hay số ngày dùng thử nào.
- Tuyệt đối không khóa ôn tập FSRS hay tra từ điển cơ bản.
- Màn Paywall theo đúng VIPER + UIKit (`DesignSystem`), giữ nguyên 5 tab, không dùng SwiftUI trong app target, không thêm dependency ngoài, có nút đóng rõ ràng, có `Restore Purchases`, liên kết Điều khoản / Quyền riêng tư đúng URL hiện hành của app, thông báo tự gia hạn + hủy bất kỳ lúc nào rõ ràng, không dark pattern.
- Đầy đủ bản địa hóa `vi` / `en` / `ja` cho toàn bộ chuỗi hiển thị mới và đã sửa.
- Chạy kiểm chứng độc lập trên Simulator `iPhone 17e`: **197/197 test PASS**, **0 compiler warning** trên toàn bộ 23 file trong diff.

---

## 2. Xác minh chi tiết theo từng tiêu chí bắt buộc

### 2.1 Không khóa ôn tập FSRS / tra từ điển cơ bản — **ĐẠT**
- **Bằng chứng mã nguồn:**
  - `ProFeatureGate.canReviewFlashcards == true` và `ProFeatureGate.canSearchDictionary == true` là bất biến cứng tại [ProUsageGate.swift](../../../FlashcardApp/Services/ProUsageGate.swift#L134-L139).
  - Kiểm tra toàn bộ tham chiếu `ProFeatureGate`, `ProEntitlementService`, `PaywallWireframe` trên `FlashcardApp/`: **0 tham chiếu** trong `Card`, `CardReview`, `StudyCard`, `FSRS`, `RemoteDeck`, `DictionaryEntry`, `DictionarySaved`, `KanjiBrowse`, cũng như đường tìm kiếm chữ `DictionaryPresenter.search` / `beginSearch` / `queryChanged`.
  - Màn Paywall hiển thị cam kết rõ ràng ở cả hero lẫn trạng thái `comingSoon` ([PaywallViewController.swift](../../../FlashcardApp/Modules/Paywall/PaywallViewController.swift#L153), [PaywallViewController.swift](../../../FlashcardApp/Modules/Paywall/PaywallViewController.swift#L434)).
- **Bằng chứng test chạy thật:** `ProUsageGateTests/test_fsrsReviewAndBasicDictionarySearchAreNeverLocked`, `CardReviewPresenterTests` (34/34), `ReviewSchedulerTests` (16/16), `DictionaryPresenterTests` (21/21) đều PASS.

### 2.2 Không giá giả / Xử lý khi chưa có sản phẩm trên ASC — **ĐẠT**
- **Bằng chứng mã nguồn:**
  - Product IDs đúng chuẩn brief: `com.ds.FlashcardApp.pro.monthly` và `com.ds.FlashcardApp.pro.yearly` ([ProEntitlementService.swift](../../../FlashcardApp/Services/ProEntitlementService.swift#L8-L15)), khớp `PRODUCT_BUNDLE_IDENTIFIER = com.ds.FlashcardApp` trong `ReleaseConfig.xcconfig`.
  - `displayPrice`, `price`, `subscriptionPeriod`, `introductoryOffer` (kèm kiểm tra `await subscription.isEligibleForIntroOffer`) lấy trực tiếp từ StoreKit 2 `Product` ([ProEntitlementService.swift](../../../FlashcardApp/Services/ProEntitlementService.swift#L194-L202), [ProEntitlementService.swift](../../../FlashcardApp/Services/ProEntitlementService.swift#L326-L344)).
  - Phần trăm tiết kiệm của gói năm chỉ được tính từ `Decimal` thật của StoreKit khi có đủ cả 2 gói và mức chênh ≥ 5% ([PaywallPresenter.swift](../../../FlashcardApp/Modules/Paywall/PaywallPresenter.swift#L329-L340)).
  - Khi StoreKit trả mảng rỗng (`products.isEmpty` do chưa tạo trên ASC hoặc đang chạy bundle `.dev` chưa gắn `.storekit`), `PaywallPresenter` chuyển sang `.comingSoon` (*"Kiokoto Pro sắp ra mắt"*), ẩn CTA mua (`primaryButtonTitle = nil`), không sinh giá giả, không crash ([PaywallPresenter.swift](../../../FlashcardApp/Modules/Paywall/PaywallPresenter.swift#L276-L278), [PaywallViewController.swift](../../../FlashcardApp/Modules/Paywall/PaywallViewController.swift#L429-L440)).

### 2.3 Restore Purchases & Quản lý thuê bao có mặt — **ĐẠT**
- **Bằng chứng mã nguồn:**
  - Tầng service: `restorePurchases()` gọi `AppStore.sync()` rồi đọc lại `Transaction.currentEntitlements` (chỉ nhận giao dịch `.verified`, `revocationDate == nil`, chưa hết hạn), lưu vào Keychain và phát thông báo cập nhật ([ProEntitlementService.swift](../../../FlashcardApp/Services/ProEntitlementService.swift#L246-L293), [ProEntitlementService.swift](../../../FlashcardApp/Services/ProEntitlementService.swift#L462-L466)).
  - Tầng UI: nút `Restore Purchases` (`accessibilityIdentifier = "paywall_restore"`) luôn hiển thị ở footer (`showRestoreButton: true`) kể cả khi `.comingSoon`, khóa chống bấm đúp khi `isBusy`, và thông báo kết quả rõ ràng cho cả 2 nhánh có/không có thuê bao ([PaywallPresenter.swift](../../../FlashcardApp/Modules/Paywall/PaywallPresenter.swift#L175-L200), [PaywallViewController.swift](../../../FlashcardApp/Modules/Paywall/PaywallViewController.swift#L226-L231)).
  - Khi đã là Pro: hiện nút `Manage Subscription` (`paywall_manage`) gọi `AppStore.showManageSubscriptions(in:)` (có fallback URL `https://apps.apple.com/account/subscriptions`) ([PaywallWireframe.swift](../../../FlashcardApp/Modules/Paywall/PaywallWireframe.swift#L36-L53)).
  - Link `Terms of Use` và `Privacy Policy` mở `https://kiokoto.com/<lang>/terms` và `.../privacy` bằng `SFSafariViewController`, đồng nhất với `SettingWireframe` ([PaywallWireframe.swift](../../../FlashcardApp/Modules/Paywall/PaywallWireframe.swift#L55-L62)).

### 2.4 Gating Scan / Voice / Handwriting, Bài học J4+, Settings & Quảng cáo — **ĐẠT** (có lưu ý P1)
- **Bộ đếm 5 lượt/ngày local:** `ProDailyUsageCounter` lưu theo khóa ngày `yyyy-MM-dd` trên `Calendar.autoupdatingCurrent`, giới hạn miễn phí 5 lượt dùng chung cho `.scan`, `.voice`, `.handwriting`, tự reset khi sang ngày local mới, không tăng quá `dailyLimit` khi bị từ chối; tài khoản Pro trả `true` không giới hạn và không tiêu hao bộ đếm ([ProUsageGate.swift](../../../FlashcardApp/Services/ProUsageGate.swift#L11-L92), [ProUsageGate.swift](../../../FlashcardApp/Services/ProUsageGate.swift#L159-L165)).
- **Điểm chặn Scan / Voice / Handwriting:** chặn lượt thứ 6 tại [DictionaryPresenter.swift](../../../FlashcardApp/Modules/Dictionary/DictionaryPresenter.swift#L216-L236) và nút quét tiếp `scanAnother()` sau khi đã nhận diện tại [DictionaryScanPresenter.swift](../../../FlashcardApp/Modules/DictionaryScan/DictionaryScanPresenter.swift#L98-L107), mở Paywall kèm banner ngữ cảnh `.dailyToolLimit`. *(Xem P1-1 bên dưới về thời điểm trừ lượt khi mở modal).*
- **Điểm chặn bài J4+:** `LessonListPresenter` dùng `levelCode` thật từ API; `J5` luôn mở miễn phí, `J4`/`J3`/`J2`/`J1`/`J1+` hiển thị `lock.fill` + nhãn VoiceOver *"Requires Kiokoto Pro"* và mở Paywall khi chạm nếu chưa Pro, tự cập nhật ngay khi nhận `ProEntitlementService.stateDidChange` ([LessonListPresenter.swift](../../../FlashcardApp/Modules/LessonList/LessonListPresenter.swift#L60-L97), [LessonListViewController.swift](../../../FlashcardApp/Modules/LessonList/LessonListViewController.swift#L92-L111)).
- **Settings & Ads:** Mục `kiokoto_pro` trong section đầu của Settings cập nhật `Upgrade` / `Active` theo `ProEntitlementService.stateDidChange` ([SettingPresenter.swift](../../../FlashcardApp/Modules/Setting/SettingPresenter.swift#L599-L615)). `AdsService` tắt `canLoadAds` + `privacyOptionsRequired` khi `isPro` và phát `AdsService.stateDidChange` để `AdsBannerView` thu chiều cao về `0` ngay lập tức ([AdsService.swift](../../../FlashcardApp/Services/AdsService.swift#L28-L52)).

### 2.5 Bản địa hóa `vi` / `en` / `ja` & Accessibility — **ĐẠT**
- Đối chiếu bằng script kiểm tra tự động toàn bộ **102 khóa `NSLocalizedString`** trong các file mới/đã sửa với [Localizable.xcstrings](../../../FlashcardApp/Resources/Localizable.xcstrings): **0 khóa thiếu**, **0 bản dịch rỗng** ở cả `en`, `vi`, `ja`; toàn bộ định dạng `%@`, `%lld`, `%%` khớp chính xác; tiếng Việt đầy đủ dấu, tiếng Nhật tự nhiên.
- Tôn trọng `UIAccessibility.isReduceMotionEnabled`, Dynamic Type (`UITraitPreferredContentSizeCategory` chuyển hàng link pháp lý sang dọc ở cỡ chữ Accessibility), và VoiceOver (`accessibilityLabel`, traits `.header`/`.selected`, `UIAccessibility.post(notification: .announcement, ...)`).

### 2.6 Phạm vi diff & Tính toàn vẹn project — **ĐẠT**
- `git diff --stat main...HEAD`: đúng 23 file (`+4451 / -41`), chỉ gồm module Paywall/Pro mới, điểm nối tối thiểu (`AppDelegate`, `AdsService`, `Setting*`, `Dictionary*`, `DictionaryScan*`, `LessonList*`), `Localizable.xcstrings`, `project.pbxproj`, 3 file test mới và `PAYWALL_REPORT.md`. Không đụng sang file của các lane song song (`Today`, `Onboarding`, `Loto`).
- `plutil -lint FlashcardApp.xcodeproj/project.pbxproj`: `OK`.

---

## 3. Phát hiện P0 / P1

### P0 (Chặn merge / vi phạm yêu cầu cốt lõi)
- **Không có (0 P0).**

### P1 (Không chặn merge lane này, cần lưu ý ở vòng tích hợp / trước khi nộp App Store)

1. **[P1-1] Trừ lượt miễn phí ngay khi mở modal (`showScanner` / `showVoice` / `showHandwriting`) thay vì khi nhận diện thành công**
   - **Vị trí:** [DictionaryPresenter.swift](../../../FlashcardApp/Modules/Dictionary/DictionaryPresenter.swift#L216-L236), [DictionaryScanPresenter.swift](../../../FlashcardApp/Modules/DictionaryScan/DictionaryScanPresenter.swift#L98-L107).
   - **Hiện trạng:** Để giữ phạm vi sửa tối thiểu theo brief (không sửa `DictionaryVoice*` và `DictionaryHandwriting*`), `proGate.consumeDailyToolUse(...)` đang được gọi ngay lúc bấm mở công cụ từ màn Từ điển. Nếu người dùng mở màn Scan/Voice/Handwriting rồi bấm Đóng ngay, hủy chọn ảnh, hoặc đang bị tắt quyền Camera/Micro (`.denied` / `.unavailable`), họ vẫn bị trừ 1 lượt trong tổng 5 lượt/ngày; ngược lại nếu mở `DictionaryVoice` một lần rồi bấm *"Listen again"* nhiều lần trong cùng phiên sheet thì chỉ tính 1 lượt.
   - **Đề xuất:** Ở đợt tích hợp tiếp theo (khi cho phép chạm nhẹ `DictionaryVoicePresenter` và `DictionaryHandwritingPresenter`), chỉ kiểm tra `remainingDailyToolUses != 0` tại `DictionaryPresenter`, và dời `consumeDailyToolUse` vào thời điểm nhận diện thành công (`.recognized`, `.result`, hoặc chọn chữ viết tay).

2. **[P1-2] Đồng bộ danh sách quyền lợi trên Paywall trước khi kích hoạt SKU thật trên App Store Connect (App Review Guideline 2.3.1 / 3.1.2(c))**
   - **Vị trí:** [PaywallPresenter.swift](../../../FlashcardApp/Modules/Paywall/PaywallPresenter.swift#L426-L441) & mục GAP trong [PAYWALL_REPORT.md](PAYWALL_REPORT.md#L88).
   - **Hiện trạng:** Brief yêu cầu liệt kê đầy đủ quyền lợi Phương án A của hội đồng nên Paywall đang hiển thị cả *"Advanced Study Statistics (memory forecasts...)"* và *"Streak Freeze"*, và báo cáo đã ghi trung thực đây là GAP thuộc lane khác. Khi chưa tạo SKU trên ASC, Paywall hiển thị `.comingSoon` nên hoàn toàn an toàn. Tuy nhiên, nếu tạo 2 SKU thật trên ASC và gửi App Review trong khi binary chưa có tính năng *Streak Freeze* và *dự báo trí nhớ*, App Review có thể từ chối vì mô tả gói thuê bao chứa tính năng chưa hoạt động.
   - **Đề xuất:** Trước khi bật bán SKU thật trên ASC để nộp duyệt, hoàn tất 2 tính năng này hoặc tạm ẩn 2 dòng lợi ích đó cho tới khi code của chúng lên `main`.

3. **[P1-3] Kiểm tra lối vào `LessonReader` trực tiếp từ màn `Today` sau khi merge các nhánh hội đồng**
   - **Vị trí:** [TodayPresenter.swift](../../../FlashcardApp/Modules/Today/TodayPresenter.swift#L566-L573), [TodayPresenter.swift](../../../FlashcardApp/Modules/Today/TodayPresenter.swift#L727-L728).
   - **Hiện trạng:** Lane Paywall đã khóa đúng `J4`–`J1+` tại `LessonListPresenter` và tuân thủ nghiêm quy tắc không sửa `Modules/Today` (thuộc lane `council-today-focus-2026-12-07`). Trên nền `main` hiện tại, `TodayPresenter` vẫn có hàm đẩy thẳng `LessonReaderWireframe(slug:title:)` không qua `LessonList`.
   - **Đề xuất:** Sau khi merge `council-today-focus-2026-12-07` và `council-paywall-2026-12-07`, rà lại xem `Today` còn mở trực tiếp bài học cấp `J4+` không; nếu còn thì gắn thêm `ProFeatureGate` tại điểm mở hoặc trong `LessonReader`.

---

## 4. Bằng chứng chạy kiểm thử độc lập

- **Môi trường:** Simulator `iPhone 17e` (`B62FF190-C72B-45A1-B608-A2D6F7ED5D3E`), scheme `FlashcardApp-Local`, DerivedData độc lập.
- **Lệnh thực thi:**
  ```bash
  xcodebuild test \
    -project FlashcardApp.xcodeproj \
    -scheme FlashcardApp-Local \
    -destination 'platform=iOS Simulator,id=B62FF190-C72B-45A1-B608-A2D6F7ED5D3E' \
    -derivedDataPath /tmp/dd-paywall-review \
    -parallel-testing-enabled NO \
    -only-testing:FlashcardAppTests/ProEntitlementServiceTests \
    -only-testing:FlashcardAppTests/ProUsageGateTests \
    -only-testing:FlashcardAppTests/PaywallPresenterTests \
    -only-testing:FlashcardAppTests/LocalizationTests \
    -only-testing:FlashcardAppTests/AdsServiceTests \
    -only-testing:FlashcardAppTests/SettingPresenterTests \
    -only-testing:FlashcardAppTests/DictionaryPresenterTests \
    -only-testing:FlashcardAppTests/DictionaryScanPresenterTests \
    -only-testing:FlashcardAppTests/DictionaryVoicePresenterTests \
    -only-testing:FlashcardAppTests/DictionaryHandwritingPresenterTests \
    -only-testing:FlashcardAppTests/LessonListPresenterTests \
    -only-testing:FlashcardAppTests/CardReviewPresenterTests \
    -only-testing:FlashcardAppTests/ReviewSchedulerTests
  ```
- **Kết quả thực tế (`** TEST SUCCEEDED **` — 197/197 PASS, 0 FAIL, 4.817s, 0 warning ở các file trong diff):**
  - `ProEntitlementServiceTests`: 11/11 passed
  - `ProUsageGateTests`: 7/7 passed
  - `PaywallPresenterTests`: 11/11 passed
  - `LocalizationTests`: 12/12 passed
  - `AdsServiceTests`: 3/3 passed
  - `SettingPresenterTests`: 46/46 passed
  - `DictionaryPresenterTests`: 21/21 passed
  - `DictionaryScanPresenterTests`: 8/8 passed
  - `DictionaryVoicePresenterTests`: 10/10 passed
  - `DictionaryHandwritingPresenterTests`: 9/9 passed
  - `LessonListPresenterTests`: 9/9 passed
  - `CardReviewPresenterTests`: 34/34 passed
  - `ReviewSchedulerTests`: 16/16 passed
