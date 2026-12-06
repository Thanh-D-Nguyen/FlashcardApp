# UGC iOS Follow-up — Đánh giá Độc lập (Carbon)

- **Ngày thực hiện:** 2026-12-07 (JST)
- **Reviewer:** Carbon (Independent Reviewer — `0` file mã nguồn hoặc test bị sửa đổi)
- **Repo & Worktree:** `~/Documents/Develop/FlashcardApp` (worktree `~/Documents/Develop/FlashcardApp-ugc-ios`)
- **Nhánh & Commit kiểm toán:** `ugc-ios-followup-2026-12-06` · commit `0675d37` (`feat(ugc): wire Apple authorizationCode delete re-auth, moderation APIs, block list, and 422 filter errors`) trên base `a40fb5e`
- **Backend đối chiếu hợp đồng:** `~/Documents/Projects/nihongo-bjt` (`main` @ `1206e495`, đã merge `ugc-backend-2026-12-05`)
- **Kết luận:** **`VERDICT=ĐẠT`** · **`P0=0`** · **`P1=0`** (`2` ghi chú `P2` không chặn phát hành)

---

## 1. Tóm tắt Kết quả Kiểm chứng theo 5 Hạng mục Yêu cầu

| # | Hạng mục kiểm chứng | Kết quả | Bằng chứng xác minh độc lập |
| --- | --- | --- | --- |
| **1** | **`authorizationCode` gửi khi xóa tài khoản Apple + đường hủy an toàn** | **ĐẠT (`0 P0`, `0 P1`)** | Rà soát đầy đủ `AppleIDTokenProvider`, `MailLoginInteractor`, `AuthSession`, `KeychainAuthTokenManager`, `NativeAuthAPI`, `SettingPresenter`, `SettingWireframe`; chạy `AppleDeletionReauthTests` (`5/5`), `SettingPresenterUGCFollowupTests` (`3/3`), `KeychainAuthTokenManagerTests` ký ad-hoc (`5/5`) và `ugctest.TestAppleAuthorizationCodeRevokedOnAccountDeletion` trên PostgreSQL 17. Hủy ở hộp thoại xác nhận hoặc ở sheet Apple (`ASAuthorizationError.canceled`) phát sinh `0` request xóa, giữ nguyên Keychain/Realm, hạ cờ `isDeletingAccount = false` và hiển thị thông báo rõ ràng. |
| **2** | **Danh sách chặn & bỏ chặn khớp hợp đồng backend** | **ĐẠT (`0 P0`, `0 P1`)** | Đối chiếu trực tiếp với Go `server.go` / `handler_flashcard_deck_moderation.go` / `moderation.go` và chạy kiểm chứng HTTP thật qua TCP loopback (`cmd/api` + PostgreSQL 17 + Redis 8): `GET /api/public/decks/{token}` gửi `Bearer` khi đăng nhập (nhận `403` → `.authorBlocked`), `POST /api/public/decks/{token}/block-author` (`200`), `GET /api/flashcards/author-blocks` (`200 {"blocks":[...]}` với `moderation_id` và RFC3339 microsecond `createdAt`), `DELETE /api/flashcards/author-blocks/{authorId}` (`204` rỗng qua `performData`). Chặn/bỏ chặn bắn `.authorBlocksDidChange` xóa cache `CardPresenter` để làm mới thư viện. |
| **3** | **Báo cáo theo share token & theo thẻ (card)** | **ĐẠT (`0 P0`, `0 P1`)** | Kiểm chứng cả 3 bề mặt báo cáo khớp `DisallowUnknownFields()` của Go: `POST /api/public/decks/{token}/report` (`{"reason"}`), `POST /api/flashcards/cards/{cardId}/report` kèm `{"reason","shareToken"}` từ `SharedDeckViewController` (2 chạm qua nút cờ `>= 44×44pt`), và kèm `{"reason","deckId"}` từ `RemoteDeckViewController` (swipe/context menu gửi đúng `ServerDeckCard.variantId = entry.card.id`, tránh lỗi `404` nếu gửi nhầm `deck_card.id`). Chia sẻ link kiểm tra bắt buộc `termsAccepted` ở cả `ContentTermsViewController` lẫn `DeckSharingInteractor`. |
| **4** | **Lỗi bộ lọc xuất bản (`422`) được bản địa hóa đầy đủ** | **ĐẠT (`0 P0`, `0 P1`)** | `BJTLearnerAPI.statusError` ánh xạ HTTP `422` `deck_publication_rejected` → `.publicationRejected` và `deck_publication_too_long` → `.publicationTooLong` trên mọi đường tạo bộ thẻ, chia sẻ link và đồng bộ (`PUT /api/flashcards/sync/decks/{id}`). `SyncCoordinator` đánh dấu `isPermanentFailure = true` ngay ở lần thử đầu (không retry vô hạn nội dung vi phạm) và hiển thị chuỗi lỗi đã dịch. Kiểm tra tự động toàn bộ `35/35` khóa mới/chạm tới trong `Localizable.xcstrings` và chạy `LocalizationTests` (`12/12 PASS`): đủ `en`, `vi`, `ja`, `0` khóa thiếu hoặc chưa dịch. |
| **5** | **Full suite chính xác tuyệt đối** | **ĐẠT (`0 P0`, `0 P1`)** | Chạy `FlashcardAppTests` trên **iPhone 17 Simulator · iOS 27.2 (`24B114`, `AAEE78CE-966D-4502-B637-C4A5C83CDC36`)** với `-parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO`: `xcresulttool` ghi nhận chính xác **`1.682` passed, `2` expected failures, `14` skipped, `0` failed / `1.698` total** (`runtimeWarnings = 0`), khớp từng đơn vị với commit `0675d37`. Build `FlashcardApp-Production` (`Release`) đạt **`** BUILD SUCCEEDED **`**; script kiểm tra môi trường đạt **`26/26`**. |

---

## 2. Phân tích & Bằng chứng Chi tiết Từng Hạng mục

### 2.1. Sign in with Apple `authorizationCode`, Tái xác thực khi Xóa Tài khoản & Độ An toàn Đường Hủy

1. **Thu thập `authorizationCode` và lưu nhà cung cấp xác thực vào Keychain:**
   - `FlashcardApp/Services/AppleIDTokenProvider.swift:8-18,75-101`: `AppleAuthorizationFlow` gửi `request.nonce = SHA256(nonce)` (hex chữ thường, khớp `apps/api-go/internal/httpserver/apple_jwt.go:163-164`), trích xuất `credential.authorizationCode` (UTF-8 khác rỗng) vào `AppleIDTokenProof(idToken:nonce:authorizationCode:)`.
   - `FlashcardApp/Interactors/MailLoginInteractor.swift:42-47` → `FlashcardApp/Services/AuthSession.swift:84-102` → `FlashcardApp/Networks/BJTClient/NativeAuthAPI.swift:116-126`: kiểm tra biên độ dài `authorizationCode` (`1...2048` byte UTF-8, ASCII in được — khớp điều kiện `len(in.AuthorizationCode) > 2048` tại `handler_apple_login.go:42`), gửi `POST /api/auth/apple` kèm `{"idToken","nonce","authorizationCode"}` và `Origin`, sau đó lưu nguyên tử `StoredSession(accessToken:userId:authProvider: .apple)` vào một mục Keychain duy nhất (`FlashcardApp/Services/AuthTokenManager.swift:39-89`).
   - `FlashcardApp/Services/AuthSession.swift:44-59`: `isAppleSignedIn` ưu tiên `currentAuthProvider == .apple` (bền vững qua khởi động lạnh nhờ Keychain) và dự phòng hậu tố `@privaterelay.appleid.com` cho phiên cũ trước khi nâng cấp.

2. **Luồng tái xác thực trước khi xóa tài khoản Apple (`5.1.1(v)` / TN3194):**
   - `FlashcardApp/Modules/Setting/SettingPresenter.swift:418-468` & `SettingWireframe.swift:118-139`: khi `requiresAppleReauthenticationForDeletion == true`, sau bước xác nhận cảnh báo xóa, app gọi `wireframe.requestAppleReauthentication()` trình bày sheet hệ thống qua `ASPresentationAnchor` (`viewController.view.window`, không bị xung đột với tiến trình đóng `UIAlertController`).
   - `FlashcardApp/Services/AuthSession.swift:208-257`:
     1. Từ chối đóng an toàn (`NativeAuthError.appleCredentialsRejected`) nếu `proof.authorizationCode` thiếu hoặc rỗng — tuyệt đối không rơi về xóa không thu hồi.
     2. Gọi `POST /api/auth/apple` với `authorizationCode` mới để backend (`apple_oauth.go:117-155`) đổi mã lấy `refresh_token`, mã hóa AES-256-GCM và ghi vào `auth.identity_provider_account.apple_refresh_grants` dưới khóa dòng profile.
     3. Gọi `GET /api/auth/me` bằng `freshToken` và đối chiếu `accountProfile.id == expectedUserId`. Nếu người dùng xác thực nhầm Apple Account khác trên thiết bị, client gọi ngay `POST /api/auth/logout` hủy `freshToken`, trả `NativeAuthError.appleReauthAccountMismatch` và **giữ nguyên** tài khoản gốc.
     4. Gọi `POST /api/auth/delete` bằng `freshToken` để backend thu hồi toàn bộ Apple refresh grants qua `/auth/revoke` và xóa cascade dữ liệu tài khoản + bộ thẻ/link/report/review. Nếu thu hồi Apple tạm thời lỗi (`HTTP 503`), `NativeAuthAPI.swift:191-192` ánh xạ thành `NativeAuthError.appleRevocationUnavailable` và giữ nguyên phiên cục bộ lẫn Realm để thử lại.
     5. Chỉ sau khi nhận `200 {"ok":true}`, client mới xóa Keychain (`finishAccountDeletion`), gọi `sync.purgeAllData(for: deletedId)`, hiển thị thông báo xác nhận đã xóa tài khoản và thu hồi quyền Apple, rồi điều hướng về màn hình chào mừng.

3. **Độ an toàn của mọi đường hủy và lỗi giữa chừng:**
   - **Hủy ở hộp thoại cảnh báo đầu tiên:** `onConfirm` không chạy, `isDeletingAccount` giữ `false`, không có tác dụng phụ.
   - **Hủy ở sheet Sign in with Apple (`ASAuthorizationError.canceled`):** `AppleIDTokenProvider.swift:103-105` ánh xạ sang `AppleSignInError.cancelled`; chuỗi `flatMap` dừng trước `deleteAccountSession` (`0` lệnh mạng `/auth/apple` hay `/auth/delete`); Keychain và Realm nguyên vẹn; `SettingPresenter.swift:456-461` đặt lại `isDeletingAccount = false`, gọi `reloadSections()` và mở `showDeletionCancelledNotice` (*"Account Not Deleted"*), cho phép người dùng tiếp tục sử dụng hoặc thử xóa lại bất kỳ lúc nào.
   - **Đổi phiên / đăng xuất đồng thời:** bảo vệ bằng `generation` UUID trong `AuthSession` (`isCurrent(attempt)` và `finishAccountDeletion`).

### 2.2. Danh sách Đã Chặn, Bỏ Chặn & Hiệu lực Chặn trên Link Chia Sẻ

1. **Đối chiếu hợp đồng API và kiểm chứng HTTP trực tiếp trên Go backend (`1206e495`):**
   - `GET /api/public/decks/{token}` (`FlashcardApp/Networks/BJTClient/BJTLearnerAPI.swift:154-181`, `BJTDeckShareAPI.swift:142-145`): `performOptionalAuth` đính kèm `Authorization: Bearer` khi đã đăng nhập và bỏ header này khi ở chế độ khách. Trên server thật, sau khi chặn tác giả qua `POST /api/public/decks/{token}/block-author` (`200 {"success":true}`), cả `GET /api/public/decks/{token}` lẫn `POST /api/flashcards/decks/clone/{token}` với `Bearer` đều trả `403 {"error":"deck author blocked"}`.
   - `BJTLearnerAPI.swift:266` tách chính xác lỗi CSRF (`"forbidden: ..." → .originRejected`) khỏi lỗi nghiệp vụ (`"deck author blocked" → .forbidden`), nhờ đó `SharedDeckPresenter.swift:133-134,166-168` chỉ chuyển sang `.authorBlocked` khi tác giả thực sự bị chặn.
   - `GET /api/flashcards/author-blocks` (`BJTFlashcardLibraryAPI.swift:117-120`, `BJTLearnerDTO.swift:148-157`): giải mã `{"blocks":[{"authorId","displayName","createdAt"}]}` với `authorId` là `moderation_id` (tách biệt `user_id` của tác giả) và `createdAt` chuẩn RFC3339 có phần thập phân microsecond + múi giờ (ví dụ thực nghiệm `2026-12-07T01:45:10.120211+09:00`), tương thích hoàn toàn với `BJTSyncDate.parse` (`BJTSyncAPI.swift:27-32`).
   - `DELETE /api/flashcards/author-blocks/{authorId}` (`BJTFlashcardLibraryAPI.swift:122-125`): gửi `DELETE` kèm `Origin` + `Bearer` qua `performData` (không ép giải mã JSON trên thân rỗng của `204 No Content`). Trên server thật, sau khi nhận `204` (`0` byte), danh sách chặn về `[]` và người học xem lại (`200`) cũng như sao chép (`201`) được bộ thẻ chia sẻ.

2. **Giao diện quản lý và đồng bộ trạng thái thư viện:**
   - `FlashcardApp/Modules/Setting/SettingPresenter.swift:490-491,724-728` chỉ hiển thị mục **Blocked authors** (`setting_blocked_authors`) khi đã đăng nhập, điều hướng tới `BlockedAuthorsViewController` + `BlockedAuthorsPresenter` + `AuthorBlocksInteractor` tuân thủ đúng ranh giới VIPER/UIKit (`ENGINEERING_GUARDRAILS.md` §1).
   - Cả 3 thao tác `CardLibraryServerInteractor.blockAuthor`, `DeckSharingInteractor.blockSharedDeckAuthor` và `AuthorBlocksInteractor.unblock` đều phát `Notification.Name.authorBlocksDidChange` khi thành công; `CardPresenter.swift:219-224` hủy request đang chạy, xóa snapshot cũ (`decksLoad = .idle`) và đặt `decksChanged = true` để lần hiển thị tiếp theo của tab **Thẻ** luôn tải lại dữ liệu mới từ server.

### 2.3. Báo cáo Bộ Thẻ Chia Sẻ (Token) & Báo Cáo Cấp Thẻ (Card)

- **Báo cáo bộ thẻ qua share token:** `SharedDeckViewController` (`shared_deck_menu` → *Report deck* → chọn 1 trong 4 lý do chuẩn `spam|abuse|sexual|other`, tổng 3 chạm) gọi `POST /api/public/decks/{token}/report` (`BJTDeckShareAPI.swift:156-162`). Nếu đang là khách, `SharedDeckPresenter.swift:178-180` yêu cầu đăng nhập rồi tải lại preview (áp dụng ngay danh sách chặn trước khi thao tác tiếp).
- **Báo cáo thẻ mẫu trong preview link:** `BJTSharedDeckPreviewDTO.Sample` giải mã `id` (`flashcard_variant.id`); `SharedDeckViewController.swift:167-184` gắn nút báo cáo riêng cho từng thẻ có UUID hợp lệ (`shared_deck_report_card_<index>`, kích thước chạm tối thiểu `Design.HitTarget.minimum = 44pt`, hỗ trợ VoiceOver), gửi `POST /api/flashcards/cards/{cardId}/report` với `{"reason","shareToken"}` trong 2 chạm.
- **Báo cáo thẻ trong chi tiết bộ công khai:** `ServerDeckMapper.detail` (`FlashcardApp/Entities/ServerDeck.swift:105,149`) lưu `entry.card.id` vào `ServerDeckCard.variantId` tách biệt khỏi `entry.id` (`deck_card.id`). Kiểm chứng trực tiếp trên Go backend xác nhận gửi `deck_card.id` trả `404`, trong khi gửi `variantId` kèm `{"reason","deckId"}` từ `RemoteDeckPresenter.reportCard(at:)` (`RemoteDeckPresenter.swift:250-273`) trả `200 {"success":true}`. `RemoteDeckViewController.swift:212-236` cung cấp cả thao tác vuốt (tự động lộ diện trong VoiceOver rotor) lẫn context menu.
- **Ràng buộc điều khoản chia sẻ:** `ContentTermsViewController.swift:53-60,97-128` giữ nút *Share link* khóa cho tới khi người dùng chủ động tích ô đồng ý và cập nhật mô tả sàng lọc khớp chính sách backend; `DeckSharingInteractor.swift:59-67` chặn thêm ở tầng nghiệp vụ bằng `LearnerAPIError.termsNotAccepted`.

### 2.4. Bản địa hóa Lỗi Bộ Lọc Xuất Bản (`422`) & Xử lý Outbox Đồng Bộ

- **Ánh xạ mã lỗi HTTP 422:** `FlashcardApp/Networks/BJTClient/BJTLearnerAPI.swift:268-273` đọc trường `code` trong `BJTErrorBodyDTO`:
  - `"deck_publication_rejected"` → `LearnerAPIError.publicationRejected`
  - `"deck_publication_too_long"` → `LearnerAPIError.publicationTooLong`
  - Các lỗi `422` khác (như không có thẻ khớp bộ lọc tạo tự động) giữ nguyên `.invalidRequest(message)`.
- **Độ phủ toàn ứng dụng:** Mọi client trong `FlashcardApp/Networks/BJTClient/` (`createDeck`, `shareDeck`, `upsertDeck`, dictionary/lesson/magazine/search) đều đi qua `BJTLearnerAPI.statusError`.
- **Không lặp vô hạn khi đồng bộ nền:** `FlashcardApp/Services/SyncCoordinator.swift:668-704` xếp `.publicationRejected` và `.publicationTooLong` vào nhóm `isImmediatePermanent = true`, đặt `outbox.isPermanentFailure = true` và `deck.syncStateRaw = .failed` ngay ở lần đẩy đầu tiên (đúng yêu cầu hợp đồng tại `UGC_BACKEND_NOTES.md:31`), lưu thông báo đã dịch vào `outbox.lastError` để hiển thị trên trạng thái đồng bộ tại Cài đặt. Khi người học sửa lại nội dung bộ thẻ trên máy, `Realm.enqueueDeckUpsert` (`RSyncState.swift:50-68`) thay thế mục outbox cũ bằng `mutationId` mới với `isPermanentFailure = false`, cho phép đồng bộ lại bình thường.
- **Kiểm tra đa ngôn ngữ (`vi` / `en` / `ja`):** Script đối chiếu toàn bộ `35` khóa chuỗi thêm/chạm tới trong commit `0675d37` với `FlashcardApp/Resources/Localizable.xcstrings` xác nhận `35/35` khóa có bản dịch `state = "translated"`, khác rỗng và đúng placeholder ở cả 3 ngôn ngữ; `LocalizationTests` pass `12/12` trên bundle biên dịch thực tế.

---

## 3. Kiểm chứng Build, Keychain, Hợp đồng Live & Full Suite

Các lệnh đã thực thi trực tiếp trên nhánh `ugc-ios-followup-2026-12-06` (`HEAD = 0675d37`):

| Kiểm định | Lệnh / Môi trường | Kết quả thực tế |
| --- | --- | --- |
| **1. Kiểm tra cấu hình môi trường** | `bash scripts/tests/environment-validation.sh` | **PASS (`26/26` cases)** |
| **2. Full Unit Suite (`FlashcardAppTests`)** | `xcodebuild test -project FlashcardApp.xcodeproj -scheme FlashcardApp-Local -destination 'platform=iOS Simulator,id=AAEE78CE-966D-4502-B637-C4A5C83CDC36' -only-testing:FlashcardAppTests -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO -resultBundlePath /tmp/ugc_followup_review_unit.xcresult` (iPhone 17 · iOS 27.2 `24B114`) | **PASS chính xác:** `1.682` passed, `2` expected failures, `14` skipped (`5` Keychain unsigned + `9` live integration opt-in), `0` failed / **`1.698` total**, `0` runtime warnings |
| **3. Keychain + UGC Suite ký Ad-hoc** | `xcodebuild test ... -only-testing:FlashcardAppTests/KeychainAuthTokenManagerTests` + 5 suite trong `UGCFollowupTests` với `CODE_SIGN_IDENTITY="-" AD_HOC_CODE_SIGNING_ALLOWED=YES` | **PASS (`23/23` passed, `0` skipped, `0` failed)** — xác nhận Keychain thật đọc/ghi/xóa phiên nguyên tử |
| **4. Production Release Build** | `xcodebuild build -project FlashcardApp.xcodeproj -scheme FlashcardApp-Production -destination 'platform=iOS Simulator,id=AAEE78CE-966D-4502-B637-C4A5C83CDC36' CODE_SIGNING_ALLOWED=NO` | **`** BUILD SUCCEEDED **`** (kèm `builtin-validationUtility -validate-for-store`) |
| **5. Hợp đồng Live HTTP với Go Backend** | `scripts/quality/with-test-db.sh` chạy `go test ./internal/httpserver/ugctest` + khởi chạy `./cmd/api` trên PostgreSQL 17 & Redis 8 dùng một lần, bắn 14 kiểm định HTTP đúng header `Origin` / `Bearer` và DTO của iOS | **PASS (`TestAppleAuthorizationCodeRevokedOnAccountDeletion` + `14/14` live wire assertions)** |

---

## 4. Ghi chú Không Chặn Phát hành (`P2`)

- **`P2-01` (Cổng vận hành ngoài repo / thiết bị thật trước khi gửi App Review):** Client iOS và backend Go đều đã nối xong `authorizationCode` → lưu refresh grant mã hóa → thu hồi qua `/auth/revoke` khi xóa tài khoản và đã pass trọn bộ kiểm thử giả lập. Trước khi phát hành bản chính thức, chủ dự án vẫn cần cấu hình `APPLE_OAUTH_CLIENT_SECRETS` + `APPLE_OAUTH_TOKEN_KEY` trên môi trường triển khai và chạy xác nhận một vòng đăng nhập + xóa tài khoản bằng tài khoản Apple thử nghiệm trên thiết bị iOS thật (cũng như xác nhận vận hành hộp thư `support@kiokoto.com` và quy trình xử lý báo cáo trong 24 giờ theo `UGC_BACKEND_NOTES.md:111,120`).
- **`P2-02` (Chi tiết hiển thị sẵn có từ trước tại `RemoteDeckViewController.swift:71`):** `RemoteDeckViewController` dùng chung `noticeLabel` màu `Design.Color.error` cho cả thông báo lỗi lẫn lời cảm ơn sau khi gửi báo cáo (*"Report received…"*), trong khi `SharedDeckViewController` và `BlockedAuthorsViewController` dùng màu `.metadata` trung tính. Không ảnh hưởng chức năng hay khả năng đọc.

```text
VERDICT=ĐẠT
P0=0
P1=0
```
