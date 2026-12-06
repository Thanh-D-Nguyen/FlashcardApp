# Lane HIDE-LOTO — Đánh giá Độc lập (`REVIEW-hideloto`)

- **Ngày thực hiện:** 2026-12-07 (JST)
- **Vai trò:** Independent Reviewer (`0` file mã nguồn hoặc test bị sửa đổi)
- **Đề bài đối chiếu:** `/tmp/prompt_flashcard_p68.txt`, `docs/plans/COUNCIL-CLAUDE.md`, `AGENTS.md`
- **Nhánh & Commit kiểm toán:** `council-hide-loto-2026-12-07` @ `d1fbae5` (`feat(discover,magazine): hide Loto and Horoscope behind iOS feature flags and prioritize learning`) so với `main` @ `dd2c1c9` (`22` file thay đổi, `+595 / -88`, `0` file bị xóa)
- **VERDICT:** **`DAT`**
- **Số lỗi nghiêm trọng:** **`P0 = 0`** · **`P1 = 0`** (`P2 = 2` ghi chú không chặn merge)

---

## 1. Đối chiếu Yêu cầu Đề bài & Quy tắc Bắt buộc

| # | Hạng mục yêu cầu (`/tmp/prompt_flashcard_p68.txt`) | Kết quả | Bằng chứng mã nguồn & kiểm chứng độc lập |
| --- | --- | --- | --- |
| **1** | **Feature flag (mặc định TẮT trên iOS) ẩn toàn bộ bề mặt Loto trong Discover (hero card, entry, deep link nếu có) — không xóa code/module** | **DAT (`0 P0`, `0 P1`)** | Cờ định nghĩa duy nhất tại `FlashcardApp/Services/FeatureFlags.swift:7-59` (`FeatureFlags.defaultIOS = FeatureFlags(isLotoEnabled: false, isMagazineHoroscopeEnabled: false)`, bảo vệ `overrideFlags` bằng `NSLock`). Launch argument `-EnableLotoAndHoroscope` / `-EnableLoto` / `-EnableHoroscope` nằm trong `#if DEBUG` (`FeatureFlags.swift:35-43`), đã kiểm chứng biên dịch sạch ở bản `Release` (`FlashcardApp-Production`). Khi cờ tắt: `DiscoverFeature.available` bỏ `.loto` (`DiscoverFeature.swift:41-45`); `DiscoverViewController` bỏ qua section `.featured` rỗng (`DiscoverViewController.swift:17-29`); `DiscoverPresenter.viewDidLoad()` không gọi `loto.load()` (`DiscoverPresenter.swift:65`); `presenter.select(.loto)`, `-DiscoverOpenLoto` và `DiscoverWireframe.show(.loto)` đều chặn điều hướng (`DiscoverPresenter.swift:82`, `DiscoverWireframe.swift:27-29`). Rà toàn bộ `StudyDeepLink.swift`, `DeepLinkRouter.swift`, `AppDelegate.swift`, `SceneDelegate.swift`, `StudyIntents.swift` xác nhận không có URL deep link hay App Intent nào mở Loto. Toàn bộ `Modules/Loto`, `Entities/Loto.swift`, `Interactors/Loto*.swift`, `LotoTests.swift` giữ nguyên (`34/34` test Loto pass). |
| **2** | **Ẩn tag/loại "Tử vi" khỏi Magazine trên iOS bằng cùng cơ chế flag** | **DAT (`0 P0`, `0 P1`)** | Dùng chung `FeatureFlags.isMagazineHoroscopeEnabled` tại: (a) `MagazineKind.isAvailable(flags:)` & `available(flags:)` (`Entities/Magazine.swift:54-63`); (b) chip tag trên thẻ Tạp chí của Discover (`DiscoverFeature.swift:79`, `DiscoverPresenter.swift:59-61`); (c) thẻ từ vựng niêm phong `DiscoverFind` bỏ qua bài `.horoscope` (`DiscoverPresenter.swift:98-107`); (d) `MagazineFilter.available(flags:)` và `MagazineFilterBar` chỉ dựng chip cho các filter khả dụng, loại hoàn toàn `magazine_filter_horoscope` khỏi view hierarchy (`MagazinePresenter.swift:15-17,147-149`, `MagazineCells.swift:41,48-75`); (e) chặn `presenter.select(.kind(.horoscope))` và launch argument `-MagazineFilter horoscope` (`MagazinePresenter.swift:262-265`, `MagazineViewController.swift:56-58`); (f) `MagazineInteractor` chặn ở cả tầng dữ liệu: `loadPage(kind: .horoscope)` trả rỗng không gọi mạng, `summary(from:flags:)` lọc bỏ `magazine_horoscope` khỏi feed tổng, `article(from:flags:)` ném `LearnerAPIError.invalidResponse` (`MagazineInteractor.swift:65-78,146-171`). |
| **3** | **Discover sau khi ẩn: thứ tự ưu tiên học tập — Cấp độ/Bài học, Tạp chí, nội dung đời sống; không để khoảng trống/layout vỡ; chụp screenshot trước/sau** | **DAT (`0 P0`, `0 P1`)** | `DiscoverFeature.available(flags: .defaultIOS)` trả đúng thứ tự `[.levels, .magazine, .scenarios]` (`DiscoverFeature.swift:7-11,41-45`): **Trình độ BJT** (`Bài học · Từ vựng · Kanji · Ngữ pháp` → `HomeWireframe`) → **Tạp chí** (`Từ vựng · Thời tiết · Tiếng Nhật công sở` → `MagazineWireframe`) → **Tình huống đời sống** (`Giấy tờ hành chính · Sức khoẻ và bệnh viện · Công việc · Ăn uống` → `ScenarioListWireframe`). Kiểm tra trực tiếp 5 ảnh chụp thật trong `docs/plans/council-night-2026-12-07/shots/` (`discover-before.png`, `discover-after.png`, `discover-flag-on.png`, `magazine-before.png`, `magazine-after.png`): sau khi ẩn Loto, mục `Đọc và học` nằm ngay dưới khối `Cuộc thám hiểm hôm nay` với khoảng cách đều `Design.Spacing.l`, không có khoảng trống thừa hay chồng lấp; chip `Tử vi` biến mất ở cả thẻ Discover lẫn thanh lọc Tạp chí; khi bật `-EnableLotoAndHoroscope` (`discover-flag-on.png`), thẻ hero Loto hiện lại đúng vị trí. |
| **4** | **Test: flag tắt thì không còn entry Loto/Tử vi trong view hierarchy/model; flag bật (test) thì hiện lại** | **DAT (`0 P0`, `0 P1`)** | Kiểm chứng cả ở unit test (`DiscoverPresenterTests`, `MagazineInteractorTests`, `MagazinePresenterTests`) lẫn XCUITest chạy thật trên Simulator (`DiscoverUITests`): kiểm tra model, network spy (`loto.loadCalls == 0`), wireframe push guard, cây `UIView` thực tế (`discover_loto` = `nil`, `magazine_filter_horoscope` = `nil`, frame `maxY < minY` theo thứ tự học tập khi cờ tắt; khôi phục đầy đủ khi cờ bật). |
| **5** | **Quy tắc chung: VIPER/UIKit, giữ 5 tab, không SwiftUI/dependency mới, đủ `vi`/`en`/`ja`, Reduce Motion / Dynamic Type / VoiceOver, đúng phạm vi file, báo cáo trung thực** | **DAT (`0 P0`, `0 P1`)** | `MainTab` giữ nguyên 5 tab (`MainPresenterTests` / `DiscoverPresenterTests:104-108`); thuần UIKit + VIPER; không thêm SPM dependency. Đối chiếu `Localizable.xcstrings` bằng script + chạy `LocalizationTests` (`12/12 PASS`): 100% chuỗi hiển thị trên Discover & Magazine có bản dịch `state = "translated"` cho cả `en`, `vi`, `ja` và không còn chuỗi phụ đề nào nhắc tới Loto/Tử vi. Giữ nguyên hỗ trợ Dynamic Type (`isAccessibilityCategory`), VoiceOver (`accessibilityLabel`, `accessibilityHint`, `accessibilityTraits`, `accessibilityIdentifier`) và bổ sung guard `UIAccessibility.isReduceMotionEnabled` trong `playEntrance()` (`DiscoverViewController.swift:46`). Toàn bộ `22` file trong diff nằm gọn trong phạm vi `Modules/Discover`, lọc tag `Magazine`, `Services/FeatureFlags.swift` (`+ project.pbxproj`), test và tài liệu báo cáo của lane. |

---

## 2. Kết quả Thực thi Kiểm thử & Build Độc lập

Môi trường kiểm chứng: Simulator `iPhone 17e` (`B62FF190-C72B-45A1-B608-A2D6F7ED5D3E`, iOS 27.2), chạy độc lập không sửa bất kỳ dòng code nào:

| # | Hạng mục chạy thực tế | Lệnh chính | Kết quả |
| --- | --- | --- | --- |
| **1** | **Environment validation** | `sh scripts/tests/environment-validation.sh` | **PASS (`26/26` cases)** |
| **2** | **7 suite XCTest trọng tâm (khớp báo cáo lane)** | `xcodebuildmcp simulator test --project-path FlashcardApp.xcodeproj --scheme FlashcardApp-Local --simulator-id B62FF190-C72B-45A1-B608-A2D6F7ED5D3E` (`DiscoverPresenterTests`, `LocalizationTests`, `LotoTests`, `MagazineAPITests`, `MagazineArticlePresenterTests`, `MagazineInteractorTests`, `MagazinePresenterTests`, `CODE_SIGNING_ALLOWED=NO`) | **PASS `144/144` (`0` failed, `0` skipped)** — khớp chính xác từng suite trong `HIDELOTO_REPORT.md`: `DiscoverPresenterTests` `15/15`, `LocalizationTests` `12/12`, `LotoTests` `34/34`, `MagazineAPITests` `11/11`, `MagazineArticlePresenterTests` `21/21`, `MagazineInteractorTests` `26/26`, `MagazinePresenterTests` `25/25` |
| **3** | **Suite Scenario liên đới (cho mục `.scenarios` mới trên Discover)** | `xcodebuildmcp simulator test ... -only-testing:FlashcardAppTests/ScenarioTests -only-testing:FlashcardAppTests/BJTScenarioAPITests` | **PASS `8/8` (`0` failed, `0` skipped)** |
| **4** | **Build Release `FlashcardApp-Production`** | `xcodebuildmcp simulator build --project-path FlashcardApp.xcodeproj --scheme FlashcardApp-Production --configuration Release --simulator-id B62FF190-C72B-45A1-B608-A2D6F7ED5D3E --extra-args="CODE_SIGNING_ALLOWED=NO"` | **BUILD SUCCEEDED** — xác nhận nhánh biên dịch không có `DEBUG` loại bỏ hoàn toàn launch-argument override |
| **5** | **UI Test `DiscoverUITests` (ký ad-hoc)** | `xcodebuildmcp simulator test ... -only-testing:FlashcardAppUITests/DiscoverUITests` với `CODE_SIGN_IDENTITY=- AD_HOC_CODE_SIGNING_ALLOWED=YES` | **PASS `6/6` (`0` failed, `0` skipped)** — cả 6 kịch bản XCUITest chạy thực tế từ đầu đến cuối (ẩn `discover_loto`, đúng thứ tự `levels < magazine < scenarios`, mở từng màn, ẩn `magazine_filter_horoscope`, và hiện lại cả hai khi truyền `-EnableLotoAndHoroscope`) |

> **Ghi nhận về tính trung thực của `HIDELOTO_REPORT.md`:** Tác giả lane ghi `DiscoverUITests` là `NOT VERIFIED` do `FlashcardAppUITests-Runner` bị `signal kill before establishing connection` (nguyên nhân kỹ thuật: chạy XCUITest với `CODE_SIGNING_ALLOWED=NO` trên iOS 27 Simulator bị AMFI chặn tiến trình runner chưa ký). Khi reviewer cấp cờ ký ad-hoc (`CODE_SIGN_IDENTITY=- AD_HOC_CODE_SIGNING_ALLOWED=YES`), toàn bộ `6/6` test trong `DiscoverUITests.swift` chạy xanh ngay lần đầu mà không cần chỉnh sửa gì. Báo cáo của lane hoàn toàn trung thực, không khai khống số liệu.

---

## 3. Ghi chú Không Chặn Merge (`P2`)

1. **`P2-01` (Rà lại chuỗi `NSMotionUsageDescription` ở lane phát hành/privacy trước khi nộp App Store 1.0):**
   - `FlashcardApp/Info.plist:268-269` và `FlashcardApp/Resources/InfoPlist.xcstrings:100-122` vẫn nhắc tới *"while the Loto drum spins" / "khi lồng quay Loto đang quay"*. Lane `HIDE-LOTO` giữ nguyên là **đúng quy tắc** vì `Info.plist` nằm ngoài phạm vi file được giao, module `Modules/Loto` được yêu cầu giữ lại, và `LocalizationTests.swift:141` đang assert bắt buộc khóa này; tác giả cũng đã nêu rõ trong `HIDELOTO_REPORT.md:50`. Trước khi submit bản 1.0 lên App Review, nên cân nhắc gỡ `NSMotionUsageDescription` (hoặc viết lại mục đích tổng quát + cập nhật `LocalizationTests`) để metadata không còn nhắc tới Loto.
2. **`P2-02` (Phòng vệ trạng thái `alpha` khi bật Reduce Motion muộn & cảnh báo `UIWindow(frame:)` trong test):**
   - `DiscoverViewController.swift:46`: `playEntrance()` return sớm khi `UIAccessibility.isReduceMotionEnabled == true`. Trong luồng chọn tab bình thường `viewDidLoad` và `viewDidAppear` chạy sát nhau nên hiển thị đúng; tuy nhiên nếu `viewDidLoad` từng chạy lúc Reduce Motion tắt (`alpha = 0`) rồi người dùng bật Reduce Motion trước lần đầu mở tab Discover, việc return sớm mà không đặt lại `view.alpha = 1; view.transform = .identity` có thể giữ thẻ ở `alpha = 0`.
   - Helper dựng cửa sổ trong `DiscoverPresenterTests.swift:125` và `MagazinePresenterTests.swift:432` dùng `UIWindow(frame:)` (giống các test cũ trong repo) nên sinh 2 cảnh báo deprecated trên SDK iOS 26 (`Use init(windowScene:) instead`). Không ảnh hưởng hành vi hay kết quả test.

---

```text
VERDICT=DAT
P0=0
P1=0
P2=2
```
