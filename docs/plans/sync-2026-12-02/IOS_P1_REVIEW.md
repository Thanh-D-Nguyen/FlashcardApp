# Báo cáo Review Đối kháng Độc lập — iOS Sync Phase 1 (Carbon)

- **Ngày kiểm toán:** 2026-12-02
- **Reviewer:** Carbon (Độc lập, đối kháng)
- **Worktree & Branch:** `/Users/thanhnguyen/Documents/Develop/FlashcardApp-sync-p1` — `sync-p1-ios-2026-12-02`
- **Phạm vi diff được kiểm toán (trước khi sửa):** `main..7aa9820` (5 commit, 32 file, `+4.350 / -74` dòng)
- **Commit sửa lỗi P0/P1 + test hồi quy đối kháng:** `1308df8` (`fix(review): resolve P0/P1 sync data loss, tombstone crash, and settings sync UI`)
- **Thiết kế đối chiếu:** `docs/plans/sync-2026-12-02/SYNC_DESIGN.md` (Phần A, C.1, C.3, C.4, C.5 P1, Phụ lục quyết định của chủ app)
- **Kết luận cuối cùng:** **`VERDICT=ĐẠT`** *(sau khi viết test hồi quy RED và tự sửa dứt điểm 3 lỗi P0 + 2 lỗi P1)*

---

## 1. Đối chiếu Từng Yêu cầu Brief Implement (Mục 1–5)

| Mục | Yêu cầu trong `SYNC_DESIGN.md` & Brief | Trạng thái ban đầu (`7aa9820`) | Trạng thái sau `fix(review)` (`1308df8`) | Nhận xét chi tiết |
| --- | --- | --- | --- | --- |
| **1** | **Migration Realm `7 → 8` + Fixture Test** (`ownerKey`, metadata sync, tombstone trên `RDesk`/`RCard`, `isSyncedToServer` trên `RReviewAttempt`, bảng `RSyncOutbox` & `RSyncCursor`) | Đạt phần schema/test đơn lẻ, **LỖI P0 (`F-01`)** ở bước hậu-migration khi user đang đăng nhập sẵn | **ĐẠT 100%** | `RealmService.migrate` tất định, không đụng Keychain/AuthSession, giữ nguyên 100% dòng dữ liệu từ Schema 1…7. Đã sửa `SyncCoordinator.start()` để tự động nhận quyền sở hữu (`ownerKey = userId`) cho dữ liệu vừa nâng cấp của user đang đăng nhập sẵn. |
| **2** | **Sync Engine 2 chiều** (`BJTSyncAPI`, Outbox coalescing, Push/Pull theo cursor & `afterSeq`, Tombstone, 5 Trigger, Exponential Backoff ≤ 300s + jitter, Capability Gate 404/405, Stale-session guard) | Có khung đầy đủ, nhưng dính **LỖI P0 (`F-03`)** crash tombstone và **LỖI P1 (`F-05a`)** tái sử dụng `clientMutationId` cũ khi sửa tiếp | **ĐẠT 100%** | Push trước Pull, bảo vệ phiên bằng `(userId, bearerToken)`, 404/405 chuyển sang `.deferred` an toàn và nhớ trong phiên, backoff mũ chuẩn, retry mạng giữ nguyên `clientMutationId` còn chỉnh sửa mới sinh `mutationId` mới. |
| **3** | **Cold Restore & Tái tạo FSRS-6** (Kéo bộ thẻ + thẻ hệ thống `clientDeckKey`/`clientCardKey` + nhật ký `RReviewAttempt` 3 kỹ năng → `rebuildSchedules` → `TodayPlan` & `OftenMissedQueue`) | **ĐẠT** *(trên máy trống mới hoàn toàn)* | **ĐẠT 100%** | Khôi phục chính xác từng bộ thẻ, giữ nguyên khóa `"dictionary-saved"` / `"dict:..."`, khớp tuyệt đối `due` (tới mili-giây), `stability`, `difficulty`, `reviews`, `lapses`, `TodayPlan` và `OftenMissedQueue`. |
| **4** | **Ca biên Vòng đời Tài khoản & Mặc định `private`** (Gộp Guest tự động lần đầu vs hỏi xác nhận khi đổi tài khoản; Đăng xuất xóa bản sao đã sync & giữ ẩn mục offline kèm cảnh báo; Đổi tài khoản cô lập tuyệt đối; Xóa tài khoản sau xác nhận server) | Dính **LỖI P0 (`F-02`, `F-01b`)** mất sạch deck đã sync khi đăng nhập lại sau offline logout, ghi đè `lastKnownSignedInUserId`, và **LỖI P1 (`F-05b/c`)** lệch `cardId` khi gộp trùng thẻ hệ thống / trùng publish | **ĐẠT 100%** | Đã xóa `RSyncCursor` & `RReviewState` của tài khoản khi đăng xuất giữ dữ liệu offline để lần đăng nhập lại kéo lại đủ toàn bộ dữ liệu server + đẩy tiếp attempt thẻ hệ thống; bảo vệ cả mục `isPermanentFailure` không bị xóa mất lúc đăng xuất; mặc định 100% `visibility = "private"`. |
| **5** | **UI Tối thiểu + Tính trung thực dữ liệu + Localization `vi`/`en`/`ja`** | **CHƯA ĐẠT — LỖI P1 (`F-04`)**: thiếu hoàn toàn dòng trạng thái đồng bộ / nút đồng bộ thủ công trong Cài đặt; engine phát `.pendingOffline(0)` sai sự thật | **ĐẠT 100%** | Bổ sung dòng `Cloud sync` (`id: "sync_now"`) trong mục *"Dữ liệu của bạn"* ở Cài đặt (chỉ hiện khi đã đăng nhập), đọc trực tiếp `SyncCoordinator.statusRelay`, định dạng số/giờ theo `AppLanguage.current.locale`, bấm tay gọi `syncNow()`, đủ bản dịch `vi`/`en`/`ja` qua `LocalizationTests`. |

---

## 2. Bảng Phân loại Phát hiện (P0 / P1 / P2) & Trạng thái Xử lý

| Mã | Mức | Vị trí file & dòng | Mô tả lỗi & Hệ quả đối kháng | Trạng thái |
| --- | --- | --- | --- | --- |
| **F-01** | **P0** | `FlashcardApp/Services/SyncCoordinator.swift` (hàm `start()`) | **(a)** Khi người học vốn đang đăng nhập trong Keychain cập nhật app từ Schema 7 lên Schema 8, migration gán `ownerKey = ""` cho toàn bộ bộ thẻ cũ nhưng `SyncCoordinator.start()` không kiểm tra `guestMergeDecision` / không gọi `mergeGuestData`, khiến **100% bộ thẻ cục bộ biến mất khỏi tài khoản**, bỏ qua `DeckAccountLinks` cũ, và lộ ra màn hình Guest nếu đăng xuất.<br/>**(b)** Nếu tài khoản B đăng nhập sau tài khoản A khi có dữ liệu Guest (`.askUser`) rồi app khởi động lại trước khi người dùng chọn, `start()` ghi đè `lastKnownSignedInUserId = userB`, làm lần kiểm tra sau tự động gộp nhầm dữ liệu Guest vào B không hỏi ý kiến. | **ĐÃ SỬA** (`1308df8`, test `test_01`, `test_06`) |
| **F-02** | **P0** | `FlashcardApp/Services/SyncCoordinator.swift` (`cleanupAfterLogout`, `executeSyncSteps`, `pendingSyncCount`) | **(a)** Khi đăng xuất lúc offline có mục chưa đẩy (`preserveUnsynced: true`), hàm xóa toàn bộ `RDesk` và `RReviewAttempt` đã đồng bộ nhưng **không xóa `RSyncCursor`** (`deckCursor`, `lastAttemptServerSeq`) của `userId`. Khi có mạng đăng nhập lại, app chỉ kéo delta sau mốc cũ → **mất vĩnh viễn toàn bộ bộ thẻ và lịch sử FSRS đã đồng bộ trước đó trên máy**.<br/>**(b)** Nếu mục chưa đẩy là `RReviewAttempt` của thẻ hệ thống (`"dict:..."`) thuộc bộ thẻ đã đồng bộ vừa bị xóa lúc logout, `pushPendingAttempts` chạy trước `pullAllDeckChanges` không có `serverDeckCardId` nên bỏ sót không đẩy trong vòng khôi phục.<br/>**(c)** `pendingSyncCount` lọc bỏ `isPermanentFailure == true`, khiến bộ thẻ bị lỗi đẩy `400` bị xóa mất không cảnh báo khi người dùng bấm Đăng xuất. | **ĐÃ SỬA** (`1308df8`, test `test_05`) |
| **F-03** | **P0** | `FlashcardApp/Storage/Managements/CardManagement.swift`, `DeskManagement.swift` | **(a)** Khi xóa một thẻ hệ thống (`"dict:..."`, `"magazine:..."`, `"lesson:..."`, `"life:..."`) khỏi bộ thẻ đã đồng bộ, thẻ thành tombstone (`deletedAt != nil`) giữ nguyên khóa chính trong Realm. Lưu lại chính từ đó từ Từ điển (`CardManagement.add(_:toDesk:)`) tạo `RCard` mới trùng khóa chính gây **crash sập app tức khắc (`RLMException` không bắt được)**; còn lưu từ Magazine/Bài học/Life (`add([CardEntity], toDesk:)`) ném lỗi giả *"A card in this deck already belongs to another deck."*<br/>**(b)** Xóa cả bộ thẻ hệ thống đã đồng bộ rồi tạo mới lại bộ đó với 1 từ mới (`isResurrectingOwnTombstone`) làm **sống lại toàn bộ các thẻ cũ đã xóa** và ghi đè mất `serverDeckCardId`. | **ĐÃ SỬA** (`1308df8`, test `test_04`, `test_z03`) |
| **F-04** | **P1** | `FlashcardApp/Modules/Setting/SettingPresenter.swift`, `SettingViewController.swift`, `SettingsRowCell.swift`, `SyncCoordinator.swift`, `Localizable.xcstrings` | **(a)** Thiếu hoàn toàn UI tối thiểu trong Cài đặt: không có Presenter/View nào đăng ký đọc `SyncCoordinator.statusRelay`, người học không xem được trạng thái đồng bộ/lỗi/số mục chờ mạng và không có nút bấm *"Đồng bộ đám mây"* (`syncNow()`) trong Cài đặt.<br/>**(b)** Khi offline mà `pending == 0`, `SyncCoordinator.finishCycle` phát `.pendingOffline(0)` sai sự thật thay vì giữ trạng thái đồng bộ gần nhất / `.idle`.<br/>**(c)** Bấm liên tiếp *Đăng xuất* trong lúc đang chờ `flushBeforeLogout` (3s) có thể mở chồng 2 tiến trình flush. | **ĐÃ SỬA** (`1308df8`, test `test_07`) |
| **F-05** | **P1** | `FlashcardApp/Storage/Models/RSyncState.swift`, `SyncCoordinator.swift`, `DeckPublishInteractor.swift`, `CardLibraryServerInteractor.swift` | **(a)** Khi người học sửa tiếp bộ thẻ sau một lần `PUT` bị `.interrupted` (hoặc đang bay), `enqueueDeckUpsert` giữ nguyên `mutationId` cũ; nếu server đã lưu `mutationId` đó trong bảng idempotency thì bản sửa mới của người học bị server bỏ qua.<br/>**(b)** Trong `mergeGuestData(into:)`, khi gộp thẻ hệ thống của Guest trùng với thẻ hệ thống của tài khoản đang mang UUID né va chạm PK, thẻ Guest bị xóa nhưng `RReviewAttempt`/`RCardExample` không được ánh xạ sang ID thẻ sống sót → kẹt không đẩy được lên server và mất lịch FSRS.<br/>**(c)** `DeckPublishInteractor.accountDeckId` và `CardLibraryServerInteractor.saveToDevice` chưa tra `RDesk.serverDeckId`, có thể cho phép publish hoặc tải trùng bộ thẻ đã đồng bộ. | **ĐÃ SỬA** (`1308df8`, test `test_03`, `test_06`) |
| **F-06** | **P2** | `FlashcardApp/Services/SyncCoordinator.swift` (`reconcileLegacyDeckLinks`) | `reconcileLegacyDeckLinks` đã gắn đúng `serverDeckId` từ `DeckAccountLinks` để chống nhân đôi bộ thẻ, nhưng chưa gọi trước `GET /api/flashcards/decks/{id}` để ghép cặp từng thẻ cũ theo `(frontText, backText, reading)` cho các bộ thẻ tự tạo đã publish từ bản cũ có UUID thẻ khác server. | **GHI NHẬN (P2)** |
| **F-07** | **P2** | `FlashcardApp/Interactors/ReviewHistoryStore.swift`, `CardStudyPresenter.swift` | Trong phiên học dài, mỗi lượt trả lời lưu vào `RealmReviewHistoryStore` đều kích hoạt debounce 2 giây của `SyncCoordinator` thay vì gom theo mốc mỗi 10 câu trong phiên dài như gợi ý tối ưu pin/mạng ở `SYNC_DESIGN.md` C.3 §2 (vẫn an toàn nhờ serial sync + batch idempotent). | **GHI NHẬN (P2)** |
| **F-08** | **P2** | `FlashcardApp/Modules/Today/TodayViewController.swift` | Màn Today dùng `UIScrollView` chưa gắn `UIRefreshControl` kéo-để-làm-mới thủ công (người học hiện kéo làm mới ở Tab Thẻ hoặc bấm dòng *Đồng bộ đám mây* trong Cài đặt, cộng với tự động đồng bộ khi mở app / vào foreground / sửa dữ liệu). | **GHI NHẬN (P2)** |

---

## 3. Kiểm tra Tính Trung thực Dữ liệu (Data Truthfulness Audit)

Đã kiểm tra toàn bộ đường đi từ `SyncCoordinator` tới UI (`SettingPresenter`, `CardPresenter`, `TodayPresenter`, `MailLoginPresenter`):
1. **Không hardcode bất kỳ con số hay trạng thái đồng bộ nào:**
   - Số mục chờ đồng bộ trong hộp thoại cảnh báo Đăng xuất (`SettingPresenter.requestLogout`) và dòng trạng thái Cài đặt (`SettingPresenter.syncStatusText`) đều lấy trực tiếp từ `RSyncOutbox` + `RReviewAttempt(isSyncedToServer == false)` của đúng `userId` hiện hành và từ `SyncCoordinator.statusRelay`.
   - Khi `pending == 0` và mất mạng, engine gọi `updateIdleStatus(for:)` giữ nguyên mốc `lastSuccessfulSyncAt` thật trong `RSyncCursor` (hoặc `.idle` nếu chưa từng đồng bộ), tuyệt đối không báo giả `"0 thay đổi chờ đồng bộ"`.
   - Định dạng con số và thời gian tuân thủ `AppLanguage.current.locale` (`1.538` cho Tiếng Việt, `1,538` cho English / 日本語).
2. **Không hiển thị trạng thái đồng bộ giả cho khách (Guest):** Khi chưa đăng nhập (`user == nil`), mục *Dữ liệu của bạn* / *Đồng bộ đám mây* hoàn toàn không xuất hiện trong Cài đặt.
3. **Lịch FSRS-6 trên Today & Hay nhầm:** Tính toán 100% tất định từ tập sự kiện thật `RReviewAttempt` qua `RealmReviewHistoryStore.rebuildSchedules(ownerKey:)`.

---

## 4. Bằng chứng Kiểm thử Tự chạy (RED → GREEN & Full Suite)

### 4.1. Môi trường thực thi
- **Thiết bị Simulator duy nhất:** `iPhone 17` (`AAEE78CE-966D-4502-B637-C4A5C83CDC36`, iOS 27.2, Light mode, cỡ chữ hệ thống mặc định)
- **Scheme:** `FlashcardApp-Local` (`CODE_SIGNING_ALLOWED=NO`, `-parallel-testing-enabled NO`)
- **Kiểm tra cấu hình môi trường (`sh scripts/tests/environment-validation.sh`):** `Environment validation: 26 cases passed.`
- **Kiểm tra Build & Run thực tế trên Simulator:** `FlashcardApp.app` (`com.ds.FlashcardApp.dev`) build, cài đặt và khởi chạy sạch (`PID 66684`), chụp màn hình xác nhận 5 tab hoạt động bình thường.

### 4.2. Bằng chứng TDD Đối kháng (`FlashcardAppTests/SyncAdversarialReviewTests.swift`)

| Test case đối kháng | Pha RED (trước khi sửa, `task-124`) | Pha GREEN (sau khi sửa, `task-176` & `task-199`) | Kịch bản kiểm chứng |
| --- | --- | --- | --- |
| `test_01_migrationSchema7RepresentativeFixturePreservesRowCountsAndClaimsForSignedInUpgradeUser` | **FAIL** (`userADecks.count == 0 != 5`, `serverDeckId == nil`) | **PASS** | Tạo file `.realm` Schema 7 thật gồm 5 bộ thẻ (1 custom + 4 system decks), 10 thẻ, 3 câu ví dụ, 6 attempts, 3 FSRS states, 2 bài học → nâng lên Schema 8 đếm khớp 100% số dòng trước/sau → user đang đăng nhập sẵn khởi động `SyncCoordinator.start()` giữ đủ 5 bộ thẻ, ghép đúng `DeckAccountLinks` và đẩy đủ 5 bộ lên server (`pendingSyncCount == 0`). |
| `test_02_coldRestoreIntoEmptyRealmMatchesEverySingleCardAndSkillDueDate` | **PASS** | **PASS** | Tạo 3 bộ thẻ (5 thẻ), ghi 13 lượt trả lời trải đều 3 kỹ năng (`flip`, `quiz`, `type`) qua nhiều ngày → đồng bộ → khôi phục vào `d2Realm` trống hoàn toàn → so khớp từng `(cardID, skill)` về `due` (sai số `< 0.001s`), `stability`, `difficulty`, `reviews`, `lapses`, `contentVersion`. |
| `test_03_duplicateMutationPushAppliedOnceAndSubsequentUserEditGeneratesFreshMutationId` | **FAIL** (`titleVi == "Version 2" != "Version 3"`) | **PASS** | Giả lập rớt mạng `.interrupted` sau khi server stub đã commit cả `PUT` deck lẫn `POST` batch attempts → client tự retry đẩy trùng lần 2 giữ nguyên `clientMutationId`, server stub xác nhận `deckAppliedCount == 1` (`deckDuplicateCount == 1`) và `attemptAppliedCount == 1` (`attemptDuplicateCount == 1`). Sau đó sửa tiếp tên bộ thẻ sang `"Version 3"` trước khi retry → sinh `mutationId` mới và cập nhật đúng `"Version 3"`. |
| `test_04_pullDeltaWithCardAndDeckTombstonesRemovesCardsLocallyAndResurrectsCleanly` | **FAIL** (ném lỗi `invalidInput` khi lưu lại thẻ Magazine vừa xóa; làm sống lại 2 thẻ cũ của bộ `lesson-words` đã xóa) | **PASS** | Pull delta có `deletedAt != nil` xóa sạch thẻ #2 khỏi máy; xóa thẻ Magazine cục bộ thành tombstone rồi lưu lại từ đó khôi phục mượt; xóa cả bộ `lesson-words` (2 thẻ cũ) rồi lưu 1 từ mới chỉ hiện đúng 1 từ mới. |
| `test_05_offlineLogoutWithPendingOutboxWarnsPreservesUnsyncedAndRestoresFullHistoryOnRelogin` | **FAIL** (mất 2 bộ thẻ đã sync trước đó, kẹt `pendingRemaining == 1`, mất 2 attempts cũ) | **PASS** | Đăng xuất qua `SettingPresenter` khi đang offline còn 1 bộ thẻ mới + 1 attempt mới: chạy flush 3s, bật cảnh báo *Có thay đổi chưa đồng bộ (2)*, màn Guest trống sạch, giữ an toàn dữ liệu chưa đẩy (kể cả deck bị lỗi `400` `isPermanentFailure`), và khi đăng nhập lại khôi phục trọn vẹn cả 3 bộ thẻ + cả 3 attempts (`pendingRemaining == 0`). |
| `test_06_twoAccountsAlternatingLoginsNeverLeakDecksOutboxOrGuestDataAndDefaultPrivate` | **FAIL** (`start()` ghi đè `.askUser` thành `.autoMerge`; thiếu ánh xạ `cardId` khi gộp trùng thẻ hệ thống; `accountDeckId` trả `nil`) | **PASS** | Hai tài khoản `userA` ↔ `userB` đăng nhập luân phiên tuyệt đối không thấy deck/outbox của nhau; deck tạo mới mặc định `visibility == "private"`; giữ nguyên `.askUser` qua `start()`; ánh xạ đúng `cardId` khi gộp thẻ hệ thống né va chạm PK; `DeckPublishInteractor` & `CardLibraryServerInteractor` nhận diện đúng `serverDeckId`. |
| `test_07_settingsSyncRowDisplaysTruthfulLiveEngineStatusAndTriggersManualSync` | **FAIL** (phát `.pendingOffline(0)` sai sự thật; thiếu dòng `sync_now` trong `SettingPresenter`) | **PASS** | Engine không phát `.pendingOffline(0)`; Guest không có dòng sync; user đăng nhập thấy dòng `sync_now` cập nhật trực tiếp theo `statusRelay` (`.pendingOffline(1538)` → `"1.538"` ở `vi`, `.pendingOffline(2048)` → `"2,048"` ở `en`, `.syncing`, `.failed`), bấm gọi `syncNow()`. |
| `test_z03_resavingTombstonedDictionaryCardResurrectsWithoutCrashing` | **CRASH (`RLMException` duplicate PK `'dict:dictionary-saved:vocabulary:voc-crash-1'`)** | **PASS** | Xóa từ vựng trong bộ `"dictionary-saved"` đã đồng bộ (sinh tombstone cục bộ) rồi lưu lại đúng từ đó qua `DictionaryDeckWriter` → khôi phục tại chỗ giữ nguyên `serverDeckCardId`, không crash. |

### 4.3. Kết quả Chạy Toàn bộ Unit Test (`FlashcardAppTests`)
- **Trước khi sửa (Baseline `task-96`):** 1.618 test khám phá — **1.605 PASS, 0 FAIL, 13 SKIP** (225,3s).
- **Sau khi sửa + thêm 8 test đối kháng (`task-199`):** 1.626 test khám phá — **1.613 PASS, 0 FAIL, 13 SKIP** (88,5s).
  - *Giải thích 13 test skip (theo thiết kế môi trường chạy `CODE_SIGNING_ALLOWED=NO` / offline):* 5 test `KeychainAuthTokenManagerTests` cần Keychain entitlement có ký, 7 test `LiveProductionContractTests` opt-in cần token thật, 1 test `LocalBackendReviewSyncTests` opt-in cần server local.
  - Các bộ test trọng tâm: `SyncAdversarialReviewTests` (8/8), `RealmServiceTests` (10/10), `DeskManagementTests` (13/13), `SyncCoordinatorTests` + `BJTSyncAPIContractTests` (13/13), `NewDeviceRestoreTests` (2/2), `SyncAccountLifecycleTests` (7/7), `SettingPresenterTests` (49/49), `MailLoginPresenterTests` (26/26), `SharedDeckPresenterTests` (5/5), `LocalizationTests` (10/10).

---

## 5. Kết luận Nghiệm thu

Toàn bộ yêu cầu của Phase 1 phía iOS theo `SYNC_DESIGN.md` đã được kiểm chứng đối kháng, bổ sung đầy đủ bài kiểm thử hồi quy và khắc phục triệt để mọi lỗi P0 (3 lỗi) và P1 (2 lỗi). Không còn bất kỳ blocker P0/P1 nào đối với nhánh iOS P1.

`VERDICT=ĐẠT P0=3 P1=2 FIXED=5 TESTS=1613/1613`
