# Today Tab Redesign — "Một ngày ở Nhật" (Day Journey)

- **Branch**: `today-dayjourney-2026-12-03` (base `main` `f128562`)
- **Scope**: Today tab only (`Modules/Today/`, `Interactors/TodayInteractor.swift`, `Resources/Localizable.xcstrings`, `FlashcardAppTests/TodayDayJourneyTests.swift`, `project.pbxproj`)
- **Architecture**: VIPER + UIKit, 5 tabs preserved, zero new dependencies, zero Realm schema changes.
- **Production Swift diff**: ~1,130 non-blank lines (1,255 total lines across new + edited Swift files, within the ~1,200 line budget).

---

## 1. Nguồn dữ liệu của từng trạm (Data Source Matrix)

Mọi trạm đều ưu tiên dữ liệu thật trên máy/API của người dùng trước; khi một loại nội dung chưa có nguồn dữ liệu thật (hoặc người dùng chưa có bộ thẻ / mất mạng), app rơi về **bundled phrases** (`DayJourneyPhraseBook` hoặc `SampleLifeContent` dựng bằng `LifeLessonDraft` và mở trên `LifeLessonWireframe` sẵn có — có TTS đọc tiếng Nhật, lưu từ vào bộ thẻ và bài luyện nhớ/trắc nghiệm).

| # | Trạm | Khung giờ | Nguồn ưu tiên (Real data) | Nguồn fallback (Bundled phrases) | Flow mở ra |
|---|---|---|---|---|---|
| 1 | **起床 Wake** | 06:00–08:30 | 3 thẻ đầu từ bộ thẻ đang học (`TodayPlan.sessionCardIDs` / `practiceCardIDs`, Realm/FSRS) | `DayJourneyPhraseBook.lesson(.wake)` — câu chào sáng mùa đông (`今朝は冷えますね`) | `CardStudyWireframe` / `LifeLessonWireframe` |
| 2 | **通勤 Commute** | 07:00–09:30 | Thẻ `.transit` live từ `TodayLifeHub` (`/api/life/feed`) | `DayJourneyPhraseBook.lesson(.commute)` — shadowing thông báo tàu Yamanote (`次は新宿。まもなく一番線に電車が参ります`) | `LifeLessonWireframe` |
| 3 | **午前 Work/Study AM** | 09:30–12:00 | Bài học có cấu trúc từ `TodayLessonSlot` (`.continueLesson` / `.next`, Realm `LessonProgressStore`) | `DayJourneyPhraseBook.lesson(.workAM)` — kính ngữ công sở (`ご確認いただけますか・承知いたしました`) | `LessonReaderWireframe` / `LifeLessonWireframe` |
| 4 | **昼ごはん Lunch** | 12:00–13:30 | Thẻ `.food` live từ `TodayLifeHub` | `SampleLifeContent` (`.food` — gọi món) | `LifeLessonWireframe` |
| 5 | **午後 Work/Study PM** | 13:30–17:30 | Phiên ôn **FSRS đến hạn chính** từ `TodayPlan` (Realm `ReviewHistoryStore` / `ReviewScheduler`) | Trạng thái onboarding tạo bộ thẻ đầu tiên (`NewDeckFlow`) | `CardStudyWireframe` / `NewDeckFlow` |
| 6 | **買い物 Shopping** | 17:30–19:30 | Thẻ `.shopping` live từ `TodayLifeHub` | `SampleLifeContent` (`.shopping` — thanh toán `税込・ポイントカード`) | `LifeLessonWireframe` |
| 7 | **夕ごはん・帰宅 Evening** | 19:30–21:30 | Thẻ `DailyRadarItem` thật từ `TodayRadarLoader` | `DayJourneyPhraseBook.lesson(.evening)` — mẫu câu về nhà & bữa tối (`ただいま・温かいスープ`) | `DailyRadarCardViewController` / `LifeLessonWireframe` |
| 8 | **お風呂・就寝前 Wind-down** | 21:30–24:00 | Ôn nhanh tối đa **5 thẻ** FSRS / bộ đang học để khoá trí nhớ & bảo vệ streak | `DayJourneyPhraseBook.lesson(.windDown)` — câu thư giãn trước ngủ (`お風呂に入って・おやすみなさい`) | `CardStudyWireframe` / `LifeLessonWireframe` |

### Cá nhân hoá từ dữ liệu thật
- **Cấp độ JLPT (`inferredLevel`)**: suy tự động theo thứ tự: (1) lựa chọn onboarding inline (lưu per-owner trong `UserDefaults`), (2) `levelCode` của `TodayLessonSlot` (`J5–J1` → `N5–N1`), (3) tên bộ thẻ người dùng đang có (`JLPT N5...` → `N5`).
- **Kỹ năng yếu (`LearnerWeakSkill`)**: tính từ lịch sử `ReviewAttempt` 30 ngày gần nhất trong `RealmReviewHistoryStore` (yêu cầu ≥ 3 lượt trả lời thật và tỉ lệ lỗi/gợi ý ≥ 25%):
  - Hay dùng gợi ý audio (`ReviewHint.audio`) → `.listening` → gắn nhãn gợi ý mạnh hơn ở trạm **通勤 Commute**.
  - Sai gõ kana (`typedIncorrect`) hoặc gợi ý cách đọc (`ReviewHint.reading`) → `.reading` → gắn nhãn ở **午前 Work/Study AM**.
  - Sai quiz / cần ôn lại (`incorrect`, `needsReview`) → `.recall` → gắn nhãn ở **午後 Work/Study PM**.
- **Chưa đăng nhập / chưa có dữ liệu**: hiển thị thanh chọn cấp độ JLPT nhẹ (`N5`–`N1`) ngay trong Hero của Today; chọn xong lập tức mở trải nghiệm cá nhân hoá, không có màn hình trống.
- **XP ngày & trạng thái `済`**:
  - Lưu per-owner, per-calendar-day trong `UserDefaults` (`UserDefaultsDayJourneyStore`), không đổi schema Realm.
  - Tự động đồng bộ trạng thái hoàn thành từ dữ liệu thật (`plan.kind == .doneToday` → `.workPM` done; `lessonCompletedToday` → `.workAM` done; `radarCompletedToday` → `.evening` done; quay về từ phiên học có tăng số thẻ đã lưu → tự đóng dấu `済`).
  - Công thức XP minh bạch từ dữ liệu thật: `completedStations * 15 + savedCardsToday * 2`.

---

## 2. Quyết định thiết kế (Design Decisions)

1. **Injectable Clock (`DaypartProvider`)**:
   - `SystemDaypartProvider` dùng đồng hồ thật trong Release và hỗ trợ launch argument `#if DEBUG` (`-DayJourneyTime HH:mm`, `-DayJourneyDate yyyy-MM-dd`) để test & chụp màn hình tất cả các khung giờ.
   - `FixedDaypartProvider` dùng cho unit tests quyết định tuyệt đối.
2. **Xử lý khung giờ chồng lấn 07:00–08:30 (`起床` vs `通勤`)**:
   - `06:00–07:29`: trạm hiện tại là **起床 Wake** (nhưng nếu đã hoàn thành Wake thì tự chuyển sang **通勤 Commute**).
   - `07:30–09:29`: trạm hiện tại là **通勤 Commute** (giờ cao điểm đi tàu).
   - Trạm quá giờ chưa làm chuyển sang `.missed` (vòng màu hổ phách, CTA `"Làm bù ngay"`) — cho phép làm bù bất kỳ lúc nào, không phạt.
3. **Bố cục ngang (Horizontal Rail) cho Day Line**:
   - Chọn tuyến ngang lấy cảm hứng từ **tuyến Yamanote (`JY`, màu xanh lá `#80C241`)** thay vì danh sách dọc 8 dòng để giữ Today gọn gàng, nhìn thấy ngay Hero + Day Line + Thẻ CTA trạm hiện tại trong một khung màn hình đầu tiên trên iPhone.
   - Auto-scroll căn giữa trạm hiện tại/đang chọn; chạm bất kỳ trạm nào sẽ trượt biểu tượng tàu (spring) sang trạm đó và cập nhật thẻ CTA ngay bên dưới.
4. **Hoà nhập khối cũ, không nhân đôi**:
   - `TodayDayHeroView` thay thế `TodayDateHeaderView` khi `dayJourney != nil` (tránh lặp ngày/lời chào 2 lần).
   - Giữ nguyên và sắp xếp lại mạch lạc bên dưới Action Card: `TodayResumeCardView` (khi đang học dở bài), `TodayStreakView` (thêm hiệu ứng rung nhẹ ngọn lửa), `TodayQuestCardView` (vòng tiến độ + checklist), `TodayHeroView` (đổi bộ thẻ / chọn thời lượng phiên), `TodayRadarCardView`, `TodayLifeHubView`, `TodayScenarioBannerView`, `levelsRow`, và kết bằng `TodayDayFooterView` (tiến độ ngày %, số trạm còn lại hoặc tổng kết cuối ngày, gợi ý giờ vàng tiếp theo).
5. **Hiệu ứng & Accessibility**:
   - `CAEmitterLayer` bắn confetti khi hoàn thành một trạm; `CASpringAnimation` làm dấu hanko đỏ `済` nảy lên; biểu tượng tàu trượt mượt bằng spring; gradient Hero chuyển mượt khi đổi daypart; bộ đếm XP & % chạy số mượt; ngọn lửa streak rung nhẹ.
   - Tất cả hiệu ứng đều kiểm tra `UIAccessibility.isReduceMotionEnabled` và tắt/nhảy thẳng giá trị cuối khi người dùng bật Reduce Motion.
   - Tránh đặt `CGAffineTransform` trực tiếp lên `UILabel` có Auto Layout (đã phát hiện và xử lý triệt để vòng lặp `UILabel._updateSystemConstraints` qua `sample` trong quá trình chạy thử trên iOS 27 Simulator).

---

## 3. Ảnh chụp Before / After

Thiết bị Simulator thực tế: **iPhone 17** (`AAEE78CE-966D-4502-B637-C4A5C83CDC36`, iOS 27.2, đã boot sẵn; máy không cài simulator tên `iPhone 17 Pro`). Ngôn ngữ `-AppleLanguages (vi)` với fixture `-SeedCardsFixture`, ngày `2026-12-03` (mùa đông, thứ Năm).

- `shots/before_today_light.png` — Today trước redesign
- `shots/after_0730_dawn_light.png` — 07:30 Bình minh (`.dawn`, trạm `通勤`, Light)
- `shots/after_1230_day_light.png` — 12:30 Ban ngày (`.day`, trạm `昼ごはん`, Light)
- `shots/after_2130_night_light.png` — 21:30 Ban đêm (`.night`, trạm `お風呂・就寝前`, Light)
- `shots/after_2130_night_dark.png` — 21:30 Ban đêm (`.night`, Dark mode)

---

## 4. Hạn chế / Chưa làm được (Known Limits)

- **Dữ liệu live từng trạm (Commute / Lunch / Shopping)**: khi backend local không chạy (`/api/life/feed` trả về connection refused), 3 trạm này tự rơi về `DayJourneyPhraseBook` / `SampleLifeContent` (đã ghi rõ trong bảng trên). Khi `/api/life/feed` có thẻ `.live` đúng topic, trạm tự ưu tiên thẻ live.
- **Thu âm shadowing riêng trong trạm Commute**: tái dùng `LifeLessonWireframe` (có đọc mẫu TTS, lưu từ, bài tập recall/choice) thay vì dựng màn hình ghi âm mới, nhằm tôn trọng ràng buộc tái dùng flow hiện có và giữ diff gọn.
- **Keychain / Live production tests**: 14 test trong `FlashcardAppTests` tự skip khi chạy với `CODE_SIGNING_ALLOWED=NO` (Keychain không khả dụng ở bản build chưa ký và không có server production/local đang bật).
- **Simulator device**: dùng `iPhone 17` (6.3" cùng thế hệ, iOS 27.2) vì Xcode trên máy chỉ cài `iPhone 17`, `iPhone 17e`, `iPhone Air`, `iPhone 18 Pro`, `iPhone 18 Pro Max` (không có runtime `iPhone 17 Pro`).

## 5. Sửa các finding P0/P1

- **P0-01.** Trạm chiều dùng số thẻ phiên thật, tổng số thẻ đến hạn và ước lượng từ quy mô phiên. Khi có nhiều bộ thẻ, CTA mở bộ chọn. Khi tập cả bộ đã ôn hết, số thẻ lấy từ bộ đó.
- **P0-02.** Khi không đọc được tiến độ, Today dựng trạng thái lỗi và ẩn Day Journey.
- **P1-01.** Ngày hiển thị và khóa dấu trạm dùng 04:00 giờ địa phương. Khung giờ chồng lấn vẫn mở cho đến giờ kết thúc trên trạm. Thống kê ngày hiện có của Quest và streak tiếp tục theo ngày lịch.
- **P1-02.** Bỏ nút tự đóng dấu. Phiên thẻ ngắn gửi tín hiệu sau lượt lưu đầu tiên thành công. Bài Life gửi tín hiệu sau khi người học làm hết bài tập. Bài học có cấu trúc, phiên ôn chính và Radar dùng cùng dữ liệu với Quest. Radar giữ quy ước hiện có của Quest rằng mở bài Radar là đã đọc. Đồng bộ chỉ làm mới màn Today trong lúc màn hình đang hiện.
- **P1-03.** Ray trung tính với từng trạm có dấu hoàn thành riêng. Khối chọn bộ thẻ và thời lượng nằm trong một panel gọn dưới Life Hub. Banner quảng cáo nằm cuối nội dung cuộn.
- **GAP — Brief gốc.** Không tìm thấy `/tmp/prompt_flashcard_p19.txt` trong máy. Các hướng sửa và bằng chứng Part 1 được đối chiếu với [TODAY2_REVIEW.md](TODAY2_REVIEW.md). Hai test P0 của reviewer giữ nguyên nội dung.

## HOLIDAY_NOTES

- Tính lịch Gregorian bằng ngày cố định, Happy Monday và công thức xấp xỉ Xuân phân/Thu phân. Khoản 2 xử lý ngày nghỉ bù. Khoản 3 kiểm tra hai ngày lễ liền kề. Công thức Xuân phân/Thu phân có khoảng áp dụng 1948–2150. Ngày chính thức được công bố qua công báo và áp dụng theo lịch Cabinet Office. [Lịch chính thức và Điều 3 Luật Ngày lễ Nhật Bản](https://www8.cao.go.jp/chosei/shukujitsu/gaiyou.html) · [Đài Thiên văn Quốc gia Nhật Bản](https://www.nao.ac.jp/faq/a0302.html).
- Lịch chính thức ghi Xuân phân 2027 vào Chủ nhật 21/03, nghỉ bù vào thứ Hai 22/03. Lịch 2026 xác nhận nghỉ bù 06/05 và ngày nghỉ giữa hai ngày lễ 22/09.
- Ngày lễ trong tuần có tên tiếng Nhật ở lời chào và huy hiệu 祝 trên tuyến. Khi ngày lễ trùng cuối tuần, giao diện dùng nhịp cuối tuần như thường lệ.
- Trạm đi chơi dùng tối đa năm thẻ. Phiên ưu tiên thẻ đến hạn trong kế hoạch FSRS. Khi hết thẻ đến hạn, phiên lấy thẻ có lượt sai hoặc cần ôn gần nhất trong 30 ngày, theo phiên bản nội dung và chế độ học hiện tại. Khi thiếu thẻ phù hợp, app mở chọn bộ thẻ hoặc chọn trình độ.

## 6. Bằng chứng kiểm tra

- iPhone 17, iOS 27.2, scheme `FlashcardApp-Local`, cỡ chữ mặc định. Lượt RED có 15 pass và 4 fail đúng kỳ vọng, gồm hai test P0 và hai test về ranh giới ngày/khung giờ. Lượt tập trung sau sửa có 101 pass, gồm l10n vi/en/ja và các test 祝日.
- XCUITest đạt 3/3. Kiểm tra CTA của trạm trên màn đầu, huy hiệu ngày Văn hóa và mở bài rồi quay lại, luồng chọn bộ thẻ, đổi thời lượng, lưu lượt trả lời và quay lại Today.
- Kiểm tra môi trường đạt 26/26. Diff production 876 dòng tính cả phần thêm và xóa, gồm catalog. Không phát sinh file Swift cần thêm vào target.
- Toàn bộ `FlashcardAppTests` đạt **1643/1657**, 0 fail và 14 skip trên cùng simulator. Lượt cuối dùng `CODE_SIGNING_ALLOWED=NO` và tắt chạy song song như đợt review. Năm skip cần Keychain có signing, chín skip là test hợp đồng hoặc đồng bộ live có điều kiện. Hai lượt full trước đó bị runner dừng bằng `SIGKILL` giữa các suite khác nhau.
- Hai test P0 giữ nguyên nội dung và đều pass trong bundle cuối `/tmp/djfix-full-final-20261205.xcresult`. Test holiday, ngày nghỉ bù, phiên đi chơi, và `LocalizationTests` cũng pass trong bundle đó. Bundle luồng UI ở `/tmp/djfix-ui-20261205.xcresult`.

### Ảnh từ simulator

- [07:30 bình minh](shots/fix_0730_dawn_light.jpg) · [14:30 chọn bộ thẻ](shots/fix_1430_day_light.jpg)
- [18:15 hoàng hôn](shots/fix_1815_dusk_light.jpg) · [21:30 giao diện tối](shots/fix_2130_night_dark.jpg)
- [Ngày Văn hóa, 07:30](shots/fix_0730_holiday_light.jpg) · [Khu điều khiển bộ thẻ sau khi cuộn](shots/fix_deck_controls_scrolled_light.png)
