# Báo cáo Lane TODAY-FOCUS — Today một CTA duy nhất

**Ngày:** 2026-12-07  
**Nhánh:** `council-today-focus-2026-12-07`  
**Phạm vi:** `FlashcardApp/Modules/Today`, `FlashcardApp/Entities/TodayPlan.swift` (`totalReviewedToday`), điểm nối tối thiểu `FlashcardApp/Modules/Discover`, `FlashcardApp/Resources/Localizable.xcstrings`, và unit test liên quan.

## 1. Đã làm gì

1. **Hero đầu Today một CTA duy nhất (`TodayFocusHeroView`, `TodayPresenter.makeFocusHero`)**
   - Rút gọn màn Today từ **16 khối xếp chồng** xuống còn **3 khối nội dung + banner quảng cáo cuối màn**: Hero trọng tâm → Mục tiêu ngày + Streak → Rail Day Journey mỏng → `AdsBannerView`.
   - Khi có thẻ FSRS cục bộ đến hạn (`plan.kind` là `.due` hoặc `.returning`, `N = plan.dueCount > 0`): hiển thị `"Hôm nay: N thẻ đến hạn · ~M phút"` cùng nút **"Bắt đầu"** lớn dẫn thẳng vào phiên ôn thật (`CardStudyWireframe` với `deckID` và `sessionCardIDs`).
   - **Công thức ước lượng thời gian `M` từ `N` (`TodayFocusEstimate`)**:
     - Giả định `secondsPerCard = 8` giây/thẻ.
     - `N <= 0` → `0` phút (không hiển thị thời lượng).
     - `N > 0` → `max(1, Int(ceil(Double(N * 8) / 60.0)))` (tối thiểu 1 phút; ví dụ 1–7 thẻ → ~1 phút, 8–15 thẻ → ~2 phút, 23 thẻ → ~4 phút, 60 thẻ → ~8 phút).
   - Khi `N = 0` (`.doneToday` / `.nothingDue`): hiển thị trạng thái **"Đã xong hôm nay"** kèm gợi ý học bài tiếp theo từ tiến độ bài học thật (`TodayLessonSlot`: tiếp tục bài đang dở, mở bài tiếp theo, hoặc chọn bài theo cấp độ), giữ liên kết phụ nhẹ **"Luyện thêm"** để ôn bộ thẻ nếu muốn.
   - Khi bộ thẻ mới chưa ôn lần nào (`.practice`): hiển thị trung thực `"Hôm nay: N thẻ cần luyện · ~M phút"` + nút **"Bắt đầu"** (không gọi thẻ chưa học là "đến hạn"). Khi chưa có bộ thẻ (`.noDeck`) hoặc nhiều bộ chưa chọn (`.chooseDeck`), hiển thị CTA rõ ràng ("Tạo bộ thẻ" / "Chọn bộ thẻ") và gợi ý học bài tiếp theo.
   - Khi đọc dữ liệu cục bộ lỗi (`phase == .failed`): ẩn Hero, Mục tiêu ngày và Day Journey, chỉ hiện `TodayFailureView` + nút thử lại (không bao giờ hiển thị số 0 giả).

2. **Một thước đo ngày duy nhất (`TodayDailyGoalView`, `TodayDailyGoalRingView`, `TodayPresenter.makeDailyGoal`)**
   - Hợp nhất tiến độ ngày vào 1 thẻ duy nhất gồm: vòng tròn mục tiêu ngày (`thẻ đã ôn hôm nay / mục tiêu ngày`, lấy từ `plan.totalReviewedToday` — tổng số lượt ôn thật trong `TodayBusinessDay` trên mọi bộ thẻ của `ownerKey`, luôn giữ `>= plan.progress.saved` — và `TodayBudget(minutes: plan.budgetMinutes).itemLimit` thật, có nút đổi thời lượng phiên `3 / 5 / 10 phút` dùng `AppLanguage.current.locale`) + huy hiệu **streak** thật từ `AccountStreak` khi đã đăng nhập và `days > 0` (ẩn hoàn toàn khi là khách/chưa tải được/`days <= 0`, không bịa streak).
   - Gỡ bỏ hiển thị **XP riêng** (`TodayDayHeroView`, `TodayDayFooterView`) và **Quest checklist** (`TodayQuestCardView`) khỏi `TodayViewController` (giữ nguyên file mã nguồn của các module để không phá vỡ nơi khác và test hiện có).

3. **Day Journey thu thành rail mỏng (`TodayDayLineView(style: .slim)`)**
   - Thu gọn thành một thanh rail mỏng đặt ngay dưới khối Mục tiêu ngày: giữ huy hiệu `JY`, huy hiệu ngày lễ khi có, bộ đếm `X/8 済` (không XP) và 8 trạm cuộn ngang kèm dấu `済`.
   - Bỏ thẻ `TodayStationActionCardView` cạnh tranh CTA; chạm trực tiếp vào bất kỳ trạm nào trên rail vẫn chọn và mở thẳng trạm đó (`selectDayStation` + `startDayStation`) như cũ.

4. **Đẩy khối phụ khỏi Today sang Discover**
   - `levelsRow`: đã có sẵn trong `DiscoverFeature.levels` (`HomeWireframe`), gỡ khỏi Today.
   - `Scenario` (`TodayScenarioBannerView`): thêm `DiscoverFeature.scenarios` trong `DiscoverFeature.swift` và điều hướng `ScenarioListWireframe()` trong `DiscoverWireframe.swift`; gỡ khỏi Today.
   - `LifeHub` và `Radar`: ẩn khỏi Today (xem mục GAP bên dưới).

5. **Banner quảng cáo, bản địa hóa & khả năng tiếp cận**
   - Giữ nguyên `AdsBannerView` ở cuối màn và vòng đời `AdsService.shared.prepare(from:)` / `adBanner?.refresh()`.
   - Bổ sung 18 khóa `NSLocalizedString` đủ **vi / en / ja** trong `FlashcardApp/Resources/Localizable.xcstrings`.
   - Tôn trọng **Reduce Motion** (tắt animation vòng tiến độ / pulse / confetti), **Dynamic Type** (tự động đổi trục stack ở cỡ chữ Accessibility, font scale chuẩn) và **VoiceOver** (`accessibilityLabel`, `accessibilityTraits`, `accessibilityIdentifier`).

## 2. Kiểm chứng & số liệu thực tế

- **Build & Unit Tests (focused suites)** trên Simulator (`FlashcardApp-Local`, `CODE_SIGNING_ALLOWED=NO`, `-derivedDataPath /tmp/dd-todayfocus`):
  - Lệnh: `xcodebuild test -project FlashcardApp.xcodeproj -scheme FlashcardApp-Local -destination "platform=iOS Simulator,id=29D08734-11CA-4305-82CA-7891EA9584BC" -derivedDataPath /tmp/dd-todayfocus -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO` với 11 suite:
    `TodayFocusTests`, `TodayPresenterTests`, `TodayPresenterStreakTests`, `TodayPresenterRadarTests`, `TodayDayJourneyTests`, `TodayInteractorTests`, `TodayPlannerTests`, `TodayQuestTests`, `TodayStreakStripTests`, `DiscoverPresenterTests`, `LocalizationTests`.
  - **Kết quả đo được:** **173/173 test PASS, 0 failures** (`TEST SUCCEEDED`, 2.237s). Chạy thêm `StudyOverviewTests` + `StudySnapshotTests`: **18/18 PASS** (`0.151s`), và `bash scripts/tests/environment-validation.sh`: **26/26 PASS**.
  - Bao gồm `TodayFocusTests` (7 test) + regression test trong `TodayPlannerTests` và `TodayInteractorTests`: chứng minh `P1-01` không còn reset mục tiêu ngày về `0/15` khi tạo bộ thẻ thứ 2 (`.chooseDeck`) hoặc chuyển sang bộ thẻ khác trong cùng `TodayBusinessDay`, không đếm nhầm người học khác hay mốc thời gian tương lai, reset đúng ở mốc 4:00 sáng, chặn `AccountStreak(days: 0)`, và kiểm chứng số ít/số nhiều tiếng Anh (`N = 1` / `N = 2`) cùng `vi`/`ja`.
  - `LocalizationTests`: PASS toàn bộ (12/12, xác nhận đủ 3 ngôn ngữ `en/vi/ja`, đúng placeholder, tiếng Nhật có ký tự kana/kanji).
- **Ảnh chụp màn hình Simulator (trước / sau, cỡ chữ mặc định, tiếng Việt `-AppleLanguages (vi)`):**
  - Trước: `docs/plans/council-night-2026-12-07/shots/today-before.png` (`iPhone 17e`, Dark appearance — hiển thị hero chào mừng `+0 XP`, Day Line lớn và `TRẠM HIỆN TẠI` che khuất CTA ôn tập).
  - Sau: `docs/plans/council-night-2026-12-07/shots/today-after.png` (`Glass Lane iPhone 17`, Light appearance với `-SeedCardsFixture -SeedDueReviewFixture` — hiển thị đúng 3 khối gọn trên màn hình đầu: Hero `"Hôm nay: 4 thẻ đến hạn · ~1 phút"` + nút `"▶ Bắt đầu"`, Mục tiêu ngày `0/15`, Rail Day Journey mỏng `0/8 済` không cắt chữ, 5 tab giữ nguyên).

## 2b. Sửa lỗi theo `REVIEW-todayfocus.md` (Fix P1 + P2 rẻ)

- **`P1-01` (Đã sửa):** Thêm `TodayPlan.totalReviewedToday` được tính trong `TodayPlanner.plan` từ `attemptsToday.count` (tổng lượt ôn trong `TodayBusinessDay` cho `ownerKey` trên mọi bộ thẻ, tính trước các nhánh return sớm `.noDeck`/`.chooseDeck`, và giữ nguyên khi `DayJourneyReviewProgress` bảo toàn qua nửa đêm). `TodayPresenter.makeDailyGoal` và dòng trạng thái `.doneToday` của `makeFocusHero` đọc `max(0, max(plan.totalReviewedToday, plan.progress.saved))`, giữ nguyên hợp đồng `plan.progress.saved` theo từng bộ thẻ. Thêm 3 bộ regression test trong `TodayPlannerTests`, `TodayInteractorTests` (end-to-end Realm), và `TodayFocusTests`.
- **`P2-02` (Đã cập nhật ảnh `today-after.png`):** Chụp lại `shots/today-after.png` với `-SeedCardsFixture -SeedDueReviewFixture` hiển thị trực tiếp trạng thái có thẻ đến hạn (`"Hôm nay: 4 thẻ đến hạn · ~1 phút"` + `"▶ Bắt đầu"`).
- **`P2-03` (Đã sửa phần trong phạm vi):**
  - Bổ sung `variations.plural` / `substitutions` cho 4 khóa tiếng Anh (`"Today: %1$lld due cards · ~%2$lld min"`, `"Today: %1$lld cards to practise · ~%2$lld min"`, `"Reviewed %lld cards today."`, `"Session of %1$lld cards · %2$lld more waiting"`) với cấu trúc đồng bộ `en`/`vi`/`ja` trong `Localizable.xcstrings` (`N = 1` hiển thị `"1 due card"` / `"1 card"`).
  - Sửa `TodayDailyGoalView.updateBudgetButton()` dùng `String(format: ..., locale: AppLanguage.current.locale, currentBudgetMinutes)`.
  - Chặn `streak.days > 0` trong `TodayPresenter.makeDailyGoal` để không bao giờ hiện `"0-day streak"`.
- **`P2-01` & `FlashcardAppUITests` (Giữ lại ghi nhận khi merge):** Thống nhất hằng số tốc độ `8s/thẻ` vs `TodayBudget.assumedSecondsPerItem = 20` và cập nhật `FlashcardAppUITests` nằm ngoài phạm vi sửa nhỏ của lane, ghi nhận để đồng bộ khi hợp nhất nhánh.

## 3. GAP & NOT_VERIFIED (trung thực)

- **GAP — LifeHub (`TodayLifeHubView`) chưa có chỗ độc lập trên Discover:** Repo chưa có màn hình danh sách LifeHub độc lập (chỉ có `LifeLessonWireframe` cho từng bài lẻ và strip nhúng trên Today). Theo quy tắc không tự tạo màn mới, đã ẩn `TodayLifeHubView` & `TodayDateHeaderView` khỏi Today và giữ nguyên `TodayLifeHubLoader` để các trạm trên rail Day Journey (`commute`, `lunch`, `shopping`) vẫn dùng nội dung thật khi có dữ liệu live.
- **GAP — Daily Radar (`TodayRadarCardView`) chưa có chỗ tự tải trên Discover:** `DailyRadarCardViewController` yêu cầu truyền sẵn một `DailyRadarItem` đã tải, chưa có màn hình độc lập trên Discover. Theo quy tắc không tự tạo màn mới, đã ẩn `TodayRadarCardView` khỏi Today; thẻ Radar thật vẫn truy cập được qua trạm buổi tối (`.evening`) trên rail Day Journey.
- **GAP — UI Tests cũ (`FlashcardAppUITests`):** Các file trong `FlashcardAppUITests/` (nằm ngoài phạm vi sửa `Modules/Today` + điểm nối `Discover`) còn tham chiếu tới các identifier cũ trên Today (`today_levels_row`, `today_scenarios`, `today_life_hub`, `today_radar_card`, `today_station_cta`). Cần cập nhật đồng bộ khi hợp nhất nhánh và chạy với backend local bật.
- **NOT_VERIFIED:**
  - `FlashcardAppUITests` trên Simulator (chưa chạy vì không có backend local chạy trong phiên này và nằm ngoài phạm vi sửa).
  - Thiết bị iPhone thật, VoiceOver thực tế trên thiết bị, ma trận cỡ chữ Accessibility lớn / Dark+Light cho tất cả 3 ngôn ngữ, và hiển thị AdMob banner thực tế trong môi trường mạng có quảng cáo.
  - Màn Today thực tế với tài khoản đang đăng nhập có streak server trên Simulator (đã xác minh logic & render qua unit test `TodayFocusTests` với dữ liệu `TodayPlan` và `AccountStreak`; trạng thái bộ thẻ có thẻ FSRS đến hạn đã được xác minh và chụp lại tại `shots/today-after.png`).
