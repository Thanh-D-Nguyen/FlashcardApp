# COUNCIL20 Todayflow

Phạm vi gồm các mục 02, 05, 10, 11, 12, 13, 14 và 15 của đề xuất Codex. Bàn giao trong worktree `council20-todayflow`, trên nền `010cfb3`.

| Mục | Phần iOS đã triển khai | Phụ thuộc còn lại |
| --- | --- | --- |
| 02 · Phiên đầu | Tối đa 5 thẻ từ bộ cá nhân đã có. Với máy trống, mục tiêu thi và sống/làm việc tải bài có hoạt động qua LessonReader và dùng cache bài khi máy đã tải. Du lịch tạo 5 thẻ từ ngữ liệu tàu và mua sắm có sẵn của app, học được ngoại tuyến. Nếu bài chưa tải được, người học có thể thử lại hoặc tạo thẻ bằng tay. CTA **Học thử** ở Today mở lại chọn mục tiêu và cấp. Hoàn tất bài hoặc ôn thẻ theo cơ chế lưu hiện có. | **BLOCKED** · Khách chọn J4+ cần bài mẫu miễn phí đúng cấp được duyệt ở mục 03. iOS dùng bài J5 thấy rõ cấp, hoặc dùng cấp đã chọn khi quyền truy cập cho phép. |
| 05 · Tổng kết | Phiên local hiện lượt đã lưu, thẻ cần ôn lại, lịch gần nhất từ FSRS, và số còn đến hạn sau phiên Today. Có nút ôn nhóm hay sai và nút về Today. Phiên tài khoản hiện số xác nhận thành công và số lượt Again/Hard cần ôn thêm, cùng lối về Today. | **BLOCKED** · API gửi điểm tài khoản trả `success`. Cần API xác nhận lịch kế tiếp hoặc lịch theo thẻ trước khi hiển thị mốc ôn của phiên tài khoản. |
| 10 · Tiếp tục phiên | Checkpoint theo tài khoản và bộ thẻ, hết hiệu lực lúc 04:00. Today chỉ mời tiếp tục khi còn thẻ chưa trả lời. Khi mở lại, đối chiếu lượt đã lưu ở Realm và bỏ thẻ đã xóa. Nếu cùng phiên được mở ở hai màn, màn tiếp tục mới giữ quyền ghi. | |
| 11 · Tuần này | Mở báo cáo thứ Hai–Chủ nhật theo ngày học 04:00. Hiện số thẻ riêng biệt đã ôn, bài đã hoàn tất, ngày có hoạt động và tối đa 5 thẻ hay sai theo lịch sử trên máy. | **BLOCKED** · Cần xác nhận phạm vi dữ liệu dự báo và quyền Pro trước khi phát hành thử nghiệm xu hướng bốn tuần và tải ôn sắp tới. |
| 12 · Ôn 5 thẻ | Khi có tồn ngoài phiên hoặc quay lại sau thời gian nghỉ với trên 5 thẻ đến hạn, bộ chọn thời lượng cho chọn 5 thẻ ưu tiên theo lịch. CTA lấy tối đa 5 thẻ, lựa chọn áp dụng cho một lần mở. Tổng kết đọc lại số đến hạn của bộ. | |
| 13 · Nhắc học | Bỏ lượt nhắc của ngày học khi đã xong phần ôn hoặc đạt mục tiêu ngày, dựa trên snapshot cùng tài khoản, múi giờ và ngày học. Hiện lời nhắc trung tính với số đến hạn bằng 0, giữ giờ người dùng chọn. | |
| 14 · Widget | Tổng kết phiên ôn thành công thứ hai hiện một lời mời có thể bỏ qua. Hướng dẫn dùng tên app từ bundle và giải thích widget mở luồng ôn. Bộ đếm dùng chung cho phiên local và phiên tài khoản trên thiết bị. | |
| 15 · Ngày thi | Chọn ngày thi và một bộ thẻ từ **Tuần này**. Lưu theo tài khoản. Số phiên gợi ý dựa trên ngày còn lại, số thẻ mới và đang đến hạn, cùng kích thước phiên thường dùng. | |

## Kiến trúc và xác nhận dữ liệu

Today, Onboarding, CardStudy và CardReview giữ UIKit/VIPER. Interactor đọc Realm, lịch ôn và tiến độ bài. Wireframe điều hướng. Snapshot widget có thêm các trường tùy chọn tương thích dữ liệu cũ. Checkpoint và ngày thi lưu bằng UserDefaults. Diff giữ nguyên schema Realm và API, tránh các module của lane Kanji và Pro Dictionary. Catalog thêm 30 khóa với đủ vi/en/ja. Kiểm tra JSON xác nhận 1.420 khóa cũ giữ nguyên. Các đường điều hướng và hiệu ứng mới tôn trọng Reduce Motion.

Danh mục J5 công khai có 84 bài. Đã xác nhận GET ẩn danh của `j5-w02-l04` (mục tiêu thi) và `j5-02-office-daily` (sống/làm việc) đều trả đúng slug và cấp J5, mỗi bài có 5 hoạt động. Đường ghi qua mạng hiện có giữ nguyên. Bài và câu trả lời khách dùng cơ chế lưu cục bộ hiện có. Nội dung du lịch lấy từ từ vựng trong Day Journey và Learn from Life. Phiên này lưu thẻ do người học chọn học và kết quả chỉ phát sinh khi người học trả lời.

Rà soát độc lập đề xuất chặn đổi tài khoản và cạnh tranh quyền ghi khi mở lại phiên, cùng hai điểm về đồng hồ lùi và snapshot tài khoản cũ. Đã triển khai chặn cả bốn trường hợp. Kiểm tra hồi quy bao gồm đổi tài khoản, đóng app sau khi lưu, bỏ thẻ đã xóa, mốc 04:00, lựa chọn phiên ngắn, lời mời widget một lần và lọc snapshot theo tài khoản/múi giờ.

## Kiểm chứng trên simulator

- `xcodebuildmcp simulator build` với scheme `FlashcardApp-Local` thành công. Các tệp Swift chỉnh sửa đã có trong target tương ứng. Kiểm tra `git diff --check` sạch.
- Lượt `xcodebuildmcp simulator test` đầy đủ theo phạm vi trên iPhone 17 (iOS 27.2) ghi **320 pass, 0 fail, 0 skip, 1 expected failure có sẵn**. Chạy 13 lớp XCTest và hai XCUITest. Expected failure thuộc kiểm tra thay thẻ qua đêm của Day Journey cũ. Bộ test dùng `-parallel-testing-enabled NO` và `-enableCodeCoverage YES`.
- Đã xem ảnh thật từ hai XCUITest ở giao diện sáng, cỡ chữ mặc định, tiếng Việt. Onboarding dùng bộ cục bộ có sẵn trên simulator và xác nhận lưu câu trả lời. Today tạo thẻ, lưu câu trả lời, đóng/mở app, tiếp tục đúng thẻ, mở tổng kết và vào **Tuần này**. Ảnh cho thấy lịch ôn tiếp theo, số thẻ cần ôn, lời mời widget và phần kế hoạch thi. Kiểm tra riêng với Realm trong bộ nhớ xác nhận bộ du lịch tạo đủ năm thẻ và dùng lại bộ đã có.
- Kết quả lượt đầy đủ: `test_sim_2026-12-08T06-08-37-317Z_pid13775_bc3d0d97.xcresult`. Coverage dòng theo file trong lượt này: `CardStudyInteractor.swift` 67/70, `TodayInteractor.swift` 320/354, `OnboardingInteractor.swift` 283/330 và `StudySnapshotRefresher.swift` 118/124.
- Sau khi chỉnh bộ chọn phiên ngắn và số thứ tự khi tiếp tục, chạy lại 142 XCTest và một XCUITest, cả 143 pass. Ảnh tổng kết của lượt này hiện đồng nhất 2/2 thẻ trong phiên và 2/2 đã lưu. Kết quả: `test_sim_2026-12-08T06-11-34-586Z_pid18018_599bc37e.xcresult`.
- Bản chốt đã build lại cả hai màn tổng kết rồi chạy 34 XCTest CardReview và XCUITest Onboarding, cả 35 pass. Đã xem ảnh màn tổng kết cuối, nút **Về màn Hôm nay** nằm ngay sau số liệu. Kết quả: `test_sim_2026-12-08T06-14-36-794Z_pid22421_d68fd0c5.xcresult`.
- Lượt RED ban đầu vướng linker do build bắt đầu trước lúc mã nguồn ổn định, nên thiếu RED hành vi cho kiểm tra nhắc trung tính. Hai lượt trên simulator dùng chung bị gián đoạn khi runner nhận SIGKILL. iPhone 18 Pro thử riêng gặp lỗi CoreSimulator thiếu display port, nên quay về iPhone 17 để hoàn tất. Lượt chạy đầy đủ phát hiện fixture Tuần này còn theo 00:00. Đã chuyển fixture sang khung thời gian sau 04:00 và kiểm riêng biên 04:00.
- **NOT VERIFIED** · Chưa chạy bài miễn phí online trong app Local vì backend localhost chưa lắng nghe khi đối chiếu. Chưa thao tác widget thật trên SpringBoard, chờ thông báo iOS tới giờ hoặc thực hiện giao dịch ASC. Bản dịch vi/en/ja qua kiểm tra catalog. Quan sát UI chỉ ở thiết bị và cấu hình nêu trên.
