# Báo cáo Lane ONBOARD — Onboarding 4 bước (≤ 60 giây)

**Ngày:** 2026-12-07 · **Nhánh:** `council-onboarding-2026-12-07` · **Simulator kiểm chứng:** `Widget Lane iPhone 17` (`15D3AC28-C218-4739-829C-F45D9B114D85`, chế độ sáng, cỡ chữ mặc định, tiếng Việt `vi_VN`).

## 1. Đã làm gì

### Module VIPER mới (`FlashcardApp/Modules/Onboarding/`)
- `OnboardingEntities.swift`: định nghĩa value types cho 4 bước (`OnboardingStep`), mục tiêu học (`OnboardingGoal`: thi JLPT/BJT, sống & làm việc ở Nhật, du lịch Nhật Bản), trình độ (`OnboardingLevel`: N5–N1 + chưa biết), mục tiêu phút mỗi ngày (`OnboardingDailyMinutes`: 5/10/20 phút), giờ nhắc (`OnboardingDraft`, mặc định `19:00`), trạng thái quyền thông báo và đích bắt đầu học thật (`OnboardingStartDestination`).
- `OnboardingInteractor.swift`:
  - Cờ lần đầu (`hasCompletedOnboarding`) lưu local trong `UserDefaultsPreferences`; tự động **không hiện** với người dùng cũ đã có dữ liệu học (kiểm tra `RDesk`, `RReviewAttempt`, `RReviewState`, `RLessonProgress` trong Realm và `selectedOnboardingLevel` trong `UserDefaultsDayJourneyStore`).
  - Lưu lựa chọn (mục tiêu, trình độ, số phút/ngày, giờ nhắc) vào `UserDefaultsPreferences` và đồng bộ mức trình độ sang `UserDefaultsDayJourneyStore` + ngân sách phiên sang `UserDefaultsTodayPreferences` (`5 → 5`, `10/20 → 10` để không đụng `TodayBudget` của lane khác).
  - Xin quyền thông báo (`UNUserNotificationCenter.requestAuthorization`) **sau** khi người dùng chọn giờ và bấm Tiếp tục ở Bước 3, nối trực tiếp vào `DailyStudyReminder.shared.schedule(hour:soundEnabled:)`. Nếu người dùng từ chối vẫn lưu giờ nhắc đã chọn, tắt cờ bật thông báo và đi tiếp bình thường sang Bước 4.
  - Bước 4 không bịa deck: ưu tiên bộ thẻ thật có sẵn trên máy (`CardStudyWireframe`); nếu chưa có thì gọi `BJTLessonAPI` lấy bài học đầu tiên thật của cấp độ tương ứng (`J5`…`J1` → `LessonReaderWireframe`); nếu offline thì dẫn thẳng vào danh sách bài học thật của cấp độ đó (`LessonListWireframe`).
- `OnboardingPresenter.swift`: máy trạng thái 4 bước, cho phép quay lại và **Bỏ qua (Skip)** rõ ràng ở mọi bước; cả hoàn thành và bỏ qua đều ghi cờ hoàn thành để không hiện lại; bỏ qua không kích hoạt prompt xin quyền thông báo.
- `OnboardingViewController.swift`: thuần UIKit theo `DesignSystem` (nền giấy washi, serif `Design.TextRole.display`, `applyCardSurface`, `Design.Color.hero`), hỗ trợ Dynamic Type (tự chuyển hàng ngang sang dọc ở cỡ chữ Accessibility), Reduce Motion (`UIAccessibility.isReduceMotionEnabled`), và đầy đủ VoiceOver labels/traits/identifiers.
- `OnboardingWireframe.swift`: lắp ráp VIPER và bàn giao về `MainWireframe` (giữ nguyên 5 tab), tự động push màn học/bài đầu tiên thật lên navigation stack của tab Hôm nay.

### Điểm nối tối thiểu
- `StartUpInteractor.swift`, `StartUpPresenter.swift`, `StartUpWireframe.swift`: kiểm tra `shouldShowOnboarding()` sau khi mở Realm xong để định tuyến sang `OnboardingWireframe` (bỏ qua nếu có deep link đang chờ hoặc cờ debug không thuộc onboarding; thêm `-ResetOnboarding` chỉ trong `#if DEBUG` để kiểm chứng/chụp ảnh).
- `UserPreferences.swift`, `SettingInteractor.swift`, `SettingPresenter.swift`: bổ sung lưu trữ `hasCompletedOnboarding`, `studyGoal`, `studyLevel`, `dailyGoalMinutes` vào settings hiện có và hiển thị mục **Kế hoạch học** (có thể đổi lại bằng menu chọn native) trong Cài đặt khi đã có lựa chọn; giữ nguyên mọi test cũ của `SettingPresenterTests`.
- `Localizable.xcstrings`: thêm 51 khóa dịch đầy đủ `en` / `vi` / `ja`.
- `FlashcardApp.xcodeproj/project.pbxproj`: thêm 5 file nguồn của module `Onboarding` vào target `FlashcardApp` và `OnboardingTests.swift` vào target `FlashcardAppTests`.

## 2. Kết quả kiểm chứng (số liệu thật)

### Focused XCTest (trên `Widget Lane iPhone 17`, scheme `FlashcardApp-Local`, `CODE_SIGNING_ALLOWED=NO`)
Lệnh: `xcodebuild test -project "$PWD/FlashcardApp.xcodeproj" -scheme FlashcardApp-Local -destination "id=15D3AC28-C218-4739-829C-F45D9B114D85" -derivedDataPath /tmp/dd-onboard CODE_SIGNING_ALLOWED=NO -parallel-testing-enabled NO -only-testing:FlashcardAppTests/OnboardingTests -only-testing:FlashcardAppTests/StartUpPresenterTests -only-testing:FlashcardAppTests/SettingPresenterTests -only-testing:FlashcardAppTests/LocalizationTests -only-testing:FlashcardAppTests/TodayPreferencesTests`

| Test Suite | Executed | Failures | Thời gian |
|---|---:|---:|---:|
| `OnboardingTests` | 14 | 0 | 0.243s |
| `LocalizationTests` | 12 | 0 | 0.098s |
| `SettingPresenterTests` | 46 | 0 | 0.230s |
| `StartUpPresenterTests` | 8 | 0 | 0.515s |
| `TodayPreferencesTests` | 5 | 0 | 0.020s |
| **Tổng cộng** | **85** | **0** | **1.110s** |

### Kiểm chứng thực tế trên Simulator & ảnh chụp 4 bước
- `docs/plans/council-night-2026-12-07/shots/onboard-step1-goal.png` — Bước 1 (chọn mục tiêu, nút Bỏ qua rõ ràng, đã kiểm tra ảnh và phát hiện/sửa lỗi Auto Layout `topBar`/`scrollView` trước khi chụp lại).
- `docs/plans/council-night-2026-12-07/shots/onboard-step2-level.png` — Bước 2 (trình độ N5–N1 + Chưa biết, nút quay lại + Bỏ qua).
- `docs/plans/council-night-2026-12-07/shots/onboard-step3-schedule.png` — Bước 3 (5/10/20 phút + giờ nhắc mặc định `19:00` + menu 24 giờ + chip chọn nhanh; khi nhấn Tiếp tục hộp thoại xin quyền thông báo hệ thống hiện đúng lúc).
- `docs/plans/council-night-2026-12-07/shots/onboard-step4-summary.png` — Bước 4 (thẻ tóm tắt lộ trình + thẻ phiên học đầu tiên thật + nút "Bắt đầu học ngay").
- Đã kiểm tra tương tác thật trên Simulator: bấm "Bắt đầu học ngay" mở thẳng màn học thật (`study_card`), đóng và mở lại app (không kèm `-ResetOnboarding`) đi thẳng vào tab Hôm nay đủ 5 tab (không hiện lại onboarding), mở tab Cài đặt hiển thị đúng `Thông báo: Bật`, `Giờ nhắc học mỗi ngày: 19:00`, `Mục tiêu: Sống & làm việc ở Nhật`, `Trình độ: N4`, `Mục tiêu mỗi ngày: 10 phút / ngày`.

## 3. GAP / NOT_VERIFIED

- **Backend local tắt (`localhost:18081` không chạy):** đường dẫn Step 4 mở thẳng `LessonReaderWireframe` từ `GET /levels/{code}/lessons` mới được kiểm chứng bằng unit test (`OnboardingTests`) với mock API, chưa chạy end-to-end với server thật đang bật (`NOT VERIFIED` live API). Trường hợp máy có deck cục bộ (`CardStudyWireframe`) đã được kiểm chứng trực tiếp trên Simulator; trường hợp không có deck + offline rơi về `LessonListWireframe` đã được phủ bằng unit test.
- **Ma trận cấu hình (Dynamic Type cỡ cực lớn, Dark Mode, tiếng Anh/tiếng Nhật, VoiceOver/Reduce Motion trên máy thật):** code đã cài đặt đầy đủ `adjustsFontForContentSizeCategory`, đổi trục stack khi `isAccessibilityCategory`, màu semantic Light/Dark, kiểm tra `UIAccessibility.isReduceMotionEnabled`, VoiceOver labels và `LocalizationTests` xác nhận đủ 3 ngôn ngữ `en`/`vi`/`ja`; tuy nhiên theo fast-loop chỉ chụp và kiểm tra trực tiếp ở cấu hình mặc định (Light, default text size, tiếng Việt) trên 1 Simulator (`NOT VERIFIED` trên thiết bị thật và các biến thể hiển thị khác).
- **Nhắc học giao thực tế từ iOS sau khi lập lịch:** đã xác minh prompt quyền thông báo xuất hiện đúng sau Bước 3 và `DailyStudyReminder.schedule` được gọi + hiển thị bật trong Cài đặt, chưa chờ tới giờ thực tế trên iPhone thật để xác nhận banner thông báo hiển thị (`NOT VERIFIED` on physical device).
- **Đồng bộ mục tiêu 20 phút sang `TodayBudget`:** vì không sửa `TodayPlan.swift` (ngoài phạm vi lane), `UserDefaultsPreferences.dailyGoalMinutes` lưu đúng `20` và Settings hiển thị `20 phút / ngày`, còn `TodayPreferences.budgetMinutes` tạm ánh xạ `20 → 10` (mức trần hiện tại của `TodayBudget.allowedMinutes = [3, 5, 10]`).
