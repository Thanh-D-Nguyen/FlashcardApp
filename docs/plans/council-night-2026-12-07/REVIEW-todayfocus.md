# Independent Review — Lane TODAY-FOCUS (`Today một CTA duy nhất`)

- **Ngày kiểm toán:** 2026-12-07 (JST)
- **Reviewer:** Independent Reviewer (Carbon — `0` file mã nguồn hoặc test bị sửa đổi)
- **Worktree:** `/Users/thanhnguyen/Documents/Develop/FlashcardApp-todayfocus`
- **Nhánh & Commit kiểm toán:** `council-today-focus-2026-12-07` · commit `36761e4` (`feat(today): focus Today around single FSRS review CTA, unified daily goal, and slim Day Journey rail`) trên base `main` @ `dd2c1c9`
- **Prompt đối chiếu:** `/tmp/prompt_flashcard_p67.txt`, `AGENTS.md`, `docs/plans/COUNCIL-CLAUDE.md`, `docs/plans/council-night-2026-12-07/TODAYFOCUS_REPORT.md`
- **VERDICT:** **`CHUA_DAT`**
- **Counts:** **`P0=0`** · **`P1=1`** · **`P2=3`** (không chặn riêng lẻ nhưng ghi nhận để đồng bộ)

---

## 1. Bảng Đối Chiếu Toàn Bộ Yêu Cầu & Quy Tắc Bắt Buộc

| # | Hạng mục yêu cầu (`/tmp/prompt_flashcard_p67.txt` & `AGENTS.md`) | Kết quả | Bằng chứng kiểm chứng độc lập |
|---|---|---|---|
| **1** | **Hero đầu Today:** `"Hôm nay: N thẻ đến hạn · ~M phút"` + nút `Bắt đầu` lớn dẫn vào phiên ôn FSRS local thật; `N=0` hiện `"Đã xong hôm nay"` + gợi ý bài tiếp theo; ghi rõ công thức `M` từ `N` | **ĐẠT (`0 P0`, `0 P1`)** | `TodayPresenter.swift:95-102, 562-665` & `TodayViewController.swift:172-357`: khi `.due`/`.returning`, lấy `due = plan.dueCount` từ `TodayPlanner` (`RealmReviewHistoryStore`, `FSRSParameters.algorithm`), tính `M = max(1, Int((Double(N * 8) / 60.0).rounded(.up)))` (`8` giây/thẻ, ghi rõ trong code và báo cáo), hiển thị `"Hôm nay: %1$lld thẻ đến hạn · ~%2$lld phút"` + nút `Bắt đầu` (`>= 52pt`, `buttonSize = .large`) gọi `CardStudyWireframe(deckId:cardIDs: plan.sessionCardIDs)`. Khi `N=0` (`.doneToday`/`.nothingDue`), hiển thị `"Đã xong hôm nay"` + gợi ý bài thật từ `TodayLessonSlot` (`Continue` / `Next lesson` / `Levels`) + nút phụ nhẹ `"Luyện thêm"`. Khi `.failed`, `focusHero = nil` (không bao giờ hiện số `0` giả). Reviewer đã chạy thêm Simulator với `-SeedCardsFixture -SeedDueReviewFixture`: màn hình render chuẩn `"Hôm nay: 4 thẻ đến hạn · ~1 phút"` + `"▶ Bắt đầu"`. |
| **2** | **Một thước đo ngày duy nhất:** vòng mục tiêu ngày (`thẻ đã ôn/mục tiêu`) + streak; gỡ XP riêng và Quest checklist khỏi Today (giữ code module) | **CHƯA ĐẠT (`0 P0`, `1 P1`)** | Đã gỡ hoàn toàn `TodayDayHeroView`, `TodayDayFooterView` (XP) và `TodayQuestCardView` (Quest) khỏi `TodayViewController.swift:95-98` mà vẫn giữ nguyên mã nguồn module & pass `TodayQuestTests` (`12/12`). Streak chỉ hiển thị từ `AccountStreak` thật khi đăng nhập (`nil` khi khách/lỗi). **Tuy nhiên dính `P1-01`:** `makeDailyGoal` đọc `plan.progress.saved` (chỉ tính theo 1 bộ thẻ đang chọn và bị trả sớm `0` ở `.chooseDeck`) thay vì tổng thẻ đã ôn trong ngày, làm hiển thị sai **`0/15 thẻ đã ôn`** ngay cả khi người học đã ôn thẻ thật hôm nay trên máy (xem chi tiết Mục 2). |
| **3** | **Day Journey thu thành rail mỏng dưới hero** (`tuyến trạm + 済`), trạm vẫn bấm được như cũ | **ĐẠT (`0 P0`, `0 P1`)** | `TodayDayLineView(style: .slim)` (`TodayDayJourneyView.swift:206-530`) ẩn `timeLabel`, `subLabel`, `trainBadge`, giữ huy hiệu `JY`, huy hiệu ngày lễ `Holiday badge`, bộ đếm `X/8 済` (không XP), vòng tròn 34pt + con dấu đỏ `済` và vùng chạm `84×60pt` (`>= 44×44pt`). Bấm trạm bất kỳ trên rail gọi `selectDayStation(id)` + `startDayStation(id)` (`TodayViewController.swift:118-121`), mở đúng phiên học/bài học/Radar (`TodayFocusTests:1431-1436`). |
| **4** | **Đẩy `Scenario`/`LifeHub`/`Radar`/`levelsRow` khỏi Today sang Discover** nếu có chỗ; nếu chưa có chỗ an toàn thì ẩn khỏi Today và ghi `GAP` (không tạo màn mới) | **ĐẠT (`0 P0`, `0 P1`)** | Cả 4 khối đã gỡ sạch khỏi `TodayViewController`. `levelsRow` đã có sẵn tại `DiscoverFeature.levels` (`HomeWireframe`). `Scenario` được nối tối thiểu vào `DiscoverFeature.scenarios` (`DiscoverFeature.swift:10,25,34,46,55,64,74,86`) và `DiscoverWireframe.swift:26` (`ScenarioListWireframe()`), pass `DiscoverPresenterTests` (`9/9`). `LifeHub` và `Radar` chưa có màn danh sách/tự tải độc lập trên Discover nên được ẩn khỏi Today (vẫn truy cập được qua các trạm trên rail Day Journey) và được ghi nhận `GAP` trung thực tại `TODAYFOCUS_REPORT.md:52-53`. |
| **5** | **Giữ banner quảng cáo cuối màn** + chụp screenshot Today trước/sau lưu `docs/plans/council-night-2026-12-07/shots/` | **ĐẠT (`P2-02`)** | `AdsBannerView(owner: self)` giữ nguyên ở cuối `stack` (`TodayViewController.swift:40-44, 110-112`), không che khuất CTA hay tab bar. Có đủ 2 file `shots/today-before.png` và `shots/today-after.png` (có lưu ý `P2-02` về độ đồng nhất thiết bị/fixture giữa 2 ảnh). |
| **6** | **Quy tắc chung:** VIPER/UIKit, 5 tab, không SwiftUI trong app target, không thêm dependency, đủ `vi`/`en`/`ja` (`Localizable.xcstrings`), Reduce Motion + Dynamic Type + VoiceOver, đúng phạm vi file | **ĐẠT (`0 P0`, `0 P1`)** | `git diff main...HEAD --stat` chỉ chạm `11` file đúng phạm vi (`Modules/Today`, `Modules/Discover`, `Localizable.xcstrings`, 2 file unit test, report + 2 ảnh). `rg "import SwiftUI" FlashcardApp/` = `0` kết quả; `Package.resolved` và `MainTab` (5 tab) không đổi. Kiểm tra tự động toàn bộ `39/39` khóa `NSLocalizedString` trong code mới đều có đủ bản dịch `en`/`vi`/`ja` (`state = "translated"`), `LocalizationTests` pass `12/12`. Mọi animation (`TodayDailyGoalRingView`, `TodayDayLineView`, `TodayStationNodeView`) đều kiểm tra `!UIAccessibility.isReduceMotionEnabled`; layout tự đổi trục ở `isAccessibilityCategory`; VoiceOver có `accessibilityLabel`/`accessibilityTraits` rõ ràng và tắt trùng lặp trên `ringView`. |

---

## 2. Chi Tiết Lỗi Chặn (`P1`)

### `P1-01` — `TodayDailyGoal` đọc `plan.progress.saved` (tiến độ cục bộ của 1 bộ thẻ đơn lẻ, bằng `0` cứng ở `.chooseDeck`) thay vì tổng lượt ôn trong ngày, gây hiển thị sai `0/15 thẻ đã ôn` dù người học đã ôn thật hôm nay

- **Vị trí:**
  - `FlashcardApp/Modules/Today/TodayPresenter.swift:396` (`state.dailyGoal = plan.map { Self.makeDailyGoal(plan: $0, ...) }`)
  - `FlashcardApp/Modules/Today/TodayPresenter.swift:590-612` (`let reviewed = max(0, plan.progress.saved)`)
  - Đối chiếu nguồn dữ liệu tại `FlashcardApp/Entities/TodayPlan.swift:164-167, 187-195` và logic cũ tại `FlashcardApp/Modules/Today/TodayPresenter.swift:425-436`.
- **Cơ chế gây lỗi:**
  1. Trong `TodayPlanner.plan` (`TodayPlan.swift:166-167`):
     ```swift
     let deck = decks.first { $0.id == selectedDeckID } ?? (decks.count == 1 ? decks[0] : nil)
     guard let deck else { return TodayPlan(kind: .chooseDeck, budgetMinutes: budget.minutes) }
     ```
     Khi người học có từ **2 bộ thẻ trở lên** và chưa ghim `selectedDeckID` (`plan.kind == .chooseDeck`), `TodayPlanner.plan` **return sớm ở dòng 167 trước khi duyệt `attemptsToday` (dòng 187–195)**. Do đó `plan.progress.saved` luôn bằng `0` mặc định, bất kể trong Realm hôm nay đã lưu bao nhiêu `RReviewAttempt` thật.
  2. Trên `main` trước đó, `TodayPresenter.makeState` (`TodayPresenter.swift:418, 425-436`) tuân thủ bất biến *"Everything on screen is stated from the plan: real counts, or no number at all"* bằng cách return sớm với `state.progress = nil` cho cả `.noDeck` và `.chooseDeck` (ẩn hoàn toàn dòng đếm).
  3. Trên nhánh `council-today-focus-2026-12-07`, `TodayPresenter.publish` (`TodayPresenter.swift:396`) gọi `makeDailyGoal` vô điều kiện cho mọi `TodayKind` và lấy trực tiếp `reviewed = max(0, plan.progress.saved)`, hiển thị vòng `0/15` và chuỗi `"0/15 thẻ đã ôn"` ngay cả ở trạng thái `.chooseDeck` (như thấy trực tiếp trên ảnh `shots/today-after.png`).
- **2 kịch bản thực tế làm sai lệch số liệu học tập của người dùng:**
  1. **Mất trắng mục tiêu ngày vừa hoàn thành khi lưu từ tạo bộ thẻ thứ 2 (luồng cực phổ biến):**
     - Người học mới có **1 bộ thẻ** (`Deck A`). Vì `decks.count == 1`, `TodayPlanner` tự lấy `decks[0]` mà `preferences.selectedDeckID` vẫn là `nil`.
     - Người học bấm **`Bắt đầu`** trên Today và ôn xong **15 thẻ** → Today báo `"Đã xong hôm nay"` và vòng Mục tiêu ngày báo **`✓ 15/15 thẻ đã ôn · Đạt mục tiêu ngày`**.
     - Người học làm theo chính gợi ý của Hero (hoặc sang Từ điển / Tạp chí / LifeLesson) và bấm **"Lưu từ"** — ứng dụng tự tạo bộ thẻ thứ 2 (`"Saved from lessons"` / `"Magazine"` / `"Saved from dictionary"`).
     - Khi quay lại tab **Hôm nay**, do `decks.count == 2` và `selectedDeckID == nil`, `plan.kind` chuyển sang `.chooseDeck` (`plan.progress.saved == 0`). Khối **Mục tiêu ngày** lập tức tụt từ **`✓ 15/15`** về **`0/15 thẻ đã ôn`** (trong khi Widget dùng `StudyOverview.reviewedToday` tại `TodayInteractor.swift:162` vẫn tính tổng đúng là `15`, và nếu người dùng đăng nhập có `AccountStreak.countsToday == true`, cùng một thẻ `TodayDailyGoalView` vừa ghi **`0/15 thẻ đã ôn`** bên trái vừa ghi **`🔥 Chuỗi N ngày · Hôm nay đã học`** bên phải).
     - Tương tự, người học có ≥ 2 bộ thẻ chưa chọn bộ mặc định trên Today nhưng vào tab **Thẻ** ôn 12 thẻ hôm nay rồi mở tab **Hôm nay** cũng bị báo giả **`0/15 thẻ đã ôn`**.
  2. **Đổi bộ thẻ trên Today làm "Mục tiêu ngày" tự reset về `0/15`:**
     - Vì `TodayPlanner.plan` (`TodayPlan.swift:188`) lọc `for attempt in attemptsToday where versions[attempt.cardID] != nil` theo **1 bộ thẻ đang chọn**, khi người học ôn xong 15 thẻ ở `Bộ A` (`15/15 · Đạt mục tiêu ngày`) rồi bấm chip chọn bộ thẻ trên Hero (`today_deck_row`) chuyển sang `Bộ B` để ôn tiếp, thẻ **"Mục tiêu ngày"** (vốn được định nghĩa ở Yêu cầu 2 là thước đo của cả *ngày* đi kèm *streak*) lại bị reset về **`0/15 thẻ đã ôn`**.
- **Hướng khắc phục tối thiểu:**
  - Nếu giữ nguyên phạm vi chỉ trong `Modules/Today`: khi `plan.kind == .chooseDeck` (và `.noDeck` chưa có bộ thẻ), không được hiển thị con số `0/target thẻ đã ôn` giả từ `plan.progress` chưa tính (ẩn `TodayDailyGoalView` hoặc hiển thị trạng thái chờ chọn bộ thẻ, hoặc đọc tổng `reviewedToday` qua `StudyOverviewProviding` vốn đã được `TodayInteractor` conform sẵn tại `TodayInteractor.swift:59, 140-165` có chỉnh chuẩn ranh giới `TodayBusinessDay`).
  - Tốt nhất (khi cho phép chạm 2 dòng ở `TodayInteractor`/`TodayPlan`): truyền tổng số lượt ôn thực tế trong `TodayBusinessDay` trên mọi bộ thẻ của `ownerKey` vào `makeDailyGoal` để **"Mục tiêu ngày"** phản ánh đúng tổng thẻ đã ôn trong ngày, không bị reset khi thêm/chuyển bộ thẻ hay ở `.chooseDeck`.

---

## 3. Ghi Chú Không Chặn (`P2`)

1. **`P2-01` — Hai giả định tốc độ ôn khác nhau cùng xuất hiện trên màn Today (`8s/thẻ` vs `20s/thẻ`):**
   - `TodayFocusEstimate` (`TodayPresenter.swift:96`) tính `~M phút` theo `8 giây/thẻ` (đúng gợi ý của prompt: `15 thẻ đến hạn → ~2 phút`), trong khi `TodayBudget` (`Entities/TodayPlan.swift:54`, ngoài phạm vi `Modules/Today`) tính giới hạn phiên theo `20 giây/thẻ` (`5 phút → mục tiêu 15 thẻ`). Khi có đúng 15 thẻ đến hạn, Hero hiển thị `"Hôm nay: 15 thẻ đến hạn · ~2 phút"` ngay phía trên Mục tiêu ngày `"0/15 thẻ đã ôn · [5 phút]"`. Nên thống nhất hằng số ước lượng khi hợp nhất nhánh.
2. **`P2-02` — Ảnh chụp `today-before.png` và `today-after.png` khác thiết bị/giao diện và chưa bật `-SeedDueReviewFixture`:**
   - `shots/today-before.png` chụp trên `iPhone 17e` (Dark, `.noDeck`), còn `shots/today-after.png` chụp trên `Glass Lane iPhone 17` (Light, `.chooseDeck` do chỉ truyền `-SeedCardsFixture` mà thiếu `-SeedDueReviewFixture` có sẵn tại `DebugFixtures.swift:70`). Reviewer đã tự cài và chạy kiểm chứng độc lập trên `Glass Lane iPhone 17` với `-SeedCardsFixture -SeedDueReviewFixture`: trạng thái có thẻ đến hạn (`"Hôm nay: 4 thẻ đến hạn · ~1 phút"` + `"▶ Bắt đầu"`) hiển thị sạch, rõ, không cắt chữ và không đè tab bar.
3. **`P2-03` — Số ít/số nhiều tiếng Anh (`N = 1`), định dạng locale nút thời lượng & đồng bộ `FlashcardAppUITests` khi merge:**
   - Các chuỗi tiếng Anh mới trong `Localizable.xcstrings` (`"Today: %1$lld due cards · ~%2$lld min"`, `"Today: %1$lld cards to practise · ~%2$lld min"`, `"Reviewed %lld cards today."`, `"Session of %1$lld cards · %2$lld more waiting"`) dùng `stringUnit` phẳng thay vì `variations.plural` (khi `N = 1` sẽ hiện `"1 due cards"`).
   - `TodayDailyGoalView.updateBudgetButton()` (`TodayViewController.swift:520`) dùng `String.localizedStringWithFormat` (`Locale.current`) thay vì `AppLanguage.current.locale` (`AGENTS.md` #12); `makeDailyGoal` (`TodayPresenter.swift:533`) nên chặn thêm `streak.days > 0` phòng trường hợp khởi tạo trực tiếp ngoài `AccountStreak.current`.
   - `FlashcardAppUITests` (`FlashcardAppUITests.swift:21,348,369,372,1283,1660,1665,1682` và `ScenarioUITests.swift:35`) còn tham chiếu các `accessibilityIdentifier` cũ đã gỡ khỏi Today (`today_levels_row`, `today_scenarios`, `today_life_hub`, `today_radar_card`, `today_station_cta`). Lane đã giữ đúng kỷ luật không sửa ngoài phạm vi và đã ghi nhận trung thực trong `TODAYFOCUS_REPORT.md:54`; cần cập nhật khi merge.

---

## 4. Bằng Chứng Thực Thi Build & Kiểm Thử Độc Lập

Reviewer đã thực thi trực tiếp trên commit `36761e4` (không sửa bất kỳ dòng code/test nào):

| Kiểm định | Lệnh thực thi | Kết quả thực tế |
|---|---|---|
| **1. Kiểm tra cấu hình môi trường** | `bash scripts/tests/environment-validation.sh` | **PASS (`26/26` cases)** |
| **2. Build & chạy 21 XCTest suites liên quan** (bao gồm đủ 11 suite trong báo cáo lane + 10 suite mở rộng cho Overview/Snapshot/DeepLink/Scenario/Life/Streak/Preferences) | `xcodebuild test -project FlashcardApp.xcodeproj -scheme FlashcardApp-Local -destination "platform=iOS Simulator,id=29D08734-11CA-4305-82CA-7891EA9584BC" -derivedDataPath /tmp/dd-todayfocus -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO` với 21 suite | **`** TEST SUCCEEDED **` — `260/260` passed, `0` failed** (`5.843s` test execution). Riêng 11 suite nêu trong `TODAYFOCUS_REPORT.md` khớp chính xác **`169/169` passed** (`TodayFocusTests`: 5, `TodayPresenterTests`: 41, `TodayPresenterStreakTests`: 1, `TodayPresenterRadarTests`: 7, `TodayDayJourneyTests`: 31, `TodayInteractorTests`: 16, `TodayPlannerTests`: 29, `TodayQuestTests`: 12, `TodayStreakStripTests`: 6, `DiscoverPresenterTests`: 9, `LocalizationTests`: 12). |
| **3. Kiểm toán tĩnh `Localizable.xcstrings` & Ràng buộc kiến trúc** | Đối chiếu tự động mọi khóa `NSLocalizedString` trong diff với `Localizable.xcstrings`; kiểm tra `rg "import SwiftUI" FlashcardApp/`, `Package.resolved`, `MainTab` | **`39/39` khóa có đủ `en`/`vi`/`ja` (`ISSUES: []`)**; `0` SwiftUI trong app target; `0` dependency mới; giữ nguyên 5 tab. |
| **4. Kiểm chứng trực quan Simulator với thẻ FSRS đến hạn thật** | Cài `FlashcardApp.app` lên `Glass Lane iPhone 17` (`29D08734-11CA-4305-82CA-7891EA9584BC`) và chạy `-AppleLanguages "(vi)" -AppleLocale vi_VN -SeedCardsFixture -SeedDueReviewFixture` | Render đúng 3 khối gọn gàng trên màn đầu: Hero `"Hôm nay: 4 thẻ đến hạn · ~1 phút"` + `"▶ Bắt đầu"`, Mục tiêu ngày, Rail Day Journey mỏng `"Hành trình ngày · 0/8 済"` và 5 tab Liquid Glass không chồng lấn. |

```text
VERDICT: CHUA_DAT
P0: 0
P1: 1
```
