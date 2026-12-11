# Kiokoto · Phiên đăng nhập và ảnh ngữ pháp, câu ví dụ

Ngày 2026-12-11 JST. Worktree `fc-session-img`, base `0e061f4`.

## Phiên 24 giờ · NOT_FOUND

Không tìm thấy giới hạn 24 giờ trong ứng dụng iOS. Tuổi thọ phiên do backend quyết định. Không sửa mã xác thực.

| Điểm truy vết | Hành vi hiện tại |
| --- | --- |
| `AuthSession.signIn`, `currentUser`, `bearerToken`, `currentAuthProvider` | Email, Google và Apple đổi thông tin đăng nhập lấy token ứng dụng. `/auth/me` xác nhận hồ sơ trước khi lưu. Đọc lại phiên kiểm tra token hợp lệ về ký tự và UUID khi cần. Không đọc timestamp hoặc claim của token phiên. |
| `KeychainAuthTokenManager.save`, `storedSession`, `clear` | Mục Keychain hiện tại lưu `accessToken`, `userId`, `authProvider`. Định dạng cũ đọc hai mục token và user ID. Không có tuổi phiên trong Keychain hay UserDefaults. |
| `NativeAuthAPI.me`, `request`, `isValidToken` | Gửi bearer đến host theo `EnvironmentConfig` lúc subscribe. Kiểm tra ASCII và HTTP, ánh xạ HTTP 401 sang `.unauthorized`. Đọc JWT ở `GoogleIDTokenProvider` chỉ kiểm tra `aud` của Google trước khi đổi token. |
| `BJTLearnerAPI.perform` và nhánh xử lý 401 | API tài khoản lấy bearer từ `AuthSession`, loại phản hồi nếu bearer đã đổi và ánh xạ 401 sang `.signInRequired`. Các luồng có xác minh lại gồm `SyncCoordinator`, `CardLibraryServerInteractor`, `DeckSharingInteractor` và `PictureSearchInteractor`. |
| `SceneDelegate.sceneWillEnterForeground`, `SyncCoordinator.handleForeground`, `SettingPresenter.viewWillAppear` | Foreground kích hoạt snapshot và đồng bộ. Mốc 60 giây trong sync giới hạn tần suất pull. Settings tải lại hồ sơ bằng `AuthSession.refresh`. Luồng khởi động chuẩn bị dữ liệu và điều hướng. |
| `AuthSession.refresh`, `clear`, `logout`, `finishAccountDeletion` | HTTP 401 của `/auth/me` xóa phiên còn cùng generation. Lỗi mạng giữ phiên. Đăng xuất chủ động xóa cục bộ trước khi thu hồi phía máy chủ. Xóa tài khoản cần xác nhận của server. Generation chặn phản hồi cũ cập nhật phiên. |

Tìm theo chuỗi và lần theo các caller sau khi CodeGraph báo worktree chưa có index.

```sh
rg -ni '86_?400|24\s*\*\s*60|addingTimeInterval\(|timeIntervalSince|expir|jwt|willEnterForeground|didBecomeActive|statusCode == 401|clearToken' FlashcardApp -g '*.swift'
rg -n '401|refresh\(|AuthSession.shared.clear|authSession.clear|session.clear|\.logout\(|KeychainAuthTokenManager|\.accessToken|appMovedToForeground' FlashcardApp/{AppDelegate.swift,SceneDelegate.swift,Commons,Networks,Modules,Services} -g '*.swift'
rg -n 'token|expires|expiry' FlashcardApp -g '*.swift' | rg 'UserDefaults|Calendar|Date|expiration|lastLogin|signedInAt'
```

Hằng số 86.400 giây tìm thấy trong lịch học, review, sync review và màn Today. Test hồi quy tạo token giả lập có hình dạng JWT, `iat` cách 7 hoặc 89 ngày và `exp` cách ngày phát hành 24 giờ. Session được dựng lại từ token store in-memory rồi đi qua `NativeAuthAPI` thật với `URLProtocol` giả lập. Cùng bearer được gửi cho HTTP 200 và lần xác minh tiếp theo. HTTP 401 làm mất hồ sơ, bearer và cả hai giá trị trong store. Tuổi của token là dữ liệu fixture.

## Ảnh Production · NOT_VERIFIED

GET công khai lúc **21:54:45 JST ngày 2026-12-11**. Kiểm tra các khóa JSON ở mọi cấp, đối chiếu với báo cáo polish2 §4 lúc 21:21 JST.

| Endpoint | HTTP | Bằng chứng |
| --- | --- | --- |
| [Danh sách ngữ pháp J4](https://kiokoto.com/api/levels/J4/grammar) | 200 | 30 mục. Các khóa `details`, `explanationVi`, `id`, `jlptLevel`, `meaningVi`, `pattern`. Không có khóa ảnh. |
| [Chi tiết mẫu 1](https://kiokoto.com/api/content/grammar/09473ad6-8284-4090-a427-25c0f58df990), [mẫu 2](https://kiokoto.com/api/content/grammar/73b3d3ca-f552-4c95-a1cb-7ef2593e4ffb) | 200 | Cả hai có `id`, `pattern`, `meaningVi`, `jlptLevel`, `category`, `details`. Các dòng detail có `explanation`, `position`, `synopsis`. Không có khóa ảnh. |
| [Tìm câu ví dụ cho 日本](https://kiokoto.com/api/search?scope=example&q=%E6%97%A5%E6%9C%AC&limit=10) | 200 | 10 mục. Các khóa `description`, `id`, `kind`, `reading`, `title`. Không có khóa ảnh. |

Chọn trường tùy chọn `imageUrl` theo DTO từ vựng. `APIContentMediaURL` xử lý URL theo cùng quy tắc với ảnh từ vựng. Ảnh đi qua `HomeRow` đến chi tiết ngữ pháp theo cấp, qua `GrammarDetail` ở tra cứu và qua `CardExample` / `DictionaryItem` đến hàng câu ví dụ và chi tiết câu. Tận dụng `EntryIllustrationView` và Kingfisher, gồm khung chờ, biểu tượng lỗi và nhãn VoiceOver đã địa phương hóa. Payload cũ thiếu URL tiếp tục hiện nội dung chữ với bố cục cũ. Ảnh thật và tên trường backend cuối cùng đợi xác nhận khi backend phát hành.

## Kiểm tra trên Simulator

Dùng `Session Image Lane iPhone 17`, iOS 27.2. Hai tệp test và bộ tải ảnh đã thuộc target tương ứng. Theo brief, chạy scheme `FlashcardApp-Production` với `CODE_SIGNING_ALLOWED=NO`. Các lệnh dưới đây gộp cờ chung của các lượt đã chạy.

```zsh
sim=2E6F1C8F-2208-487A-AABF-1731E356C2BE
common=(--project-path FlashcardApp.xcodeproj --scheme FlashcardApp-Production
  --simulator-id "$sim" --derived-data-path /tmp/fc-session-img-dd --prefer-xcodebuild)
rtk proxy xcodebuildmcp simulator test "${common[@]}" --configuration Debug \
  --json '{"extraArgs":["CODE_SIGNING_ALLOWED=NO","-only-testing:FlashcardAppTests/NativeAuthAPITests/testRestoredSessionDefersLifetimeToHTTPForSevenAndEightyNineDayTokens","-only-testing:FlashcardAppTests/DictionaryEntryPresenterTests/testGrammarAndExampleImagesReachTheViewsOnlyWhenPublished","-only-testing:FlashcardAppTests/DictionaryEntryPresenterTests/testLevelGrammarOnlyMapsPublishedImageToTheRow","-parallel-testing-enabled","NO","-enableCodeCoverage","YES"]}' \
  > /tmp/fc-session-img-red.log 2>&1
rtk proxy xcodebuildmcp simulator test "${common[@]}" --configuration Debug \
  --json '{"extraArgs":["CODE_SIGNING_ALLOWED=NO","-only-testing:FlashcardAppTests/NativeAuthAPITests","-only-testing:FlashcardAppTests/AuthSessionTests","-only-testing:FlashcardAppTests/DictionaryEntryPresenterTests","-only-testing:FlashcardAppTests/DictionaryEntryMapperTests","-only-testing:FlashcardAppTests/LevelAPITests","-only-testing:FlashcardAppTests/LevelEntryDetailPresenterTests","-parallel-testing-enabled","NO","-enableCodeCoverage","YES"]}' \
  > /tmp/fc-session-img-focused.log 2>&1
rtk proxy xcodebuildmcp simulator test "${common[@]}" --configuration Debug \
  --json '{"extraArgs":["CODE_SIGNING_ALLOWED=NO","-only-testing:FlashcardAppTests","-parallel-testing-enabled","NO","-enableCodeCoverage","YES"]}' \
  > /tmp/fc-session-img-full.log 2>&1
rtk proxy xcodebuildmcp simulator build "${common[@]}" --configuration Release \
  --json '{"extraArgs":["CODE_SIGNING_ALLOWED=NO"]}' > /tmp/fc-session-img-release.log 2>&1
rtk proxy sh scripts/tests/environment-validation.sh
```

| Lượt | Pass | Fail ngoài dự kiến | Skip | Fail dự kiến | Bằng chứng |
| --- | ---: | ---: | ---: | ---: | --- |
| RED, trước khi nối ảnh | 1 | 2 | 0 | 0 | Test phiên qua. Hai test ảnh báo URL bị bỏ và số ảnh bằng 0. Test UI còn gặp một lần chờ theo thời lượng cố định khi state vẫn đang tải. Bản chốt chờ state thực tế và giữ các assertion ảnh. |
| Focused, Debug | 107 | 0 | 0 | 0 | Sáu nhóm auth, DTO, presenter và màn theo cấp. |
| Toàn bộ `FlashcardAppTests`, Debug | 1911 | 0 | 15 | 2 | 1928 ca. Hai expected failure có sẵn ở `TodayInteractorTests` và `TodayPresenterRadarTests`. |
| Kiểm tra cấu hình môi trường | 26 | 0 | 0 | 0 | `scripts/tests/environment-validation.sh`. |

Kết quả lấy từ `xcresulttool get test-results summary` cho ba bundle RED `test_sim_2026-12-11T12-58-08-817Z_pid20148_20826970.xcresult`, focused `test_sim_2026-12-11T13-01-00-679Z_pid25844_d364c6ca.xcresult` và full `test_sim_2026-12-11T13-02-00-696Z_pid27686_03199327.xcresult`. Trong lượt focused, `xccov` đo `DictionaryEntryMapper.grammar` 10/10 dòng, `DictionaryEntryMapper.sentence` 5/5, closure ánh xạ ngữ pháp theo cấp 10/10 và thân hàm `exampleRow` 37/37.

Build **Production Release cho Simulator thành công** trong 184,7 giây. Binary nằm trong `/tmp/fc-session-img-dd/Build/Products/Release-iphonesimulator/FlashcardApp.app`. Log của XcodeBuildMCP là `build_sim_2026-12-11T13-04-04-109Z_pid31045_45f268f7.log`.

Đã xem ảnh chụp cửa sổ UIKit thật trên Simulator ở Light, cỡ chữ mặc định. Fixture nạp hai SF Symbols vào cache Kingfisher. Ảnh chụp hiển thị cùng lúc ảnh ngữ pháp, ảnh thu nhỏ cạnh câu ví dụ, câu tiếng Nhật, bản dịch và nút nghe. Test cũng mở controller chi tiết câu từ item mà presenter chuyển đi và kiểm tra số ảnh khi có hoặc thiếu URL. [Ảnh Simulator từ fixture](shots/grammar-and-example-fixture.png)

## NOT_VERIFIED

- Ảnh thật trên Production và tên trường backend cuối cùng. Mẫu GET thiếu khóa ảnh. Bằng chứng ảnh là từ fixture trên Simulator.
- Gia hạn phiên 90 ngày trên tài khoản Production. Test mới xác nhận nhánh client qua HTTP giả lập. Trong full suite, 6 ca Keychain bị skip ở build không ký và 9 ca tích hợp backend live/local bị skip. Không có lượt đăng nhập hoặc ghi dữ liệu Production trong lane này.

## Phạm vi commit

- DTO API — `BJTDictionaryDTO.swift`, `BJTLevelDTO.swift`, `BJTSearchDTO.swift`.
- Dữ liệu và ánh xạ — `CardExample.swift`, `DictionaryEntry.swift`, `DictionaryItem.swift`, `HomeInteractor.swift`.
- Màn tra cứu — `DictionaryEntryPresenter.swift` và ba phần mở rộng `DictionaryEntryViewController+Grammar.swift`, `+Sentence.swift`, `+Vocabulary.swift`.
- Hồi quy — `AuthSessionTests.swift`, `DictionaryEntryPresenterTests.swift`.
- Bàn giao — báo cáo này và một ảnh trong `shots/`. Rà soát diff trực tiếp trong cùng lane.
