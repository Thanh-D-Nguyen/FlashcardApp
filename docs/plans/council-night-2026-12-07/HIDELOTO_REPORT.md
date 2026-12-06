# Lane HIDE-LOTO — Báo cáo thực hiện (2026-12-07)

**Nhánh:** `council-hide-loto-2026-12-07` · **Simulator kiểm chứng:** `iPhone 17e` (`B62FF190-C72B-45A1-B608-A2D6F7ED5D3E`, iOS 27.2, cỡ chữ mặc định, tiếng Việt).

## 1. Đã làm gì

1. **Feature flag định nghĩa một chỗ (`FlashcardApp/Services/FeatureFlags.swift`, đã đăng ký target `FlashcardApp` trong `FlashcardApp.xcodeproj/project.pbxproj`):**
   - `FeatureFlags.defaultIOS` mặc định **TẮT** cả hai cờ trên iOS 1.0: `isLotoEnabled = false`, `isMagazineHoroscopeEnabled = false`.
   - Đọc qua `FeatureFlags.current` (có khóa `NSLock` an toàn đa luồng khi test override + `FeatureFlags.reset()`).
   - Trong bản `#if DEBUG`, hỗ trợ launch argument `-EnableLotoAndHoroscope` (hoặc `-EnableLoto`, `-EnableHoroscope`) để kiểm chứng/UI test bật lại; bản Release không có backdoor launch argument.
   - Không xóa code hay module `Modules/Loto` hay `MagazineKind.horoscope`.

2. **Ẩn toàn bộ bề mặt Loto khỏi Discover & sắp xếp lại Discover theo thứ tự học tập:**
   - `DiscoverFeature.swift`: thêm `.scenarios` (`Daily-life situations` / `Tình huống đời sống`, mở `ScenarioListWireframe`), sắp xếp thứ tự học tập ưu tiên:
     1. **Cấp độ / Bài học** (`discover_levels` → `HomeWireframe`, tag: `Bài học`, `Từ vựng`, `Kanji`, `Ngữ pháp`)
     2. **Tạp chí** (`discover_magazine` → `MagazineWireframe`, tag lấy từ `MagazineKind.available(flags:)` nên không còn tag `Tử vi` khi cờ tắt)
     3. **Tình huống đời sống** (`discover_scenarios` → `ScenarioListWireframe`, tag: 4 nhóm thực tế từ `ScenarioCategory`)
     - Toàn bộ chuỗi hiển thị tái sử dụng các key đã dịch đủ `vi`/`en`/`ja` trong `Localizable.xcstrings`.
   - `DiscoverPresenter.swift`, `DiscoverWireframe.swift`, `DiscoverViewController.swift`:
     - Khi cờ tắt: `.loto` bị ẩn khỏi `DiscoverFeature.available`, section `.featured` tự động bỏ qua nên không để khoảng trống/vỡ layout; không gọi `loto.load()`; `presenter.select(.loto)`, `-DiscoverOpenLoto` và `wireframe.show(.loto)` đều bị chặn; `DiscoverPresenter.find(in:now:flags:)` bỏ qua bài `.horoscope`.
     - Khi cờ bật: `.loto` và tag `Tử vi` hiện lại đầy đủ.
     - Tôn trọng Reduce Motion (bỏ animation vào màn ở `playEntrance()` khi bật Reduce Motion), Dynamic Type, VoiceOver labels và giữ nguyên 5 tab.
   - Kiểm tra deep link toàn repo: `StudyDeepLink` chỉ có `reviewDue` và `dictionarySearch`, không có URL deep link `kiokoto://loto`.

3. **Ẩn tag/loại "Tử vi" khỏi Magazine bằng cùng cơ chế `FeatureFlags`:**
   - `Entities/Magazine.swift`: thêm `MagazineKind.isAvailable(flags:)` và `MagazineKind.available(flags:)`.
   - `Interactors/MagazineInteractor.swift`: khi `isMagazineHoroscopeEnabled == false`, `loadPage(kind: .horoscope, ...)` trả rỗng ngay không gọi API; `page(from:)` / `summary(from:)` bỏ bài `magazine_horoscope`; `article(from:)` từ chối bằng `LearnerAPIError.invalidResponse`.
   - `Modules/Magazine/MagazinePresenter.swift`, `MagazineCells.swift`, `MagazineViewController.swift`, `MagazineWireframe.swift`: thêm `MagazineFilter.available(flags:)` và `presenter.availableFilters`; `MagazineFilterBar` chỉ dựng chip cho các filter được bật (không còn `magazine_filter_horoscope` trong view hierarchy khi cờ tắt); `select(.kind(.horoscope))` và debug `-MagazineFilter horoscope` bị bỏ qua khi cờ tắt, hoạt động lại khi cờ bật.

## 2. Kết quả build, test và ảnh chụp thật

| Hạng mục | Kết quả | Chi tiết thực tế |
| --- | --- | --- |
| `sh scripts/tests/environment-validation.sh` | **PASS** | `Environment validation: 26 cases passed.` |
| Build `FlashcardApp-Local` (`iPhone 17e`) | **PASS** | `BUILD SUCCEEDED` (cả app, `FlashcardAppTests`, `FlashcardAppUITests`) |
| Focused XCTest (`FlashcardAppTests`, 7 suite) | **PASS 144/144** | `DiscoverPresenterTests`: 15/15 (gồm test view hierarchy cờ tắt/bật, thứ tự frame, chặn `loto.load()` và wireframe push), `LocalizationTests`: 12/12, `LotoTests`: 34/34, `MagazineAPITests`: 11/11, `MagazineArticlePresenterTests`: 21/21, `MagazineInteractorTests`: 26/26, `MagazinePresenterTests`: 25/25 (gồm test `MagazineFilterBar` view hierarchy cờ tắt/bật) |
| Screenshot trước/sau/cờ bật trên `iPhone 17e` | **VERIFIED** | [discover-before.png](shots/discover-before.png), [discover-after.png](shots/discover-after.png), [magazine-before.png](shots/magazine-before.png), [magazine-after.png](shots/magazine-after.png), [discover-flag-on.png](shots/discover-flag-on.png) |
| `DiscoverUITests` (6 test case XCUITest) | **NOT VERIFIED** | Đã viết & biên dịch xong 6 case trong `FlashcardAppUITests/DiscoverUITests.swift`, nhưng trên môi trường Simulator hiện tại (5 simulator đang boot song song trên máy), `FlashcardAppUITests-Runner` bị hệ thống kết thúc với `Test crashed with signal kill before establishing connection.` trước khi chạy test case đầu tiên. |

### So sánh trực quan từ ảnh chụp thật
- **Trước (`discover-before.png`, `magazine-before.png`):** Discover đặt thẻ hero "Dự đoán Loto" chiếm giữa màn hình; thẻ "Tạp chí" có chip `Tử vi`; "Trình độ BJT" bị đẩy xuống dưới thanh tab; thanh lọc trong Tạp chí hiện chip `✨ Tử vi`.
- **Sau (`discover-after.png`, `magazine-after.png`):** Không còn thẻ Loto, không có khoảng trống thừa; ngay dưới banner đầu là mục "Đọc và học" theo thứ tự **Trình độ BJT** (`Bài học · Từ vựng · Kanji · Ngữ pháp`) → **Tạp chí** (`Từ vựng · Thời tiết · Tiếng Nhật công sở`) → **Tình huống đời sống**; thanh lọc Tạp chí chỉ còn `Tất cả · Từ vựng · Thời tiết · Tiếng Nhật công sở`.
- **Bật cờ test (`discover-flag-on.png`, `-EnableLotoAndHoroscope`):** Thẻ hero "Dự đoán Loto" hiện lại đúng vị trí phía trên "Đọc và học".

## 3. GAP / NOT_VERIFIED trung thực

- **`DiscoverUITests` (XCUITest):** **NOT VERIFIED** ở runtime do `FlashcardAppUITests-Runner` bị `signal kill` trước khi kết nối trên máy host (đã kiểm chứng bù bằng unit test dựng `UIWindow` + view hierarchy thật cho cả `DiscoverViewController` và `MagazineViewController` trong `DiscoverPresenterTests` và `MagazinePresenterTests`, cộng với chạy app thật và chụp ảnh ở cả hai trạng thái cờ tắt và cờ bật).
- **Backend local (`localhost:18081`):** Không chạy trong phiên này (nên màn Tạp chí trên Simulator hiện trạng thái ngoại tuyến nhưng vẫn dựng đầy đủ thanh lọc `MagazineFilterBar` để xác minh; logic lọc payload API có bài `magazine_horoscope` được kiểm bằng fixture JSON thật trong `MagazineInteractorTests`).
- **Dark mode / Dynamic Type lớn / VoiceOver thực tế / thiết bị iPhone thật / bản Release `FlashcardApp-Production`:** **NOT VERIFIED** trong fast-loop một Simulator theo guardrails; đã giữ đủ thuộc tính accessibility, Dynamic Type, Reduce Motion và `NSLocalizedString` vi/en/ja (được `LocalizationTests` 12/12 kiểm).
- **`NSMotionUsageDescription` trong `InfoPlist.xcstrings`:** Vẫn giữ nguyên vì module `Modules/Loto` chưa bị xóa và `LocalizationTests.test_everyPermissionPromptHasAPurposeInAllThreeLanguages` yêu cầu mô tả cho `NSMotionUsageDescription`; khi nộp bản 1.0 lên App Store nên rà lại với App Review / lane privacy xem có cần điều chỉnh chuỗi mô tả motion không.
