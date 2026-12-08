# COUNCIL20 · Lưới Kanji J4

Nguồn phạm vi là mục 01, 06, 07, 08 và 09 trong `/tmp/COUNCIL20_CODEX.md`. Thay đổi nằm trên nhánh `council20-kanjigrid`, từ `010cfb3`.

## Phần iOS

| Mục | Kết quả |
| --- | --- |
| 01 | Tab Kanji của J4 dùng lưới UIKit hai cột, một cột ở cỡ chữ trợ năng. Backend quyết định thứ tự và thành phần của danh sách. Ảnh nhỏ dùng Kingfisher, có tải trước gần vùng nhìn thấy và hủy khi ô được tái sử dụng. Chữ hiện ngay trong lúc tải và khi ảnh thiếu hoặc lỗi. Mở chi tiết vẫn đi qua LevelEntryDetail. |
| 06 | Tìm theo chữ, nghĩa Việt có hoặc không dấu và âm đọc trong các trang đã tải. Màn hình báo phạm vi tìm và giữ hành động tải tiếp cả khi chưa có kết quả. Phiên giữ trang, truy vấn, lựa chọn và vị trí theo UUID khi đổi tab hoặc quay lại từ chi tiết. Menu loại nội dung vẫn dùng được khi cuộn qua bộ chọn. |
| 07 | Chọn tối đa 10 chữ có nghĩa, xem trước hai mặt rồi lưu vào bộ Kanji J4. Hộp thoại báo số thêm và số đã có. Phiên học chỉ mở nhóm vừa chọn. Đăng ký khóa bộ/thẻ J4 với kho hiện có để nhận diện cùng UUID qua lượt lưu lặp và gộp dữ liệu khách. |
| 08 | CardStudy của bộ J4 bắt đầu ở chế độ tự nhớ. Mặt trước chỉ cho thấy chữ và thao tác mở đáp án. Sau khi lật, mặt sau hiện nghĩa, âm đọc và ảnh nếu có. Chỉ lượt tự chấm thành công mới được ghi vào lịch ôn qua luồng đang dùng. |
| 09 | Chi tiết J4 mở màn luyện viết cho chữ có mẫu nét đúng mã Unicode trong tài nguyên KanjiVG đã có. Lượt tập thử dùng canvas và bộ nhận dạng hiện có, không ghi lịch ôn. Tuyến SVG có xác thực SHA-256 hiện có được giữ nguyên. |

Phần giao diện dùng chuỗi vi/en/ja. Việc khôi phục vị trí không tạo chuyển động. CardStudy dùng hiệu ứng mờ khi bật Reduce Motion, và màn cấp độ dùng điều hướng hệ thống thay cho hiệu ứng phóng to trong chế độ này.

## Ảnh gốc và hợp đồng dữ liệu

- Sáu trang công khai của `GET /levels/J4/kanji` có cỡ 30, 30, 30, 30, 30 và 17. Có 167 UUID duy nhất, khớp chỉ số từ `GET /levels`. Mọi dòng đều có nghĩa Việt. Không dòng nào trả về `illustrationUrl` tại thời điểm kiểm kê. [Danh sách J4](https://kiokoto.com/api/levels/J4/kanji?limit=30&offset=0)
- `GET /content/kanji/groups` có 20 thẻ. Sáu ảnh Fluent Emoji khớp cả UUID và chữ J4 gồm 茶, 肉, 魚, 犬, 鳥 và 牛. Cả sáu URL trả HTTP 200 với `image/png`. iOS dùng nguồn này như lớp bổ sung ảnh, với 161 chữ còn lại hiển thị bằng chữ. [Catalog theo chủ đề](https://kiokoto.com/api/content/kanji/groups)
- Manifest N4 của owner ở `~/kanji-art/manifests/n4_results_manifest.json` khớp 167/167 cặp UUID và chữ. Có 167 file WebP trên máy, 164 mục ghi PASS và ba mục ghi FAIL gồm 以, 口 và 少. URL thử cho ảnh gốc của 会 trả HTTP 404. [URL ảnh mẫu](https://kiokoto.com/api/media/kanji-illustrations/u4f1a.webp)

**BLOCKED — mục 01, tranh gốc J4.** Backend cần phát hành các tranh đã qua QC và trả ánh xạ URL đã duyệt theo UUID trong từng trang J4 hoặc qua API theo lô. Ba ảnh ghi FAIL cũng cần quyết định QC trước khi phát hành. Bản iOS hiện tại chạy với catalog đã xác nhận và hiển thị chữ khi thiếu ảnh. Công việc này không yêu cầu App Store Connect.

## Kiểm chứng

- Scheme `FlashcardApp-Local`, iPhone 17, iOS 27.2, UDID `AAEE78CE-966D-4502-B637-C4A5C83CDC36`. Dùng XcodeBuildMCP CLI với Derived Data riêng cho lane.
- Build Simulator qua. XCTest tập trung gồm HomePresenter, CardStudyPresenter, LevelEntryDetailPresenter, KanjiWriting, KanjiStrokeDrawing và Localization. Lượt 139 XCTest qua gồm chống trùng qua Realm thật trong bộ nhớ, gộp Guest, tìm qua trang, ghép ảnh đúng chữ, lật trước khi chấm và luyện viết đúng mã Unicode.
- Đợt thử RED ban đầu dừng ở lỗi biên dịch do đang thay đổi giao diện giữa HomePresenter và HomeWireframe, nên không có bằng chứng RED từ assertion. Chưa đo độ bao phủ cho phạm vi mới.
- Rà soát độc lập phát hiện thao tác đổi tab khó tiếp cận khi cuộn sâu, trùng thẻ sau gộp Guest và các xung đột layout khi ẩn ảnh hoặc nút đọc. Các điểm này đã được sửa trong lane.
- XCUITest `testJ4KanjiGridSearchWritingAndRecall` qua trên iPhone 17 ở giao diện sáng, cỡ chữ mặc định và tiếng Việt. Test mở đúng lưới hai cột, tìm chữ không dấu, mở chi tiết và màn viết, quay lại với bộ lọc còn nguyên, lưu nhóm, lật và chấm, rồi tải năm trang tiếp để tìm 肉 ở trang cuối. Đã xem cả hai ảnh chụp từ app đang chạy. [Lưới trang đầu](/tmp/council20-kanjigrid-verified/j4-kanji-grid.png) · [Ảnh của 肉 ở trang cuối](/tmp/council20-kanjigrid-verified/j4-kanji-last-page-art.png)
- Do backend phát triển ở cổng 18081 ban đầu không chạy, lượt XCUITest dùng proxy localhost tạm thời chỉ chuyển tiếp GET công khai sang Kiokoto. Build dùng cấu hình Local của repo. Một số lượt Simulator bị dừng bằng tín hiệu kill khi khởi chạy test. Lượt chạy lại từ test products đi hết luồng và đã xác nhận đủ sáu GET J4 trả 200.
- **NOT VERIFIED** trên thiết bị với cỡ chữ trợ năng, Reduce Motion, cuộn sâu rồi đổi tab, mạng chậm và đồng bộ J4 qua hai thiết bị. Các kiểm tra phân trang, quay về từ chi tiết, gộp Guest trong Realm và kiểm tra bản dịch đã chạy trong phạm vi nêu trên.
- Home và LevelEntryDetail giữ điều hướng trong wireframe. CardStudy áp dụng chính sách hiện mặt thẻ cho khóa bộ J4. Kho lưu tái dùng `clientDeckKey` và `clientCardKey` hiện có, nên không cần migration. Catalog chuỗi chỉ thêm 15 khóa của lane. Các thay đổi dùng tệp đã có trong target.
- `CardStudyPresenter` là điểm tích hợp dùng chung với Todayflow. Khi hợp nhánh, giữ chế độ lật của J4 trong phần khởi tạo phiên học cùng logic checkpoint của Todayflow. Chưa kiểm thử hai lane sau khi hợp nhánh.
