# Polish2 — 2026-12-11 · Tương phản, Bài đọc hôm nay, nền Profile, ảnh

Branch `fc-polish2` (worktree `fc-polish2`), commit cục bộ, **không merge/push**. Không tuyên bố PASS toàn cục:
kết quả dưới đây chỉ đúng cho phạm vi đã chạy/đo.

Claude trên agy thực hiện phần polish ban đầu và dừng khoảng 20:35 JST do hết hạn mức 5 giờ. Gemini trên agy nhận bàn giao nhưng cũng hết quota trước khi xác minh và commit. Codex `gpt-6.2-sol` hoàn tất rà soát, sửa các lỗi còn lại, kiểm chứng và commit ngày 2026-12-11 JST.

## 0. Môi trường kiểm chứng

| Mục | Giá trị |
| --- | --- |
| Simulator | `Polish2 Lane iPhone 17` (iOS 27.2, `DA3F1F45-…`) — tạo riêng để không đụng simulator của lane khác |
| Build app | `FlashcardApp-Production`, cấu hình **Release**, `CODE_SIGNING_ALLOWED=NO` → `** BUILD SUCCEEDED **` (build cuối: xem §6) |
| API khi chụp | `https://kiokoto.com/api` (bundle `com.ds.FlashcardApp`), chưa đăng nhập |
| Cỡ chữ | mặc định; ngôn ngữ simulator: English |
| Giao diện | Light cho mọi màn. Settings được kiểm lại ở Light, Dark và với Reduce Motion trên build chốt. |
| Đo tương phản | (a) công thức WCAG 2.x trên giá trị sRGB của token (alpha được trộn với nền thật) — `scratch/contrast.py`; (b) **đo pixel trên screenshot thật**: màu nền chiếm đa số trong khung và pixel chữ khác nền nhiều nhất — `scratch/sample.py` |

## 1. Tương phản (WCAG: chữ thường ≥ 4.5:1, chữ lớn/biểu tượng ≥ 3:1)

Ưu tiên sửa **token dùng chung** trong `Commons/Utils/DesignSystem.swift`; chỉ vá tại chỗ khi màn không dùng token.

| # | Điểm | Trước | Sau | Cách đo | Sửa ở đâu |
| --- | --- | --- | --- | --- | --- |
| 1 | `Design.Color.textSecondary` (Light) — phụ đề, giá trị trong Settings, tiêu đề mục, tag, ngày/bản dịch trong bài báo… (~99 chỗ gọi + vai trò chữ reading/metadata/eyebrow/sectionTitle) | `secondaryLabel` 60%: **3.32** trên giấy `#F6F3ED`, **3.44** trên trắng, **3.18** trên `surfaceTint` | `#5E5C63` đặc: **5.95 / 6.59 / 5.39** | đo pixel (Onboarding, Discover, Settings, Today, bài Magazine) | token (Dark giữ `secondaryLabel`, đã ≥ 5.6) |
| 2 | `Design.Color.placeholder` | `placeholderText`: **1.71** (L) / **2.42** (D) | `#68666C` / `#8F8F96`: **≥ 4.63** (L) / **≥ 4.82** (D) | công thức | token + `PlaceholderTextView` (Tạo bộ thẻ, Nhập hàng loạt); email đăng nhập dùng token sẵn |
| 3 | Nút design-system bị **disabled** (mọi nút gọi `enableAdaptiveCornerStyle()`, 57 chỗ — VD "Continue" Onboarding) | nền `#E7E4E0`, chữ `#B4B2B1`: **1.67** | nền `#ECE8DF`, chữ `#5E5C63`: **5.39**; bật lại → `#2A4B7C`/trắng **8.76** | đo pixel trước/sau trên Onboarding | `UIButton.enableAdaptiveCornerStyle` cài `configurationUpdateHandler` (bỏ qua nút đã có handler riêng); UIKit vẫn làm mờ `baseForegroundColor` khi disabled nên màu tiêu đề/biểu tượng được đặt tường minh |
| 4 | `Design.Color.error` (Dark) | `systemRed` **4.51** trên `surfaceElevated` | `#FF6961` **5.49** (6.79 trên nền) | công thức | token |
| 5 | Hàng Settings bị "dimmed" (VD Thông báo khi chưa cấp quyền) | `tertiaryLabel` **1.71** (L) / **2.42** (D) | `textSecondary` **5.95** / **6.27** | công thức | `SettingsRowCell` |
| 6 | Chevron hàng Home / Thư viện bộ thẻ | `tertiaryLabel` **1.74** (biểu tượng cần 3:1) | **6.59** | công thức | `HomeCells`, `DeckLibraryCell` |
| 7 | Vòng radio chưa chọn ở Onboarding | `separator` **1.23** | **6.59** | đo pixel | `OnboardingViewController` |
| 8 | Ghi chú màn Điều khoản nội dung | `.secondaryLabel` trực tiếp **3.32** | token **5.95** | công thức | `ContentTermsViewController` |
| 9 | Nút "i" (nguồn ảnh) trên ảnh thẻ học — biểu tượng | scrim đen 22% + trắng 85%: **1.58** trên ảnh trắng | scrim 55% + trắng: **4.74** (trường hợp xấu nhất) | công thức | `StudyCardView` |
| 10 | Bộ thủ thay ảnh trên thẻ Kanji (chữ lớn) | hero 55%: **2.84** | hero 72%: **4.29** | công thức | `KanjiCardCell` |
| 11 | "0/8 済" và huy hiệu JY/tàu, ga đã xong — Day Journey (Today) | xanh Yamanote `#80C240`: **2.16** | `#3A7A1C` **5.28** (Dark giữ `#80C240` cho chữ, 7.87) | đo pixel | `TodayDayJourneyView` (đường ray/viền vẫn giữ xanh nhạt) |
| 12 | Nền động mới của Settings (§3) | — | Màu cánh hoa chốt theo độ tương phản ngay ở độ đục tối đa. Trên màu cánh hoa đặc, chữ phụ Light đạt **4.74:1**, chữ lỗi Dark đạt **4.70:1**. | công thức | `ProfileBackdropView` |
| 13 | Biểu tượng cờ trắng trên thao tác vuốt báo cáo thẻ công khai (Dark) | **2.82:1** với token lỗi mới `#FF6961` | **6.54:1** trên nền riêng `#B3261E` | công thức | `RemoteDeckViewController` |

Đã soi nhưng **đạt sẵn** (không đổi): chữ trên hero chàm (`onHero` 9.4, `onHeroSecondary` 6.9, chip 6.1), vàng `#F0C36A` trên hero 6.3, accent 7.9/9.1, error/success/warning Light 5.9/5.9/6.1, mực của thẻ poster Kanji 6.2, màu loại bài Magazine ≥ 5.

**Còn lại / không sửa trong lượt này:**
- Ô nhập/tìm kiếm hệ thống (`UITextField`, `UISearchBar`) vẫn dùng `placeholderText` của iOS (1.7:1) — đổi cần vá từng màn (≈12 chỗ) bằng `attributedPlaceholder`.
- `UISwitch` tắt: rãnh `#BFBCBA` trên trắng **1.89** (control hệ thống; trạng thái còn thể hiện bằng vị trí núm).
- Thanh tiến trình Onboarding (đoạn chưa tới) 1.10 — phụ trợ, cùng thông tin có ở chữ "STEP 1 OF 4".
- `TodayDayHeroView` (gradient bình minh/hoàng hôn, 2.0–2.3) **không còn được gắn vào app** (`TodayPresenterTests` xác nhận) nên không sửa.
- Màn Loto/Tử vi bị tắt cờ trên iOS: không soi.

## 2. Discover — "Bài đọc hôm nay" (bỏ cơ chế niêm phong)

- Xoá hẳn `DiscoverFindCard` (mặt niêm phong, 封, shimmer, pháo vàng, `reveal()`, `isRevealed`, cờ debug `-DiscoverRevealFind`) và 5 chuỗi cũ ("Today's find", "Tap to break the seal", "Sealed card…", "Tap to open the article", "Every day hides something new"). `grep` không còn `seal`/`reveal`/`Find` trong module Discover.
- Thẻ mới `DiscoverReadingCard`: nhãn **"Bài đọc hôm nay" / "Today's reading" / "今日の読みもの"**, tiêu đề bài (tiếng Nhật, của server), **1 dòng mô tả** (`summaryVi`, nếu trống thì tiêu đề tiếng Việt; ở cỡ chữ Accessibility hiện đủ thay vì cắt), nút "Đọc bài →". **Chạm một lần mở bài** (`openReading` → `showMagazineArticle`). VoiceOver: một nút, nhãn "Today's reading, <tiêu đề>", value = mô tả, hint "Opens the article".
- Tiêu đề hero đổi từ câu FOMO "Mỗi ngày đều giấu một điều mới" thành **"Tiếng Nhật ngoài sách vở" / "Japanese beyond the lessons" / "教科書の外の日本語"**.
- Chọn bài: một bài trong trang mới nhất theo ngày Nhật (giữ nguyên logic băm theo ngày + ưu tiên theo mục tiêu), bỏ bài không có tiêu đề. Không có kho lưu trữ riêng trong Discover; lịch sử bài vẫn ở màn Magazine (không đổi).
- Khi tài khoản đã đăng nhập và chọn mục tiêu Du lịch, thẻ tình huống giao thông dùng nhãn **Tình huống đời sống** và hành động **Luyện tình huống** theo bản dịch hiện có. Gợi ý VoiceOver khớp với hành động. Một lần chạm mở bài luyện tương ứng.
- **Lỗi thật đã sửa**: trên Production, trang 1 của `/api/magazine` hiện toàn bộ là bài Loto (Magazine bỏ qua) nên thẻ cũ **không bao giờ hiện** (screenshot "before"). Nay nếu trang mới nhất không có bài hợp lệ thì hỏi thêm một trang theo loại (`vocab`, hoặc `bjt_phrase` với mục tiêu "Sống & làm việc"). GET công khai, chỉ đọc.
- Ảnh: `/api/magazine` **không trả trường ảnh nào** (đã kiểm khoá JSON thật) → thẻ dùng biểu tượng loại bài, không ảnh giả (xem §4).

## 3. Nền sống động cho Profile/Settings

`Modules/Setting/Views/ProfileBackdropView.swift` (mới, đã thêm vào target), gắn làm `backgroundView` của bảng Settings:
1. **Ba vệt màu nước** (sakura, chàm, vàng kim) dạng gradient tròn trôi rất chậm (19–27 s, tự đảo chiều).
2. **Cánh hoa anh đào rơi** thưa (CAEmitterLayer, ~0.6 cánh/giây).

- Toàn bộ là Core Animation chạy ở render server, không có timer/CADisplayLink trên main thread. **60 fps: NOT VERIFIED** bằng Instruments (chỉ có quan sát trên simulator).
- **Reduce Motion**: không thêm animation trôi, emitter tắt & ẩn; lắng nghe `reduceMotionStatusDidChangeNotification` để đổi ngay. Dừng khi rời màn (`didMoveToWindow`).
- Không nhận chạm, ẩn với VoiceOver, nằm dưới các hàng (không che chữ).
- Tương phản: ảnh Dark bàn giao có cánh hoa tại RGB `(98, 77, 85)`, chỉ đạt 2.75:1 với chữ lỗi. Đã bỏ biến thiên alpha của bộ phát và dùng màu cánh hoa `#FAD0DA` (Light) và `#482531` (Dark), đủ tương phản ngay khi đặc. Mẫu pixel ở giữa cánh hoa trên ảnh chốt 603 × 1311 là `(244, 220, 225)` tại `(347, 319)` ở Light, cho **5.07:1** với chữ phụ, và `(57, 32, 42)` tại `(481, 246)` ở Dark, cho **5.27:1** với chữ lỗi.
- Đổi Light/Dark thay cả `CAEmitterLayer`. Kiểm tra trên bản Release cho thấy việc thay riêng cell vẫn để cánh hoa đã phát sống tiếp trên nền Tối, có điểm chỉ đạt 1.76:1 với màu chữ lỗi giả định trên đó. Thay lớp loại bỏ toàn bộ cánh hoa từ chế độ trước ngay khi giao diện đổi.
- Không thêm dependency, không SwiftUI.

## 4. Ảnh — kiểm dữ liệu backend (Production, GET công khai)

Kiểm lại ngày 2026-12-11 lúc 21:21 JST. Các endpoint công khai trong bảng trả HTTP 200. Trang `/api/magazine` mới nhất có 13 bài Loto 6 và 7 bài Loto 7. Các mẫu `vocab`, `bjt_phrase` và `weather` đều thiếu trường ảnh. Tìm câu ví dụ với `q=日本` trả 10 mẫu, đều thiếu trường ảnh. [Magazine](https://kiokoto.com/api/magazine) · [Ngữ pháp J4](https://kiokoto.com/api/levels/J4/grammar) · [Tìm câu ví dụ](https://kiokoto.com/api/search?scope=example&q=%E6%97%A5%E6%9C%AC&limit=10)

| Màn | Endpoint đã kiểm | Có trường ảnh? | Kết quả |
| --- | --- | --- | --- |
| Ngữ pháp (chi tiết) | `GET /content/grammar/{id}`, `GET /levels/J4/grammar` | **Không** (chỉ `pattern, meaningVi, jlptLevel, category, details`) | **NOT_VERIFIED / thiếu backend** — 2.163 ảnh grammar-scenes đang chờ nạp; app chưa có trường để đọc và không bịa DTO |
| Câu ví dụ | `GET /search?scope=example` | **Không** | NOT_VERIFIED / thiếu backend |
| Discover / Magazine | `GET /magazine`, `?kind=vocab|bjt_phrase|weather` | **Không** (`slug, titleJp, titleVi, summaryVi, publishDate, vocabWords…`) | thẻ "Bài đọc hôm nay" dùng biểu tượng loại bài; NOT_VERIFIED / thiếu backend |
| Profile | `photoUrl` của tài khoản | Có (đã hiển thị bằng Kingfisher trong `AccountCell`) | NOT_VERIFIED trong lượt này: cần đăng nhập tài khoản thật |
| (tham chiếu) Từ vựng / Kanji theo cấp | `GET /levels/J4/vocabulary`, `/kanji` | `imageUrl` 22/50, `illustrationUrl` 49/50 | đã hiển thị từ trước (không đổi) |

## 5. Test

| Lệnh | Kết quả |
| --- | --- |
| `xcodebuild … -scheme FlashcardApp-Production test-without-building -only-testing:FlashcardAppTests` (trước khi thêm `DesignButtonStateTests`) | **1920 test, 0 lỗi, 15 skip** |
| RED: tạm tắt fallback trang Magazine và handler nút disabled, chạy test mới | thất bại đúng chỗ (fallback: `[nil] != [nil, vocabulary]`; nút: 3 test fail) — rồi khôi phục mã |
| 20:32 JST, lượt full trước bàn giao (`/tmp/fc-polish2-unit-final.log`) | **1924 test, 1 lỗi, 15 skip**. Lỗi ở phép đo màu pixel sau khi bật lại nút. |
| 21:18 JST, chạy lại `DesignButtonStateTests` | **3 pass, 1 fail, 0 skip**. Một test sai ở cả ba kênh RGB. Bitmap của renderer lưu mỗi kênh dưới dạng float 16 bit. Bản sửa thứ tự BGRA trước bàn giao vẫn đọc dữ liệu theo byte 8 bit. |
| 21:19 JST, `DesignButtonStateTests` sau khi chuyển pixel qua bitmap sRGB 8 bit | **4 pass, 0 fail, 0 skip**. Giữ nguyên màu kỳ vọng, sai số và ngưỡng tương phản. |
| 21:20 JST, RED cho thẻ Du lịch | **0 pass, 1 fail, 0 skip**. CTA và gợi ý VoiceOver nói về bài viết trong khi nút mở tình huống. Lượt cuối kiểm tra cả nhãn và đích đến. |

Test mới/sửa: `DiscoverPresenterTests` (8 test phần "Today's reading", gồm fallback Loto-only và thẻ hiện ngay tiêu đề/mô tả/nút đọc, không còn 封), `DesignButtonStateTests` (disabled đọc được và khôi phục màu; config đặt lúc disabled; nút có handler riêng giữ nguyên; token chữ phụ/placeholder/disabled ≥ 4.5 trên 3 bề mặt × 2 giao diện).

## 6. Kết quả cuối

Lệnh chạy ngày 2026-12-11 JST trên `Polish2 Lane iPhone 17`, iOS 27.2. Scheme Production chạy XCTest với cấu hình Debug và build ứng dụng kiểm tra giao diện với cấu hình Release.

```sh
polish2_sim=DA3F1F45-DA45-4701-B2C4-FB084DB7BED3

rtk proxy xcodebuildmcp simulator test --project-path FlashcardApp.xcodeproj \
  --scheme FlashcardApp-Production --configuration Debug --simulator-id "$polish2_sim" \
  --derived-data-path /tmp/fc-polish2-dd-test --prefer-xcodebuild \
  --json '{"extraArgs":["CODE_SIGNING_ALLOWED=NO","-only-testing:FlashcardAppTests/DesignButtonStateTests","-parallel-testing-enabled","NO"]}' \
  > /tmp/fc-polish2-codex-focused.log 2>&1

rtk proxy xcodebuildmcp simulator test --project-path FlashcardApp.xcodeproj \
  --scheme FlashcardApp-Production --configuration Debug --simulator-id "$polish2_sim" \
  --derived-data-path /tmp/fc-polish2-dd-test --prefer-xcodebuild \
  --json '{"extraArgs":["CODE_SIGNING_ALLOWED=NO","-only-testing:FlashcardAppTests","-parallel-testing-enabled","NO","-enableCodeCoverage","YES"]}' \
  > /tmp/fc-polish2-codex-unit-final.log 2>&1

rtk proxy xcodebuildmcp simulator build --project-path FlashcardApp.xcodeproj \
  --scheme FlashcardApp-Production --configuration Release --simulator-id "$polish2_sim" \
  --derived-data-path /tmp/fc-polish2-dd --prefer-xcodebuild \
  --json '{"extraArgs":["CODE_SIGNING_ALLOWED=NO"]}' \
  > /tmp/fc-polish2-codex-release-final.log 2>&1

rtk proxy xcodebuildmcp simulator test --project-path FlashcardApp.xcodeproj \
  --scheme FlashcardApp-Production --configuration Debug --simulator-id "$polish2_sim" \
  --derived-data-path /tmp/fc-polish2-dd-test --prefer-xcodebuild \
  --json '{"extraArgs":["CODE_SIGNING_ALLOWED=NO","-only-testing:FlashcardAppUITests/DiscoverUITests/test_tappingMagazineOpensTheMagazineWithoutHoroscopeFilter","-parallel-testing-enabled","NO","-enableCodeCoverage","YES"]}' \
  > /tmp/fc-polish2-codex-discover-ui.log 2>&1

rtk proxy sh scripts/tests/environment-validation.sh
```

| Kiểm tra | Kết quả |
| --- | --- |
| `DesignButtonStateTests`, 21:19 JST | **4 pass, 0 fail, 0 skip**. Cả bốn test cũng nằm trong suite chốt. |
| `FlashcardAppTests`, `.xcresult` hoàn tất lúc 21:28:20 JST | **1925 test**. 1908 pass, 15 skip, 2 expected failure có sẵn trong suite, 0 lỗi ngoài dự kiến. Kết quả `Passed` từ `xcresulttool get test-results summary`. Bundle `test_sim_2026-12-11T12-26-28-544Z_pid72810_6bebefde.xcresult` trong thư mục `result-bundles` của XcodeBuildMCP. |
| Coverage từ bundle trên | `DiscoverPresenter.swift` **91.2%** (135/148 dòng), hàm `reading(in:now:flags:goal:level:)` **90.5%** (19/21). `DesignSystem.swift` **81.4%** (302/371). Số liệu theo tệp và hàm. |
| Build Production Release, 21:28 JST | **Build succeeded**, 100.3 giây. Release biên dịch `ProfileBackdropView.swift` trong target app. XCTest biên dịch và chạy `DesignButtonStateTests.swift` trong target test. |
| Kiểm tra cấu hình môi trường | **26 ca qua**. |
| XCUITest Discover → Magazine, 21:32 JST | **1 pass, 0 fail, 0 skip**. Xác nhận màn Tạp chí mở với bộ lọc dự kiến. |
| Discover trên app Production Release, 21:24 JST | Mở Khám phá ở cỡ chữ mặc định, giao diện Light và tiếng Việt. Thẻ hiển thị tên bài và mô tả từ server. Chạm một lần vào `discover_reading` mở `magazine_article` có đúng tiêu đề `10月24日のオフィスで使う言葉`. |
| Settings trên app Production Release chốt, 21:29–21:31 JST | Cỡ chữ mặc định, tiếng Anh. Chuyển Light → Dark, kiểm tra màu cánh hoa ngay sau chuyển. Bật Reduce Motion trong iOS Settings và quay lại ứng dụng: hai ảnh chụp phần dưới thanh trạng thái trùng từng pixel, không thấy cánh hoa. Đã khôi phục Appearance `System` và tắt Reduce Motion như ban đầu. Ba ảnh Settings sau sửa nằm trong `shots/`. |

## 7. Rủi ro còn lại

- **NOT_VERIFIED** trên ma trận thiết bị, cỡ chữ, ngôn ngữ và các màn Dark ngoài Settings.
- **NOT_VERIFIED** mốc 60 fps bằng Instruments.
- **NOT_VERIFIED** ảnh grammar, ví dụ và Magazine trên app do thiếu trường ảnh trong payload đã kiểm. Ảnh Profile cần phiên đăng nhập thật để kiểm.
- **NOT_VERIFIED** giao diện thao tác vuốt báo cáo thẻ thật. Tương phản được tính từ màu chữ và nền.

## Screenshots (`shots/`)

| Trước | Sau |
| --- | --- |
| `before-onboarding.png` (subtitle 3.32, Continue disabled 1.67, radio 1.23) | `after-onboarding.png` (5.95 / 5.39 / 6.59), `after-onboarding-enabled.png` |
| `before-today.png` (0/8 済 2.16) | `after-today.png` (5.28) |
| `before-discover.png` (không có thẻ, headline FOMO) | `after-discover.png`, `after-discover-open-article.png` (chạm 1 lần mở bài) |
| `before-settings.png` | `after-settings-light.png`, `after-settings-dark.png`, `after-settings-reduce-motion.png` |
