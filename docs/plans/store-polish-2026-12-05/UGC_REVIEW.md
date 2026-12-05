# UGC safety — đánh giá độc lập

**Verdict: CHƯA ĐẠT.** Phạm vi iOS là `061d0e6...461f0d0` trên `ugc-store-2026-12-05`. Tôi đối chiếu diff và [ghi chú triển khai](UGC_NOTES.md), rà client và backend, rồi chạy các luồng HTTP bằng tài khoản dùng một lần trên PostgreSQL và Redis riêng. Binary Go được build từ snapshot `2be093b3`. Schema thử nghiệm được cấp bằng script chuẩn của checkout backend, trong đó có migration sync đang làm dở. Các kết quả HTTP dưới đây là kết quả của môi trường local này. [App Review Guideline 1.2](https://developer.apple.com/app-store/review/guidelines/#user-generated-content)

## Checklist Guideline 1.2 và yêu cầu của lane

| Mục | Kết quả | Bằng chứng và cách kiểm tra |
| --- | --- | --- |
| Lọc nội dung phản cảm trước khi đăng | **P0 · GAP** | Xem `CreateDeck` và `ShareDeck` trong `apps/api-go/internal/flashcarddeck/store.go`. Hai đường ghi trực tiếp bộ công khai hoặc token chia sẻ. Không thấy bước lọc tiêu đề, mô tả, văn bản thẻ hay ảnh trước khi hiển thị. Quyền sử dụng ảnh, điều khoản và gỡ bộ thẻ sau báo cáo không thực hiện bước lọc này. |
| Báo cáo bộ công khai trong tối đa ba lần chạm và gửi được | **ĐẠT** | Từ chi tiết bộ của người khác trong **Thẻ → Công khai**, mở menu `…`, chọn **Report deck**, rồi chọn lý do. Lần chạm thứ ba gửi báo cáo. `RemoteDeckPresenter.report()` hiển thị xác nhận sau thành công. API độc lập trả 200 với `success:true` cho cả bốn lý do và cho báo cáo trùng. |
| Báo cáo trong bản xem trước qua link và ở cấp thẻ | **P0 · GAP** | **Thẻ → Thêm bộ thẻ được chia sẻ** dẫn đến `SharedDeckViewController`, chỉ cung cấp xem trước và sao chép. Tôi tìm trong `BJTClient`, bộ đăng ký route Go và handler kiểm duyệt. Route dành cho người học chỉ nhận ID của bộ công khai. Bộ riêng đã chia sẻ qua link vẫn xem được, còn gọi route report với ID thật của bộ trả 404. Không có route báo cáo nhận token hoặc ID thẻ. |
| Phản hồi báo cáo kịp thời | **P1 · NOT VERIFIED** | Có hàng đợi `ops.deck_report` và API quản trị để xử lý, kể cả gỡ bộ. Kiểm tra xác nhận được khả năng tiếp nhận. Thời gian xử lý thực tế chưa có bằng chứng. |
| Chặn tác giả ở thư viện, tìm kiếm, chi tiết theo ID và Discover | **ĐẠT trong các bề mặt đã nêu** | Go áp dụng cùng điều kiện `ops.deck_author_block` trong `ListDecks` và `GetDeck`. `CardPresenter.remoteList(for:)` tìm trên kết quả thư viện và xóa snapshot cũ sau block. Trong phiên đăng nhập mới, hai bộ của cùng tác giả biến mất khỏi danh sách và đều trả 404 ở chi tiết. Tài khoản đối chứng vẫn có cả hai bộ. Registry Discover chỉ có Loto, Magazine và cấp độ BJT, nên không có feed bộ thẻ để lọc. |
| Chặn tác giả khi mở chi tiết qua link | **P0 · GAP** | Bản xem trước dùng client ẩn danh `BJTPublicDeckAPI`, còn sao chép dùng route có đăng nhập riêng. Cả hai truy vấn theo token đều thiếu điều kiện lọc tác giả. Sau khi chặn, chính tài khoản đã chặn vẫn nhận 200 với thẻ mẫu từ link, sao chép được (201) và thấy bản sao mới trong thư viện. Đây là đường nội dung lọt qua bộ lọc. |
| Danh sách đã chặn tồn tại qua khởi động lại và bỏ chặn khôi phục nội dung | **CHƯA ĐẠT · cùng P0 với chặn qua link** | Hai bộ vẫn bị ẩn sau khi đăng nhập lại, xác nhận block được lưu theo tài khoản trong PostgreSQL. Realm chưa có model danh sách chặn, Settings chưa có màn quản lý, và cả lớp API iOS lẫn router Go đều thiếu thao tác liệt kê và bỏ chặn. Payload của bộ người khác thiếu định danh tác giả có thể dùng để lọc link. Không thể kiểm tra relaunch bằng Realm hoặc khôi phục qua unblock. |
| Chấp nhận điều khoản trước khi đăng qua iOS | **ĐẠT trên iOS · P1 ở cấp dịch vụ** | **Chi tiết bộ của mình → Share link** mở điều khoản với ô đồng ý trống và nút Share bị khóa. Presenter chờ callback đồng ý và kiểm tra lại tài khoản trước khi gọi API. Upload từ thư viện tạo bộ riêng. API chia sẻ không nhận bằng chứng đồng ý. Web gọi API chia sẻ trực tiếp từ `deck-detail-client.tsx`, và fixture HTTP của reviewer tạo được link mà không có bước chấp nhận. |
| Thông tin liên hệ từ Settings | **ĐẠT về đường vào · P1 về xác nhận kênh** | **Settings → Contact** công bố `support@kiokoto.com`, có nút sao chép và mở trang feedback theo ngôn ngữ. `/en/feedback` trả HTTP 200. Chưa xác nhận hộp thư nhận thư hay có phản hồi từ người xử lý. |

## Xóa tài khoản · 5.1.1(v)

**P0 · GAP.** Trong Settings khi đã đăng nhập, **Delete Account → xác nhận** đi qua `SettingPresenter.requestDeleteAccount()`, `SettingInteractor`, `AuthSession` và `NativeAuthAPI.deleteAccount()`. Client gửi `POST /api/auth/delete` với bearer, đợi `ok:true` rồi xóa phiên và gọi dọn Realm theo tài khoản. Handler Go gọi `DELETE FROM profile.user_profile`. Endpoint trả 200 và bearer cũ nhận 401 ở `/auth/me`.

Bộ công khai của tài khoản đã xóa vẫn trả 200 cho tài khoản khác, và bản xem trước của bộ riêng đã chia sẻ vẫn trả 200 với thẻ mẫu. Migration của `learning.deck.owner_user_id` không có khóa ngoại cascade về profile, và handler không dọn bộ thẻ hay thu hồi link. Client cũng bỏ qua lỗi của `sync.purgeAllData` trước khi báo thành công. Với Sign in with Apple, iOS hướng dẫn thu hồi thủ công và tôi không tìm thấy bước thu hồi token Apple trong handler xóa tài khoản. Phần thu hồi Apple chưa được thử với tài khoản thật. [Hướng dẫn xóa tài khoản của Apple](https://developer.apple.com/help/app-review/guideline-reference/5-1-1-account-deletion)

## Diff và kiểm thử

- Kiểm tra khóa localization bằng cách so diff Swift với catalog. Cả 12 khóa được dùng ở các dòng thêm hoặc sửa, gồm 9 khóa mới, đều có giá trị `vi`, `en` và `ja`. Chuỗi giao diện đã đủ ba bản dịch. Địa chỉ email dùng chung cho ba ngôn ngữ. Alert hiển thị trực tiếp địa chỉ viết trong mã, nằm ngoài quy tắc `NSLocalizedString` của lane. Chi tiết này thuộc P1 Contact.
- Diff production gồm 9 file (+373/−14). Diff project chỉ đăng ký `ContentTermsViewController.swift` vào app target. Không có thay đổi package, lockfile, SwiftUI, hay quảng cáo trong màn học và ôn tập.
- Script kiểm tra cấu hình môi trường chạy **26/26**.
- `FlashcardAppTests` chạy đủ target bằng scheme `FlashcardApp-Local`, trên **iPhone 17 / iOS 27.2 (24B114)**, tắt parallel testing và chạy theo cấu hình unsigned trong lệnh mẫu của repo. `xcresulttool` ghi nhận **1.633 pass / 1.649 total, 2 fail, 14 skip**. Trong 14 skip có 5 test Keychain và 9 test tích hợp opt-in. `LocalizationTests` pass **10/10**.
- **P1 · Gate full suite đỏ.** Hai lỗi nằm ở `TodayDayJourneyTests.test_adversarial_failedProgressReadMustNotDisplayDayJourneyZeros` và `TodayDayJourneyTests.test_adversarial_userWithZeroDueTwoCardDeckNeverShowsFabricatedFiveCardCount`. Cả hai đã được ghi ở base và file Day Journey không có trong diff lane. Lỗi cảnh báo logout offline ghi trong lượt triển khai không tái hiện trong lượt review này. [Báo cáo Day Journey](../today-dayjourney-2026-12-03/TODAY2_REVIEW.md)
- XCUITest trên cùng iPhone 17, với build ký ad hoc và backend fixture local, chạy **3/3 pass**, không skip. Bài mới `testContactInformationIsReachableFromSettings` xác nhận địa chỉ email và hai thao tác hỗ trợ. Hai bài hiện có xác nhận điều khoản trong Settings, mở được hộp thoại report và block từ bộ công khai, và chỉ bật nút Share khi đã chọn đồng ý. Các bài UI hủy hộp thoại trước khi gửi. Kết quả gửi report, block và xóa tài khoản đến từ lượt HTTP riêng. Tôi đã xem ảnh do test chụp của màn điều khoản và hộp thoại báo cáo trên giao diện tiếng Anh, chế độ sáng.
- Kết quả gốc của lượt review nằm trong `/tmp/ugc-review.ULg5sI/Unit.xcresult` và `/tmp/ugc-review.ULg5sI/UI.xcresult` trên máy chạy simulator. Review thêm một test UI và không sửa production.

Bốn P0 gồm lọc trước khi đăng, phạm vi báo cáo, hiệu lực và quản lý danh sách chặn, và xóa dữ liệu tài khoản. Bốn P1 gồm thời gian xử lý báo cáo, ràng buộc điều khoản ở cấp dịch vụ, xác nhận kênh liên hệ và gate full suite đỏ.

```text
VERDICT=CHƯA ĐẠT
P0=4 P1=4
UNIT_TESTS=1633/1649
```
