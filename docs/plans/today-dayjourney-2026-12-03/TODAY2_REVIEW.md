# Báo cáo Review Đối kháng Độc lập — Today "Day Journey" Redesign (Carbon)

- **Ngày kiểm toán:** 2026-12-04 (JST)
- **Reviewer:** Carbon (Adversarial Reviewer — kiểm chứng độc lập từ mã nguồn, XCTest và ảnh chụp thực tế)
- **Implementer:** Neon (`891244e` trên nhánh `today-dayjourney-2026-12-03`, base `main` @ `f128562`)
- **Worktree:** `/Users/thanhnguyen/Documents/Develop/FlashcardApp-sync-today2`
- **Thiết bị Simulator thực thi:** `iPhone 17` (`AAEE78CE-966D-4502-B637-C4A5C83CDC36`, iOS `27.2`, Light & Dark mode, cỡ chữ hệ thống mặc định). *Lưu ý hạ tầng:* Kiểm tra trực tiếp bằng `xcodebuildmcp simulator list` xác nhận máy host chỉ cài runtime iOS `27.2` (`iPhone 17`, `iPhone 17e`, `iPhone Air`, `iPhone 18 Pro`, `iPhone 18 Pro Max`), **không có** thiết bị tên `iPhone 17 Pro` hay runtime `iOS 26.4`.
- **Kết luận tổng quát:** **`VERDICT=CHƯA ĐẠT`** — Phát hiện **`2 P0`** (bịa số lượng thẻ/thời lượng hiển thị ở trạm `午後` và hiện số `0` giả khi lỗi đọc Realm `.failed`), **`3 P1`** (lệch mốc ranh giới ngày `00:00` vs `04:00` lúc nửa đêm, tự đóng dấu `済` không cần hoàn thành thật & lệch trạng thái với Quest, thanh tiến độ xanh lá tô giả 100% qua trạm `.missed` kèm nhân đôi khối Hero & banner AdMob che nút CTA), và đã tự sửa nhanh, an toàn **`4 P2`** (`FIXED=4`).

---

## 1. Đối chiếu 8 Hạng mục Kiểm tra Bắt buộc

| # | Hạng mục kiểm tra | Trạng thái | Kết quả kiểm chứng độc lập từ code, XCTest & ảnh chụp |
|---|---|---|---|
| **1** | **Concept fidelity** (đủ 8 trạm, `DaypartProvider` injectable, logic `done`/`current`/`upcoming`/`missed`) | **ĐẠT MỘT PHẦN (`P1-01`)** | Có đủ 8 trạm (`wake`, `commute`, `workAM`, `lunch`, `workPM`, `shopping`, `evening`, `windDown`), `DaypartProvider` (`SystemDaypartProvider` + `FixedDaypartProvider`) được tiêm từ `TodayWireframe.swift:33-38`. Ở mức lắp ghép tĩnh (`DayJourneyAssembler`), 4 trạng thái hoạt động đúng (kể cả `00:30` chọn `.windDown` và đánh dấu 7 trạm trước `.missed`). Tuy nhiên bị lệch mốc cắt ngày lúc `00:00–03:59` giữa Assembler (`04:00`) và `UserDefaultsDayJourneyStore` (`00:00`) — xem **`P1-01`**. |
| **2** | **Dữ liệu thật** (due count, streak, XP từ store/Realm thật; số liệu bịa = `P0`) | **CHƯA ĐẠT (`P0-01`, `P0-02`)** | Streak lấy từ `TodayStreakLoader` + `RealmReviewHistoryStore` (ẩn khi khách/0 ngày); bài học từ `RealmLessonProgressStore`; Radar từ `TodayRadarLoader`. **Tuy nhiên phát hiện 2 lỗi `P0` vi phạm trung thực dữ liệu:** (1) `TodayDayJourney.swift:374-382` dùng `max(activeCards.count, 5)` bịa `"Luyện 5 thẻ"` cho bộ thẻ chỉ có 2 thẻ hoặc bộ đã học hết `0 due`, ghi nhãn `"thẻ đến hạn FSRS"` bằng `sessionCards.count` thay vì `plan.dueCount`, và báo giả `"Tạo bộ thẻ FSRS đầu tiên"` khi người học đã có nhiều bộ thẻ (`.chooseDeck`); (2) khi lỗi đọc Realm (`phase == .failed`), Today vẫn hiển thị `0/8 済 · +0 XP` và `0%`. |
| **3** | **Hiệu ứng & Reduce Motion** (confetti, stamp `済`, tàu di chuyển, hero đổi theo daypart, tôn trọng Reduce Motion) | **ĐẠT CƠ BẢN (có lưu ý ở `P1-02`)** | Cả 5 hiệu ứng đều có thật trong `TodayDayJourneyView.swift` & `TodayStreak.swift`: `CAEmitterLayer` bắn confetti (`:310-328`), dấu đỏ `済` nảy bằng `CASpringAnimation` (`:409-413`), biểu tượng tàu `tram.fill` trượt spring + cuộn ngang căn giữa (`:295-306`), Hero đổi 4 dải màu + biểu tượng trời kèm `CABasicAnimation(keyPath: "colors")` (`:148-165`), và **mọi animation đều kiểm tra `!UIAccessibility.isReduceMotionEnabled`**. Hạn chế liên đới thuộc `P1-02`: hoàn thành phiên học từ `TodayHeroView` / `TodayQuestCardView` / `TodayRadarCardView` bên dưới không đặt `justCompletedStationID` nên không nổ confetti. |
| **4** | **Hoà nhập khối cũ** (quest checklist, streak, resume card còn hoạt động, không nhân đôi tính năng) | **CHƯA ĐẠT (`P1-02`, `P1-03`)** | `TodayQuestCardView`, `TodayStreakView`, `TodayResumeCardView` vẫn hoạt động và toàn bộ test cũ đều pass. Tuy nhiên **bị nhân đôi & lệch trạng thái**: (1) `TodayStationActionCardView` / `TodayDayLineView` (`0/8 済`) và `TodayQuestCardView` (`Đã xong 0/3`) cùng theo dõi tiến độ ngày trên một màn nhưng lưu ở 2 store riêng, bấm `"✓ 済"` trên trạm không cập nhật Quest; (2) giữ nguyên `TodayHeroView` (khối indigo lớn) bên dưới `TodayDayHeroView` + `TodayStationActionCardView` tạo ra **2 khối Hero cạnh tranh trực diện** (thậm chí mâu thuẫn `"Tạo bộ thẻ"` vs `"Chọn bộ thẻ"` ở `review_1430_scrolled_light.png`). |
| **5** | **Localization (`vi`/`en`/`ja` + `LocalizationTests`)** | **ĐẠT (đã sửa thêm `P2-01`, `P2-03`)** | Kiểm tra tự động toàn bộ `135` khoá chuỗi liên quan trong `Localizable.xcstrings` và chạy thực tế `LocalizationTests` trên Simulator: **10/10 PASS** (`en`, `vi`, `ja` đầy đủ, đúng placeholder và bảng chữ cái). Đã sửa thêm lỗi `P2-01` lặp đúp câu chào/tên trạm khi giao diện chọn Tiếng Nhật và `P2-03` định dạng số XP/`%` theo `AppLanguage.current.locale`. |
| **6** | **Full Unit Test Suite + ≥ 3 Test Đối kháng Mới** | **ĐÃ CHẠY ĐẦY ĐỦ (`1631/1647` pass)** | Đã viết **6 test đối kháng mới** trong `FlashcardAppTests/TodayDayJourneyTests.swift` bao phủ đủ `(a)` nửa đêm `00:30`, `(b)` user không có deck & user có deck `0 due`, `(c)` đổi giờ hệ thống qua 2 daypart (`07:30 .dawn → 12:30 .day → 21:30 .night`), tiếng Nhật + streak đã tính, và `phase == .failed`. Chạy full `FlashcardAppTests`: **1647 discovered — 1631 passed, 2 failed (đúng 2 test đối kháng bắt `P0-01` & `P0-02`), 14 skipped**. |
| **7** | **Screenshots & Đánh giá chất lượng thị giác** | **ĐÃ CHỤP BỔ SUNG & ĐÁNH GIÁ (`P1-03`)** | Bộ ảnh gốc của implementer chỉ có 3/4 daypart (`dawn`, `day`, `night` — thiếu hẳn `.dusk` `17:00–20:00`) và 2 ảnh (`after_0730_dawn_light.png`, `after_2130_night_dark.png`) bị **AdMob Test Banner nền trắng đè kín nút CTA chính**. Reviewer đã tự chụp bổ sung 5 ảnh sạch quảng cáo (`review_*.png`) bao gồm `.dusk` `18:15`, `14:30` + cuộn dọc, `07:30` Light và `21:30` Dark. Nhận xét thị giác chi tiết ở Mục 4. |
| **8** | **Regression, Dependencies & File rác** | **ĐẠT 100%** | `Package.resolved` không đổi (`0` dependency mới); không đụng `RealmService` (giữ nguyên schema `8`), `Networks`, `Entities`, `DataManager` hay 4 tab còn lại (`Dictionary`, `Card`, `Discover`, `Setting`). `sh scripts/tests/environment-validation.sh`: **26/26 passed**. Không có file rác trong diff. |

---

## 2. Chi tiết Các Phát hiện Lỗi (`P0` / `P1` — Ghi rõ, Không Tự sửa Lan man)

### 🔴 P0 — Vi phạm Trung thực Dữ liệu (Data Honesty)

#### `P0-01` — Bịa số thẻ `"5 thẻ"` / thời lượng `"3 phút"` ở trạm `午後`, ghi sai số thẻ đến hạn khi có backlog, và báo giả `"chưa có bộ thẻ"` khi người dùng có nhiều bộ thẻ
- **Vị trí:** `FlashcardApp/Modules/Today/TodayDayJourney.swift:371-382`
- ** Đoạn mã gây lỗi:**
  ```swift
  case .workPM:
      if let deckID, let plan = input.plan {
          let m = plan.estimatedMinutes ?? 3
          let g = plan.dueCount > 0
              ? String.localizedStringWithFormat(t("%1$lld min · %2$lld FSRS cards due"), m, sessionCards.count)
              : String.localizedStringWithFormat(t("%1$lld min · Practise %2$lld cards"), m, max(activeCards.count, 5))
          ...
      } else {
          (mins, goal, sub, cta, src, act) = (3, t("3 min · Create your first FSRS deck"), ..., t("Create a deck"), .onboarding, .createDeck)
      }
  ```
- **3 kịch bản sai lệch dữ liệu thực tế:**
  1. **Hardcode sàn `max(activeCards.count, 5)` và `plan.estimatedMinutes ?? 3` bịa số liệu giả:**
     - Khi người học có bộ thẻ thật gồm **2 thẻ** và `dueCount == 0` (chưa học hoặc đã học xong hết, `plan.kind == .nothingDue`, `activeCards.count == 0` hoặc `2`), trạm `午後` hiển thị **`"3 phút · Luyện 5 thẻ"`** (hoặc `"1 phút · Luyện 5 thẻ"`) — bịa ra con số **5 thẻ** không tồn tại trong Realm. (Đã chứng minh bằng test đối kháng RED `test_adversarial_userWithZeroDueTwoCardDeckNeverShowsFabricatedFiveCardCount`).
     - Khi người học có bộ thẻ **12 thẻ** đã học hết (`unseenCount == 0`, `dueCount == 0` → `activeCards == []`), nút CTA truyền `cardIDs: nil` (mở học cả 12 thẻ) nhưng tiêu đề vẫn bịa cứng `"3 phút · Luyện 5 thẻ"`.
  2. **Đánh tráo số thẻ của 1 phiên ngắn (`sessionCards.count`) thành tổng `"thẻ đến hạn FSRS"`:**
     - Khi người học có `plan.dueCount = 40` thẻ đến hạn và chọn ngân sách 3 phút (`sessionCards.count = 9`, `backlog = 31`), trạm `午後` hiển thị **`"3 phút · 9 thẻ đến hạn FSRS"`** (che giấu 31 thẻ đang quá hạn và mâu thuẫn với `TodayHeroView` ghi `"9 trong 40 cần ôn"` ngay bên dưới; nếu `sessionCards` rỗng sẽ in `"0 thẻ đến hạn FSRS"`).
  3. **Báo giả `"Tạo bộ thẻ FSRS đầu tiên"` khi người học đã có ≥ 2 bộ thẻ (`plan.kind == .chooseDeck`):**
     - Khi người dùng có nhiều bộ thẻ nhưng chưa chọn bộ mặc định (`plan.kind == .chooseDeck` → `plan.deckID == nil`, đúng như fixture `-SeedCardsFixture` có 3 bộ / 15 thẻ), nhánh `else` hiển thị **`"3 phút · Tạo bộ thẻ FSRS đầu tiên" → "Tạo bộ thẻ"`**, đối nghịch trực tiếp với `TodayHeroView` ngay bên dưới đang hiển thị **`"Hôm nay học bộ thẻ nào?" → "Chọn bộ thẻ"`** (xem ảnh bằng chứng `shots/review_1430_scrolled_light.png`).
- **Hướng sửa đề xuất:** Phân nhánh đầy đủ theo `plan.kind` giống `TodayPresenter.makeState` và `TodayQuestAssembler`: với `.chooseDeck` hiển thị hành động chọn bộ thẻ (`changeDeck`); với `.nothingDue`/`.doneToday` khi `activeCards.isEmpty` dùng đúng `plan.cardCount` thật (hoặc không hiển thị con số giả) và ước lượng phút từ `TodayBudget.estimatedMinutes(forItems:)`; với `.due`/`.returning` hiển thị rõ `sessionCards.count` trên tổng `plan.dueCount` khi `plan.backlog > 0`; bỏ hoàn toàn `max(..., 5)`.

#### `P0-02` — Khi không đọc được dữ liệu Realm (`TodayViewState.phase == .failed`), màn Today vẫn dựng Day Journey với các con số `0` giả (`0/8 済 · +0 XP`, `0%`) và thanh onboarding người mới
- **Vị trí:** `FlashcardApp/Modules/Today/TodayPresenter.swift:283-291, 319-337`; `FlashcardApp/Modules/Today/TodayViewController.swift:168-206`
- **Mô tả:** Hợp đồng kiến trúc của Today ghi rõ tại `TodayPresenter.swift:97` & `TodayInteractor.swift:11`: khi đọc tiến độ thất bại (`phase == .failed`), tuyệt đối **không được hiển thị số 0** (*"The saved progress could not be read. Never shown as zeros."*). Tuy nhiên trong khối `catch` của `reload()`, `publish(_:)` vẫn gọi `DayJourneyAssembler.assemble(...)` với `plan = nil`. Kết quả là `TodayDayHeroView` (`0/8 済 · +0 XP` + `"Chọn cấp độ JLPT để bắt đầu ngay"`), `TodayDayLineView` (`0/8 済`), `TodayStationActionCardView` và `TodayDayFooterView` (`0%`) vẫn hiện đầy đủ phía trên `TodayFailureView`, làm người dùng tưởng dữ liệu học đã bị xoá về `0`. (Đã chứng minh bằng test đối kháng RED `test_adversarial_failedProgressReadMustNotDisplayDayJourneyZeros`).
- **Hướng sửa đề xuất:** Trong `TodayPresenter.publish(_:)`, đặt `state.dayJourney = state.phase == .failed ? nil : DayJourneyAssembler.assemble(...)` (tương tự cách ẩn `heroView` khi `.failed`).

---

### 🟠 P1 — Lỗi Logic Ranh giới Ngày, Đồng bộ Trạng thái & Chất lượng Thị giác

#### `P1-01` — Lệch mốc cắt ngày lúc nửa đêm `00:00–03:59` giữa `DayJourneyAssembler` (`04:00`) và `UserDefaultsDayJourneyStore` (`00:00`), kèm đánh dấu `.missed` sớm ở khung chồng lấn `07:30–08:29`
- **Vị trí:** `FlashcardApp/Modules/Today/TodayDayJourney.swift:193-195, 245, 259`
- **Mô tả:**
  1. `DayJourneyAssembler.currentStationID` coi `00:00–03:59` (`m < 240`) là phần kéo dài của đêm trước (trạm `.windDown`, các trạm `06:00–21:30` là `.missed`). Ngược lại, `UserDefaultsDayJourneyStore.doneKey` lại lưu theo `AccountStreak.dayKey(date, calendar: cal)` (cắt đúng `00:00`). Hệ quả: lúc `00:30`, mọi trạm người học đã đóng dấu `済` trước nửa đêm bị mất trắng về `0/8 済`; đồng thời nếu người học hoàn thành `.windDown` lúc `00:30` ngày `2026-12-04`, dấu `済` bị ghi vào ngày `2026-12-04`, làm sáng hôm đó (`07:30`) trạm tối `21:30` đã báo `済` sẵn.
  2. Trạm `起床` hiển thị khung giờ `06:00–08:30`, nhưng từ `07:30` (`m = 450 < 510`), do `currentStationID` chuyển sang `.commute` (`curIdx = 1`) và `stationStatus` kiểm tra `idx < curIdx`, trạm `起床` bị đổi sang `.missed` (`"Làm bù ngay"`) sớm 1 tiếng trước giờ kết thúc `08:30`.
- **Hướng sửa đề xuất:** Dùng chung một hàm `logicalJourneyDay(for:calendar:)` (lùi 4 giờ trước khi lấy `startOfDay`) cho `UserDefaultsDayJourneyStore` và hiển thị ngày của Day Journey, hoặc cắt nhất quán ở `00:00`; tại `stationStatus`, chỉ đánh dấu `.missed` khi `m >= station.endMinute` (hoặc `m < 240`).

#### `P1-02` — Đóng dấu `済` (+15 XP + confetti) không gắn với hoàn thành thật và lệch trạng thái với `TodayQuestCardView` / `TodayResumeCardView`
- **Vị trí:** `FlashcardApp/Modules/Today/TodayPresenter.swift:240-243, 270-277, 678-690, 698-705`; `FlashcardApp/Modules/Today/TodayDayJourneyView.swift:455-457`
- **Mô tả:**
  1. **Mở bài rồi bấm Back ngay vẫn được đóng dấu `済` và cộng `+15 XP`:** Các action `.openLesson`, `.openLifeLesson`, `.openBundledLesson` đặt `requiresCardSave = false`. Người học bấm mở bài học cấu trúc rồi thoát ra ngay (`lessonCompletedToday == false`), `viewWillAppear -> reload()` vẫn đánh dấu trạm `済` và nổ confetti, trong khi `TodayResumeCardView` & `TodayQuestCardView` ngay bên dưới vẫn báo bài chưa xong.
  2. **Rò `syncObserver` khi đang học thẻ làm mất dấu `済` thật:** `TodayPresenter` lắng nghe `SyncCoordinator.didSyncNotification` suốt vòng đời mà không tạm ngưng khi rời màn; nếu đồng bộ nền chạy xong lúc người dùng đang ở trong `CardStudyViewController` (chưa lưu thẻ nào), `reload()` tiêu thụ sớm `pendingLaunchedStation = nil`, khiến khi học xong quay ra lại không được đóng dấu `済` hay bắn confetti.
  3. **Nút thủ công `"✓ 済"` cho phép đánh dấu xong cả trạm tương lai (`.upcoming`) và lệch hẳn với `TodayQuestCardView`:** Lúc `07:30` sáng vẫn bấm `"✓ 済"` được cho trạm `21:30` tối; bấm `"✓ 済"` ở `午後` / `午前` / `夕ごはん` làm Day Journey báo `ĐÃ XONG · 済` nhưng `TodayQuestCardView` bên dưới vẫn giữ `0/3`. Ngược lại, hoàn thành nhiệm vụ từ `TodayQuestCardView` / `TodayHeroView` / `TodayRadarCardView` không gán `justCompletedStationID` nên thiếu hiệu ứng ăn mừng trên Day Line.

#### `P1-03` — Thanh `railProgress` tô xanh hoàn thành giả qua các trạm `.missed`, nhân đôi khối Hero trên luồng cuộn, và `AdsBannerView` che khuất nút CTA chính
- **Vị trí:** `FlashcardApp/Modules/Today/TodayDayJourneyView.swift:291-296`; `FlashcardApp/Modules/Today/TodayViewController.swift:103, 127-138`
- **Mô tả:**
  1. `railProgress` dùng màu xanh hoàn thành Yamanote (`#80C241`) nhưng độ rộng lại tính theo `cIdx * step` (vị trí giờ hiện tại). Lúc `21:30` dù `0/8 済` (cả 7 trạm trước đều bị bỏ lỡ `.missed`), thanh tiến độ vẫn xanh rực 100% chiều dài tuyến (`after_2130_night_light.png`, `review_2130_night_dark.png`).
  2. Giữ nguyên `TodayHeroView` (panel indigo lớn) bên dưới `TodayDayHeroView` + `TodayStationActionCardView` làm xuất hiện 2 khối Hero lớn cạnh tranh nhau trên cùng màn hình (`review_1430_scrolled_light.png`).
  3. Khi quảng cáo bật (mặc định khi không có `-disableAds`), `AdsBannerView` neo cố định ở đáy màn hình đè kín hàng nút CTA chính của `TodayStationActionCardView` ở vị trí mở màn đầu tiên (`after_0730_dawn_light.png`, `after_2130_night_dark.png`), buộc người dùng phải cuộn mới thấy nút bấm.

---

## 3. Các Lỗi Nhỏ `P2` Đã Tự Sửa An Toàn (`FIXED=4`) và Ghi Nhận Thêm

### Đã sửa trực tiếp trong đợt review (`FIXED=4`)
1. **`P2-01` — Tránh lặp đúp câu chào & tên trạm khi giao diện đặt Tiếng Nhật (`ja`):**
   - *Trước sửa:* Khi `AppLanguage.current == .japanese`, `TodayDayHeroView` hiện 2 dòng `"おはようございます"` liên tiếp (hoặc `"おはようございます、Minhさん"` rồi `"おはようございます, Minh"`), nút trạm hiện `"起床"` đè trên `"起床"`, và thẻ hành động hiện `"昼ごはん · 昼ごはん"`.
   - *Đã sửa (`TodayDayJourney.swift:306, 416-429`, `TodayDayJourneyView.swift:156, 398, 502`):* Ẩn dòng chào phụ khi `language == .japanese`, ẩn nhãn phụ trùng lặp trên node (giữ nguyên chiều cao cột bằng `alpha = 0`), và gộp tiêu đề thẻ hành động khi `localizedTitle == japaneseTitle`.
2. **`P2-02` — Giải phóng `selectedStationID` cũ khi đồng hồ thực chuyển sang trạm mới:**
   - *Trước sửa:* Nếu người học chạm xem thử một trạm bất kỳ buổi sáng (`selectDayStation`), biến `selectedStationID` bị giữ mãi khiến buổi trưa/tối khi app nhận `significantTimeChangeNotification` / `willEnterForegroundNotification`, tàu và thẻ CTA vẫn kẹt ở trạm cũ thay vì đi theo `currentStationID` mới.
   - *Đã sửa (`TodayPresenter.swift:200, 319-328`):* Theo dõi `lastCurrentStationID`; khi `currentStationID` thực tế chuyển sang trạm khác, tự động đặt lại `selectedStationID = nil` để tàu và thẻ CTA bám theo giờ mới.
3. **`P2-03` — Bổ sung `InsetPillLabel` chuẩn padding dọc/ngang và định dạng số XP/`%` theo `AppLanguage.current.locale`:**
   - *Trước sửa:* `rhythmPill`, `xpPill`, `statusBadge`, `recTag` dùng `UILabel` trần độn dấu cách `"  ...  "` (`top/bottom = 0pt`), làm dấu nặng tiếng Việt (`TRẠM HIỆN TẠI`, `Nhịp ngày thường`) dính sát mép dưới capsule; số XP và `%` nối chuỗi trực tiếp không qua `AppLanguage.current.locale` (`AGENTS.md` #12).
   - *Đã sửa (`TodayDayJourneyView.swift:3-17, 29-30, 178-181, 440, 498-501, 560-574`):* Tạo `InsetPillLabel` (`insets: 3, 8, 3, 8`) và định dạng số bằng `.formatted(.number.locale(AppLanguage.current.locale))`.
4. **`P2-04` — Không nhắc giữ chuỗi buổi tối khi chuỗi tài khoản hôm nay đã được tính (`streak.countsToday == true`):**
   - *Trước sửa:* `DayJourneyAssembler.buildFooter` (`TodayDayJourney.swift:454`) vẫn hiện `"Giữ chuỗi N ngày tối nay nhé"` kể cả khi `streak.countsToday == true`.
   - *Đã sửa (`TodayDayJourney.swift:456`):* Ràng buộc `if let streak, streak.days > 0, !streak.countsToday`.

### Ghi nhận `P2` còn lại (không tự sửa để tránh mở rộng phạm vi)
- **Cắt chữ ở hai rìa ngang `TodayDayLineView`:** `UIScrollView` chưa có `CAGradientLayer` mask mờ 12pt ở hai mép trái/phải nên nhãn trạm nằm mấp mé rìa thẻ bị cắt ngang chữ (`:ごはん`, `Chiều ôn FSRS -> CI`).
- **Câu chào mùa đông cố định ở fallback `.wake`:** `TodayDayJourney.swift:345, 483` dùng cố định mẫu câu mùa đông (`winter morning phrase` / `今朝は冷えますね`) quanh năm thay vì đổi theo `month` như `seasonalContext(month:)`.
- **Dọn khoá `UserDefaults` cũ:** `UserDefaultsDayJourneyStore` lưu mảng trạm theo ngày `yyyy-MM-dd` (~50 byte/ngày), lâu dài nên dọn các khoá cũ hơn 30 ngày.

---

## 4. Đánh giá Thẳng thắn Chất lượng Thị giác (Screenshots Before/After & 4 Dayparts)

### Bộ ảnh trong `docs/plans/today-dayjourney-2026-12-03/shots/`
- **Ảnh của implementer (5 ảnh):** `before_today_light.png`, `after_0730_dawn_light.png`, `after_1230_day_light.png`, `after_2130_night_light.png`, `after_2130_night_dark.png`.
  - *Phát hiện thiếu & lỗi ảnh:* Thiếu hoàn toàn daypart **`.dusk` (`17:00–20:00`)**; `after_0730_dawn_light.png` và `after_2130_night_dark.png` chụp khi chưa tắt quảng cáo test nên bị khung trắng `"AdMob Adaptive Banner — Test mode"` che mất toàn bộ nút CTA chính; chưa có ảnh cuộn kiểm tra các khối cũ bên dưới.
- **Ảnh do Reviewer tự chụp bổ sung với `-disableAds` + sau khi sửa `P2` (5 ảnh):**
  - `review_0730_dawn_light.png` — `07:30` Bình minh (`.dawn`, Light, lộ rõ trọn vẹn nút `"Shadowing trên tàu →"` & `"✓ 済"`).
  - `review_1430_workpm_light.png` & `review_1430_scrolled_light.png` — `14:30` Ban ngày (`.day`, trạm `午後` + ảnh cuộn lộ rõ mâu thuẫn `"Tạo bộ thẻ"` vs `"Chọn bộ thẻ"` và hai khối Hero).
  - `review_1815_dusk_light.png` — `18:15` Hoàng hôn (`.dusk`, gradient tím-đỏ cam `お疲れ様です`, trạm `買い物`).
  - `review_2130_night_dark.png` — `21:30` Ban đêm (`.night`, Dark Mode sạch không bị AdMob trắng chói che khuất).

### Nhận xét cụ thể: Bố cục, Khoảng trắng & Tương phản Dark Mode
1. **Bố cục (Layout):**
   - *Điểm tốt:* Chọn thanh ngang kiểu Yamanote (`TodayDayLineView`) thay vì danh sách dọc 8 hàng là hợp lý cho màn hình điện thoại — khi không có banner quảng cáo, 3 tầng `Hero → Tuyến 8 trạm → Thẻ hành động trạm hiện tại` nằm gọn trong khung nhìn đầu tiên (`852pt`), thứ bậc thị giác từ ngữ cảnh ngày xuống 1 hành động duy nhất rất rõ.
   - *Điểm chưa đạt:* (a) Khi có `AdsBannerView`, chiều cao tổng 3 khối vượt vùng nhìn còn lại khoảng `~70pt` làm nút hành động chính bị che khuất ngay lúc mở app; (b) hai mép trái/phải của `TodayDayLineView` cắt thẳng vào chữ và vòng tròn trạm lân cận mà không có vùng đệm mờ; (c) cuộn xuống gặp ngay `TodayHeroView` màu chàm đậm kích thước lớn gây cảm giác "hai màn hình Today ghép chồng lên nhau".
2. **Khoảng trắng & Typography (Whitespace):**
   - Nhịp khoảng cách ngoài (`16pt` gutter, `12pt` giữa Hero – Day Line – Action Card, `16pt` trước phần dưới) và padding trong thẻ (`16pt`) đều đặn, thoáng mắt hơn bản `before_today_light.png`.
   - Cỡ chữ câu chào tiếng Nhật Mincho `26pt` đặt cạnh biểu tượng mặt trời/mặt trăng mờ (`78×78pt`, `alpha 0.24`) cân đối, không đè chữ ở độ dài thông thường. Các nhãn capsule sau khi áp dụng `InsetPillLabel` (`P2-03`) đã hết tình trạng dính sát chân dấu nặng tiếng Việt.
3. **Độ tương phản Dark Mode (`review_2130_night_dark.png` vs `after_2130_night_dark.png`):**
   - *Đạt tốt:* Nút CTA chính trong Dark Mode dùng nền xanh lam sáng (`#9AB8F7`) + chữ tối đậm đạt tương phản cao, nổi bật rõ trên nền thẻ `#1C1C1E`; viền hổ phách của các trạm `.missed` và vòng xanh lá Yamanote của trạm `.current` tách biệt rõ.
   - *Cần cải thiện:*
     - Góc trên-trái của `TodayDayHeroView` ở `.night` (`#0F172E`) không có đường viền mảnh (`1pt separator/white 0.08`), nên gần như hoà lẫn vào nền đen `#000000` ngay dưới tiêu đề `"Hôm nay"`.
     - Ô ngày tháng `metaCard` dùng nền `UIColor.black.withAlphaComponent(0.18)` cố định: ở Light Mode (`.dawn`/`.day`/`.dusk`) tách lớp tốt, nhưng ở `.night` Dark Mode độ chênh sáng so với nền xanh đen rất thấp khiến khung bị chìm.
     - Chữ phụ `10pt` (`textSecondary`) của các trạm `.upcoming` bị nhân thêm `alpha = 0.62` (`TodayDayJourneyView.swift:388`), làm độ tương phản trên nền tối giảm xuống dưới chuẩn đọc thoải mái cho chữ cỡ `10pt`.

---

## 5. Kết quả Chạy Kiểm thử Thực tế (`FlashcardAppTests`)

- **Lệnh thực thi:**
  ```sh
  sh scripts/tests/environment-validation.sh
  xcodebuildmcp simulator test \
    --project-path /Users/thanhnguyen/Documents/Develop/FlashcardApp-sync-today2/FlashcardApp.xcodeproj \
    --scheme FlashcardApp-Local \
    --simulator-id AAEE78CE-966D-4502-B637-C4A5C83CDC36 \
    --extra-args CODE_SIGNING_ALLOWED=NO -only-testing:FlashcardAppTests -parallel-testing-enabled NO
  ```
- **Số liệu thực tế trên Simulator `iPhone 17` (`iOS 27.2`):**
  - **Tổng số test (`total`):** `1647`
  - **Passed:** `1631` (bao gồm `LocalizationTests`: `10/10` pass; toàn bộ suite cũ của Today & 4 tab còn lại: `100%` pass)
  - **Failed:** `2` — chính là **2 bài test đối kháng RED** do Reviewer bổ sung để khoá chặt bằng chứng `P0-01` và `P0-02`:
    1. `TodayDayJourneyTests.test_adversarial_userWithZeroDueTwoCardDeckNeverShowsFabricatedFiveCardCount` → bắt lỗi `workPM` bịa `'3 min · Practise 5 cards'` trên bộ thẻ 2 thẻ (`0 due`).
    2. `TodayDayJourneyTests.test_adversarial_failedProgressReadMustNotDisplayDayJourneyZeros` → bắt lỗi `TodayPresenter` vẫn trả `dayJourney` (`0 XP`, `0%`) khi `phase == .failed`.
  - **Skipped:** `14` (do điều kiện môi trường chạy `CODE_SIGNING_ALLOWED=NO` / offline, không phải lỗi mã nguồn: `5` test `KeychainAuthTokenManagerTests` cần entitlement Keychain có ký, `7` test `LiveProductionContractTests` opt-in bảo vệ server thật, `1` test `LocalBackendReviewSyncTests` và `1` test `SyncCoordinatorTests` live opt-in khi Go backend local tắt).
- **Danh sách 6 bài test đối kháng mới đã thêm trong `FlashcardAppTests/TodayDayJourneyTests.swift`:**
  1. `test_adversarial_midnight0030SelectsWindDownAndMarksEarlierStationsMissed` — **(a) PASS**
  2. `test_adversarial_userWithNoDeckRendersValidJourneyWithoutCrashOrFakeNumbers` — **(b - không có deck) PASS**
  3. `test_adversarial_userWithZeroDueTwoCardDeckNeverShowsFabricatedFiveCardCount` — **(b - có deck 2 thẻ, 0 due) FAIL (`P0-01`)**
  4. `test_adversarial_failedProgressReadMustNotDisplayDayJourneyZeros` — **(lỗi đọc store `.failed`) FAIL (`P0-02`)**
  5. `test_adversarial_changingSystemClockAcrossTwoDaypartsUpdatesHeroAndCurrentStation` — **(c - đổi giờ qua `.dawn → .day → .night`) PASS**
  6. `test_adversarial_japaneseLanguageAndCountedStreakAvoidRedundantCopy` — **(kiểm chứng sửa `P2-01` & `P2-04`) PASS**

---

VERDICT=CHƯA ĐẠT, P0=2, P1=3, FIXED=4, UNIT_TESTS=1631/1647
