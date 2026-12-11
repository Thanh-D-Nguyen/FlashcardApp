# Kiokoto · Hiệu năng năm tab

Ngày 2026-12-12 JST. Worktree `fc-perf-jank`, mốc gốc `e462cc6`. Main checkout sạch và trùng `origin/main` lúc bắt đầu. Phạm vi là lane hiệu năng từng tab.

Đã đọc brief, `AGENTS.md`, `docs/ENGINEERING_GUARDRAILS.md` và các quyết định liên quan trong báo cáo Today Focus, Today Enrich, Brand Polish và App Store. Giữ mốc 04:00 của Today, nội dung Week/Word/Resume, bốn mục Cards, phân trang và fallback Dictionary, bố cục và animation Discover, cũng như kiểm tra phiên tại Settings. CodeGraph của worktree chưa có index. Context của checkout main ở cùng commit và mã nguồn có số dòng được dùng cho lần rà này.

## Mốc trước khi sửa

| Tab | Đường chạy trên `e462cc6` và bằng chứng | Cách đối chiếu |
| --- | --- | --- |
| Today | `TodayViewController.swift:26–30` gọi `TodayPresenter.swift:328–348,745–748` đồng bộ khi xuất hiện. `TodayInteractor.swift:113–139` dựng snapshot từ các bộ thẻ và lịch ôn. `ReviewHistoryStore.swift:85–91,133–139,191–196` sắp xếp và giải mã **mọi** lần trả lời thành giá trị Swift chỉ để so tập khóa bộ lập lịch, gồm cả lịch sử ngoài cửa sổ 30 ngày. `TodayInteractor.swift:298–319` cũng dựng ứng viên của bộ ưu tiên lần hai khi bộ đó rỗng. Ảnh ở `CardImageView.swift:78–112` đã xử lý nền hoặc qua Kingfisher. | Đo riêng kiểm tra lịch đã có bằng Realm fixture với lịch sử lặp trên cùng Simulator. Kiểm lịch thiếu, thuật toán cũ, loại kết quả bản mới và cách ly tài khoản. |
| Dictionary | `DictionaryViewController.swift:57–61,147–159,218–236` dựng lại bảng idle khi relay lịch sử phát nguyên giá trị cũ. `DictionaryPresenter.swift:221–235` khởi động lại yêu cầu Kanji nếu quay lại khi request còn chạy. Bảng kết quả thật đã giữ footer riêng và chèn phần đuôi của trang mới ở `DictionaryViewController.swift:322–349`. | Đếm lần phát lịch sử và số request đang chạy. Kiểm lại cập nhật/xóa lịch sử và retry sau lỗi. |
| Cards | `CardPresenter.swift:245–258,274–280,450–461` dựng thư viện cục bộ hai lần khi khách mở tab/đổi scope. Callback đăng nhập ở dòng 505–512 cũng lặp bước reset cache và render mà `loadServerData` đã làm. Mỗi lượt đi qua `DeskInteractor.swift:32–34` → `DeskManagement.swift:56–60`, chuyển toàn bộ thẻ từ Realm, lọc/sắp xếp/dựng row ở `CardPresenter.swift:402–440`. Cả ba scope máy chủ làm việc này rồi thay nội dung. | Đếm lần đọc thư viện cục bộ qua vòng mở, đổi scope, sửa bộ và quay lại. Giữ trạng thái tài khoản, cache máy chủ, thứ tự và CTA hiện có. |
| Discover | `DiscoverViewController.swift:13–33,44–76,296–356` tạo stack/hiệu ứng vào màn một lần, ambient chạy khi hiện và dừng khi rời, chỉ trên thẻ nổi bật. `DiscoverPresenter.swift:78–104,122–136` tải từ `viewDidLoad`, với tối đa một fallback Magazine trong lượt tải. Không thấy việc lặp đáng sửa trên đường chuyển tab đã rà. | Mở, cuộn và quay lại trên Simulator. Giữ nguyên mã. |
| Settings | `SettingPresenter.swift:187–220,541–554,609–610` phát section kể cả khi không đổi, qua `SettingViewController.swift:65–72` thành `reloadData` mỗi lần. Với tài khoản, `AuthSession.swift:148–174` gọi `me` mỗi lần và có thể phát auth rồi completion cho cùng một profile. Với khách, nhánh không token hoàn tất ngay. | Đếm section thực sự phát và giữ giá trị mới, giữ kiểm tra hết hạn và xử lý offline. |

Phép đo CPU này chỉ đo lời gọi đồng bộ của Realm trong một fixture có lịch đã dựng. Nó có thể xác nhận chi phí giải mã lịch sử được gỡ khỏi đường mở Today. Báo cáo giữ từng lượt và khoảng dao động, không dùng ngưỡng thời gian làm điều kiện XCTest. Số thao tác của các tab còn lại đo bằng spy. Không quy đổi các phép đo này thành FPS hay thời gian chuyển tab.

Mốc Simulator trước khi sửa: iPhone 17 / iOS 27.2, Debug `FlashcardApp-Local`, chạy XCTest tuần tự, 36.400 lần trả lời có sẵn và 400 lịch đang dùng, 2 lượt làm nóng và 9 mẫu. Trung vị **862,7 ms**, min–max **855,5–875,7 ms** cho riêng `ensureSchedules`. Số lịch và giá trị lịch giữ nguyên. Bốn test cơ chế khác xác nhận các đường lặp ở Cards, Dictionary và Settings trước khi chỉnh mã.

Đường Today còn gọi `TodayInteractor.swift:328–331` để dựng mã nội dung cho mỗi thẻ, mỗi hash lại dùng 32 lần `String(format:)` trong `StudySession.swift:38–44`. Đối chiếu riêng snapshot của một bộ Realm 1.500 thẻ, với một lịch đang đến hạn, sau khi sửa kiểm tra lịch. Chuỗi SHA-256 đã lưu phải khớp từng byte với fixture hiện có trong `StudySessionTests`.

## Thay đổi và đối chiếu

| Tab | Sau thay đổi | Kết quả trước → sau |
| --- | --- | --- |
| Today | `RealmReviewHistoryStore.ensureSchedules` lấy cặp thẻ/kết quả duy nhất trong Realm trước khi ánh xạ sang kỹ năng. Điều kiện và thứ tự khi phải dựng lại lịch được giữ. `StudyCard.contentVersion` ghi trực tiếp các chữ số hex UTF-8, cùng dữ liệu đầu vào, phân cách trường và SHA-256. | Kiểm tra lịch **862,7 → 301,5 ms** (trung vị 9 lượt), **855,5–875,7 → 300,0–304,6 ms** (min–max). Snapshot với 1.500 thẻ **99,0 → 58,4 ms**, **98,2–99,8 → 57,9–59,3 ms**. Hai phép đo dùng fixture riêng. Realm vẫn duyệt lịch sử đồng bộ trong mẫu lớn. |
| Dictionary | `DictionaryPresenter` chỉ phát relay lịch sử khi giá trị đổi. Lượt tải Kanji đang chạy được dùng chung khi quay lại, và lần xuất hiện sau lỗi vẫn có thể thử lại. | Chuỗi có thêm một truy vấn, quay lại tab, xóa truy vấn **3 → 2** lần phát. Hai lượt vào trước khi trả lời **2 → 1** request Kanji, với một lần thử lại sau lỗi ở cả hai bản. |
| Cards | `CardPresenter` dựng dữ liệu cục bộ cho scope Của tôi và dùng một lần render đầu khi tải; vẫn cập nhật khi phản hồi đến. | Chuỗi khách mở Của tôi, đổi qua ba scope, mở lại Gần đây và quay về Của tôi **12 → 2** lần đọc toàn bộ thư viện, với **0** lần đọc toàn bộ ở scope phía máy chủ. |
| Discover | Giữ đường đã rà và animation hiện tại. | Tải phụ theo `viewDidLoad`, không thấy nguồn công việc lặp đáng sửa khi đổi tab. |
| Settings | `SettingPresenter` so sánh toàn bộ section đã dựng trước khi phát. Rollback công tắc vẫn phát giá trị đã lưu. `/auth/me` giữ lịch kiểm tra phiên cũ, gồm xử lý hết hạn và cancellation khi rời màn. | Mở màn với profile cũ và callback quyền thông báo giống cũ **3 → 0** lần phát; lượt sau khi profile đổi **2 → 1**. |

Phép đo Realm lưu các mẫu theo mili giây, làm tròn một chữ số:

- Trước: 861,2 · 857,9 · 863,8 · 862,7 · 868,8 · 855,5 · 862,4 · 875,7 · 870,4.
- Sau: 300,7 · 300,8 · 300,0 · 301,2 · 302,8 · 301,5 · 302,7 · 304,6 · 302,4.

Mỗi lượt đọc dùng cùng Simulator, cửa sổ dữ liệu cố định và dữ liệu Realm dựng trước ngoài đoạn đo. Số lịch và giá trị lịch được kiểm tra để phát hiện vô tình bỏ qua lượt đọc hoặc dựng lại lịch. Phép đo bao gồm query Realm, ánh xạ khóa và đối chiếu trạng thái. Chưa có profile để quy riêng phần còn lại cho từng hàm Realm hay Swift.

Snapshot 1.500 thẻ gọi trực tiếp `TodayInteractor.reloadSnapshot` với một lịch đến hạn. Kiểm từng lượt giữ nguyên plan `returning` và số đến hạn. Mốc trước của phép đo này đã có tối ưu kiểm tra lịch, còn bước định dạng hash dùng mã cũ. Hai lượt làm nóng, sau đó chín mẫu mili giây:

- Trước: 98,7 · 98,7 · 99,3 · 99,4 · 99,0 · 99,8 · 98,8 · 98,2 · 99,2.
- Sau: 58,5 · 58,2 · 57,9 · 58,0 · 59,3 · 57,9 · 58,4 · 59,0 · 58,7.

Hai phép đo dùng cùng XcodeBuildMCP, iPhone 17 và Debug, không gắn ngưỡng thời gian. Patch cục bộ tái tạo hai test đo nằm ở `/tmp/fc-perf-jank2-evidence/benchmark.patch`. Test giữ lại trong repo kiểm giao diện nhận đúng cập nhật, đếm công việc lặp và kiểm tương thích dữ liệu.

## Build và kiểm chứng

| Gate | Đạt | Lỗi ngoài dự kiến | Bỏ qua | Lỗi dự kiến |
| --- | ---: | ---: | ---: | ---: |
| RED trên mã gốc, gồm mẫu đo Realm | 3 | 4 | 0 | 0 |
| GREEN cùng bảy ca | 7 | 0 | 0 | 0 |
| Snapshot 1.500 thẻ, mốc trước đổi format | 1 | 0 | 0 | 0 |
| Snapshot 1.500 thẻ và fixture hash sau đổi format | 2 | 0 | 0 | 0 |
| Lượt cuối gồm XCTest và XCUITest | 288 | 0 | 0 | 1 |
| Trình kiểm tra môi trường | 26 | 0 | 0 | 0 |

- XcodeBuildMCP đã build và launch `FlashcardApp-Local`, sau đó build-for-testing và test trên iPhone 17 iOS 27.2, UUID `AAEE78CE-966D-4502-B637-C4A5C83CDC36`. Lượt cuối chạy với `CODE_SIGNING_ALLOWED=NO -parallel-testing-enabled NO -enableCodeCoverage YES`. Các tệp Swift đều đã thuộc target có sẵn.
- Lượt cuối gồm 282 ca XCTest đạt, một ca XCTest lỗi dự kiến và sáu XCUITest đạt. Lỗi dự kiến sẵn có là `TodayInteractorTests.test_journeyDoesNotRestoreReviewProgressForACardReplacedOvernight`, ngoài phạm vi lane. Lần đo snapshot đầu tiên dùng kỳ vọng `due` thay vì `returning`; đã sửa kỳ vọng theo fixture và chạy lại mốc trước. Lỗi biên dịch trung gian khi gọi `byteCount` đã được sửa bằng API tĩnh `SHA256.Digest.byteCount`.
- XCTest đã chọn: `ReviewHistoryStoreTests`, `StudySessionTests`, `TodayInteractorTests`, `TodayPresenterTests`, `CardPresenterTests`, `CardLibraryScopesTests`, `CardsIntegrationTests`, `DictionaryPresenterTests`, `DictionaryViewControllerTests`, `SettingPresenterTests`, `DiscoverPresenterTests` và `ReviewSyncTests`. Sáu XCUITest kiểm Today mở phiên ôn từ reminder, Dictionary mở/đóng bộ chọn ảnh, Cards/Cài đặt khi offline, bốn mục Cards, đổi giao diện trong Settings và thứ tự các lối vào Discover.
- Coverage theo tệp từ lượt cuối: `ReviewHistoryStore.swift` 168/168, `StudySession.swift` 202/215, `DictionaryPresenter.swift` 192/218 và `SettingPresenter.swift` 770/952 dòng. `CardPresenter.swift` 452/581 dòng, riêng `reload()` 15/17. Đây là coverage của các tệp đã đo trong suite tập trung.
- `scripts/tests/environment-validation.sh` đạt 26 ca. `git diff --check` sạch. `xcresulttool get test-results summary` xác nhận số ca của lượt cuối. Log XcodeBuildMCP trong `~/Library/Developer/XcodeBuildMCP/workspaces/fc-perf-jank-85e5e0e755af/` và log chạy ở `/tmp/fc-perf-jank2-evidence/`. Bundle lượt cuối là `test_sim_2026-12-11T18-26-37-742Z_pid16537_60057ac0.xcresult`.

Ảnh từ app Debug thật, giao diện sáng, tiếng Việt, cỡ chữ mặc định, ảnh PNG 1206 × 2622. Dùng bộ thẻ mẫu có sẵn của Debug và cờ `-disableAds` để chụp. Đã mở lần lượt năm tab, cuộn xuống và về đầu Discover, rồi trở lại Today.

- [Today, tiếp tục phiên ôn và từ của ngày](shots/01-today.png)
- [Dictionary, trang chủ offline](shots/02-dictionary.png)
- [Cards, mục Của tôi với các bộ thẻ mẫu](shots/03-cards.png)
- [Settings, giao diện khách và tùy chọn](shots/04-settings.png)

## Bàn giao

- `598831e` giảm chi phí đọc lịch Realm và mã hóa SHA-256 trong Today.
- `a8eee48` bỏ lượt đọc/dựng thư viện lặp trong Cards.
- `dd772d0` bỏ lượt tải lại lịch sử không đổi và dùng chung request Kanji đang chạy.
- `5817d27` chỉ phát section Settings khi đổi hoặc cần đồng bộ lại giá trị công tắc.
- Diff mã và test gồm 10 tệp, +167/−36 dòng. Báo cáo và bốn ảnh là năm tệp bằng chứng. Realm schema, Xcode target membership và hợp đồng backend giữ nguyên.
- Repo có 0 GitHub Actions workflow theo API và không có tệp `.github/workflows/`. Không có lượt CI đã cấu hình để theo dõi.
- **NOT_VERIFIED** cho thời gian chuyển tab, frame drops, độ mượt trên iPhone thật và cảm nhận của owner. Chi phí đồng bộ còn lại của một fixture Today lớn được ghi ở bảng trên. Luồng backend live và tài khoản thật cũng **NOT_VERIFIED**. `localhost:18081` từ chối kết nối, nên kiểm UI qua các luồng offline và kiểm presenter qua XCTest.
