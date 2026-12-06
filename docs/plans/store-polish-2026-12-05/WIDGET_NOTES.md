# Widget, App Intents và nhắc ôn tập

## Snapshot dùng chung

App ghi nguyên tử tệp `study-snapshot.json` vào App Group. Debug dùng
`group.com.ds.FlashcardApp.dev`, Release dùng `group.com.ds.FlashcardApp`.
Cả app và extension nhận ID từ cấu hình tương ứng.

Schema 1 lưu `generatedAt`, `language`, `dueToday`, `dueTomorrow`,
`reviewedToday`, `streakDays`, `streakCountsToday`, `lastStudyDate`,
`stations` và `tomorrowStations`. Ngày được mã hoá dưới dạng số giây
tính từ 1/1/2001 theo định dạng Date mặc định của Swift. Mỗi trạm gồm
ID, tên đã dịch, phút bắt đầu tính từ đầu ngày theo giờ địa phương và trạng
thái hoàn thành. Widget chọn trạm sắp tới từ lịch của Day Journey.

Số đến hạn dùng FSRS trên máy, cùng cách tính với Hôm nay và cùng chế độ học
hiện tại. Thẻ mới thuộc luồng luyện tập. Khi đã chọn một bộ, widget theo bộ đó.
Khi chưa chọn và có nhiều bộ, widget cộng các bộ có thể học và màn Hôm nay cho
chọn bộ trước khi bắt đầu. `dueTomorrow` là số thẻ **mới đến hạn** ngày mai.
Qua nửa đêm, tổng của hai ngày trở thành số đến hạn trong ngày mới. Sau khi
qua khoảng dữ liệu này, widget và intent yêu cầu mở app để cập nhật. Streak
lấy từ dữ liệu tài khoản hiện có và được ẩn khi chưa có giá trị dương.

App làm mới snapshot khi chuẩn bị xong dữ liệu lúc mở app, khi vào foreground,
sau khi lưu lượt ôn hoặc đồng bộ, và khi dữ liệu liên quan thay đổi ở Hôm nay.
WidgetCenter được báo sau khi nội dung snapshot đổi. Các mục timeline dùng
mốc đầu trạm và nửa đêm. Widget chỉ đọc tệp trong App Group.

## Deep link và App Intents

| Nguồn | Đường dẫn | Kết quả |
| --- | --- | --- |
| Widget, nút Start review, StartReviewIntent, nhắc học | `kiokoto://review/due` | Chọn Hôm nay và mở phiên ôn FSRS với danh sách thẻ đến hạn. Nếu chưa chọn bộ, mở bảng chọn. Nếu hết thẻ đến hạn, giữ Hôm nay để hiển thị trạng thái. |
| SearchDictionaryIntent | `kiokoto://dictionary/search?q=…` | Chọn Từ điển và điền truy vấn đã giải mã. Truy vấn trống mở tab Từ điển. |
| DueCountIntent | Đọc snapshot | Trả số nguyên khi snapshot còn hiệu lực. Thiếu dữ liệu thì yêu cầu mở app để cập nhật. |

App Intents mở giao diện chuyển cùng URL cho router UIKit trên main thread.
WidgetKit chạy intent mở app của nút ở tiến trình app. Các cụm từ App Shortcuts
và nội dung widget có bản tiếng Việt, tiếng Anh và tiếng Nhật.

## Thông báo trước và sau

- Trước đây `DailyStudyReminder` trong `SettingInteractor.swift` tạo một lịch
  lặp cố định với ID `com.flashcardapp.study.dailyReminder`, nội dung chung và
  giờ mặc định 20:00. AppDelegate, SceneDelegate và Settings kiểm tra cùng lịch
  này. Cài đặt đã có công tắc, giờ nhắc và tuỳ chọn âm thanh. Chạm thông báo chỉ
  chọn mục Ôn tập của tab Thẻ.
- Hiện tại Settings dùng cùng công tắc, giờ nhắc và tuỳ chọn âm thanh. Mặc định
  mới là 19:00, giờ đã lưu tiếp tục được dùng. Hệ thống thay lịch lặp bằng tối
  đa một thông báo cho mỗi ngày trong cửa sổ 14 ngày. Mỗi ngày có một ID cố
  định theo ngày, giúp thay nội dung hoặc giờ đã lên lịch. Hai ngày có số thẻ
  trong snapshot dùng nội dung có số thẻ. Những ngày còn lại dùng lời nhắc
  chung. Khi lượt ôn được lưu, lịch được cập nhật từ snapshot mới.
- **Quyết định nâng cấp lịch lặp cũ (2026-12-06) – ưu tiên không nhắc trùng.**
  Bản cũ dùng chung một ID lặp `com.flashcardapp.study.dailyReminder` cho mọi
  giờ chọn (00:00–23:00, mặc định 20:00) và không ghi lịch sử giao. Khi người
  dùng xoá banner khỏi Notification Center, dữ liệu còn lại không phân biệt
  được hai lịch sử: “chưa giao hôm nay” và “đã giao ở một giờ sớm hơn rồi đổi
  sang giờ muộn hơn trên bản cũ”. Theo quyết định sản phẩm ngày 2026-12-06,
  không bao giờ để xảy ra hai lời nhắc trong cùng một ngày; việc bỏ qua lời
  nhắc trong duy nhất ngày nâng cấp là chấp nhận được. Khi migration gặp lịch
  lặp cũ, app gỡ lịch lặp, đánh dấu hôm nay đã qua mốc và đặt lịch mới theo
  giờ đã chọn (mặc định 19:00) từ ngày mai trở đi.

  | Lịch sử trong ngày nâng cấp | Trải nghiệm ngày nâng cấp | Từ ngày mai trở đi |
  | --- | --- | --- |
  | Đã nhận thông báo hôm nay (còn banner hoặc đã xoá) rồi nâng cấp, giữ nguyên hoặc đổi giờ | Lịch lặp cũ bị gỡ, không đặt thêm cho hôm nay → **1 lời nhắc** (không trùng) | Đúng 1 lời nhắc/ngày lúc giờ đã chọn |
  | Đã nhận thông báo giờ sớm hơn, xoá banner, đổi sang giờ muộn hơn trên bản cũ rồi nâng cấp trước giờ mới *(trạng thái mơ hồ)* | Lịch lặp cũ bị gỡ và hôm nay được đánh dấu đã nhắc → **1 lời nhắc** (chặn trùng tuyệt đối) | Đúng 1 lời nhắc/ngày lúc giờ đã chọn |
  | Chưa nhận lời nhắc nào hôm nay, nâng cấp trước giờ cũ hoặc gỡ lịch lặp ngay tại mốc giờ cũ trước khi iOS kịp giao *(trạng thái mơ hồ)* | Lịch lặp cũ bị gỡ, hôm nay không đặt lại (kể cả khi đổi giờ hay tắt/bật trong ngày nâng cấp) → **0 lời nhắc** (đánh đổi có chủ đích) | Đúng 1 lời nhắc/ngày lúc giờ đã chọn (mặc định 19:00 nếu chưa từng lưu giờ) |
  | Nâng cấp đúng lúc lịch lặp cũ kịp giao trước khi bị gỡ | Không đặt thêm cho hôm nay → **1 lời nhắc** (không trùng) | Đúng 1 lời nhắc/ngày lúc giờ đã chọn |
  | Cài mới (không có lịch lặp cũ) hoặc mọi ngày sau ngày nâng cấp | Không mơ hồ: đặt đúng **1 lời nhắc** hôm nay nếu còn trước giờ chọn, cập nhật được khi đổi giờ trước khi giao và không nhắc lại sau khi đã giao | Đúng 1 lời nhắc/ngày lúc giờ đã chọn |

- **GAP – lịch khi app đóng dài ngày.** Sau 14 ngày không có lần làm mới, cửa
  sổ đã lên lịch sẽ hết. iOS giữ nội dung của thông báo cục bộ từ lúc lên lịch.
  Cửa sổ hữu hạn giữ được một thông báo mỗi ngày trong khoảng đã lập lịch
  và tránh dùng số thẻ từ snapshot đã hết hạn.

## Xác minh

- iPhone 17, iOS 27.2, Xcode 27.2. Debug build nhúng `FlashcardWidget.appex`.
  App Group trên Simulator chứa snapshot có 4 thẻ đến hạn từ fixture FSRS.
  Mở URL thật `kiokoto://review/due` đưa vào phiên ôn 4 thẻ. Metadata đã
  build có 3 App Intents và 6 cụm từ App Shortcuts.
- Nhật ký Simulator ghi nhận WidgetKit chuyển thao tác chạm nút trên widget
  Medium sang `StartReviewIntent` trong app.
- Unit suite bản cuối chạy 1.680 test, 1.671 pass, 9 test live skip,
  0 lỗi. Hai ca Day Journey đã biết ở commit nền đều pass.
- Hai UI test mở Từ điển với truy vấn và mở phiên ôn khi khởi động đều pass
  trên cùng bản build. UI test mở phiên ôn được chạy riêng sau khi khởi động
  lại Simulator, vì phiên chạy gộp treo ở bước mở app.
- Sửa hai lỗi Day Journey đã được ghi nhận ở commit nền. Trạm ôn dùng số
  thẻ thật của kế hoạch, và màn Hôm nay ẩn Day Journey khi đọc tiến độ lỗi.
  [Báo cáo Day Journey](../today-dayjourney-2026-12-03/TODAY2_REVIEW.md).
- Ảnh Simulator cho thấy 4 thẻ đến hạn từ snapshot thật trên cả hai kích
  thước Home. [Small trong thư viện widget](shots-widget/home-small-gallery.png),
  [Medium trên Home Screen](shots-widget/home-medium.png).
- **GAP – ảnh Lock Screen.** Simulator vẫn ở Home sau thao tác nút Lock,
  và phiên tự động hoá thao tác chạm bị timeout. Hai family Lock Screen đã
  build cùng extension. Chưa xác minh được ảnh render của hai family này.
- **GAP – full suite.** Lần chạy đầy đủ gặp lỗi ở
  `DictionaryUITests.testAddVocabularyToAFlashcardDeckTheLearnerChooses`.
  Backend local trả HTTP 404 cho `GET /api/search` với `scope=lexeme`, trong
  khi `GET /api/levels` trả HTTP 200. Lần chạy dừng để xác minh riêng các luồng
  thuộc phạm vi lane.
- **GAP – phát hành.** Cần xác nhận profile phân phối có App Group production
  cho cả app và extension, cùng khả năng gọi App Shortcuts qua Siri trên máy thật.
