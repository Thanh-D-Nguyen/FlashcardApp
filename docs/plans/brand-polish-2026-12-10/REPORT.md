# Báo cáo đồng bộ thương hiệu Kiokoto & rà lỗi UI/UX trước App Store (2026-12-10)

- **Branch / Worktree**: `fc-brand-polish` (`/Users/thanhnguyen/orca/workspaces/FlashcardApp/fc-brand-polish`)
- **Môi trường kiểm chứng**: Simulator `iPhone 17` (`AAEE78CE-966D-4502-B637-C4A5C83CDC36`, iOS 27.2), cỡ chữ hệ thống mặc định, giao diện Light, ngôn ngữ Tiếng Việt (`vi`), scheme `FlashcardApp-Production` (`https://kiokoto.com/api`).

---

## 1. Đổi tên hiển thị & đồng bộ thương hiệu `Kiokoto`

### Các vị trí đã đổi sang `Kiokoto`

| File | Thay đổi | Lý do |
| --- | --- | --- |
| `FlashcardApp/Environments/BaseConfig.xcconfig` | `PRODUCT_DISPLAY_NAME = Kiokoto` (trước: `Flashcard`) | Project dùng `$(PRODUCT_DISPLAY_NAME)` trong `Info.plist`; đổi tại xcconfig để mọi cấu hình kế thừa thống nhất. |
| `FlashcardApp/Environments/DevelopmentConfig.xcconfig` | `PRODUCT_DISPLAY_NAME = Kiokoto` (trước: `Flashcard Local`) | Đặt display name `Kiokoto` cho mọi cấu hình theo yêu cầu. |
| `FlashcardApp/Environments/ReleaseConfig.xcconfig` | `PRODUCT_DISPLAY_NAME = Kiokoto` (trước: `Flashcard`) | Đảm bảo bản Release/Production hiển thị đúng `Kiokoto`. |
| `FlashcardApp/Info.plist` | Cập nhật 5 chuỗi `NS*UsageDescription` (`Camera`, `Microphone`, `Motion`, `SpeechRecognition`, `LocationWhenInUse`) từ `Flashcard` → `Kiokoto`; giữ `<key>CFBundleDisplayName</key><string>$(PRODUCT_DISPLAY_NAME)</string>` | Tránh chuỗi tiếng Anh fallback hiện tên cũ trong popup xin quyền hệ thống. |
| `FlashcardApp/Resources/InfoPlist.xcstrings` | Đặt `CFBundleDisplayName` và `CFBundleName` = `Kiokoto` cho cả 3 ngôn ngữ `en`/`vi`/`ja` (trước chỉ có `en` = `Flashcard` / `FlashcardApp`); cập nhật đủ 5 `NS*UsageDescription` (`en`/`vi`/`ja`) sang `Kiokoto` | Nguyên nhân gốc khiến Home Screen / hệ thống rơi về tên cũ `Flashcard` / `FlashcardApp`. |
| `FlashcardWidget/Info.plist` | Thêm `<key>CFBundleDisplayName</key><string>$(PRODUCT_DISPLAY_NAME)</string>` | Trước đó widget extension chưa khai báo `CFBundleDisplayName`; nay kế thừa `Kiokoto` từ xcconfig cấp project. |
| `FlashcardApp/Resources/Localizable.xcstrings` | Đổi key `"About Flashcard"` → `"About Kiokoto"` (`en`: `"About Kiokoto"`, `vi`: `"Về Kiokoto"`, `ja`: `"Kiokotoについて"`) | Chuỗi user-facing trong Cài đặt và hộp thoại Giới thiệu. |
| `FlashcardApp/Modules/Setting/SettingPresenter.swift` | Dùng `NSLocalizedString("About Kiokoto", ...)` | Khớp catalog đa ngôn ngữ mới. |
| `FlashcardApp/Modules/Setting/SettingWireframe.swift` | Dùng `NSLocalizedString("About Kiokoto", ...)` | Tiêu đề alert Giới thiệu khớp hàng Cài đặt. |
| `FlashcardApp/Modules/MailLogin/MailLoginViewController.swift` | `wordmark.text = "Kiokoto"` (trước: `"Flashcard"`) | Wordmark đầu màn Đăng nhập trước đây vẫn là chuỗi cứng `"Flashcard"`. |
| `FlashcardApp/Modules/CardStudy/Views/StudyReviewViews.swift` | Ưu tiên `localizedInfoDictionary["CFBundleDisplayName"]`, fallback `"Kiokoto"` (trước: `"Flashcard"`) | Hướng dẫn thêm widget tìm kiếm đúng tên `Kiokoto`. |

- **Kiểm chứng trực tiếp từ sản phẩm build (`FlashcardApp.app` & `FlashcardWidget.appex`)**:
  - `FlashcardApp.app/Info.plist`: `CFBundleDisplayName = Kiokoto`, `CFBundleIdentifier = com.ds.FlashcardApp`.
  - `FlashcardApp.app/PlugIns/FlashcardWidget.appex/Info.plist`: `CFBundleDisplayName = Kiokoto`, `CFBundleIdentifier = com.ds.FlashcardApp.widget`.
  - `en.lproj`, `vi.lproj`, `ja.lproj` `InfoPlist.strings`: đều có `CFBundleDisplayName = "Kiokoto"`, `CFBundleName = "Kiokoto"`, và 5 usage descriptions dùng `Kiokoto`.
  - Home Screen Simulator: icon hiển thị nhãn `Kiokoto`; prompt deep link hệ thống hiển thị `Open in “Kiokoto”?`.
  - Paywall: giữ nguyên `Kiokoto Pro` như yêu cầu.

### Ngoại lệ kỹ thuật giữ nguyên (KHÔNG đổi)

| Hạng mục | Giá trị giữ nguyên | Lý do |
| --- | --- | --- |
| Bundle IDs & App Groups | `com.ds.FlashcardApp`, `com.ds.FlashcardApp.dev`, `com.ds.FlashcardApp.widget`, `group.com.ds.FlashcardApp(.dev)` | Theo yêu cầu không đổi bundle ID để giữ App Store Connect, Keychain, iOS OAuth client và sandbox. |
| StoreKit Product IDs & Keychain/UserDefaults keys | `com.ds.FlashcardApp.pro.monthly`, `com.ds.FlashcardApp.pro.yearly`, `com.flashcardapp.*`, `FlashcardApp.authorBlocksDidChange` | Định danh dữ liệu bền vững và cấu hình sản phẩm IAP; đổi sẽ làm mất dữ liệu/trạng thái người dùng nâng cấp. |
| Xcode target, module, thư mục, storyboard `customModule` | `FlashcardApp`, `FlashcardWidget`, `FlashcardAppTests`, `FlashcardAppUITests`, `BJTFlashcardLibraryAPI` | Nội bộ build/code, user không nhìn thấy; tránh rủi ro gãy storyboard/pbxproj. |
| URL scheme & Deep link | `kiokoto://`, `applinks:kiokoto.com` | Đã đồng bộ sẵn với `kiokoto.com`. |
| Danh từ chung `"flashcard(s)"` trong mô tả học tập | `"Find words for flashcards"`, `"Add to flashcards"`, `"FSRS flashcard reviews..."` | Là danh từ chỉ thẻ ghi nhớ (khái niệm học tập), không phải tên thương hiệu ứng dụng. |

---

## 2. Rà soát từng chức năng trên Simulator & phân loại lỗi

### Bảng tổng hợp màn hình đã rà

| Màn / Luồng | Trạng thái rà | Ghi nhận |
| --- | --- | --- |
| **Home Screen Icon** | Đã kiểm | Hiện nhãn `Kiokoto`. |
| **Tab 1 — Hôm nay (`Today`)** | Đã kiểm | Hero, mục tiêu mỗi ngày, Hành trình ngày (4 trạm hiển thị), Tuần này (`today_week_open`) mở mượt, không tràn chữ. Đã sửa lỗi TabBar che nút ở 2 màn đẩy từ Today (Onboarding & LifeLesson). |
| **Onboarding (`Học thử` → 4 bước)** | Đã kiểm & đã sửa | Trước sửa: đẩy vào nav của Today nhưng vẫn hiện TabBar nổi bên dưới (`P1-3`). Sau sửa: `hidesBottomBarWhenPushed = true`, màn sạch và nút `Tiếp tục` thoáng. |
| **Học từ cuộc sống (`LifeLesson` từ Hành trình ngày)** | Đã kiểm & đã sửa | Trước sửa: TabBar nổi đè lên cạnh dưới nút `Luyện nhớ lại` (`P1-4`). Sau sửa: ẩn TabBar khi đẩy màn, nút `Luyện nhớ lại` rõ hoàn toàn. |
| **Tab 2 — Từ điển (`Dictionary`)** | Đã kiểm | Ô tìm kiếm, 4 scope (`Từ vựng`, `Kanji`, `Ngữ pháp`, `Câu`), thẻ `Kanji theo chủ đề`, lịch sử `Xem gần đây`, deep link tra `米` trả kết quả thật từ `kiokoto.com/api`. |
| **Kanji theo chủ đề (`KanjiBrowse`)** | Đã kiểm & đã sửa | Ảnh WebP tải mượt, nhưng header nhóm `"Ngày 1 · Ăn uống · 食べ物・飲み物 · 10 chữ"` bị co chữ vào cột 99pt ngắt đôi từ Nhật (`食 / べ物`) chừa ~150pt khoảng trống bên phải (`P1-2`). Sau sửa: hiển thị trọn 1 dòng, `"10 chữ"` căn phải thẳng mép thẻ. |
| **Chi tiết Từ điển & Chi tiết Cấp độ (`DictionaryEntry` / `LevelEntryDetail`)** | Đã kiểm & đã sửa | Ảnh minh hoạ của `米` (Kanji detail) và `お兄さん` (LevelEntryDetail + Dictionary Vocabulary detail) đều tải và hiển thị thật. Phát hiện `EntryIllustrationView` để lọt icon ẩn `photo.badge.exclamationmark` vào cây Accessibility và chưa truyền `.cacheOriginalImage` (`P1-5`). Đã sửa. |
| **Tab 3 — Thẻ (`Card`) & Tạo bộ thẻ (`CreateDesk`)** | Đã kiểm & đã sửa | Trạng thái rỗng gọn, sheet `Bộ thẻ mới` (`Tạo thủ công` / `Tạo tự động`) và trình soạn thẻ mở mượt. Tuy nhiên thanh scope 4 chip (`Ôn tập`, `Của tôi`, `Công khai`, `Gần đây`) bị kéo bằng nhau 93pt khi chọn `Công khai`, làm chip `Gần đây` tràn 5pt ra ngoài mép phải màn `402pt` (`P1-1`). Đã sửa. |
| **Tab 4 — Khám phá (`Discover`)** | Đã kiểm | Hero, Kanji theo chủ đề, Trình độ BJT (`J5–J1+` + chi tiết từ vựng), Tạp chí (danh sách + chi tiết bài `お疲れ様です` + từ vựng + câu đố nhanh), Tình huống đời sống (cổng đăng nhập). Loto đang tắt theo feature flag (`flags.isLotoEnabled`). |
| **Tab 5 — Cài đặt (`Setting`)** | Đã kiểm | Tài khoản, Nâng cấp Kiokoto Pro, Tuỳ chọn, Kế hoạch học, Chung, Giới thiệu (`Về Kiokoto 1.0`). |
| **Đăng nhập (`MailLogin`)** | Đã kiểm | Wordmark đã đổi từ `Flashcard` → `Kiokoto`; các nút Đăng nhập, Google, Apple, Tiếp tục không đăng nhập hiển thị cân đối. |
| **Paywall (`Kiokoto Pro`)** | Đã kiểm | Tiêu đề, hero, 3 quyền lợi, trạng thái `Kiokoto Pro sắp ra mắt`, Khôi phục giao dịch mua, Điều khoản / Quyền riêng tư đầy đủ, nút đóng hoạt động. |
| **Widget Deep Link (`kiokoto://`)** | Đã kiểm | `kiokoto://dictionary?q=%E7%B1%B3` mở thẳng tab Từ điển và tìm `米`; `kiokoto://review/due` chuyển về tab Hôm nay đúng luồng. |
| **Đăng nhập tài khoản thật (Email/Google/Apple), đồng bộ Cloud, mua IAP StoreKit thật, Camera OCR / Mic Voice / Shadowing, hiển thị Widget thật trên Home Screen** | **NOT_VERIFIED** | Phụ thuộc tài khoản thật, chứng chỉ ký/Keychain thật (`CODE_SIGNING_ALLOWED=NO`), phần cứng camera/micro và StoreKit sandbox/App Store Connect. |

### Danh sách vấn đề theo mức độ

| Mã | Mức | Trạng thái | Mô tả & Cách sửa |
| --- | --- | --- | --- |
| **P1-1** | P1 | **Đã sửa** | **Tràn mép phải thanh scope ở tab Thẻ (`CardScopeBar`)**: thiếu `chip.setContentHuggingPriority(.required, for: .horizontal)` trong `FlashcardApp/Modules/Card/Views/CardLibraryViews.swift`, khiến cả 4 chip giãn bằng chip rộng nhất (`93pt × 4`) và cắt mất phần cuối chip `Gần đây` khi chọn `Công khai`. Đã đặt hugging `.required` (đồng nhất với `MagazineCells.swift`), toàn bộ 4 chip nay chỉ chiếm `327pt` (dư lề trên cả màn `375pt`). |
| **P1-2** | P1 | **Đã sửa** | **Ngắt dòng xấu ở tiêu đề nhóm `KanjiGroupHeaderView`**: `FlashcardApp/Modules/KanjiBrowse/KanjiBrowseViewController.swift` dùng `trailingAnchor <=` thay vì `=` và thiếu hugging `.defaultLow` cho `titleLabel`, làm `"Ăn uống · 食べ物・飲み物"` bị bó vào `99pt` và ngắt giữa từ `食べ物`. Đã đổi ràng buộc trailing sang `equalTo` và đặt hugging `.defaultLow` cho `titleLabel`. |
| **P1-3** | P1 | **Đã sửa** | **TabBar nổi vẫn hiện khi đẩy Onboarding từ `Hôm nay`**: `OnboardingWireframe` chưa đặt `controller.hidesBottomBarWhenPushed = true`. Đã bật `hidesBottomBarWhenPushed = true` để màn Onboarding tập trung và không bị chèn nút `Tiếp tục`. |
| **P1-4** | P1 | **Đã sửa** | **TabBar nổi che nút `Luyện nhớ lại` ở màn `Học từ cuộc sống`**: `LifeLessonWireframe` chưa đặt `controller.hidesBottomBarWhenPushed = true`. Đã bật `hidesBottomBarWhenPushed = true` (đồng nhất với `DailyRadarCardViewController`). |
| **P1-5** | P1 | **Đã sửa** | **Lọt icon lỗi ẩn vào Accessibility & cache ảnh chi tiết (`EntryIllustrationView`)**: đặt `unavailable.isAccessibilityElement = false`, `indicator.isAccessibilityElement = false`, và thêm `.cacheOriginalImage` vào Kingfisher options để dùng lại ảnh đã tải từ lưới Kanji/Levels. |
| **P1-6** | P1 | **Đã sửa** | **2 cảnh báo biên dịch iOS 26 / Swift Concurrency**: thay `UIScreen.main.scale` bằng `max(traitCollection.displayScale, 1)` ở `OnboardingViewController.swift:266` và bỏ `nonisolated(unsafe)` thừa trên `AVPlayer` ở `PronunciationPlayer.swift:79`. Bản build `FlashcardApp-Production` đạt **0 warning**. |
| **P2-1** | P2 | Còn tồn (chưa sửa) | **Banner quảng cáo ở đáy màn `Cấp độ` (`HomeViewController`)** che một phần dòng số lượng của thẻ `J4` phía dưới khi chưa cuộn (đặc thù banner gắn cố định đáy của màn danh sách). Không sửa để giữ nguyên phạm vi quảng cáo hiện hành và tránh refactor layout ngoài phạm vi P0/P1. |
| **P2-2** | P2 | Còn tồn (chưa sửa) | **Onboarding chế độ `isTrial` nhảy bước `2 / 4` → `4 / 4`** (chủ ý bỏ qua bước xin quyền thông báo trong `OnboardingPresenter.swift:132`). Không sửa vì đã có unit test hành vi `OnboardingTests` khoá spec này. |
| **P2-3** | P2 | Còn tồn (chưa sửa) | **15 cảnh báo biên dịch trong target test (`FlashcardAppTests`)** (`UIWindow(frame:)` deprecated trên iOS 26, biến `var` không đổi). Giữ nguyên để tránh tăng diff ngoài phạm vi sản phẩm. |

---

## 3. Kết quả kiểm chứng (Build & Test thực tế)

1. **Environment validation** (`sh scripts/tests/environment-validation.sh`):
   - Kết quả: **PASS — 26/26 cases passed**.
2. **XCTest trên Simulator `iPhone 17` (`FlashcardApp-Local`, `CODE_SIGNING_ALLOWED=NO`, `-parallel-testing-enabled NO`)**:
   - Suites chạy: `LocalizationTests`, `CardLibraryScopesTests`, `KanjiBrowseTests`, `OnboardingTests`, `LifeLessonTests`, `SettingPresenterTests`.
   - Kết quả thực tế: **132 passed, 0 failed, 0 skipped** (bao gồm 3 regression test mới bổ sung cho brand `Kiokoto`, `CardScopeBar` không tràn 375pt, và `KanjiGroupHeaderView` không bó hẹp tiêu đề).
   - Lưu ý phạm vi: chỉ chạy 6 suite liên quan trực tiếp thay vì toàn bộ test target và không chạy `FlashcardAppUITests` (yêu cầu backend local `localhost:18081`). Phần chưa chạy ghi nhận **NOT_VERIFIED**.
3. **Build & Run `FlashcardApp-Production` (`Release`, Simulator `iPhone 17`, `CODE_SIGNING_ALLOWED=NO`)**:
   - Kết quả: **BUILD SUCCEEDED, 0 warnings**, cài đặt và chạy ổn định trên Simulator kết nối API thật `https://kiokoto.com/api`.
4. **Kiểm tra tuân thủ kỹ thuật**:
   - Diff code/config/test: `21 files, +148 / -42` (rất nhỏ so với ngân sách ~800 dòng).
   - Không thêm dependency, không thêm SwiftUI vào app target, toàn bộ chuỗi mới qua `NSLocalizedString` đủ `vi`/`en`/`ja`, mọi animation hiện có đều kiểm tra `UIAccessibility.isReduceMotionEnabled`, không dữ liệu giả.

---

## 4. Ảnh chụp màn hình sau sửa (`docs/plans/brand-polish-2026-12-10/shots/`)

1. `docs/plans/brand-polish-2026-12-10/shots/01-today.png` — Tab **Hôm nay** trên bản Production.
2. `docs/plans/brand-polish-2026-12-10/shots/02-onboarding-fixed.png` — **Onboarding** đẩy từ `Học thử` đã ẩn TabBar gọn gàng (fix P1-3).
3. `docs/plans/brand-polish-2026-12-10/shots/03-life-lesson-fixed.png` — **Học từ cuộc sống** đã ẩn TabBar, nút `Luyện nhớ lại` không còn bị che (fix P1-4).
4. `docs/plans/brand-polish-2026-12-10/shots/04-kanji-browse-fixed.png` — **Kanji theo chủ đề** với tiêu đề nhóm 1 dòng trọn vẹn, `10 chữ` căn phải và ảnh WebP hiển thị đầy đủ (fix P1-2).
5. `docs/plans/brand-polish-2026-12-10/shots/05-cards-scope-fixed.png` — Tab **Thẻ** đang chọn `Công khai`, cả 4 chip nằm gọn trong màn hình không tràn mép phải (fix P1-1).
6. `docs/plans/brand-polish-2026-12-10/shots/06-settings-kiokoto.png` — Tab **Cài đặt** hiển thị mục **Về Kiokoto 1.0**.

---

## 5. Quyết định kỹ thuật & lý do

- **Đặt `CFBundleDisplayName` qua `$(PRODUCT_DISPLAY_NAME)` trong `Info.plist` + `InfoPlist.xcstrings` thay vì chèn thêm `INFOPLIST_KEY_CFBundleDisplayName` vào `project.pbxproj`**: `FlashcardApp/Info.plist` đã dùng sẵn `$(PRODUCT_DISPLAY_NAME)`; giữ một nguồn sự thật duy nhất trong `.xcconfig` + `InfoPlist.xcstrings` cho cả app lẫn `FlashcardWidget/Info.plist` tránh xung đột khóa Info.plist khi build.
- **Không sửa `CardStudy` / `Discover` / `Home` vượt quá các lỗi P1 quan sát được**: các màn hình này qua rà soát trên Simulator hiển thị sạch, ảnh/audio/deep link hoạt động tốt và đã tôn trọng Reduce Motion; giữ diff nhỏ, không refactor lan.
