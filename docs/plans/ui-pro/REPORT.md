# UI-PRO · FlashcardApp

Ảnh minh họa từ API nay xuất hiện trên chi tiết Kanji và Từ vựng ở cả Cấp độ và Từ điển. Danh sách/lưới dùng cùng bề mặt ảnh, cách đọc có độ tương phản cao hơn, và nút Nghe dùng vùng chạm lớn. Lượt hồi quy xác nhận Tự nhớ vẫn che nghĩa và cách đọc cho đến lần chạm đầu.

- Worktree `FlashcardApp-uipro`, nhánh `ui-pro-polish`, baseline `main` tại `c099afc`.
- iPhone 17, iOS 27.2, scheme `FlashcardApp-Local`, tiếng Việt. Ảnh chính dùng cỡ mặc định. Các ảnh dark/AX được ghi riêng.
- Cổng Go API local không mở. Lượt kiểm tra nội dung dùng proxy loopback chỉ chuyển tiếp GET công khai sang Kiokoto, giữ nguyên cấu hình app. Phiên kiểm tra dùng chế độ khách. Màn học chụp từ phiên nhập môn có sẵn của app.

## Kiểm kê theo điểm vào

Kiểm kê dựa trên năm tab trong `MainPresenter`, các wireframe, controller, storyboard, registry Discover, deep link và target widget. Mỗi dòng có ghi mức kiểm tra. Ảnh chỉ xác nhận trạng thái được chụp. Các mục đánh dấu kiểm kê mã chưa được mở trên simulator trong lượt này.

| Điểm vào | Màn và biến thể | Kiểm tra và quyết định |
| --- | --- | --- |
| Hôm nay | Trang chính, hero, mục tiêu, hành trình ngày, từ hôm nay, chuỗi/ngày học, ô xem tiếp bài | [Trước](screenshots/before/today.jpg). Hero chàm có CTA ưu tiên rõ, tác vụ phụ đặt ngay dưới. Giữ thứ tự và logic gợi ý. |
| Hôm nay | Tiến độ tuần và kế hoạch thi, chọn bộ, chọn ngân sách phút, chọn thành phố, chọn đích lưu từ, xin quyền vị trí | Kiểm kê mã. Sheet hệ thống và biểu mẫu tiến độ giữ nguyên vì không liên quan đến ảnh và phân cấp từ vựng. Chưa đo contrast của từng trạng thái dữ liệu. |
| Hôm nay | Chi tiết thẻ hôm nay, Daily Radar, bài Học từ đời sống (đọc, hội thoại, bài tập, kết quả), bài có cấu trúc, tình huống hằng ngày | Kiểm kê mã. Giữ route và dữ liệu API. Weather trả 404 trong phiên khách qua proxy. |
| Từ điển | Trang tra, gợi ý, bốn scope Từ vựng/Kanji/Ngữ pháp/Câu, gần đây, đã xem, kết quả rỗng/lỗi/tải | [Trước](screenshots/before/dictionary.jpg) ở trang chủ. Công cụ tách khỏi danh sách, dùng search và segment của UIKit. Chưa duyệt trực tiếp đủ các trạng thái của bốn scope. |
| Từ điển | Chi tiết Kanji, xuất phát từ search/cấp độ/chủ đề, âm On/Kun, chữ liên quan, thứ tự nét, ví dụ và mẹo nhớ | Poster dùng mặt giấy sáng ở hai giao diện theo thiết kế của Kanji theo chủ đề. Bổ sung ảnh chi tiết từ DTO, vẫn ưu tiên ảnh poster khi vào từ chủ đề. Giữ xác minh hash SVG. [Trước](screenshots/before/dictionary-kanji-detail.jpg). |
| Từ điển | Chi tiết Từ vựng, cách đọc, Hán Việt khi API có, pitch, nghĩa, Kanji cấu thành, câu ví dụ | Nhóm cách đọc với headword, đặt loa trước ảnh và phần bổ trợ. [Trước](screenshots/before/dictionary-vocab-detail.jpg). |
| Từ điển | Chi tiết Ngữ pháp và Câu, chọn bộ để lưu, share/copy, tùy chọn hiện cách đọc | Kiểm kê mã. Đã có các phần riêng theo loại nội dung và điều hướng trở lại. Phạm vi đổi loa chỉ gồm Kanji và Từ vựng. |
| Từ điển | Đã lưu và chọn hàng loạt · Quét qua Camera/Ảnh và sửa OCR · Giọng nói · Viết tay và ứng viên · Đăng nhập khi cần lưu | Kiểm kê mã. Giữ đường đi, xác thực và xử lý quyền. Các trường hợp Camera/mic/tài khoản cần lượt thiết bị và tài khoản phù hợp. |
| Thẻ | Của tôi, Ôn tập, Công khai, Gần đây, tìm/sắp xếp, bộ trên tài khoản | [Của tôi](screenshots/before/cards-mine.jpg), [Ôn tập](screenshots/before/cards-review.jpg), [Công khai](screenshots/before/cards-publicDecks.jpg), [Gần đây](screenshots/before/cards-recent.jpg). Scope rõ và phân biệt trạng thái đăng nhập. Chưa kiểm tra khi có tài khoản. |
| Thẻ | Bộ trên máy đi vào màn học, bộ server, preview link chia sẻ, danh sách/thao tác thẻ server, lưu/tải về, báo cáo/chặn, đồng ý chia sẻ, đang tải/chia sẻ | Kiểm kê mã. Giữ nút, UUID và các luồng tải/lưu/báo cáo. Nhiều trạng thái cần tài khoản hoặc quyền thao tác remote. |
| Thẻ | Chọn cách tạo, tạo/sửa bộ và từng thẻ, sinh bộ từ cấp độ, nhập hàng loạt, tìm ảnh, Photos, trình sửa ví dụ, thẻ hay sai, chọn kiểu thẻ | Kiểm kê mã. Hệ ảnh cá nhân đã có `CardImageView` với ảnh gốc, spinner, lỗi và thử lại. Giữ đường viết Realm và thao tác chỉnh sửa. |
| Học / Review | Mặt trước, mặt sau, tự chấm, quiz, gõ cách đọc, lựa chọn, luyện viết / chấm nét, kết quả · Review từ xa và gửi đánh giá | [Mặt trước](screenshots/before/study-front.jpg), [tự chấm](screenshots/before/study-review.jpg) từ phiên nhập môn. Đồng nhất theo thiết kế của luồng học hiện có. Các biến thể còn lại kiểm kê mã, review từ xa chưa thử có tài khoản. |
| Khám phá | Hub, Kanji theo chủ đề và nhóm/lưới poster, bấm poster mở chi tiết Từ điển | [Hub trước](screenshots/before/discover.jpg). Giữ cách bố trí danh mục, poster chi tiết đi qua component mới khi có ảnh. |
| Khám phá / Cấp độ | Danh sách cấp độ, chọn loại nội dung, Kanji danh sách/lưới, tìm chữ, chọn nhóm, preview trước/sau thẻ, viết Kanji | Chỉnh hai layout, giữ tìm/lọc và thao tác tạo nhóm. [Danh sách trước](screenshots/before/kanji-list.jpg), [lưới trước](screenshots/before/kanji-grid.jpg). Tìm/chọn/preview/viết được lần theo từ wireframe, chưa chụp đủ các biến thể. |
| Khám phá / Cấp độ | Từ vựng danh sách/lưới · Chi tiết Kanji và Từ vựng · Liên kết sang Từ điển và Bài học | Chỉnh ảnh và loa. [Danh sách trước](screenshots/before/vocab-list.jpg), [lưới trước](screenshots/before/vocab-grid.jpg), [Kanji trước](screenshots/before/kanji-detail.jpg), [Từ vựng trước](screenshots/before/vocab-detail.jpg). |
| Khám phá / Cấp độ | Ngữ pháp danh sách và chi tiết, danh sách bài theo tuần, đọc bài, shadowing, luyện tập và kết quả | Kiểm kê mã. Giữ trình bày đọc và thứ tự bài. Ảnh chỉ áp dụng cho nội dung có hợp đồng API. |
| Khám phá | Tạp chí, lọc danh mục, bài chi tiết/quiz/lưu từ · Tình huống, lọc nhóm, hội thoại/lựa chọn/kết quả · Loto dưới feature flag | Kiểm kê mã và registry. Các màn đọc/quiz độc lập được giữ. Loto đang ẩn với cấu hình mặc định nên không có ảnh baseline. |
| Cài đặt | Tài khoản, giao diện, thông báo/giờ nhắc, âm thanh, mục tiêu/trình độ, ngôn ngữ, analytics, trợ giúp/thông tin, quyền quảng cáo | [Trước](screenshots/before/settings.jpg). Dùng menu, switch và cài đặt hệ thống. Các sheet và menu con được kiểm kê qua mã. |
| Cài đặt | Đăng nhập email/Google/Apple, điều khoản nội dung, chính sách/điều khoản web, About, hỗ trợ, xuất dữ liệu, tác giả bị chặn, đồng bộ, đăng xuất/xóa, cảnh báo và lỗi | Kiểm kê mã. Giữ đường dẫn và hành vi nhạy cảm. Không gửi giao dịch, thông tin tài khoản hoặc thao tác remote trong audit. |
| Paywall | Bảng Pro, gói tháng/năm, loading/unavailable, mua/khôi phục/quản lý, thông tin điều khoản | [Trước](screenshots/before/paywall.jpg) với sản phẩm chưa sẵn sàng. Giữ copy StoreKit và cảnh báo thực tế. |
| Khởi động / Onboarding | Màn nạp khởi động · Mục tiêu, trình độ, nhắc học, lời mời phiên đầu, phiên học và kết quả, bỏ qua | [Mục tiêu](screenshots/before/onboarding.jpg), [trình độ](screenshots/before/onboarding-level.jpg), [nhắc](screenshots/before/onboarding-reminder.jpg), [phiên đầu](screenshots/before/onboarding-first-session.jpg). Giữ nhập môn và permissions. |
| Battle | Tìm trong app target, module, storyboard và registry | Không tìm thấy route/controller Battle trong baseline này. |
| Widget | Study Widget, các họ kích thước trong extension, deep link Ôn/Từ điển/Thẻ chia sẻ trong app | Kiểm kê mã. Extension riêng được build theo scheme. |

## Đối chiếu skill và Apple HIG

Đã đọc `~/.codex-pro2026/skills/ui-ux-pro-max/SKILL.md` và `references/quick-reference.md`. Đã chạy `scripts/search.py 'language-learning mobile app' --domain ux|style|typography|color` (bốn lần) và `--design-system -p FlashcardApp`. UX trả mobile keyboard, bố cục mobile-first và lỗi có đường hồi phục. Style ban đầu trả Material 3/Bauhaus/Micro-interactions, typography trả Kids/Education, màu khớp Language Learning App với chàm và xanh tiến độ. Tra tiếp `touch target dynamic type`, `ios native minimalism` và `japanese readable system` lần lượt trả vùng chạm iOS 44pt, phân cấp giản lược và cặp serif/sans phục vụ chữ Nhật. Dùng nguyên tắc phân cấp đó với Hiragino Mincho và font hệ thống sẵn có. Giữ bộ token chàm/giấy và điều khiển UIKit vì gợi ý thiết kế Claymorphism và landing page của script dành cho bối cảnh khác.

| Ưu tiên | Quy tắc áp dụng và bằng chứng |
| --- | --- |
| 1 · Accessibility | Vùng đọc chính dùng Dynamic Type, điều chỉnh ngôn ngữ VoiceOver cho kana/headword và đặt tên ảnh theo mục từ. Ảnh hỏng đổi sang trạng thái có tên đọc được. Đo màu riêng bên dưới. |
| 2 · Chạm | Loa level rộng theo card, chiều cao tối thiểu 44pt và ký hiệu SF Symbols có chữ Nghe. XCUITest đo cả hai chiều. Các nhóm nút từ điển có khoảng cách 8pt và cao tối thiểu 44pt. |
| 3 · Hiệu năng | Ảnh chi tiết tải bằng Kingfisher, giới hạn decode 800px, giữ kích thước khi tải/lỗi. List tái sử dụng cell và hủy tác vụ trước khi đổi URL, grid giữ cache/prefetch đang dùng. |
| 4 · Style | Đồng nhất nền ảnh theo `surfaceTint` và góc liên tục `Radius.chip/control`. Chữ và ảnh dùng chung ở hai bối cảnh Kanji/từ vựng. UIKit vẫn cung cấp phản hồi nhấn và nút điều hướng. |
| 5 · Bố cục | Gutter 16pt, gap 8pt, bề mặt ảnh tối đa 240pt, fit giữ tỷ lệ. Nút loa nằm cạnh nội dung chính, grid một cột khi AX. Pitch dài giữ scroller cục bộ đang có. |
| 6 · Kiểu chữ/màu | Headword Mincho, Hán Việt/nghĩa đọc theo vai trò riêng, reading và metadata trọng yếu dùng `studySecondary`. Nghĩa gốc và cách đọc lấy từ API. |
| 7 · Chuyển động | Spinner hệ thống trong khung dành sẵn. Giữ chuyển màn native và thiết lập Reduce Motion hiện hữu. |
| 8 · Trạng thái | Không có URL thì giữ bố cục chữ. Có URL nhưng ảnh lỗi thì khung báo ảnh lỗi, CTA và nội dung vẫn đọc được. Empty/retry của cấp độ và từ điển theo luồng hiện hữu. |
| 9 · Điều hướng | Năm tab và các tuyến detail/back/deep link qua wireframe hiện tại. Trong Tự nhớ, lần chạm đầu lộ đáp án, lần kế mở chi tiết. Accessibility label chỉ đọc nội dung đã hiện. |
| 10 · Dữ liệu | Không thay các biểu đồ tiến độ. Kiểm kê vị trí biểu đồ trong Hôm nay và giữ số liệu từ mô hình học hiện tại. |

Tham chiếu Apple. [Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility) · [Buttons](https://developer.apple.com/design/human-interface-guidelines/buttons) · [Typography](https://developer.apple.com/design/human-interface-guidelines/typography) · [Image views](https://developer.apple.com/design/human-interface-guidelines/image-views).

Màu đo theo độ sáng tương đối WCAG trên token sRGB dạng đặc. `studySecondary` trên nền giấy/card/khung ảnh đạt lần lượt 6,68/7,39/6,05:1 ở giao diện sáng và 9,94/8,82/8,04:1 ở giao diện tối. Màu nhấn trên card đạt 8,76:1 (sáng) và 8,07:1 (tối). Phép đo này chỉ áp dụng cho các cặp màu đã nêu. Các chữ chú thích cũ và trạng thái disabled ngoài phạm vi chỉnh chưa được đo toàn bộ.

## Hợp đồng ảnh

- Đối chiếu `GET /api/levels/J4/kanji` và `GET /api/levels/J4/vocabulary` với handler cấp độ. Chi tiết cấp độ nhận lại chính URL đã được xác thực cho dòng được chọn.
- Đối chiếu `GET /api/kanji/{id}` (`illustrationUrl`) và `GET /api/content/lexemes/{id}` (`imageUrl`) với hai handler Go và mẫu GET thật cho 会, いらっしゃる. URL có thể thiếu. DTO bỏ qua kiểu dữ liệu ảnh sai và dùng resolver media đang có. Tái dùng các endpoint hiện có và URL do API cung cấp.
- Dùng chung `EntryIllustrationView` trong chi tiết cấp độ và Từ điển. Ảnh dùng aspect fit, bo góc liên tục và có khung đặt sẵn. Bộ phận rà soát độc lập phát hiện thumbnail trong stack cần được phép co về 0 khi ẩn và chữ phụ UIKit cần đo contrast. Ảnh thumbnail chỉ được gắn vào stack khi có URL và giữ khung vuông 56pt. Chữ phụ học tập dùng token riêng theo ngữ nghĩa.

## Ảnh trước và sau

Ảnh được xuất từ attachment của XCUITest trên simulator, thu nhỏ để xem trong repo. Các cặp dùng cùng route và cùng ví dụ J4. Ảnh lớn/dark là một lượt kiểm tra bổ sung.

| Màn đã đổi | Trước | Sau |
| --- | --- | --- |
| Kanji · Danh sách | [Ảnh](screenshots/before/kanji-list.jpg) | [Ảnh](screenshots/after/kanji-list.jpg) |
| Kanji · Lưới | [Ảnh](screenshots/before/kanji-grid.jpg) | [Ảnh](screenshots/after/kanji-grid.jpg) |
| Kanji · Chi tiết cấp độ | [Ảnh](screenshots/before/kanji-detail.jpg) | [Ảnh](screenshots/after/kanji-detail.jpg) |
| Kanji · Chi tiết Từ điển | [Ảnh](screenshots/before/dictionary-kanji-detail.jpg) | [Ảnh](screenshots/after/dictionary-kanji-detail.jpg) |
| Từ vựng · Danh sách | [Ảnh](screenshots/before/vocab-list.jpg) | [Ảnh](screenshots/after/vocab-list.jpg) |
| Từ vựng · Lưới | [Ảnh](screenshots/before/vocab-grid.jpg) | [Ảnh](screenshots/after/vocab-grid.jpg) |
| Từ vựng · Chi tiết cấp độ | [Ảnh](screenshots/before/vocab-detail.jpg) | [Ảnh](screenshots/after/vocab-detail.jpg) |
| Từ vựng · Chi tiết Từ điển | [Ảnh](screenshots/before/dictionary-vocab-detail.jpg) | [Ảnh](screenshots/after/dictionary-vocab-detail.jpg) |

Cùng một lần chạy hồi quy Tự nhớ. [Chưa bật](screenshots/after/recall-visible.jpg) · [Đang che](screenshots/after/recall-hidden.jpg) · [Vừa lộ một ô](screenshots/after/recall-revealed.jpg).

## Xác minh thực tế

- Baseline `build-and-run` thành công. Ca RED chụp đủ Kanji/Từ vựng trước khi báo thiếu ảnh ở hai chi tiết cấp độ và chi tiết từ vựng Từ điển. Lần mở học từ debug reminder không có thẻ đến hạn trên simulator này. Thay bằng luồng Onboarding thật đã cho ảnh phiên học và tự chấm.
- Lượt tích hợp đầu sau sửa có 60/60 bài qua. Bao gồm XCTest về Home, LevelEntryDetail, DictionaryEntryMapper, Localization và XCUITest đổi list/grid, Tự nhớ, phát âm và mở ảnh thật từ Cấp độ sang Từ điển. Loa được thử thao tác trong simulator, chưa đo tín hiệu âm thanh đầu ra.
- XCTest và XCUITest trên cùng simulator, lần build trung gian sau review ghi 70 bài qua và một lỗi điều hướng trong chính bài chụp AX. Ở AX, bộ chọn loại nội dung chuyển từ segmented control sang menu UIKit. Bài kiểm tra được cập nhật để đi đúng điểm vào này.
- Hạn chế của lượt kiểm tra. Dòng thứ tự nét của 会 báo phản hồi không mong đợi và có nút thử lại trên cả ảnh trước và sau. Runtime của các nhánh phụ thuộc đăng nhập, mua/khôi phục, quyền camera/mic, widget và các biến thể được đánh dấu kiểm kê mã vẫn **NOT VERIFIED**. Chưa đo coverage toàn app và chưa thử ngắt tải ảnh trên simulator.
- `DictionaryUITests/testEmptyResultsAndANetworkErrorThatRecoversOnRetry` qua trên cùng simulator. Retry khôi phục truy vấn đang dùng, và trạng thái không có kết quả được phân biệt với lỗi mạng. [Lỗi có thử lại](screenshots/after/search-error.jpg) · [Không có kết quả](screenshots/after/search-empty.jpg).
- Cảnh báo hiện hữu trong lượt phát âm gồm API audio session được gọi trên main thread. Ca phát âm đã hoàn tất trong lượt kiểm tra đó.
- `xcodebuildmcp simulator build` thành công với app và Widget extension trên cùng iPhone 17. Bản cuối dùng khung ảnh vuông có kích thước bắt buộc, còn dòng thiếu ảnh chỉ chứa cụm chữ. 68 XCTest trong `HomePresenterTests`, `LevelEntryDetailPresenterTests`, `DictionaryEntryMapperTests`, `KanjiBrowseTests` và `LocalizationTests` đã qua với bản này.
- `testLevelRecallHidesAnswersAndRevealsBeforeOpeningDetail` chạy lại và qua trên bản cuối. Ca này kiểm tra ô lưới, dòng danh sách, thao tác lộ đáp án trước khi mở chi tiết và điều hướng trở lại.
- Hai ca ảnh sáng và dark/AX chạy qua trên bản cuối trong `uipro-stabilized.xcresult`. Bài test mở từng loại bằng nút đếm trên dòng J4, chờ trang có dữ liệu rồi mới cuộn. Cách này tránh đoạn chờ animation của menu AX và việc cuộn qua mục cần chụp. Cả bốn chi tiết trong hai cấu hình đều tải được ảnh. Vùng chạm loa cấp độ đạt ít nhất 44 × 44pt.
- Ảnh dark/AX. Kanji [list](screenshots/after/kanji-list-dark-ax.jpg) · [grid](screenshots/after/kanji-grid-dark-ax.jpg) · [chi tiết cấp độ](screenshots/after/kanji-detail-dark-ax.jpg) · [chi tiết Từ điển](screenshots/after/dictionary-kanji-detail-dark-ax.jpg). Từ vựng [list](screenshots/after/vocab-list-dark-ax.jpg) · [grid](screenshots/after/vocab-grid-dark-ax.jpg) · [chi tiết cấp độ](screenshots/after/vocab-detail-dark-ax.jpg) · [chi tiết Từ điển](screenshots/after/dictionary-vocab-detail-dark-ax.jpg).
