# GRID-TOGGLE · Chuyển Lưới/Danh sách cho Kanji và Từ vựng

Nhánh `grid-toggle`, từ `be0157e`. Phạm vi: màn cấp độ (`Modules/Home`, chế độ nội dung), tab Kanji và Từ vựng.

## Đã làm

| Mục | Kết quả |
| --- | --- |
| Nút chuyển | Dưới bộ chọn loại nội dung, cùng hàng với tổng số ("167 kanji"). Nút ghi bố cục sẽ chuyển sang, kèm biểu tượng: "Danh sách" (`list.bullet`) khi đang ở lưới, "Lưới" (`square.grid.2x2`) khi đang ở danh sách. Ngữ pháp không có lưới nên nút bị ẩn. Định danh trợ năng là `level_content_layout`, nút cao tối thiểu 44 pt và có chuỗi vi/en/ja. |
| Ghi nhớ | `LevelLayoutPreferences` lưu riêng từng loại trong `UserDefaults` với khóa `com.flashcardapp.level.kanjiLayout` và `com.flashcardapp.level.vocabularyLayout`. Mặc định Kanji là lưới, giữ hành vi J4 hiện tại; Từ vựng là danh sách, giữ hành vi cũ. Giá trị lạ quay về mặc định. Lựa chọn áp dụng cho mọi cấp độ. |
| Danh sách | Dùng lại `ContentRowCell` dạng hàng gọn: chữ lớn, âm Hán Việt/nghĩa và cách đọc. Chạm vào hàng mở `LevelEntryDetail`. |
| Lưới | Dùng lại ô `J4KanjiTile` hiện có, nay áp dụng cho Kanji của mọi cấp và cho Từ vựng. Từ dài tự thu nhỏ để vừa ô. Tìm kiếm và "Chọn chữ để học" của J4 chỉ hiện ở lưới Kanji J4. Chuyển sang danh sách sẽ xoá truy vấn và lựa chọn, các trang đã tải được giữ nguyên, không gọi lại API. Vị trí cuộn của lưới được nhớ theo id cho từng loại. |
| Ảnh | DTO cấp độ nhận thêm `illustrationUrl` (kanji) và `imageUrl` (từ vựng), cả hai đều không bắt buộc. URL đi qua `KanjiCardItem.validatedIllustrationURL`, chỉ nhận http(s) có host. Ảnh từ API được ưu tiên hơn ảnh ghép từ `/content/kanji/groups`. Khi thiếu ảnh, lưới vẫn hiện placeholder chữ như cũ. Ở danh sách, hàng có URL hiện thumbnail 48 pt bên phải (Kingfisher, downsample); hàng không có URL vẫn là hàng chữ như cũ. |

Tệp sửa: `BJTLevelDTO.swift`, `HomeInteractor.swift`, `HomePresenter.swift`, `HomeViewController.swift`, `Cells/HomeCells.swift`, `Localizable.xcstrings` (thêm 3 khoá). Không có tệp mới trong target, không đổi schema Realm.

## Kiểm chứng

Simulator iPhone 17, iOS 27.2 (`AAEE78CE-966D-4502-B637-C4A5C83CDC36`), scheme `FlashcardApp-Local`, DerivedData riêng `/tmp/gridtoggle-dd`.

- **Unit (mới):** `HomePresenterTests` có 3 test mới. Test thứ nhất kiểm tra lựa chọn được nhớ riêng theo loại qua lần mở lại, Ngữ pháp luôn ở danh sách và giá trị lạ quay về mặc định (dùng `UserDefaults` suite riêng). Test thứ hai kiểm tra danh sách J4 ẩn công cụ, xoá truy vấn và lựa chọn, giữ trang đã tải và mở chi tiết. Test thứ ba kiểm tra ảnh từ API thắng ảnh nhóm. `LevelAPITests.testLevelContentMapsOptionalImagesWithoutLosingText` kiểm tra URL hợp lệ, `null`, thiếu trường và `file://` bị loại, chữ vẫn giữ nguyên.
- **Toàn bộ `FlashcardAppTests`:** 1891 test, 0 lỗi, 15 test skip sẵn có.
- **XCUITest:** `testLevelLayoutsSwitchIndependentlyAndSurviveRelaunch` qua. Test kiểm tra lưới hai cột, chuyển sang danh sách có "HỘI"/"カイ", mở chi tiết rồi quay lại, chuyển Từ vựng độc lập, khởi động lại app vẫn giữ lựa chọn, sau đó khôi phục mặc định. `testJ4KanjiGridSearchWritingAndRecall` (luồng lưới J4 cũ) cũng qua. Đã xem 4 ảnh chụp: Kanji lưới, Kanji danh sách, Từ vựng lưới, Từ vựng danh sách.
- **Hạ tầng:** backend local cổng 18081 không chạy. Lượt XCUITest dùng proxy tạm `/tmp/gridtoggle-proxy/proxy.py`, chỉ chuyển tiếp GET `/api/*` công khai sang `https://kiokoto.com`, từ chối mọi phương thức ghi. Mọi GET `/levels…` trả 200. Proxy đã được tắt sau khi chạy.

## Chưa kiểm chứng / chặn ngoài

- **Ảnh thật chưa có:** tại thời điểm chạy, `GET /levels/J4/kanji` và `/levels/J4/vocabulary` trên production chưa trả `illustrationUrl` hay `imageUrl`. Phần hiển thị ảnh mới chỉ được kiểm bằng unit test mapping; chưa có ảnh chụp nào cho thấy thumbnail hay ảnh trong lưới lấy từ trường mới. Tên trường theo yêu cầu của owner và trùng với `illustrationUrl` của `/content/kanji/groups`; cần xác nhận lại khi backend phát hành.
- Chưa chạy ma trận cỡ chữ trợ năng, giao diện tối hay en/ja (theo vòng nhanh trong `ENGINEERING_GUARDRAILS.md` §3). Ở cỡ chữ trợ năng, lưới vẫn dùng một cột như trước.
