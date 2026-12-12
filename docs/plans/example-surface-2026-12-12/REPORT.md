# Ảnh minh họa trong từ điển và mặt sau thẻ

**Trạng thái bàn giao — NOT_VERIFIED.** CoreSimulator và kiểm thử tích hợp PostgreSQL bị sandbox chặn. Ảnh thật của 経験 trên Production chưa được xác nhận.

## Dấu vết dữ liệu

| Bề mặt | Bằng chứng từ mã nguồn trước thay đổi |
| --- | --- |
| Chi tiết từ 経験 | App tra UUID qua `GET /api/search?q=経験&scope=lexeme`, sau đó gọi `GET /api/content/lexemes/{id}`. Handler Go tại `271e408b` đã gán `imageUrl` bằng `vocabImageURL(cfg, headword, reading)`. Helper chỉ trả URL khi tìm thấy WebP hợp lệ khớp đúng từ và cách đọc. |
| Câu ví dụ của từ | App dùng `senses[].exampleLinks[].exampleSentence` trước và tra `GET /api/search?q=経験&scope=example` khi thiếu ví dụ gắn sẵn. Trước thay đổi cả hai handler Go đều thiếu trường `imageUrl` của câu. Client đã đọc trường này ở kết quả tìm câu, còn DTO câu gắn với từ bỏ qua trường đó. |
| Flashcard | `CardStudyInteractor` đọc bộ cục bộ. `RCard.imageUrl → CardEntity.imageUrl → StudyCard.imageReference → StudyCardView` là đường của ảnh chính. API tìm câu đã có đường map vào `CardExample.illustrationURL`, nhưng màn học chỉ hiển thị chữ. Thẻ lưu từ điển có `dict:<deck>:<kind>:<UUID>` trong ID hoặc `clientCardKey`. |
| Ngữ pháp | Handler Go trả `imageUrl` và `exampleImageUrl` độc lập ở `GET /api/levels/{code}/grammar` và `GET /api/content/grammar/{id}` khi ảnh có mặt. Lô scene hiện có dùng **UUID ngữ pháp**. Luồng từ điển đã dùng scene, luồng cấp độ bỏ trường này ở `HomeInteractor`, và thẻ cục bộ không có cột `exampleImageUrl`. |

Lệnh đọc Production cho tìm từ qua `curl` trả mã 6 do DNS. Công cụ web cũng không mở được các endpoint tìm từ, tìm câu và cấp độ. API local ở cổng 18081 từ chối kết nối. Vì vậy chưa lấy được UUID, `imageUrl` thật của từ, hoặc kết quả ảnh từng câu của 経験. Lô vocab lưu cục bộ có 4.500 mục và không chứa headword đúng bằng 経験. File WebP của cặp 経験/けいけん cũng vắng trong bản cache lô này. Đây là bằng chứng cho bản cache cục bộ, còn Production cần được kiểm tra riêng.

## Thay đổi

- Chi tiết từ giữ ảnh minh họa từ ở phần đầu. Câu đầu tiên có ảnh được đưa lên đầu mục “Câu ví dụ”, với ảnh khổ rộng kèm đúng câu. Các câu không có ảnh vẫn hiện bình thường.
- Mặt sau thẻ lật hiển thị một scene khi có. Thẻ từ ưu tiên ảnh của câu còn hiện sau khi áp dụng các chỉnh sửa cục bộ, sau đó dùng ảnh từ khi phù hợp. Thẻ ngữ pháp đã lưu lấy scene bằng UUID nguồn. Nếu người học đã sửa nội dung thẻ sang một mục khác, app bỏ ảnh của mục cũ từ API. Ảnh chính khi lưu thẻ mới dùng trường Realm hiện có.
- Màn chi tiết ngữ pháp từ cấp độ nhận và dựng scene. Luồng tìm kiếm, lịch sử và đã lưu dùng màn chi tiết từ điển hiện có. Hình được tải qua `EntryIllustrationView` và cache Kingfisher, với nhãn ảnh đã bản địa hóa, màu nền ngữ nghĩa và nội dung có thể cuộn. Không thêm animation cho ảnh.
- Backend bổ sung `imageUrl` tùy chọn vào câu gắn với từ và kết quả tìm câu. Route GET/HEAD mới dùng file WebP xác thực theo UUID câu tại `/api/media/example-sentence-illustrations/{UUID}.webp`. Scene ngữ pháp tiếp tục dùng bộ UUID ngữ pháp. Trường ảnh của câu chỉ xuất hiện khi có tài sản khớp đã được đặt trên media volume.

## Kiểm chứng và bàn giao

- **iOS** — Script kiểm tra cấu hình chạy 26 trường hợp thành công. `git diff --check` sạch. `swiftc -frontend` dùng SDK iOS Simulator 27.2 và các module SPM đã có để emit module từ 351 đầu vào Swift của app, rồi typecheck 120 file Swift của target test, cả hai thoát 0. XcodeBuildMCP không liệt kê được simulator vì kết nối CoreSimulator bị từ chối. Các lệnh build và test chọn Glass Lane iPhone 17 dừng trước khi biên dịch. `xcodebuild build-for-testing` với đích generic và checkout SPM cục bộ dừng ở quyền ghi diagnostics của SwiftPM. Chưa có build Xcode hoàn chỉnh.
- **Swift Testing trên macOS** — Harness cục bộ dùng nguyên file `BJTDictionaryDTO.swift`. Với `9441d14`, assertion ảnh câu thất bại vì nhận ba giá trị nil. Với bản sửa, dòng kết quả là `✔ Test mapsPublishedSentenceIllustrationAndLeavesOtherSentencesIntact() passed`. Đây là một kiểm thử decode DTO, tách khỏi suite app trên simulator. Log tại `/private/tmp/fc-example-surface-swift-fixture-red.log` và `/private/tmp/fc-example-surface-swift-fixture-green.log`.
- **iOS simulator — NOT_VERIFIED.** Chưa có kết quả XCTest của app hay ảnh simulator trước/sau. Fixture XCTest mới dùng ảnh từ RAM cache Kingfisher cho hai trạng thái có và thiếu ảnh của trang từ và mặt sau thẻ. Khi chạy trên simulator, chúng đính kèm ảnh mang tên `vocabulary-before-example-fixture`, `vocabulary-with-example-fixture`, `study-answer-before-example-fixture` và `study-answer-with-example-fixture`. Đây là các trạng thái fixture, không phải dữ liệu thật của 経験. Dark Mode, Dynamic Type và Reduce Motion cần xác nhận trên simulator.
- **Backend** — Commit cục bộ `4973f5a2d3aa4cf7970f782df3a4e3bc4375aef5` trong `/private/tmp/fc-example-surface-backend`. Bản vá mang commit ở `/private/tmp/fc-example-surface-backend-4973f5a2.patch`. Repo chính nằm ngoài vùng ghi của phiên này. `go build ./...`, `go vet ./internal/httpserver ./cmd/route-contract`, `go run ./cmd/route-contract -check` và kiểm thử route-contract thoát 0. Harness ghi nhận RED 404 trước khi có route. Ba kiểm thử Go về route ảnh câu, dữ liệu ảnh trong kết quả tìm câu và nhận dạng chính xác tệp ảnh từ chạy thành công với race detector.
- **Backend PostgreSQL — NOT_VERIFIED.** Hai kiểm thử HTTP cần DB bị skip vì thiếu `TEST_DATABASE_URL`. Docker socket và `shmget` của PostgreSQL cục bộ bị từ chối. `quality verify --suite suite_go` không hoàn thành, `FCEX-1201` vẫn mở. Commit backend là checkpoint cục bộ.
- **Commit iOS** — Worktree được cấp quyền sửa source nhưng `git add` bị từ chối tạo `index.lock` trong kho Git dùng chung bên ngoài vùng ghi. Checkpoint được lưu trên nhánh `fc-example-surface` của bản sao `/private/tmp/fc-example-surface-ios`, với bundle có base `9441d14` tại `/private/tmp/fc-example-surface-ios.bundle`. Source và báo cáo cũng có trong worktree ban đầu.

Các suite iOS dành cho coordinator chạy lại trên một simulator là `DictionaryEntryMapperTests`, `DictionaryEntryPresenterTests`, `LevelAPITests`, `CardExampleTests`, `CardStudyPresenterTests` và `DictionaryDeckWriterTests`. Production cần đọc lại hai route từ/câu cho 経験 và thử GET/HEAD của URL thực nhận được nếu có. Phiên này chỉ thao tác cục bộ.


## Coordinator verification (2026-12-12 23:10–23:55 JST)

- Production API read directly: `GET /api/search?q=経験&scope=lexeme` returns 経験 `b9707d01-c4fe-4783-a2e6-2949eaf5ad62`; `GET /api/content/lexemes/{id}` returns `imageUrl: null` and five linked examples with no sentence `imageUrl` yet. So 経験 itself still has no published picture asset — the surface now shows one as soon as an asset is published, and grammar/example scenes that already exist (2,147/2,149) reach the level detail and study card.
- Simulator (Glass Lane iPhone 17): DictionaryEntryMapperTests, DictionaryEntryPresenterTests, LevelAPITests, CardExampleTests, CardStudyPresenterTests, DictionaryDeckWriterTests — **178/178 passed**. Fixture screenshots before/with for the vocabulary page and the study answer are attached to those tests.
- Coordinator fixes during verification: the hosted study fixture crashed on an implicitly-unwrapped constraint because the view was never loaded (`loadViewIfNeeded` in the test); the answer illustration inserted dynamically into the stack overlapped the card and hid the answer text, so it is now a permanent arranged subview shown/hidden like the examples panel, with a fixed 180pt height, and the card gives up height (240 floor) when it is present.
- Backend `4973f5a2` pushed to nihongo-bjt main; CI lifecycle initially failed because FCEX-1201 was still VERIFYING. Coordinator ran `quality green` (PASS) and `quality verify --suite suite_go` with throwaway PostgreSQL/Redis on the Mac (first run: 2,767/2,768, one unrelated flaky social-admin test that passes alone; re-run to close).
