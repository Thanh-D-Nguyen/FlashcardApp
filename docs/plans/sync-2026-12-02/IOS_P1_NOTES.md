# iOS P1 Sync — Ghi chú Triển khai & Kiểm chứng (`sync-p1-ios-2026-12-02`)

- **Ngày hoàn tất:** 2026-12-02
- **Thiết kế tham chiếu:** `docs/plans/sync-2026-12-02/SYNC_DESIGN.md` (Phần C.3, C.4, C.5 P1 + Phụ lục quyết định)
- **Các commit P1 trên branch `sync-p1-ios-2026-12-02` (từ `main` `7b713c1`):**
  1. `5712057` — `feat(sync): Realm schema 7->8 migration, ownerKey scoping, tombstones and outbox`
  2. `9653c7e` — `feat(sync): add BJTSyncAPI and SyncCoordinator two-way sync engine`
  3. `59bcf8a` — `feat(sync): cold restore refresh hooks and end-to-end new-device restore tests`
  4. `cb2e29d` — `feat(sync): guest merge, logout wipe and account isolation (step 4)`

---

## Mục 4 — Vòng đời Tài khoản, Gộp Guest, Đăng xuất & Cô lập (`cb2e29d`)

**Phạm vi 8 file:**
- `FlashcardApp/Modules/MailLogin/MailLoginPresenter.swift`
- `FlashcardApp/Modules/MailLogin/MailLoginWireframe.swift`
- `FlashcardApp/Modules/Setting/SettingPresenter.swift`
- `FlashcardApp/Modules/Setting/SettingWireframe.swift`
- `FlashcardApp/Services/SyncCoordinator.swift`
- `FlashcardApp/Resources/Localizable.xcstrings`
- `FlashcardApp.xcodeproj/project.pbxproj`
- `FlashcardAppTests/SyncAccountLifecycleTests.swift`

**Nội dung đã kiểm chứng:**
- **Gộp dữ liệu Guest (`ownerKey == ""`):**
  - Tự động gộp khi máy chưa từng đăng nhập tài khoản khác (hoặc đăng nhập lại chính tài khoản trước đó).
  - Hỏi xác nhận (*Gộp* / *Giữ riêng*) trong `MailLoginPresenter` + `MailLoginWireframe` khi chuyển sang tài khoản khác trên cùng thiết bị; `SyncCoordinator.handleAuthStateChanged()` giữ nguyên `lastKnownSignedInUserId` cho trường hợp `.askUser` để không bỏ qua hộp thoại xác nhận.
- **Đăng xuất (`SettingPresenter` + `SettingWireframe`):**
  - Khi còn mục chờ đồng bộ (`pendingSyncCount > 0`), thử đẩy nhanh tối đa 3 giây (`flushBeforeLogout(timeout: 3)`). Nếu vẫn còn mục chưa đẩy do offline, hiện cảnh báo *Có thay đổi chưa đồng bộ*; khi xác nhận đăng xuất, xóa bản sao đã đồng bộ và giữ lại bản chưa đẩy ẩn dưới `ownerKey` của tài khoản cũ để tự đẩy khi đăng nhập lại.
  - Khi không còn mục chờ đẩy, xóa toàn bộ bản sao đã đồng bộ của tài khoản đó, đưa màn hình Guest về trạng thái sạch.
- **Xóa tài khoản:** Chỉ gọi `sync.purgeAllData(for:)` xóa toàn bộ dữ liệu cục bộ sau khi server xác nhận xóa tài khoản thành công; thất bại mạng/server không xóa dữ liệu cục bộ.
- **Cô lập `ownerKey`:** Bao gồm kịch bản người dùng chọn *Giữ riêng* Guest khi Guest và tài khoản mới cùng có deck hệ thống (`dictionary-saved` / `dict:...`), không đụng khóa chính và không trộn dữ liệu.
- **Bản địa hóa:** Bổ sung đầy đủ 8 khóa chuỗi mới cho cả `en`, `vi`, `ja` trong `Localizable.xcstrings`. Không thêm thư viện bên thứ ba, không đổi layout các màn khác.

---

## Kết quả Kiểm thử Cuối

- **Môi trường:** Scheme `FlashcardApp-Local`, Simulator `iPhone 17` (`AAEE78CE-966D-4502-B637-C4A5C83CDC36`), `CODE_SIGNING_ALLOWED=NO`, `-parallel-testing-enabled NO`.
- **Nhóm test mục 4 (`-only-testing` 4 suite):** **92 / 92 PASS (0 fail)**
  - `SyncAccountLifecycleTests`: 7 / 7 pass
  - `MailLoginPresenterTests`: 26 / 26 pass
  - `SettingPresenterTests`: 49 / 49 pass
  - `LocalizationTests`: 10 / 10 pass
- **Toàn bộ unit test (`-only-testing:FlashcardAppTests`):** **1.618 test chạy, 0 fail, 13 skip** (`TEST SUCCEEDED`, 63,25s)
  - Các suite sync đều xanh: `RealmServiceTests`, `DeskManagementTests`, `BJTSyncAPIContractTests`, `SyncCoordinatorTests`, `NewDeviceRestoreTests`, `SyncAccountLifecycleTests`, `FileReviewSyncLedgerTests`, `ReviewSyncInteractorTests`, `ReviewSyncPlannerTests`, `RemoteDeckReviewSyncTests`.
  - 13 test skip theo thiết kế môi trường không ký / opt-in (không phải lỗi):
    - 5 test `KeychainAuthTokenManagerTests` (không có Keychain entitlement khi chạy `CODE_SIGNING_ALLOWED=NO`).
    - 7 test `LiveProductionContractTests` (opt-in, không cấu hình live token file).
    - 1 test `LocalBackendReviewSyncTests` (opt-in, không bật backend local IOSK-18).
