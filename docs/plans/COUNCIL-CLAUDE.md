# Hội đồng FlashcardApp (Kiokoto iOS): ý kiến của Claude

**Ngày:** 07/12/2026 · **Nguồn:** `main` `a7365f7` (worktree sạch) · **Phạm vi:** chỉ đọc và viết báo cáo, không sửa code.

## 0. Bằng chứng đã đọc và giới hạn

- **Source:** 332 file Swift, khoảng 56 nghìn dòng, 31 module. `Modules/Today` riêng đã khoảng 4.500 dòng, `TodayPresenter.swift` dài 750 dòng.
- **Docs:** `AGENTS.md`, `README.md`, roadmap `kiokoto-ios-product-roadmap-2026-11-11.md` (K-01…K-18), `TODAY2_NOTES.md` (Day Journey), `store-polish-2026-12-05/AUDIT.md`, `DiscoverFeature.swift`, `AdsService.swift`.
- **Ảnh chụp:** `store-polish-2026-12-05/shots-glass/today-light.png` và `discover-light.png`.
- **Nhịp làm việc:** 177/263 commit diễn ra từ 01/11/2026. Riêng widget có 11 vòng re-review.

**Chưa kiểm chứng:**
- Không có dữ liệu người dùng thật: chưa có analytics, retention hay doanh thu. Analytics K-11 mặc định tắt.
- Thiết kế Battle không có trong repo. Tôi chỉ dựa vào mô tả trong brief.
- Giá đối thủ lấy theo hiểu biết của tôi đến giữa năm 2026, chưa kiểm tra lại trên App Store Việt Nam. Cần đối chiếu trước khi đặt giá.
- Mọi nhận định về hành vi người dùng là **giả thuyết**, không phải số đo.

**Hiện trạng kiếm tiền:**
- Trong source chỉ có **AdMob + UMP** (`Services/AdsService.swift`). Banner nằm cuối Today, theo `TODAY2_NOTES` P1-03.
- Grep không thấy StoreKit, paywall hay premium.

---

## 1. Loãng hay tập trung? → **Loãng. Kết luận thẳng: app đang là "siêu ứng dụng của website", chưa phải một sản phẩm có một lời hứa.**

### Lập luận

1. **Mười giây đầu, Today nói về "một ngày ở Nhật", không nói "bạn sẽ nhớ được từ".**
   - Trong ảnh Today, màn đầu gồm: hero lời chào お疲れ様です, lịch 令和8年, các chữ 忘年会・年賀状, tuyến JY 8 trạm, "0/8 済 · +0 XP" và trạm "Mẫu câu buổi tối".
   - Số thẻ đến hạn, tức lý do người ta mở app flashcard, đang bị giấu thành một trạm "午後 Ôn tập buổi chiều".
   - Người mới không biết mình cần làm gì, cũng không biết làm xong thì được gì.
   - Day Journey đẹp và có cá tính, nhưng nó là **lớp trang trí quanh vòng lặp học**, chưa phải chính vòng lặp đó.

2. **Today xếp chồng tới 16 khối.**
   - Dòng 124 của `TodayViewController` thêm lần lượt: `dayHeroView, dayLineView, stationActionCard, failureView, dateHeader, resumeCard, streakView, questView, radarCard, hubView, deckControls, progressGroup, scenarioBanner, lessonSlot, levelsRow, dayFooterView`, rồi đến banner quảng cáo.
   - Trên cùng một màn có ba hệ tiến độ chồng nhau: **XP trạm, Quest checklist và Streak**. Thêm vào đó là hai lịch ôn độc lập, local FSRS và server, theo quyết định số 3 của roadmap.
   - Người học phải tự hiểu con số nào mới quan trọng.

3. **Discover đặt "Dự đoán Loto" làm thẻ hero nổi bật**, phía trên Tạp chí và Cấp độ BJT. Tạp chí còn có tag "Tử vi".
   - Trong một app học tiếng Nhật, đây là tín hiệu thương hiệu sai và là rủi ro duyệt App Store (xem §5).
   - Nó cũng cho thấy hướng đi hiện tại là "port từng tính năng của website", đúng như comment trong `DiscoverFeature`: *"The website has more features than the app; each one is added here"*. Đó là chiến lược lấp đầy, không phải chiến lược chọn lọc.

4. **Năng lực kỹ thuật bị chia mỏng.**
   - Đang cùng tồn tại: Dictionary (scan, voice, handwriting), Lessons BJT, LifeLesson, Scenario, Magazine, Loto, Radar, Shadowing, luyện viết Kanji, UGC deck, Sync, Widget, và sắp tới Battle.
   - Mỗi mảng có độ hoàn thiện khác nhau: rất nhiều mục "VERIFIED Simulator, thiết bị thật NOT VERIFIED".
   - Với một người làm solo, mỗi tính năng là thêm một bề mặt phải bảo trì, test, dịch ba ngôn ngữ và trả lời App Review.

### Lời hứa cốt lõi đề xuất (một câu)

> **"Mỗi ngày 10 phút, nhớ chắc tiếng Nhật bạn cần để sống và làm việc ở Nhật, giải thích bằng tiếng Việt."**

Trục là **nhớ lâu (FSRS)** + **nội dung đời sống/công sở có giải thích tiếng Việt**. Hai thứ này đối thủ quốc tế (Anki, WaniKani, Bunpro) không làm cho người Việt. Từ điển là **cửa vào** (tra → lưu → ôn), không phải sản phẩm riêng.

### Cắt / gác / đẩy xuống

| Hạng mục | Đề xuất | Lý do | Đánh đổi |
|---|---|---|---|
| **Loto** | **Gỡ khỏi bản 1.0** (feature flag ẩn đi, không xóa code) | Lệch thương hiệu, rủi ro duyệt, không giúp học hay kiếm tiền | Mất một "hook" lạ mắt; người dùng web quen tính năng này sẽ thắc mắc |
| **Tử vi trong Magazine** | Ẩn tag/loại này trên iOS | Cùng lý do như Loto | Tạp chí mỏng đi một chút |
| **Battle** | **Gác lại đến khi có ≥ 1.000 người dùng hoạt động hằng tuần** | 1v1 realtime cần ghép trận (đủ người online cùng lúc), chống gian lận, moderation và backend realtime. App mới không đủ người để ghép, nên trận trống sẽ giết tính năng. Chi phí bảo trì lớn nhất trong backlog | Mất "tính năng viral". Có thể thay bằng **đấu bất đồng bộ** (thách bạn bè bằng link, cùng bộ 10 câu, so điểm) với khoảng 10% chi phí |
| **Day Journey** | **Giữ nhưng thu gọn**: một dòng tuyến JY mỏng dưới CTA ôn tập; bỏ XP riêng | Đây là bản sắc đẹp, nhưng phải phục vụ vòng lặp chính | Bỏ phần công sức hiệu ứng đã làm |
| **Quest + Streak + XP** | Gộp thành **một** thước đo ngày (mục tiêu ngày + streak) | Ba hệ tiến độ khiến người học bị tải nhận thức | Phải viết lại một phần Today |
| **Scenario, LifeHub, Radar, levelsRow trên Today** | Đẩy sang Khám phá hoặc vào bên trong trạm | Today chỉ nên có một việc chính | Giảm số "cửa" dẫn vào nội dung |
| **Tab Cài đặt** | Chuyển vào avatar/nút ở góc; giải phóng một tab cho **"Tiến bộ"** (hoặc giữ 4 tab) | Một tab cấp cao dành cho Settings là lãng phí vị trí đắt nhất | Vi phạm quyết định "giữ nguyên 5 tab" của roadmap. Cần chủ app chốt lại |
| **Dictionary scan/voice/handwriting** | Giữ: đây là lý do tải app và là cửa phễu tốt | | |
| **UGC/Sync/Widget** | Giữ: phục vụ trực tiếp việc nhớ và quay lại | | |

---

## 2. Subscription nào bán được?

### Neo giá thị trường (ước lượng, cần kiểm tra lại trên App Store VN)

| App | Mô hình | Giá tham khảo |
|---|---|---|
| Anki (AnkiMobile) | Mua một lần | khoảng US$24.99 |
| Duolingo Super/Max | Subscription, free có quảng cáo + giới hạn tim | khoảng US$7–13/tháng, US$60–85/năm (giá VN thấp hơn nhiều) |
| Bunpro | Subscription | khoảng US$5/tháng, khoảng US$50/năm, có gói trọn đời |
| WaniKani | 3 level đầu miễn phí, sau đó subscription | khoảng US$9/tháng, khoảng US$89/năm, khoảng US$299 trọn đời |
| Migaku | Subscription | khoảng US$10+/tháng |

**Đặc thù Việt Nam:** sức chi thấp hơn Mỹ khoảng 3–5 lần. Người Việt quen trả cho khóa học trung tâm (vài triệu đồng mỗi khóa) và quen mục tiêu thi JLPT/BJT. Apple đã định giá theo vùng, nên nên đặt giá riêng cho VN thay vì quy đổi từ USD.

### Nguyên tắc chung

**Không bao giờ khóa:**
- ôn tập FSRS các thẻ người dùng đã có;
- tra từ điển cơ bản;
- dữ liệu của chính người dùng (export).

Khóa ôn tập là cách nhanh nhất để nhận đánh giá 1 sao và làm mất lòng tin.

**Paywall tốt nhất nằm ở khoảnh khắc "tôi muốn nhiều hơn", không phải "tôi bị chặn":**
- xong phiên ôn thứ N với streak 7 ngày;
- muốn mở bài J4 sau khi học xong J5;
- muốn scan/OCR thêm sau khi đã thấy nó hữu ích;
- muốn thống kê "từ hay sai".

### Phương án A: **Freemium nội dung + giới hạn tiện ích** (khuyến nghị)

**Free:**
- FSRS không giới hạn trên deck tự tạo và deck cộng đồng;
- từ điển tra chữ;
- toàn bộ J5 (bài + hoạt động);
- Day Journey cơ bản;
- 1 widget;
- nhắc học;
- có banner quảng cáo **chỉ ở ngoài màn học**.

**Kiokoto Pro mở:**
- toàn bộ bài J4→J1 và LifeLesson/Scenario nâng cao;
- scan/voice/handwriting không giới hạn (free 5 lượt/ngày);
- thống kê nâng cao: dự báo, thẻ hay sai, độ nhớ theo chủ đề;
- typed mode/shadowing;
- đồng bộ nhiều máy;
- không quảng cáo;
- streak freeze;
- tạo deck nhanh từ ảnh/bài đọc.

**Giá đề xuất ở VN:**
- 79.000₫/tháng;
- **499.000₫/năm** (khoảng 42k/tháng, là gói đẩy chính), dùng thử 7 ngày;
- trọn đời 1.290.000₫ (tùy chọn, xem đánh đổi).

**Giá quốc tế:** khoảng US$5.99/tháng, US$39.99/năm. Ở mức này app rẻ hơn WaniKani/Bunpro một chút.

**Lý do chọn:**
- Người học thấy giá trị cốt lõi (nhớ được) trước khi trả tiền.
- Khóa *lộ trình nội dung* là thứ người Việt đã quen trả tiền (giống mua khóa học).
- Chi phí nội dung đã có sẵn trên backend.

**Đánh đổi:**
- Free J5 có thể quá hào phóng với người mới hoàn toàn. Đổi lại, đó là phễu rất rộng.
- Gói trọn đời mang tiền mặt về ngay nhưng làm giảm doanh thu định kỳ (MRR). Chỉ nên mở trong đợt ra mắt có giới hạn thời gian.

### Phương án B: **Hard trial / "Pro là app"** (kiểu Migaku, Speak)

- Free chỉ là từ điển + ôn tối đa 20 thẻ/ngày.
- Mọi bài học cần Pro, với 7 ngày dùng thử ngay sau onboarding.
- **Ưu điểm:** tỷ lệ chuyển đổi trên mỗi lượt tải cao hơn hẳn, doanh thu đến sớm.
- **Nhược điểm:**
  - Giới hạn số thẻ ôn đúng là "khóa ôn tập", tức là phá lời hứa nhớ lâu.
  - Paywall ngay từ đầu giết retention với người dùng VN vốn nhạy cảm về giá.
  - App mới, chưa có review, sẽ khó thuyết phục người dùng trả tiền ngay.

### Phương án C: **Mua theo gói nội dung (non-consumable)**

- Ví dụ: "Gói BJT J4" 199k, "Tiếng Nhật công sở" 249k.
- **Ưu điểm:** không có cảm giác "bị thuê bao", hợp thói quen mua khóa học.
- **Nhược điểm:** không có doanh thu định kỳ. Mỗi gói phải đủ dày mới bán được. Phải quản lý nhiều SKU.
- Có thể dùng làm **bổ sung** cho A sau này.

### Khuyến nghị: **Phương án A**, gói năm là gói chính, trial 7 ngày.

**Paywall moments theo thứ tự ưu tiên:**
1. Chạm vào bài J4 đầu tiên khi đã hoàn thành ≥ 3 bài J5.
2. Lượt scan thứ 6 trong ngày.
3. Màn tổng kết sau streak ngày thứ 7 ("bạn đã nhớ X từ, muốn xem dự báo?").
4. Settings/Tiến bộ, luôn hiển thị nhẹ nhàng, không ép.

**Bẫy cần tránh:**
- Paywall trước "aha" đầu tiên, tức trước khi người học ôn xong một phiên.
- Quảng cáo xen giữa phiên học (roadmap đã cấm điều này, cần giữ).
- Free không có điểm dừng nào: Pro sẽ không có lý do tồn tại.
- Nhiều tầng giá: chỉ cần 1 tier Pro.
- Chưa có Restore Purchases và trang quản lý subscription, cả hai đều bắt buộc khi duyệt.
- Paywall dark pattern: nút X bị ẩn, tự gia hạn không ghi rõ.
- Dùng StoreKit 2 + server-side verification (App Store Server API / notifications) để backend Go cấp quyền. Không tin cờ phía client, vì cùng một tài khoản có thể dùng trên web.

**Câu hỏi phải chốt:** Pro có áp dụng cả trên website không? Nếu website kiếm tiền khác (Stripe), cần một nguồn quyền lợi (entitlement) chung trên server, và phải tuân thủ quy định của Apple về liên kết thanh toán ngoài.

---

## 3. UI/UX

### Điểm mạnh

- **Bản sắc riêng có thật:**
  - tuyến JY, dấu 済, lịch 令和 và ngày lễ Nhật tính đúng luật;
  - typography serif trên nền giấy;
  - Liquid Glass tab bar.
- **Kỷ luật kỹ thuật cao:**
  - Reduce Motion, độ tương phản và Dynamic Type có chụp ảnh kiểm chứng;
  - đủ ba ngôn ngữ vi/en/ja;
  - không bịa dữ liệu, fallback ghi rõ nguồn.
- **Không bắt đăng nhập để học:** guest học được và lưu local.
- **Từ điển có scan, voice, handwriting:** cửa vào mạnh, khác biệt so với Anki.

### Điểm yếu

- **Thiếu onboarding.** `StartUp` chỉ chuẩn bị database rồi vào Main. Thư mục `WelcomeMain` rỗng. Chọn trình độ chỉ là thanh chip N5–N1 nhỏ trong hero. Không có câu hỏi mục tiêu ("thi JLPT/BJT? đi làm ở Nhật? du lịch?") hay số phút mỗi ngày.
- **Today không có CTA chính.**
  - Nút to nhất là "Luyện câu buổi tối", một nội dung fallback từ `DayJourneyPhraseBook`, không phải thẻ đến hạn của người học.
  - Có nút "✓ 済" đặt cạnh CTA. Notes ghi là đã bỏ nút tự đóng dấu, nhưng ảnh glass vẫn còn, cần kiểm tra lại.
- **Không thấy được tiến bộ.** Có XP ngày, nhưng thiếu "bạn đã nhớ bao nhiêu từ", "sẵn sàng N4 bao nhiêu %", "độ nhớ tuần này". Đây chính là thứ bán Pro và giữ chân người học.
- **Tiếng Nhật trang trí nhiều, gây ngợp cho người N5.** Ví dụ 忘年会・年賀状・初詣 xuất hiện trên hero mà không có furigana.
- **Discover lệch trọng tâm.** Banner "cuộc thám hiểm" và Loto chiếm cả màn đầu.

### 5 cải thiện tác động lớn nhất

| # | Cải thiện | Lý do | Đánh đổi / chi phí |
|---|---|---|---|
| 1 | **Onboarding 4 bước (≤ 60 giây):** mục tiêu → trình độ (có bài test nhanh 8 câu) → phút/ngày + giờ nhắc (xin quyền thông báo *sau khi* chọn giờ) → **học ngay 5 thẻ đầu** rồi về Today có streak ngày 1 | Kích hoạt (activation) là đòn bẩy lớn nhất của app mới. Xin quyền đúng ngữ cảnh làm tăng tỷ lệ đồng ý | M, khoảng 1 tuần. Phải có bộ starter deck thật cho từng mục tiêu (lấy từ server, không bịa) |
| 2 | **Today = một nút**: hero "Hôm nay: 23 thẻ · ~8 phút → Bắt đầu" + vòng mục tiêu ngày. Bên dưới là tuyến JY mỏng (trạm = bonus), sau đó là bài tiếp theo. Mọi thứ khác chuyển sang Khám phá | Giảm tải nhận thức, tăng tỷ lệ hoàn thành phiên ôn | M. Tháo bớt khối, cập nhật UI test. Day Journey mất vị trí hero |
| 3 | **Màn tổng kết phiên + màn "Tiến bộ"**: số từ đã nhớ (stability > ngưỡng), dự báo 7 ngày, độ phủ từ vựng theo JLPT/BJT, heatmap | Cảm giác tiến bộ là lý do trả tiền. Dữ liệu FSRS local đã có (`RReviewState`) | M. Phần dự báo nâng cao dành cho Pro |
| 4 | **Một hệ tiến độ duy nhất**: mục tiêu ngày (phút hoặc thẻ) → streak; trạm 済 chỉ là huy hiệu. Bỏ XP, hoặc giữ XP chỉ để làm bảng xếp hạng tuần sau này | Gamification có chừng mực: một vòng tròn, một ngọn lửa, có streak freeze (Pro) | S–M |
| 5 | **Furigana/tooltip cho tiếng Nhật trang trí + tách bạch thẻ local và server trong UI**: một danh sách "đến hạn" duy nhất có nhãn nguồn, cho tới khi K-18 xong | Người N5 không bị ngợp. Hai lịch ôn khiến số liệu khó hiểu | S cho furigana (chỉ dùng dữ liệu API, không tự bịa). Phần hai lịch ôn phụ thuộc backend |

---

## 4. Retention

### Đã có

- FSRS (lý do quay lại tự nhiên);
- widget;
- nhắc học 19:00 (`reminder_time` trong Settings);
- streak;
- quest;
- Day Journey theo giờ (nhiều "cớ" mở app trong ngày);
- Radar;
- Magazine hằng ngày;
- sync.

### Thiếu

1. **Vòng lặp đầu tiên (D0→D1).** Không có onboarding nên không có thói quen nào được thiết lập trong phiên đầu. Nhắc học mặc định 19:00 cho mọi người, trong khi nên theo giờ người học chọn.
2. **Thông báo có nội dung.** Cần câu kiểu "12 thẻ sắp quên: 承知いたしました…" thay vì nhắc chung chung; chỉ một thông báo mỗi ngày; tự giảm tần suất nếu người dùng bỏ qua 3 ngày liền.
3. **Streak freeze/khôi phục.** Mất streak dài là thời điểm người dùng rời app phổ biến nhất.
4. **Vòng lặp tuần.**
   - Chưa có "báo cáo tuần" (Chủ nhật: nhớ thêm X từ, so với tuần trước).
   - Chưa có mục tiêu theo kỳ thi (đếm ngược JLPT tháng 7/12, BJT).
   - Đếm ngược JLPT là động lực cực mạnh với người Việt, và **là lý do trả tiền theo mùa**.
5. **Vòng lặp xã hội nhẹ:** chia sẻ deck đã có (K-16), nhưng Universal Link chưa làm. Đấu bất đồng bộ qua link (bản rút gọn của Battle) thì vừa là kênh lan truyền vừa giữ chân.
6. **Đo lường.** Analytics đang mặc định tắt (opt-in), nên chủ app sẽ không biết D1/D7. Cần ít nhất: App Store Connect Analytics + số liệu server ẩn danh (số review POST/ngày theo tài khoản), cùng một consent được thiết kế để người dùng thật sự bật.

**Đánh giá:** với người đã có deck, FSRS + widget + nhắc học là đủ để giữ lại. Với người mới hoàn toàn thì **không đủ**: họ rơi rụng trước khi có thẻ đến hạn. Điểm yếu nằm ở D0–D3, không phải ở D30.

---

## 5. Rủi ro lớn nhất nếu lên store nguyên trạng

1. **App Review: Loto, "Dự đoán", tử vi.**
   - Có thể bị xem là app nhiều chức năng không liên quan (Guideline 4.2/2.3, metadata không khớp mô tả).
   - Hoặc bị xếp vào nhóm nội dung liên quan cờ bạc/xổ số (5.3). Khi đó cần chứng minh "không mua vé" và có thể bị yêu cầu đổi rating tuổi.
   - Ngay cả khi lọt, Loto vẫn làm hại vị trí trên store: từ khóa lệch, ảnh chụp lệch.
   - *Mức độ:* có thể bị từ chối duyệt, xác suất trung bình. *Khắc phục:* ẩn ở bản 1.0.
2. **Ra mắt không có cách kiếm tiền và không đo được gì.**
   - AdMob banner trên app học niche mang lại doanh thu gần bằng 0, mà làm giảm cảm nhận chất lượng.
   - Analytics tắt nên không học được gì từ đợt ra mắt. Đây là rủi ro **kinh doanh** lớn nhất.
3. **Ấn tượng đầu "rối".** Thiếu onboarding, Today 16 khối, nhiều tiếng Nhật không furigana. Review 1–2 sao sớm kiểu "khó hiểu" rất khó gỡ khi app còn ít đánh giá.
4. **Bề mặt bảo trì quá lớn cho một người.**
   - Rất nhiều mục ghi "thiết bị thật NOT VERIFIED": mic, Pencil, camera, Keychain trong bản đã ký.
   - Crash trên máy thật ở tính năng phụ vẫn kéo điểm của cả app.
   - Widget cần 11 vòng review: đây là dấu hiệu chi phí của mỗi tính năng đang rất cao.
5. **Hai lịch ôn (local vs server) chưa reconcile (K-18).** Người dùng đăng nhập nhiều máy sẽ thấy số liệu không khớp và mất tin tưởng vào "nhớ lâu", tức đúng lời hứa cốt lõi.
6. **Nội dung:** 420 bài chưa qua content gate đầy đủ (roadmap §5 yêu cầu khoảng 20 bài/mức được kiểm tra tay). Nếu bán Pro dựa trên J4→J1 thì chất lượng nội dung chính là sản phẩm.
7. **Tuân thủ:** xóa tài khoản, App Privacy labels (AdMob + Google Sign-In + mic/camera), Sign in with Apple. Kiểm toán store đã xử lý phần lớn; cần chốt lại trên bản build đã ký.

---

## 6. Kế hoạch 30 ngày (solo dev, ưu tiên theo tác động/doanh thu)

Giả định: khoảng 5–6 giờ code mỗi ngày, mỗi tuần một chủ đề. **Không làm Battle trong 30 ngày này.**

### Tuần 1 (8–14/12): Cắt và tập trung, chuẩn bị store

- Feature flag ẩn Loto + tag Tử vi trên iOS. Discover giữ Magazine + Levels.
- Today v2: hero CTA ôn tập duy nhất + mục tiêu ngày. Day Journey thu thành rail mỏng. Chuyển Scenario/LifeHub/Radar/levelsRow sang Khám phá. Gộp XP/Quest vào mục tiêu ngày.
- Bật đo lường tối thiểu: App Store Connect + đếm phía server (review POST, lesson completion), không có PII.
- **Kết quả:** một Today mà người mới hiểu trong 10 giây (kiểm tra bằng 5 người dùng thử, hỏi "app này giúp bạn gì?").

### Tuần 2 (15–21/12): Onboarding + kích hoạt

- Onboarding 4 bước: mục tiêu, test trình độ, phút/ngày + giờ nhắc, 5 thẻ đầu.
- Starter deck theo mục tiêu, lấy từ deck công khai trên server.
- Màn tổng kết phiên ôn; thông báo có nội dung (thẻ sắp quên), theo giờ người dùng chọn.
- Furigana cho chuỗi tiếng Nhật trang trí (chỉ khi API có dữ liệu đọc; nếu không thì bỏ chuỗi đó).

### Tuần 3 (22–28/12): Kiếm tiền

- StoreKit 2: 1 nhóm subscription (tháng/năm + trial 7 ngày), Restore, trang quản lý.
- Backend: endpoint xác minh giao dịch + App Store Server Notifications V2 → entitlement theo tài khoản. Hỗ trợ guest bằng `appAccountToken` rồi gắn vào tài khoản khi đăng nhập.
- Gating: J4→J1, scan > 5 lần/ngày, thống kê nâng cao, streak freeze, không quảng cáo. **Không khóa ôn tập.**
- Paywall một màn: lợi ích + giá năm làm mặc định + nút đóng rõ ràng. Gắn 3 paywall moment đã nêu ở §2.
- Màn "Tiến bộ": bản free có số từ đã nhớ + heatmap; Pro có dự báo + từ hay sai.

### Tuần 4 (29/12–6/1): Ổn định, thiết bị thật, nộp duyệt

- TestFlight 20–50 người: nhóm học tiếng Nhật Việt Nam, thực tập sinh/kỹ sư ở Nhật.
- Kiểm tra máy thật: camera/mic/Pencil/Keychain/thông báo/mua hàng sandbox.
- Kiểm tra tay khoảng 20 bài J4 (là nội dung trả tiền đầu tiên). Bài nào lỗi thì ẩn, không sửa phía iOS.
- Metadata store: ảnh chụp theo lời hứa cốt lõi, từ khóa "học tiếng Nhật, JLPT, BJT, flashcard, kanji"; App Privacy; nộp duyệt.
- **Mục tiêu đo sau ra mắt (giả thuyết):** onboarding hoàn tất ≥ 70%, D1 ≥ 30%, D7 ≥ 12%, trial start ≥ 5% người dùng mới, trial → paid ≥ 30%.

### Sau 30 ngày (chỉ khi có số liệu)

- Đấu bất đồng bộ qua link, thay cho Battle realtime.
- Đếm ngược JLPT/BJT + gói ôn thi.
- K-18 reconcile lịch ôn.
- Mở lại Battle realtime khi có ≥ 1.000 người dùng tuần và D7 ổn định.

---

## 7. Ba quyết định quan trọng nhất chủ app cần chốt

1. **Lời hứa cốt lõi và thứ bị cắt.** Chấp nhận app là "nhớ chắc tiếng Nhật đời sống/công sở cho người Việt bằng FSRS", từ đó **ẩn Loto/Tử vi ở bản 1.0, gác Battle realtime và cho Today chỉ còn một CTA**? Hay giữ hướng "siêu app của website"? Mọi việc khác phụ thuộc vào quyết định này.
2. **Mô hình và ranh giới free/Pro.** Chốt Phương án A: ôn tập và từ điển luôn miễn phí; Pro mở J4→J1, scan không giới hạn, thống kê, không quảng cáo; gói năm khoảng 499k₫ + trial 7 ngày. Cũng cần chốt: **entitlement dùng chung với website hay chỉ trên iOS**, vì việc này quyết định thiết kế backend.
3. **Ra mắt "đủ tốt + đo được" hay "đủ tính năng".** Chốt nộp duyệt trong khoảng 4 tuần với onboarding + paywall + đo lường, và **ngừng thêm tính năng mới** (kể cả port từ website) đến khi có D1/D7 và tỷ lệ chuyển đổi thật. Kèm theo đó là chấp nhận hạ chuẩn review nội bộ cho tính năng phụ (một vòng review thay vì 11) để dồn sức vào vòng lặp chính.
