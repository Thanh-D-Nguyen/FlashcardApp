# Lane KANJI-ENTRY (iOS) — Báo cáo thực hiện (2026-12-07)

**Nhánh:** `kanji-entry-2026-12-07` · **Simulator kiểm chứng:** `iPhone 17` (`AAEE78CE-966D-4502-B637-C4A5C83CDC36`, iOS 27.2, tiếng Việt).

## 1. Tóm tắt thay đổi

### 1.1. Discover — Thẻ hero poster "Kanji theo chủ đề" ở vị trí nổi bật đầu trang
- **VIPER & Entity:**
  - `FlashcardApp/Entities/KanjiCardItem.swift`: thêm `KanjiThemeSummary` tính từ danh sách `[KanjiThemeGroup]` thật do `GET /content/kanji/groups` trả về (`themeCount`, `cardCount`, `featuredCard`, `sampleCharacters` lấy luân phiên giữa các nhóm và loại trùng). Trả về `nil` khi rỗng nên **không bao giờ bịa số hay chữ mẫu**.
  - `FlashcardApp/Modules/Discover/DiscoverFeature.swift`: thêm case `.kanjiThemes` nằm trong section `.featured` ở đầu `allCases` (hiển thị nổi bật ngay dưới banner đầu Discover sau khi Loto đã ẩn, phía trên mục "Đọc và học" gồm Cấp độ BJT / Tạp chí / Tình huống đời sống).
  - `FlashcardApp/Modules/Discover/DiscoverPresenter.swift`: nạp best-effort `kanjiBrowse.groups()` khi `viewDidLoad()`, gọi `view?.showKanjiSummary(...)`. Nếu lỗi mạng hoặc danh sách rỗng, summary là `nil` và thẻ vẫn hoạt động bình thường với mô tả trung thực, không bịa số.
  - `FlashcardApp/Modules/Discover/DiscoverWireframe.swift`: khi chọn `.kanjiThemes`, đẩy `KanjiBrowseWireframe` với `popsToRootOnLookUp: false` và `routeToDictionarySearch(_:)` để tra từ chọn trong chi tiết Kanji chuyển sang tab Từ điển mà không phá ngăn xếp điều hướng của Discover.
- **UI poster style (`DiscoverHeroViews.swift`, `DiscoverViewController.swift`, `KanjiCardCell.swift`):**
  - Tách bảng màu chung `KanjiPosterPalette` từ `KanjiCardCell` (nền giấy poster trắng, chữ mực tối cố định theo SPEC 2.3, đỏ son `#B3261E`, ô nền xanh nhạt, chip giấy ấm `#F6F3ED`) để Discover, Dictionary home, lưới `KanjiBrowse` và đầu màn chi tiết Kanji dùng chung một ngôn ngữ thị giác.
  - `DiscoverKanjiPosterCard` (`accessibilityIdentifier = "discover_kanji_themes"`): ô poster thu nhỏ bên trái (khi có dữ liệu API thật hiển thị cách đọc `こめ` + chữ Kanji lớn `米` + nghĩa đỏ son `gạo`; khi chưa có dữ liệu chỉ hiển thị biểu trưng chữ `漢`), cột phải gồm nhãn `LƯỚI POSTER`, tiêu đề `Kanji theo chủ đề`, mô tả gọn, hàng chip chữ mẫu thật (`猫`, `水`, `犬`, `茶`) và số lượng thật (`2 chủ đề · 20 chữ`) chỉ hiện khi API trả dữ liệu.

### 1.2. Tab Từ điển — Lối vào rõ ràng có nhãn chữ trên màn home
- `FlashcardApp/Modules/Dictionary/DictionaryPresenter.swift`: thêm `kanjiSummary: BehaviorRelay<KanjiThemeSummary?>` và gọi best-effort `kanjiBrowse.groups()` một lần khi `refreshHome()` (giữ `nil` nếu lỗi mạng, không bịa số).
- `FlashcardApp/Modules/Dictionary/Views/DictionaryResultCell.swift`: thêm `DictionaryKanjiEntryBannerView` và `DictionaryKanjiEntryCard` (`accessibilityIdentifier = "dictionary_kanji_entry_card"`) phong cách poster với ô vuông `56×56` chữ Kanji lớn (`米` khi có dữ liệu, `漢` khi ngoại tuyến), nhãn rõ ràng **"Kanji theo chủ đề"**, danh sách chữ mẫu + số chủ đề/chữ thật (hoặc dòng phụ trung thực khi chưa có mạng) và chevron điều hướng.
- `FlashcardApp/Modules/Dictionary/DictionaryViewController.swift`: gắn `kanjiBanner` làm `tableView.tableHeaderView` trong trạng thái `.idle` (hiện rõ cả khi chưa có lịch sử lẫn khi có lịch sử tra cứu), tự cộng `stateView.topContentInset = kanjiBanner.frame.height` để khối trạng thái rỗng `"Tra cứu tiếng Nhật"` nằm gọn bên dưới không đè nhau, và tự gỡ header khi người dùng bắt đầu tìm kiếm / xem kết quả / báo lỗi. **Giữ nguyên** nút icon lưới `dictionary_kanji_groups` trên thanh điều hướng góc phải.

### 1.3. Màn chi tiết Kanji mở từ thẻ lưới — Đã sửa gì / Không sửa gì
Kiểm tra luồng hiện tại: bấm một thẻ trong `KanjiBrowse` mở `DictionaryEntryViewController` (loại `.kanji`). Màn chi tiết từ điển hiện tại đã có bố cục rõ ràng (nút Lưu / Thêm vào thẻ, chip âm On/Kun có đọc âm thanh, thứ tự nét vẽ KanjiVG, bộ thủ/thành phần, mẹo nhớ, từ ghép, giải thích), nhưng **phần đầu cũ chỉ là chữ ghép trần cạnh Hán-Việt** và **làm mất** `glossVi` (nghĩa Việt đời thường), `cardReading`, `illustrationURL` từ thẻ lưới vì `GET /kanji/{id}` không trả các trường này.

- **Đã sửa (chỉ tinh chỉnh phần đầu + luồng truyền ngữ cảnh poster):**
  - Thêm `KanjiPosterContext` (`Entities/KanjiCardItem.swift`), truyền qua `KanjiBrowseWireframe.showCard(_:)` → `DictionaryEntryWireframe(item:kanjiPoster:...)` → `DictionaryEntryPresenter` → `DictionaryEntryState.kanjiPoster`.
  - Tinh chỉnh phần đầu trong `DictionaryEntryViewController+Kanji.swift` (`kanjiPosterHeader(_:poster:)`, `accessibilityIdentifier = "entry_kanji_poster_header"`): đặt trong thẻ poster đồng bộ với `KanjiCardCell`, hiển thị cách đọc chính (`entry_kanji_reading`), số nét + cấp JLPT, chữ Kanji lớn (`entry_title`, giữ nguyên `accessibilityLabel` gồm chữ + nghĩa Hán-Việt cho VoiceOver & UI test), nghĩa Việt đời thường màu đỏ son (`entry_gloss_vi`, ví dụ `gạo`), dòng `Âm Hán Việt: ...` (`entry_meaning_1`, ví dụ `Âm Hán Việt: MỄ`), hạng tần suất, và khung ảnh minh họa `entry_kanji_illustration` **chỉ hiển thị khi có `illustrationURL` hợp lệ** (tải bằng Kingfisher có downsample, tự ẩn nếu tải lỗi, không vẽ ảnh vỡ).
- **Không sửa (giữ nguyên vì đã rõ ràng và đã có kiểm thử):**
  - Toàn bộ phần thân bên dưới header của `DictionaryEntryViewController+Kanji.swift`: hàng nút hành động (`Lưu`, `Thêm vào thẻ`), mục `Cách đọc` (chip On'yomi / Kun'yomi + TTS), mục `Thứ tự nét` (canvas KanjiVG + nút điều khiển + Reduce Motion), mục `Thành phần`, `Mẹo nhớ`, `Từ có chứa chữ Kanji này`, `Giải thích`, cũng như các màn từ vựng / ngữ pháp / câu khác.

### 1.4. Đa ngôn ngữ & Trợ năng (vi / en / ja, Reduce Motion, Dynamic Type, VoiceOver)
- `FlashcardApp/Resources/Localizable.xcstrings`: bổ sung đủ 3 ngôn ngữ `vi`, `en`, `ja` cho 4 khóa mới (`Poster grid`, `Learn kanji with poster-style cards grouped by everyday themes.`, `Browse illustrated kanji poster cards`, `%1$lld themes · %2$lld characters`) và tái sử dụng các khóa đã có (`Kanji by theme`, `Sino-Vietnamese: %@`, `%lld strokes`, `JLPT level %@`, `Frequency rank %@`).
- **Reduce Motion:** bỏ hiệu ứng lò xo nhấn giữ trên `DiscoverKanjiPosterCard` và `DictionaryKanjiEntryCard` khi `UIAccessibility.isReduceMotionEnabled == true`; `DiscoverViewController` tiếp tục bỏ hiệu ứng vào màn khi bật Reduce Motion.
- **Dynamic Type:** `DiscoverKanjiPosterCard`, `DictionaryKanjiEntryCard` và `kanjiPosterHeader` đều chuyển sang xếp dọc ở kích cỡ trợ năng (`isAccessibilityCategory`), `adjustsFontForContentSizeCategory = true`, `numberOfLines = 0`, tự cập nhật chiều cao header của `DictionaryViewController` khi đổi cỡ chữ.
- **VoiceOver:** tất cả thẻ mới đều là một nút gộp gọn (`isAccessibilityElement = true`, `accessibilityTraits = .button`) với `accessibilityLabel`, `accessibilityValue` (chỉ có khi đã tải dữ liệu thật) và `accessibilityHint` bản địa hóa đầy đủ.

## 2. Kết quả build, kiểm thử và ảnh chụp thật

| Hạng mục | Kết quả | Chi tiết thực tế |
| --- | --- | --- |
| `sh scripts/tests/environment-validation.sh` | **PASS** | `Environment validation: 26 cases passed.` |
| Focused XCTest (`FlashcardAppTests`, 7 suite) | **PASS 96/96** | `DiscoverPresenterTests` (17/17), `KanjiBrowseTests` (9/9), `DictionaryPresenterTests` (22/22), `DictionaryViewControllerTests` (5/5), `DictionaryEntryMapperTests` (10/10), `DictionaryEntryPresenterTests` (21/21), `LocalizationTests` (12/12) — chạy lại sau lần tinh chỉnh cuối cùng |
| Focused XCUITest (`FlashcardAppUITests`) | **PASS 8/8** | `DiscoverUITests` (7/7, gồm xác minh thứ tự `discover_kanji_themes` trên `discover_levels` và mở lưới `kanji_browse_grid`) + `DictionaryUITests.testKanjiByThemeEntryCardOnDictionaryHomeOpensKanjiGrid` (1/1) |
| Ảnh chụp Simulator (`iPhone 17`, iOS 27.2, `vi`, API thật `https://kiokoto.com/api`) | **VERIFIED** | [discover-kanji-hero.png](shots/discover-kanji-hero.png), [dictionary-home-kanji-entry.png](shots/dictionary-home-kanji-entry.png), [kanji-browse-grid.png](shots/kanji-browse-grid.png), [kanji-detail-poster-header.png](shots/kanji-detail-poster-header.png) |

### Ghi nhận trực quan từ ảnh chụp Simulator
- **[discover-kanji-hero.png](shots/discover-kanji-hero.png):** Thẻ poster **LƯỚI POSTER / Kanji theo chủ đề** nằm ngay dưới banner đầu Discover (Loto đã ẩn), hiển thị thẻ mẫu `こめ / 米 / gạo`, 4 chip chữ thật `猫 水 犬 茶`, số liệu thật `2 chủ đề · 20 chữ`, phía dưới là mục `Đọc và học` (`Trình độ BJT`...).
- **[dictionary-home-kanji-entry.png](shots/dictionary-home-kanji-entry.png):** Màn home Từ điển hiển thị thẻ **Kanji theo chủ đề** với ô vuông `米`, hàng chữ mẫu `米 · 猫 · 水 · 犬 · 茶`, số liệu thật `2 chủ đề · 20 chữ` ngay dưới thanh lọc, phía trên khối `Tra cứu tiếng Nhật` mà không chồng lấn; nút lưới góc phải trên thanh điều hướng vẫn được giữ nguyên.
- **[kanji-browse-grid.png](shots/kanji-browse-grid.png):** Lưới 2 cột `Kanji theo chủ đề` mở trực tiếp từ Discover hiển thị `Ngày 1 · Ăn uống · 食べ物・飲み物 · 10 chữ` với các thẻ poster (`米`, `水`, `茶`, `酒`, `肉`, `卵`...).
- **[kanji-detail-poster-header.png](shots/kanji-detail-poster-header.png):** Màn chi tiết mở từ thẻ `米` trong lưới hiển thị phần đầu poster thống nhất (`こめ`, `6 nét · Cấp JLPT N3`, chữ lớn `米`, nghĩa Việt đỏ son `gạo`, `Âm Hán Việt: MỄ`, `Hạng tần suất 61`) ngay phía trên các mục từ điển quen thuộc (`Lưu`, `Thêm vào thẻ`, `Cách đọc`, `Thứ tự nét`).

## 3. Hạn chế / Chưa kiểm chứng trực tiếp (GAP / NOT_VERIFIED)
- **Ảnh minh họa `illustrationURL` từ API thật:** Tại thời điểm kiểm chứng, endpoint `https://kiokoto.com/api/content/kanji/groups` trả về 2 chủ đề / 20 chữ đều chưa có trường `illustrationUrl`; nhánh hiển thị `entry_kanji_illustration` khi có URL hợp lệ và nhánh ẩn khi thiếu URL đã được kiểm bằng unit test `KanjiBrowseTests.testKanjiDetailPosterHeaderShowsGlossHanVietReadingAndOptionalIllustration`.
- **Dark mode / Dynamic Type AX5 trực tiếp trên màn hình / VoiceOver phát âm thực tế / thiết bị iPhone vật lý:** Chưa chụp ảnh riêng trong phiên này; bố cục AX và thuộc tính accessibility đã được cài đặt theo chuẩn và kiểm một phần qua unit test (`DictionaryViewControllerTests`, `DiscoverPresenterTests`, `KanjiBrowseTests`).
