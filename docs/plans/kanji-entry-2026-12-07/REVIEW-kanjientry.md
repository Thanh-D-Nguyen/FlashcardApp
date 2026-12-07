# Independent Review — Lane KANJI-ENTRY (`kanji-entry-2026-12-07`)

- **Ngày kiểm toán:** 2026-12-07 (JST)
- **Vai trò:** Independent Reviewer (`0` file mã nguồn hoặc test bị sửa đổi)
- **Worktree:** `/Users/thanhnguyen/Documents/Develop/FlashcardApp-kanjientry`
- **Nhánh & Commit kiểm toán:** `kanji-entry-2026-12-07` · commit `3aaf8c7` (`feat(kanji): add poster-style Kanji by theme entries on Discover, Dictionary home, and detail header`) so với `main` @ `ac7c502` (`28` file thay đổi, `+1301 / -56`, gồm `17` file app/strings, `6` file test, `1` báo cáo và `4` ảnh chụp Simulator)
- **Đề bài & Tài liệu đối chiếu:** `/tmp/prompt_flashcard_p77.txt`, [KANJI_ENTRY_REPORT.md](KANJI_ENTRY_REPORT.md), [AGENTS.md](../../../AGENTS.md), [DEVELOPMENT.md](../../DEVELOPMENT.md)
- **Simulator kiểm chứng độc lập:** `iPhone 17` (`AAEE78CE-966D-4502-B637-C4A5C83CDC36`, iOS 27.2)
- **VERDICT:** **`DAT`**
- **Counts:** **`P0 = 0`** · **`P1 = 0`** · **`P2 = 3`** (ghi chú kỹ thuật nhỏ không chặn merge)

---

## 1. Bảng Đối Chiếu Toàn Bộ Yêu Cầu Đề Bài & Quy Tắc Dự Án

| # | Hạng mục yêu cầu (`/tmp/prompt_flashcard_p77.txt` & `AGENTS.md`) | Kết quả | Bằng chứng mã nguồn & kiểm chứng độc lập |
| --- | --- | --- | --- |
| **1** | **Discover: thẻ hero "Kanji theo chủ đề" phong cách poster (chữ Kanji lớn + ví dụ vài chữ + số chủ đề/thẻ từ API thật nếu đã có dữ liệu, không bịa số), đặt nổi bật đầu Discover sau khi Loto ẩn, bấm mở `KanjiBrowse`** | **DAT (`0 P0`, `0 P1`)** | `DiscoverFeature.kanjiThemes` đặt đầu `allCases` thuộc section `.featured` (`DiscoverFeature.swift:7,28`). Khi cờ Loto tắt mặc định (`FeatureFlags.defaultIOS`), `DiscoverKanjiPosterCard` (`accessibilityIdentifier = "discover_kanji_themes"`, `DiscoverHeroViews.swift:455-705`) nằm ngay dưới `DiscoverHeroView` và phía trên mục `"Đọc và học"` (`Trình độ BJT` → `Tạp chí` → `Tình huống đời sống`). `KanjiThemeSummary(groups:)` (`Entities/KanjiCardItem.swift:89-117`) tính từ dữ liệu thật của `GET /content/kanji/groups` (`KanjiBrowseInteractor.swift:16-18`) và trả về `nil` khi rỗng/lỗi mạng; khi `summary == nil`, thẻ chỉ hiện biểu trưng `"漢"`, ẩn hoàn toàn `sampleStack`, `statsLabel`, `previewRow` và `accessibilityValue = nil` — tuyệt đối không bịa số hay chữ mẫu. Khi chọn `.kanjiThemes`, `DiscoverWireframe.show(_:)` (`DiscoverWireframe.swift:27-31,49-65`) đẩy `KanjiBrowseWireframe` với `popsToRootOnLookUp: false` và `routeToDictionarySearch(_:)` để tra từ chọn trong chi tiết Kanji chuyển sang tab Từ điển mà không phá ngăn xếp điều hướng của Discover. |
| **2** | **Tab Từ điển: mục lối vào rõ ràng có nhãn chữ `"Kanji theo chủ đề"` trong màn home ngoài nút nav bar hiện có** | **DAT (`0 P0`, `0 P1`)** | Thêm `DictionaryKanjiEntryBannerView` / `DictionaryKanjiEntryCard` (`accessibilityIdentifier = "dictionary_kanji_entry_card"`, `DictionaryResultCell.swift:186-374`) gắn làm `tableView.tableHeaderView` trong trạng thái `.idle` (`DictionaryViewController.swift:197-207,247-281`), hiển thị rõ cả khi chưa có lịch sử lẫn khi có lịch sử tra cứu/đã xem. Khi chưa có lịch sử, `stateView.topContentInset = kanjiBanner.frame.height` (khớp cơ chế `StateView.swift:145-168`) giúp khối `"Tra cứu tiếng Nhật"` nằm ngay dưới banner, không chồng lấn và không chặn thao tác chạm. Khi chuyển sang tìm kiếm/kết quả/trống/lỗi (`.tooShort`, `.loading`, `.results`, `.empty`, `.error`), `detachHomeHeader()` gỡ banner và trả `topContentInset = 0`. Nút thanh điều hướng góc phải `dictionary_kanji_groups` (`DictionaryViewController.swift:115-118`) được giữ nguyên. |
| **3** | **Màn chi tiết Kanji mở từ thẻ lưới: trình bày dễ nhìn cùng ngôn ngữ poster (chữ lớn, cách đọc, nghĩa Việt, Hán-Việt, ảnh minh họa nếu có URL); chỉ tinh chỉnh phần đầu nếu entry đã rõ và ghi rõ đã sửa/không sửa gì** | **DAT (`0 P0`, `0 P1`)** | `KanjiPosterContext` (`Entities/KanjiCardItem.swift:121-146`) truyền ngữ cảnh thẻ poster từ `KanjiBrowsePresenter.select(_:)` → `KanjiBrowseWireframe.showCard(_:)` → `DictionaryEntryWireframe` → `DictionaryEntryPresenter` → `DictionaryEntryState.kanjiPoster`, giữ lại `reading`, `glossVi`, `meaningVi`, `illustrationURL` vốn không có trong `GET /kanji/{id}`. Chỉ phần đầu của `DictionaryEntryViewController+Kanji.swift` được thay bằng `kanjiPosterHeader(_:poster:)` (`entry_kanji_poster_header`, dòng `29-223`) dùng chung `KanjiPosterPalette`: cách đọc chính (`entry_kanji_reading`), số nét + cấp JLPT, chữ Kanji lớn (`entry_title`, giữ nguyên `accessibilityLabel` gồm chữ + Hán-Việt cho VoiceOver & `DictionaryUITests`), nghĩa Việt màu đỏ son (`entry_gloss_vi`), dòng `Âm Hán Việt: ...` (`entry_meaning_1`), hạng tần suất, và khung ảnh `entry_kanji_illustration` chỉ tạo khi `illustrationURL` hợp lệ (`http`/`https` có `host`), downsample qua Kingfisher và tự ẩn (`box?.isHidden = true`) nếu tải ảnh thất bại. Toàn bộ phần thân bên dưới (Lưu / Thêm vào thẻ, chip On/Kun + TTS, thứ tự nét KanjiVG kiểm SHA-256, Thành phần, Mẹo nhớ, Từ ghép, Giải thích) được giữ nguyên và báo cáo rõ ràng tại `KANJI_ENTRY_REPORT.md` §1.3. |
| **4** | **VIPER/UIKit, `vi`/`en`/`ja` đầy đủ, Reduce Motion / Dynamic Type / VoiceOver, ảnh chụp Simulator (Discover + Dictionary home + lưới Kanji)** | **DAT (`0 P0`, `0 P1`)** | Thuần UIKit + VIPER, giữ nguyên cấu trúc 5 tab, không dùng SwiftUI, không thêm dependency hay tạo file nguồn lệch `project.pbxproj`. Kiểm tra trực tiếp `Localizable.xcstrings` + chạy `LocalizationTests` (`12/12 PASS`): cả 4 khóa mới (`Poster grid`, `Learn kanji with poster-style cards grouped by everyday themes.`, `Browse illustrated kanji poster cards`, `%1$lld themes · %2$lld characters`) và 6 khóa tái sử dụng đều có bản dịch `translated` (hoặc `variations.plural`) đủ cho `vi`, `en`, `ja`. **Reduce Motion:** chặn spring scale khi nhấn trên cả `DiscoverKanjiPosterCard` (`DiscoverHeroViews.swift:698`) và `DictionaryKanjiEntryCard` (`DictionaryResultCell.swift:367`), cùng hiệu ứng vào màn của `DiscoverViewController` (`DiscoverViewController.swift:37,47`). **Dynamic Type:** `adjustsFontForContentSizeCategory = true`, `numberOfLines = 0`, tự chuyển sang trục dọc ở `isAccessibilityCategory` trên cả 3 khối poster mới, và tự tính lại chiều cao `tableHeaderView` qua `registerForTraitChanges([UITraitPreferredContentSizeCategory.self])`. **VoiceOver:** các thẻ lối vào gộp thành một phần tử `.button` với `accessibilityLabel`, `accessibilityHint`, và `accessibilityValue` chỉ phát khi có dữ liệu thật. **Screenshots:** đã kiểm tra trực quan 4 ảnh thật trong `docs/plans/kanji-entry-2026-12-07/shots/` (`discover-kanji-hero.png`, `dictionary-home-kanji-entry.png`, `kanji-browse-grid.png`, `kanji-detail-poster-header.png`), số liệu `2 chủ đề · 20 chữ` và `米 / こめ / gạo` khớp 100% với payload thật từ `https://kiokoto.com/api/content/kanji/groups`. |
| **5** | **Focused tests + commit + báo cáo `KANJI_ENTRY_REPORT.md` trung thực** | **DAT (`0 P0`, `0 P1`)** | Các assertion mới trong `DiscoverPresenterTests`, `DictionaryPresenterTests`, `DictionaryViewControllerTests`, `KanjiBrowseTests`, `DiscoverUITests`, `DictionaryUITests` đều kiểm chứng trạng thái thực (frame ordering `maxY < minY`, `topContentInset == banner.frame.height`, ẩn count khi offline/chưa tải, điều hướng thật tới `kanji_browse_grid`, hiển thị/ẩn `entry_kanji_illustration`), **0 assertion rỗng (non-vacuous)**. Toàn bộ số liệu trong `KANJI_ENTRY_REPORT.md` khớp chính xác với lần chạy độc lập của reviewer. |

---

## 2. Bằng Chứng Thực Thi Kiểm Thử Độc Lập

Môi trường kiểm chứng: Simulator `iPhone 17` (`AAEE78CE-966D-4502-B637-C4A5C83CDC36`, iOS 27.2), chạy độc lập qua `xcodebuildmcp` không sửa bất kỳ dòng mã nguồn hay test nào:

### 2.1. Kiểm tra môi trường & API thực tế
- `sh scripts/tests/environment-validation.sh`: **PASS (`26/26` cases)**.
- Đối chiếu GET chỉ-đọc `https://kiokoto.com/api/content/kanji/groups`: trả về đúng `themes = 2`, `cards = 20`, thẻ đầu tiên `米 / こめ / gạo` (khớp hoàn toàn với các ảnh chụp Simulator trong `shots/`).

### 2.2. Focused Unit Tests — 7 Suite XCTest (`/tmp/fc-review-kanjientry-unit.xcresult`)
Chạy qua `xcodebuildmcp simulator test` (`FlashcardApp-Local`, `iPhone 17`):
- `DiscoverPresenterTests`: **17/17 PASS**
- `KanjiBrowseTests`: **9/9 PASS**
- `DictionaryPresenterTests`: **22/22 PASS**
- `DictionaryViewControllerTests`: **5/5 PASS**
- `DictionaryEntryMapperTests`: **10/10 PASS**
- `DictionaryEntryPresenterTests`: **21/21 PASS**
- `LocalizationTests`: **12/12 PASS**
- **Tổng cộng:** **`96` passed, `0` failed, `0` skipped, `0` runtime warnings, `0` compiler/Auto Layout warnings** trên toàn bộ file trong diff (`172.9s`).

### 2.3. Focused UI Tests — 8 Kịch bản XCUITest (`/tmp/fc-review-kanjientry-ui.xcresult`)
Chạy qua `xcodebuildmcp simulator test` (`CODE_SIGN_IDENTITY=- AD_HOC_CODE_SIGNING_ALLOWED=YES`, `iPhone 17`):
- `DiscoverUITests` (**7/7 PASS**): gồm `test_discoverShowsLearningFeaturesInPriorityOrderWithoutLoto` (xác nhận `discover_kanji_themes` hiển thị trên `discover_levels`, `discover_loto` ẩn) và `test_tappingKanjiThemesOpensKanjiBrowse` (chạm thẻ hero mở `kanji_browse_grid`), cùng 5 kịch bản hồi quy của Discover & feature flag Loto/Horoscope.
- `DictionaryUITests/testKanjiByThemeEntryCardOnDictionaryHomeOpensKanjiGrid` (**1/1 PASS**): xác nhận thẻ `dictionary_kanji_entry_card` có nhãn `"Kanji theo chủ đề"` trên màn home Từ điển và chạm mở `kanji_browse_grid`.
- **Tổng cộng:** **`8` passed, `0` failed, `0` skipped**.

---

## 3. Phát Hiện `P0` / `P1` & Ghi Chú Không Chặn Merge (`P2`)

### `P0` (Chặn merge / dữ liệu giả / gãy luồng chính)
- **Không có (`0 P0`).**

### `P1` (Lỗi hành vi, thiếu đa ngôn ngữ/trợ năng bắt buộc, hoặc test rỗng)
- **Không có (`0 P1`).**

### `P2` (Ghi chú hoàn thiện nhỏ không chặn merge)
1. **`[P2-01]` Biến thể số ít/nhiều tiếng Anh cho `"%1$lld themes · %2$lld characters"` (`FlashcardApp/Resources/Localizable.xcstrings:33818`):**
   - Khóa mới đã dịch đủ `vi`, `en`, `ja`, nhưng bản `en` đang khai báo dạng `stringUnit` cố định nên nếu danh mục chỉ có `1` chủ đề sẽ hiển thị `"1 themes"` (tiếng Việt và tiếng Nhật không biến đổi số ít/nhiều nên luôn tự nhiên). Có thể nâng cấp sang `variations.plural` cho `en` ở đợt tinh chỉnh chuỗi tiếp theo.
2. **`[P2-02]` Thử tải lại tóm tắt Kanji trên Discover sau lần mở đầu tiên lúc ngoại tuyến (`FlashcardApp/Modules/Discover/DiscoverPresenter.swift:69-72`):**
   - Khác với `DictionaryPresenter.loadKanjiSummaryIfNeeded()` (giữ `hasLoadedKanjiSummary = false` khi lỗi mạng để tự nạp lại ở lần `viewWillAppear` kế tiếp), `DiscoverPresenter` chỉ gọi `kanjiBrowse.groups()` một lần trong `viewDidLoad()`. Nếu người dùng mở Discover khi mất mạng rồi có mạng lại trong cùng phiên chạy, thẻ hero trên Discover giữ trạng thái fallback trung thực (`漢`, không số đếm) cho tới lần mở app sau, dù bấm vào vẫn mở `KanjiBrowse` bình thường.
3. **`[P2-03]` Cập nhật ảnh chụp minh họa sau khi lane backend vừa bật `illustrationUrl` trên production:**
   - Tại thời điểm chụp ảnh của lane (`17:32`), API `https://kiokoto.com/api/content/kanji/groups` chưa trả `illustrationUrl` (đã được tác giả báo cáo trung thực trong `KANJI_ENTRY_REPORT.md` §3 và kiểm bằng unit test `KanjiBrowseTests:203-253`). Khi reviewer kiểm tra lại lúc `18:07`, lane backend song song đã triển khai `20/20` `illustrationUrl` trên production — code iOS hiện tại (`KanjiCardItem.validatedIllustrationURL` + `makePosterIllustrationView`) đã sẵn sàng hiển thị ngay mà không cần sửa đổi thêm.

---

```text
VERDICT: DAT
P0: 0
P1: 0
P2: 3
```
