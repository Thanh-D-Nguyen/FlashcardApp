# Lưới Kanji J4

## Phương án đã chọn

Đối chiếu [báo cáo Grid Toggle](../grid-toggle/REPORT.md) với ảnh lưới và danh sách trong `/tmp/gridtoggle-shots`. Hai cột đã hợp lý cho J4. Điểm cần chỉnh là nhịp giữa các ô và thứ tự đọc trong từng ô. Ở ảnh cũ, phần chữ sát đáy khung minh hoạ, nhãn Kanji nhỏ khi có ảnh và cách đọc hơi nhạt.

| Yếu tố | Quyết định |
| --- | --- |
| Hai hay ba cột | Giữ hai cột trên iPhone ở cỡ chữ chuẩn. Với màn rộng 402 pt, lề 16 pt và khe 12 pt, mỗi ô rộng khoảng 179 pt. Ba cột còn khoảng 115 pt mỗi ô, khiến cách đọc chữ như 会 và 自 xuống nhiều dòng. Cỡ chữ trợ năng tiếp tục dùng một cột. |
| Tỉ lệ ảnh và chữ | Vùng minh hoạ cao 108 pt, khoảng ba phần năm chiều cao một ô có hai dòng kana. Tranh nằm trọn trong khung theo tỉ lệ gốc. Kanji hiện trên nhãn 26 pt khi có tranh và ở giữa khung với cỡ 44 pt khi chưa có ảnh. |
| Thứ tự đọc và khoảng trắng | Kanji là điểm neo. Âm Hán Việt dùng chữ đậm vừa, cách đọc nhỏ hơn nhưng tăng độ tương phản và xuống dòng theo nội dung. Chừa 8 pt từ hình đến âm Hán Việt, 2 pt giữa hai cấp chữ và 12 pt giữa các ô. |
| Giao diện tối | Mặt thẻ, khung ảnh, chữ và nền dấu chọn dùng màu thích ứng. Dấu chọn có nền riêng để đọc được trên ảnh và trên ô chữ. Tranh giữ màu và độ sáng gốc. |
| Danh sách | Giữ hàng gọn với Kanji lớn, âm Hán Việt, cách đọc và ảnh thu nhỏ khi có URL. Đây là chế độ lướt nhanh qua nhiều mục. Lưới dùng khi muốn nhận diện chữ cùng minh hoạ và chọn nhóm để học. |

Thay đổi trình bày nằm trong `HomeViewController.swift` và áp dụng cho lưới Kanji J4. Các ô kiểu cũ tiếp tục phục vụ lưới cấp độ khác, Từ vựng và bản xem trước nhóm học. Cả hai kiểu dùng chung cơ chế tải ảnh, nút, định danh trợ năng và điều hướng hiện có.

## Kiểm chứng trên simulator

Dùng một iPhone 17 chạy iOS 27.2, scheme `FlashcardApp-Local`, tiếng Việt và cỡ chữ hệ thống Large. Cổng 18081 dùng proxy tạm trên loopback chỉ chuyển tiếp GET công khai sang Kiokoto. Dữ liệu J4 trong lượt này trả URL watercolor thật cho các mục đầu trang. So sánh before/after sử dụng cùng màn J4 và cùng dữ liệu live.

Baseline `ae4971b` build và chạy qua `testLevelLayoutsSwitchIndependentlyAndSurviveRelaunch`. Ảnh baseline được chụp lại để thấy tranh thật, vì ảnh lưu từ Grid Toggle phần lớn chỉ có ô chữ.

Sau chỉnh, `xcodebuildmcp simulator test` build thành công và chạy **26 test, 0 lỗi, 0 bỏ qua** trong giao diện sáng.

- 24 test thuộc `HomePresenterTests`, gồm ưu tiên ảnh API, phân trang, lọc và ghi nhớ lưới/danh sách.
- `testLevelLayoutsSwitchIndependentlyAndSurviveRelaunch` xác nhận hai cột, hàng danh sách, mở chi tiết và lựa chọn bố cục được nhớ riêng khi mở lại app.
- `testJ4KanjiGridSearchWritingAndRecall` xác nhận tìm chữ, luyện viết, tạo và học nhóm, rồi tải các trang tiếp theo.

Trên cùng simulator ở giao diện tối, chạy lại `testLevelLayoutsSwitchIndependentlyAndSurviveRelaunch` với **1 test qua, 0 lỗi, 0 bỏ qua**. Lần đặt giao diện tối đầu tiên gặp simulator đã tự tắt sau lượt sáng. Khởi động lại cùng thiết bị rồi chạy kiểm chứng thành công.

Ảnh xuất từ XCUITest trên cùng simulator. Đã đối chiếu các ô 会, 同, 事 và 自, cách đọc xuống dòng, cùng hàng danh sách có ảnh thu nhỏ.

| Màn hình | Ảnh |
| --- | --- |
| Lưới sáng trước chỉnh | [Before](shots/before-light.png) |
| Lưới sáng sau chỉnh | [After](shots/after-light.png) |
| Lưới tối sau chỉnh | [Dark](shots/after-dark.png) |
| Danh sách sau chỉnh | [Danh sách](shots/after-list.png) |

Phạm vi chạy là một simulator, tiếng Việt và chữ Large. Cỡ chữ trợ năng, en/ja và bản phát hành nằm ngoài lượt kiểm chứng này.
