# FlashcardApp — Kiểm kê Hiện trạng & Thiết kế Đồng bộ Bộ thẻ và Tiến độ Học tập

- **Ngày kiểm kê & thiết kế:** 2026-12-02
- **Phạm vi tài liệu:** Kiểm kê độc lập toàn bộ hiện trạng lưu trữ/đồng bộ phía iOS (`FlashcardApp`) + backend Go (`nihongo-bjt/apps/api-go`) và thiết kế kiến trúc đồng bộ hai chiều đầy đủ (**DESIGN ONLY** — không sửa mã nguồn app và backend trong bước này).
- **Mục tiêu sản phẩm số 1:** Người học **đăng nhập trên máy mới (hoặc sau khi cài lại app) → toàn bộ bộ thẻ cá nhân và tiến độ học tập khôi phục đầy đủ để học tiếp liền mạch**, không mất dữ liệu học tập.

---

## Tóm tắt Điều hành (Executive Summary)

Qua kiểm chứng trực tiếp mã nguồn iOS, mã nguồn Go backend và truy vấn không xác thực lên production (`https://kiokoto.com/api`), hiện trạng đồng bộ của FlashcardApp có **5 khoảng trống kiến trúc cốt lõi** khiến người học mất dữ liệu khi đổi máy hoặc cài lại ứng dụng:

1. **Hai thế giới dữ liệu tách rời (Split-Brain):**
   - Màn **Today** (`TodayInteractor`), **Học thẻ** (`CardStudyPresenter`), **Hay nhầm** (`OftenMissedQueue`) và mục **Của tôi (trên máy)** đọc/ghi độc quyền vào Realm cục bộ (`RDesk`, `RCard`, `RReviewAttempt`, `RReviewState` chạy thuật toán **FSRS-6** theo 3 kỹ năng `recognition` / `selfRecall` / `typedRecall`).
   - Mục **Ôn tập tài khoản** (`CardReviewPresenter`) và Web `/flashcards` lại chạy trên PostgreSQL (`learning.deck`, `learning.deck_card`, `learning.flashcard_variant`, `learning.user_flashcard` chạy thuật toán **SM-2**).
   - Không có bất kỳ luồng nào đồng bộ `RReviewAttempt` / `RReviewState` hay cập nhật hai chiều cho `RDesk` / `RCard`. Đổi máy = mất 100% bộ thẻ chưa publish, mất 100% chỉnh sửa sau publish, mất 100% lịch ôn FSRS Today và danh sách Hay nhầm.
2. **Luồng Publish hiện tại chỉ là sao chép một lần (One-shot Snapshot) và đứt gãy định danh:**
   - `DeckPublishInteractor.publish(deckId:)` tạo bộ thẻ mới trên server nhưng giữ nguyên UUID cục bộ trên máy (`RDesk.id`, `RCard.id`), chỉ lưu ánh xạ `[deviceDeckId: accountDeckId]` vào `UserDefaults` (`DeckAccountLinks`). Sau khi publish, sửa/thêm/xóa thẻ trên máy không đẩy lên server và cũng bị chặn không cho publish lại (`DeckPublishError.alreadySaved`). Thậm chí `ReviewSyncInteractor` cũng không nhận ra các thẻ của bộ vừa publish do lệch ID.
3. **`ReviewSync` hiện KHÔNG chạy thật trên production và mã backend IOSK-18 đã thất lạc khỏi Git:**
   - Trên iOS, `ReviewSyncInteractor` chỉ được kích hoạt thủ công bằng nút bấm trong `RemoteDeckViewController` (cho riêng các lượt tự đánh giá lật thẻ của bộ tải từ server về).
   - Trên production hiện tại (`2026-12-02`), `GET https://kiokoto.com/api/flashcards/reviews/sync-capabilities` trả **`HTTP/2 405` (`allow: POST`)** do route chưa tồn tại và bị `chi` khớp nhầm vào `POST /api/flashcards/reviews/{userFlashcardId}`.
   - Trong repo backend `/Users/thanhnguyen/Documents/Projects/nihongo-bjt`, nhánh `ios/kiokoto-k10-k18` vẫn còn nhưng chỉ dừng ở commit `e9bb0c20` (`IOSK-10` — streak/gamification); **mã backend của `IOSK-18` (`sync-capabilities` và batch review idempotent theo `deckCardId`) chưa từng được commit trước khi worktree tạm bị xóa**.
4. **Bẫy mất định danh thẻ trên Backend khi sửa bộ thẻ (`UpdateDeck`):**
   - Trong `apps/api-go/internal/flashcarddeck/store.go` (`UpdateDeck`, dòng 708–713), mỗi lần `PATCH /api/flashcards/decks/{deckId}` có truyền mảng `cards`, server chạy `DELETE FROM learning.deck_card WHERE deck_id=$1` rồi `INSERT` lại, làm **toàn bộ `deck_card.id` đổi sang UUID mới tinh**, trong khi iOS đang dùng chính `deck_card.id` làm khóa chính `RCard.id`! Nếu không sửa điểm này ở backend trước khi bật đồng bộ hai chiều, mỗi lần sửa 1 thẻ sẽ làm đứt khóa của cả bộ thẻ.
5. **Thiếu cô lập tài khoản (`ownerKey`) trên `RDesk` / `RCard`:**
   - Trong khi `RReviewAttempt`, `RReviewState`, `RCardExample`, `RLessonProgress` đều đã phân tách theo `ownerKey`, hai bảng `RDesk` và `RCard` hiện **không có `ownerKey`**, dùng chung toàn thiết bị. Khi bật đồng bộ tự động, bắt buộc phải bổ sung `ownerKey` và quy tắc chuyển giao Guest → Account / Logout để không lộ hoặc trộn bộ thẻ riêng tư giữa hai tài khoản.

---

## Phần A — Kiểm kê Hiện trạng phía App iOS

### A.1. Toàn bộ luồng dữ liệu RA server (Outbound) và VÀO app (Inbound)

#### 1. Các luồng dữ liệu RA server (Outbound Writes / Mutations)

| # | Luồng nghiệp vụ | File & Type / Hàm phía App | Endpoint gọi lên Server | Entity liên quan | Trigger (Khi nào chạy) | Retry / Offline Queue | Xử lý khi lỗi |
| --- | --- | --- | --- | --- | --- | --- | --- |
| O1 | Đăng nhập, đăng xuất, xóa tài khoản | `FlashcardApp/Services/AuthSession.swift` (`login`, `loginWithGoogle`, `loginWithApple`, `logout`, `deleteAccount`) + `FlashcardApp/Networks/BJTClient/NativeAuthAPI.swift` | `POST /api/auth/{login,google,apple,logout,delete}` | `SocialUserEntity`, Keychain `StoredSession` (`AuthTokenManager.swift`) | Người học bấm nút ở `MailLogin` hoặc `Setting` | **Không** có offline queue, không tự retry | `login`/`deleteAccount`: giữ nguyên trạng thái cũ và báo lỗi; `logout`: xóa Keychain cục bộ trước rồi gọi server (mất mạng trả `.remoteUnconfirmed`). Có `generation: UUID` hủy kết quả phiên cũ |
| O2 | Publish bộ thẻ cục bộ lên tài khoản (kèm upload ảnh thẻ) | `FlashcardApp/Interactors/DeckPublishInteractor.swift` (`publish(deckId:)`) + `FlashcardApp/Networks/BJTClient/BJTLearnerAPI.swift` (`uploadPicture`, `createDeck`), gọi từ `FlashcardApp/Modules/Card/CardPresenter.swift` (`uploadDeck(id:)`) | `POST /api/media/presign-upload` → `PUT /api/media/upload/{assetId}` → `POST /api/media/complete-upload`, sau đó `POST /api/flashcards/decks` | `DeskEntity`, `CardEntity`, `CardImageStore`, `DeckAccountLinks` | Bấm tay menu ngữ cảnh *"Lưu vào tài khoản"* (`CardViewController.swift:388`) | **Không** có queue; không tự retry `createDeck` (vì không idempotent) | Ảnh lỗi 400/404/5xx bị bỏ qua (`skipped += 1`), vẫn tạo deck; lỗi 401/429/offline dừng toàn bộ. Khi sang `.creating` ẩn nút Huỷ; nếu `.interrupted` cảnh báo kiểm tra *"Trên tài khoản"* trước khi lưu lại, không ghi link |
| O3 | Tạo bộ thẻ tự động trên server | `FlashcardApp/Interactors/DeckGeneratorInteractor.swift` (`preview`, `generate`) + `BJTLearnerAPI.swift` (`previewGeneration`, `generateDeck`) | `POST /api/flashcards/decks/generate/preview`, `POST /api/flashcards/decks/generate` | `DeckGenerationRequest`, `GeneratedDeckReceipt` | Bấm tay ở màn Tạo bộ thẻ tự động (`CardPresenter.createDeck()`) | **Không** | Báo lỗi trực tiếp trên màn tạo; không tự gọi lại để tránh sinh 2 deck trùng |
| O4 | Chọn ảnh minh họa từ tìm kiếm ảnh | `FlashcardApp/Interactors/PictureSearchInteractor.swift` + `BJTLearnerAPI.swift` (`selectImage(handle:)`) | `POST /api/media/image-selections` | `ImageAttribution` (`assetId`) | Người học chọn 1 ảnh trong màn tìm ảnh của trình soạn thẻ | **Không** | Báo lỗi tại chỗ; không tự retry vì mỗi lần gọi tạo 1 bản ghi `media.asset` |
| O5 | Chấm điểm 1 thẻ đến hạn của tài khoản (Server SRS) | `FlashcardApp/Interactors/CardLibraryServerInteractor.swift` (`submit(_:for:elapsed:)`) + `FlashcardApp/Networks/BJTClient/BJTFlashcardLibraryAPI.swift` (`submitReview`), gọi từ `FlashcardApp/Modules/CardReview/CardReviewPresenter.swift` (`rate(_:)`) | `POST /api/flashcards/reviews/{userFlashcardId}` (`{rating, elapsedMs}`) | `DueCard`, `ReviewRating` | Bấm 1 trong 4 mức đánh giá ở màn `CardReview` | **Không** có offline queue, **không** tự retry (server áp dụng SM-2 mỗi lần nhận) | Giữ nguyên thẻ trên màn hình (`CardReviewState.Failure`); người học tự chọn *Thử lại* (`retryRating()`) hoặc *Bỏ qua* (`skipCard()`). Nếu `.interrupted` gắn cờ `outcomeUnknown = true` (*"có thể đã được lưu"*) |
| O6 | Đẩy hàng loạt tự đánh giá của bản sao trên máy lên tài khoản | `FlashcardApp/Interactors/ReviewSync.swift` (`ReviewSyncInteractor.send(deckId:)`) + `FlashcardApp/Networks/BJTClient/BJTReviewSyncAPI.swift` (`reviewSyncCapabilities`, `syncReviews`), gọi từ `FlashcardApp/Modules/RemoteDeck/RemoteDeckPresenter.swift` (`sendDeviceRatings()`) | `GET /api/flashcards/reviews/sync-capabilities` → `POST /api/flashcards/reviews/batch` | `RReviewAttempt` → `BJTReviewSyncItem`, `FileReviewSyncLedger` | **Chỉ bấm tay** trong màn `RemoteDeck` khi `deviceRatingsToSend > 0` | Lưu sổ cái các ID đã xong ở `Application Support/ReviewSync/<sha256>.json`, nhưng **không có tiến trình nền tự chạy** | Trên production hiện bị chặn ngay ở bước check capabilities (trả 405 → nuốt lỗi → ẩn nút). Nếu batch lỗi mạng/500 thì không ghi vào ledger để lần bấm tay sau gửi lại |
| O7 | Lưu trữ / Báo cáo / Chặn tác giả / Chia sẻ / Clone bộ thẻ tài khoản | `CardLibraryServerInteractor.swift` (`archive`, `report`, `blockAuthor`) + `FlashcardApp/Interactors/DeckSharingInteractor.swift` (`shareLink`, `stopSharing`, `copyToAccount`) + `BJTFlashcardLibraryAPI.swift` + `BJTDeckShareAPI.swift` | `POST /api/flashcards/decks/{id}/{archive,report,block-author,share}`, `DELETE .../share`, `POST /api/flashcards/decks/clone/{token}` | `ServerDeck`, `DeckShareLink` | Bấm tay ở `RemoteDeck` hoặc `SharedDeck` | **Không** | Hiện `state.notice` báo lỗi; riêng `cloneSharedDeck` gặp `.interrupted` thì khóa nút lưu (`copyOutcomeUnknown = true` ở `SharedDeckPresenter.swift:125`) tránh tạo bản sao thứ hai |
| O8 | Ghi nhận hoàn thành bài học BJT | `FlashcardApp/Modules/LessonPractice/LessonPracticePresenter.swift` (`sendProgress()`) + `FlashcardApp/Networks/BJTClient/BJTLessonAPI.swift` (`markLessonCompleted(slug:)`) | `PUT /api/levels/lessons/{slug}/progress` (`{"completed": true}`) | `RLessonProgress` (`serverConfirmedAt`) | Tự gọi 1 lần ngay khi hoàn thành bài luyện tập (nếu đã đăng nhập) hoặc bấm tay gửi lại ở màn tổng kết | Lưu `completedAt` vào Realm trước, nhưng **không có hàng đợi nền** tự gửi lại khi có mạng | Nếu lỗi thì `serverConfirmedAt` giữ `nil`, UI hiện `.failed` / `.unknown` (khi `.interrupted`); nếu đổi tài khoản giữa chừng thì bỏ qua kết quả |
| O9 | Ghi nhận chuỗi ngày học (Streak) | `FlashcardApp/Interactors/AccountStreak.swift` (`AccountStreakRecorder.recordReview()`) + `FlashcardApp/Networks/BJTClient/BJTGamificationAPI.swift` (`recordStreakActivity`) | `POST /api/gamification/streaks/record?activityType=review&timeZone=<IANA>` | `UserDefaults` (`account.streak.recordedDay.<accountId>`) | Chỉ tự gọi sau khi `CardLibraryServerInteractor.submit` (review thẻ server) thành công (tối đa 1 lần/ngày). **Không gọi khi học bộ thẻ cục bộ ở `CardStudy`!** | **Không** tự retry ngay; đợi lần review thẻ server tiếp theo trong ngày | Ghi `logger.error`, xóa cờ `inFlight` |
| O10 | Đánh dấu từ vựng yêu thích (Bookmark từ điển) | `FlashcardApp/Interactors/DictionaryEntryInteractor.swift` + `FlashcardApp/Networks/BJTClient/BJTBookmarkAPI.swift` (`toggle`) | `POST /api/bookmarks/{type}/{id}` | Trạng thái trên RAM của `DictionaryEntry` / `DictionarySaved` | Bấm biểu tượng Lưu trên mục từ điển | **Không** (endpoint dạng toggle không idempotent) | Báo lỗi; nếu không chắc kết quả phải đọc lại bằng `GET /api/bookmarks/check/{type}/{id}` |
| O11 | Chấm bước & hoàn thành hội thoại tình huống (Scenario) | `FlashcardApp/Interactors/ScenarioInteractor.swift` + `FlashcardApp/Networks/BJTClient/BJTScenarioAPI.swift` (`answer`, `complete`) | `POST /api/scenarios/steps/{stepID}/answer`, `POST /api/scenarios/{scenarioID}/complete` | Phiên chơi trên RAM | Bấm chọn câu trả lời / kết thúc tình huống | **Không** | Báo lỗi tại màn chơi, không tự gửi lại `complete` |
| O12 | Yêu cầu trích xuất dữ liệu cá nhân | `FlashcardApp/Modules/Setting/DataExportPresenter.swift` + `FlashcardApp/Networks/BJTClient/BJTPrivacyAPI.swift` (`requestDataExport`) | `POST /api/learner/privacy/requests` (`{"kind":"export"}`) | `BJTPrivacyRequestDTO` | Bấm tay trong Cài đặt ▸ Dữ liệu của bạn | **Không** | Báo lỗi; nếu đứt kết nối thì tải lại danh sách yêu cầu thay vì POST lại |
| O13 | Sự kiện sử dụng ẩn danh (Opt-in Analytics) | `FlashcardApp/Services/AnalyticsService.swift` (`track`, `flush`) + `BJTAnalyticsAPI` | `POST /api/analytics/events` (ẩn danh, không gửi token) | Mảng `queued` trên RAM (tối đa 100 sự kiện) | Đủ 20 sự kiện hoặc khi app rời foreground (chỉ khi bật công tắc đồng ý) | Chỉ giữ trên RAM, **không ghi đĩa, không retry** | Nếu gửi lỗi thì xóa bỏ luôn batch đó (`AnalyticsService.swift:159-161`) để không đếm trùng |

#### 2. Các luồng dữ liệu VÀO app (Inbound Reads / Imports)

| # | Luồng nghiệp vụ | File & Type / Hàm phía App | Endpoint gọi lên Server | Lưu vào đâu trên máy | Trigger & Hành vi Cache / Lỗi |
| --- | --- | --- | --- | --- | --- |
| I1 | Danh sách bộ thẻ trên tài khoản & công khai | `CardLibraryServerInteractor.swift` (`decks()`) + `BJTFlashcardLibraryAPI.swift` (`libraryDecks(limit: 200)`) | `GET /api/flashcards/decks?limit=200` | Chỉ giữ trên RAM (`CardPresenter.decksLoad`, gắn `cachedAccount`) | Mở tab Thẻ / đổi mục / kéo làm mới. Cache RAM 60 giây (`CardPresenter.staleAfter`); đổi tài khoản xóa cache ngay. Lỗi khi đã có dữ liệu thì giữ danh sách cũ và hiện alert |
| I2 | Chi tiết bộ thẻ từ xa & Nhập bản sao về máy (`saveToDevice` / `importDeck`) | `CardLibraryServerInteractor.swift` (`detail`, `saveToDevice`, `copyPictures`) + `DeckGeneratorInteractor.swift` (`download`, `importDeck`) | `GET /api/flashcards/decks/{id}` + tải từng URL ảnh (`RemoteImageLoader`) | Ghi vào Realm `RDesk` (`id = deck.id`) + `RCard` (`id = deck_card.id`) và file ảnh vào `CardImageStore` (`local-image:<uuid>.jpg` + `.attribution.json`) | Khi bấm *"Lưu về máy"*, *"Học"* ở `RemoteDeck`, hoặc sau khi tạo bộ thẻ tự động. **Chỉ chép 1 lần**: nếu `RDesk(id)` đã tồn tại (hoặc khớp `DeckAccountLinks`) trả `.alreadyPresent`, **không cập nhật** nội dung mới từ server. Ảnh lỗi tải đơn lẻ bị bỏ qua, không làm hỏng việc lưu bộ thẻ |
| I3 | Danh sách thẻ đến hạn & đáp án nhiễu (Server SRS) | `CardLibraryServerInteractor.swift` (`dueCards`, `distractors`) + `BJTFlashcardLibraryAPI.swift` | `GET /api/flashcards/reviews/due?limit=50`, `GET /api/flashcards/reviews/{id}/distractors?n=3` | Chỉ giữ trên RAM (`CardPresenter.dueLoad`, `CardReviewPresenter.cards`) | Mở tab Thẻ (tải badge số thẻ đến hạn) hoặc bắt đầu phiên `CardReview`. Không lưu vào Realm; offline không ôn được |
| I4 | Xem trước bộ thẻ qua link chia sẻ | `DeckSharingInteractor.swift` (`preview`) + `BJTPublicDeckAPI` (`BJTDeckShareAPI.swift`) | `GET /api/public/decks/{token}` (ẩn danh) | Chỉ giữ trên RAM (`SharedDeckPresenter`) | Khi dán link chia sẻ Kiokoto |
| I5 | Hồ sơ phiên đăng nhập | `AuthSession.swift` (`signIn`, `refresh`) + `NativeAuthAPI.me` | `GET /api/auth/me` | `accessToken` + `userId` vào Keychain (`KeychainAuthTokenManager`); `displayName`, `email` trên RAM | Ngay sau đăng nhập hoặc khi mở Cài đặt / nhận lỗi 401. Nếu `/auth/me` trả 401 thì `AuthSession.clear()` tự đăng xuất cục bộ |
| I6 | Danh sách & nội dung bài học BJT | `FlashcardApp/Networks/BJTClient/BJTLessonAPI.swift` (`lessons`, `lessonPayload`) + `LessonReaderInteractor.swift` + `LessonCache.swift` | `GET /api/levels/{code}/lessons`, `GET /api/levels/lessons/{slug}` (**gọi ẩn danh, không gửi token!**) | Cache nguyên văn JSON bài đã mở vào `Application Support/Lessons/<slug>.json` (`isExcludedFromBackup = true`) | Mở danh sách cấp độ / mở bài đọc. Mất mạng hoặc server 5xx/429 thì fallback đọc bản cache. **Hệ quả quan trọng:** vì gọi ẩn danh nên `isCompleted` luôn trả `false`; app **không bao giờ đọc tiến độ bài học đã hoàn thành từ server về máy** |
| I7 | Chuỗi ngày học (Streaks) | `BJTGamificationAPI.swift` (`streaks()`) + `AccountStreak.swift` | `GET /api/gamification/streaks` | Chỉ giữ trên RAM (`TodayPresenter`) | Khi mở màn Today (đã đăng nhập) hoặc sau thông báo `AccountStreakRecorder.didRecord` |
| I8 | Danh sách & trạng thái Bookmark từ điển | `BJTBookmarkAPI.swift` (`list`, `check`) + `DictionarySavedInteractor.swift` | `GET /api/bookmarks/{words,kanji,grammar}?limit=100`, `GET /api/bookmarks/check/{type}/{id}` | Chỉ giữ trên RAM | Mở mục Đã lưu của Từ điển hoặc mở chi tiết từ. Không lưu offline |
| I9 | Từ điển, Cấp độ, Magazine/Loto, Daily Radar, Life Hub/Weather, Scenarios, Privacy Export | `BJTSearchAPI`, `BJTDictionaryAPI`, `BJTLevelAPI`, `BJTMagazineAPI`, `BJTDailyRadarAPI`, `BJTLifeFeedAPI`, `BJTLifeLessonAPI`, `BJTScenarioAPI`, `BJTPrivacyAPI` | Các endpoint `GET` công khai / phiên tương ứng | Hầu hết trên RAM; riêng Daily Radar cache ở `Application Support/DailyRadar/cards.json`. Khi người học bấm *"Lưu từ vào bộ thẻ"* ở Từ điển (`DictionaryDeckWriter`), Bài học (`LessonWordSaver`), Magazine (`MagazineInteractor`), Life (`LifeLessonInteractor`) → ghi cục bộ vào `RDesk`/`RCard` | Chỉ ghi cục bộ trên thiết bị, không gọi API lưu từ lên server |

---

### A.2. Kiểm kê Dữ liệu CHỈ Nằm ở Máy & Đánh giá Mất mát khi Đổi máy / Cài lại

Bảng dưới đây kiểm kê toàn bộ các kho lưu trữ cục bộ của ứng dụng (Realm schema 7 tại `Library/flash_card.realm`, `Application Support`, `UserDefaults.standard`, `Keychain`, RAM):

| Kho lưu trữ | Entity / Type & Đường dẫn file | Các trường chính & Phân tách tài khoản (`ownerKey`) | Mất máy / Xóa app cài lại thì MẤT GÌ? | Cái gì TÁI TẠO ĐƯỢC từ server hiện tại? |
| --- | --- | --- | --- | --- |
| **Realm** (`schemaVersion = 7`, `Services/RealmService.swift`) | **`RDesk` ↔ `DeskEntity`** (`Storage/Models/RDesk.swift`, `Entities/DeskEntity.swift`) | `id` (PK: UUID tự sinh, hoặc `deck.id` server, hoặc `"dictionary-saved"`, `"lesson-words"`, `"magazine"`, `"life-learning"`), `name`, `desc`, `sortingLanguage` (`0`/`1`), `imageNamed`, `cards: List<RCard>`, `date`. **KHÔNG có `ownerKey`!** | **Mất vĩnh viễn** mọi bộ thẻ tạo trên máy chưa publish (gồm cả 4 bộ thẻ gom từ Từ điển, Bài học, Magazine, Life); **mất sạch mọi chỉnh sửa/thêm/xóa thẻ sau khi publish**; mất chiều thẻ đã chỉnh. | Chỉ tải lại được thủ công từng bộ đã publish trước đó (bản snapshot cũ lúc publish) hoặc bộ đã tạo trên Web/Generator. |
| **Realm** | **`RCard` ↔ `CardEntity`** (`Storage/Models/RCard.swift`, `Entities/CardEntity.swift`) | `id` (PK: UUID, hoặc `deck_card.id`, hoặc `dict:...`, `lesson:...`, `magazine:...`, `life:...`), `frontText`, `frontExtraText` (reading), `backText`, `backExtraText` (**ghi chú mặt sau `note`**), `imageUrl`, `videoUrl`. **KHÔNG có `ownerKey`!** | **Mất vĩnh viễn** toàn bộ thẻ thuộc deck chưa publish, các thẻ mới thêm vào deck đã publish, và **100% ghi chú cá nhân mặt sau (`backExtraText`)** vì server hiện chưa có cột lưu ghi chú thẻ. | Mặt trước, mặt sau, cách đọc (`reading`) và ảnh của các thẻ thuộc bộ đã nằm trên server. |
| **Realm** | **`RReviewAttempt` ↔ `ReviewAttempt`** (`Storage/Models/RReviewAttempt.swift`, `Entities/StudySession.swift`, `Interactors/ReviewHistoryStore.swift`) | `recordId` (`ownerKey\|attemptId`, PK), `attemptId` (`<runUUID>/<pos>`), `ownerKey` (UUID tài khoản hoặc `""`), `cardId`, `contentVersion` (SHA-256 `front\u{1F}reading\u{1F}back`), `result` (`correct`, `incorrect`, `remembered`, `needsReview`, `typedCorrect`, `typedIncorrect`), `hints` (`reading`, `audio`), `answeredAt`. | **MẤT VĨNH VIỄN 100%** lịch sử trả lời của cả 3 kỹ năng (`recognition` trắc nghiệm, `selfRecall` lật thẻ, `typedRecall` gõ kana) và biểu đồ ngày học trong tuần trên Today (`TodayInteractor.studiedDaysInCurrentWeek`). | **Không tái tạo được** (kể cả khi `ReviewSync` hoạt động thì nó chỉ đẩy một chiều `selfRecall` sang SM-2 của server, không lưu và không kéo ngược về `RReviewAttempt`). |
| **Realm** (Dẫn xuất) | **`RReviewState` ↔ `ReviewState`** (`Storage/Models/RReviewAttempt.swift`, `Entities/ReviewScheduler.swift`) | `recordId` (`ownerKey\|cardId\|skill`, PK), `ownerKey`, `cardId`, `skill`, `contentVersion`, `algorithm` (`"fsrs6-default"`), `stability`, `difficulty`, `due`, `lastReview`, `reviews`, `lapses`. | **Mất toàn bộ lịch ôn FSRS-6 trên Today** (`stability`, `difficulty`, ngày `due`, số lần quên `lapses`). Mọi thẻ quay về trạng thái chưa từng học trên Today. | **Không tái tạo được từ server hiện tại.** *(Lưu ý quan trọng cho thiết kế: `RReviewState` là hàm tất định 100% của `RReviewAttempt` qua `RealmReviewHistoryStore.rebuildSchedules(ownerKey:)` — chỉ cần đồng bộ `RReviewAttempt` là tái tạo chính xác tuyệt đối `RReviewState`!)* |
| **Realm** | **`RCardExample`** (`Storage/Models/RCardExample.swift`, `Interactors/CardExampleStore.swift`) | `id` (PK), `cardId`, `ownerKey`, `kind` (`custom`, `edited`, `hidden`), `serverExampleId`, `japanese`, `reading`, `translation`, `createdAt`, `updatedAt`. | **Mất vĩnh viễn 100%** câu ví dụ người học tự viết thêm, sửa lời dịch hoặc ẩn đi trên từng thẻ. | Chỉ còn các câu ví dụ gốc của từ điển công khai trên server. |
| **Realm** | **`RLessonProgress` ↔ `LessonProgress`** (`Storage/Models/RLessonProgress.swift`, `Interactors/LessonProgressStore.swift`) | `recordId` (`ownerKey\|slug`, PK), `ownerKey`, `slug`, `lessonId`, `levelCode`, `sortOrder`, `contentVersion`, `activityTotal`, `answers` (`activityId\|optionKey`), `startedAt`, `completedAt`, `serverConfirmedAt`. | Mất tiến độ câu trả lời đang làm dở (`answers`), mất các bài làm xong lúc offline (`serverConfirmedAt == nil`), và **trên app hiện tại mất luôn hiển thị bài đã hoàn thành + gợi ý bài kế tiếp trên Today** (do `BJTLessonAPI` không gửi token và không đọc lại tiến độ từ server). | Dữ liệu `(user_id, lesson_id, completed_at)` của các bài đã xác nhận **đã nằm sẵn trong bảng `curriculum.bjt_lesson_progress`** trên server — chỉ thiếu luồng đọc về app! |
| **RAM** (Thuần tính toán) | **`StudySession`** (`Entities/StudySession.swift`) | `cards`, `order`, `position`, `isFlipped`, `mode`, `options`, `attempts`… | Chỉ mất vị trí thẻ đang xem dở của phiên hiện tại; các câu đã trả lời trong phiên vốn đã được ghi ngay tức khắc vào `RReviewAttempt` (`CardStudyPresenter.persistCurrentAttempt`). | Không cần tái tạo (trạng thái tạm thời của màn hình). |
| **RAM** (Thuần tính toán) | **`OftenMissedQueue`** (`Entities/OftenMissedQueue.swift`) | `OftenMissedQueue.build(decks:schedules:)` lọc thẻ có tổng `RReviewState.lapses >= 2` khớp `contentVersion` hiện tại (tối đa 50 thẻ). | Mất danh sách *"Hay nhầm"* do mất `RDesk`/`RCard` và `RReviewState`. | Tự động tái tạo 100% ngay khi khôi phục được `RDesk`/`RCard` và `RReviewAttempt` (`RReviewState`). |
| **Application Support** | **`CardImageStore`** (`Services/CardImageStore.swift`, `CardImages/<uuid>.jpg` + `.attribution.json`) | File JPEG ≤ 1600px và metadata nguồn ảnh (`ImageAttribution`, `assetId`). | **Mất vĩnh viễn** ảnh chụp/chọn từ máy của các bộ chưa publish hoặc ảnh mới thêm sau khi publish. | Tải lại được ảnh `primaryImage` của các bộ đã lưu trên server (qua `/api/media/{id}/stream`, `/private-preview` hoặc Unsplash URL). |
| **Application Support** | **`FileReviewSyncLedger`**, **`LessonCache`**, **`FileDailyRadarCache`**, **`LocalMetricsCollector`** | `ReviewSync/<sha256>.json`, `Lessons/<slug>.json`, `DailyRadar/cards.json`, `Metrics/summary.json`. | Mất cache offline bài học / radar và thống kê MetricKit cục bộ. | Bài học và Daily Radar tải lại từ API công khai; sổ cái sync không ảnh hưởng nếu server dedupe theo `clientMutationId`. |
| **UserDefaults** | **`DeckDraftStore`** (`Services/DeckDraftStore.swift`, `Entities/DeckDraft.swift`) | `com.flashcardapp.cards.draft.<deckId\|new>` (JSON `DeckDraft`). | Mất bản nháp đang gõ dở chưa bấm Lưu. | Không (bản nháp chống crash cục bộ). |
| **UserDefaults** | **`DeckAccountLinks`** (`Interactors/DeckPublishInteractor.swift`) | `com.flashcardapp.cards.accountLinks.<accountId>` (`[deviceDeckId: accountDeckId]`). | Mất bảng ánh xạ ID bộ thẻ máy cũ ↔ tài khoản. | Không cần trên máy mới nếu bộ thẻ đã có định danh đồng bộ thống nhất. |
| **UserDefaults** | **`UserDefaultsDictionaryHistoryStore`** (`Services/DictionaryHistoryStore.swift`) | `recentQueries` (≤ 20), `recentItems` (≤ 30). | Mất lịch sử gõ tìm kiếm gần đây. | Danh sách từ Đã lưu (Bookmark) giữ nguyên trên server (`/api/bookmarks/...`). |
| **UserDefaults** | **Cài đặt & Tuỳ chọn học** (`UserPreferences.swift`, `StudyPreferences.swift`, `TodayPreferences.swift`, `LifeLessonPreferences.swift`, `TodayQuest.swift`, `DictionaryPreferences.swift`, `CardPresenter.sortKey`) | Giao diện sáng/tối, ngôn ngữ, thông báo nhắc học, âm thanh/rung, chế độ học (`flip`/`quiz`/`type`), `cardStyleSlug`, `today.deck.<ownerKey>`, `today.budget.<ownerKey>`, thành phố Life, hoàn thành quest Radar trong ngày. | Quay về mặc định trên máy mới (phải chọn lại bộ thẻ Today, thời lượng học, kiểu thẻ, giờ nhắc học). | Server thực tế đã có cột `flashcard_style_slug` và `daily_study_minutes` trong `profile.user_profile` nhưng iOS chưa đọc/ghi. |
| **Keychain** | **`KeychainAuthTokenManager`** (`Services/AuthTokenManager.swift`) | `com.flashcardapp.session` (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`). | Phải đăng nhập lại trên máy mới (thiết kế bảo mật chuẩn `ThisDeviceOnly`). | Đăng nhập lại cấp session token mới từ `/api/auth/{login,google,apple}`. |

---

### A.3. Xác minh Chi tiết `DeckAccountLinks` và Hành vi Sau khi Publish

Kiểm chứng trực tiếp tại `FlashcardApp/Interactors/DeckPublishInteractor.swift` (dòng 18–39, 121–148), `FlashcardApp/Modules/Card/CardPresenter.swift` (dòng 353, 531–544), `FlashcardApp/Modules/Card/Views/CardViewController.swift` (dòng 383–391) và `FlashcardApp/Interactors/CardLibraryServerInteractor.swift` (dòng 118–139):

1. **Nơi lưu trữ & Vòng đời:**
   - `DeckAccountLinks` lưu dictionary `[String: String]` (`[deviceDeckId: accountDeckId]`) vào `UserDefaults.standard` dưới khóa `"com.flashcardapp.cards.accountLinks.<accountId>"`.
   - **Có sống qua các phiên chạy app** và sống qua cả thao tác đăng xuất rồi đăng nhập lại cùng tài khoản trên cùng thiết bị (vì `AuthSession.clear()` chỉ xóa Keychain, không xóa `UserDefaults`). Tuy nhiên sẽ mất khi gỡ cài đặt app hoặc chuyển sang thiết bị mới.
2. **Vai trò thực tế của `DeckAccountLinks`:**
   - Đúng như comment tại dòng 17 (`"Not a sync state, only a guard against saving twice"`):
     - Chặn người dùng bấm *"Lưu vào tài khoản"* lần thứ 2 (`DeckPublishInteractor.swift:123` trả `DeckPublishError.alreadySaved`), đồng thời đổi nút trong menu ngữ cảnh của `CardViewController` (`dòng 383–386`) thành *"Open on account"* (`openAccountDeck(id: accountDeckId)`).
     - Giúp `CardLibraryServerInteractor.hasDeviceCopy(deckId:)` (`dòng 121`) nhận biết bộ thẻ tài khoản này xuất phát từ bộ thẻ cục bộ `deviceDeckId`, từ đó ẩn khỏi khu vực *"Trên tài khoản"* trong tab *"Của tôi"* (`CardPresenter.swift:353`) và chặn tải trùng về máy (`saveToDevice`, `dòng 126`).
3. **Sau khi publish, sửa / xóa / thêm thẻ ở local CÓ ĐƯỢC ĐẨY TIẾP KHÔNG? → KHÔNG (0%).**
   - **Sửa / thêm / xóa thẻ:** `CreateDeskInteractor.save(_:)` (`CreateDeskInteractor.swift:70–88`) chỉ gọi `DeskManagement.update(entity)` ghi vào Realm cục bộ. Toàn bộ codebase iOS **không có bất kỳ hàm nào gọi `PATCH /api/flashcards/decks/{deckId}`**.
   - **Xóa bộ thẻ:** `DeskInteractor.deleteDesk(withId:)` (`DeskInteractor.swift:42–54`) chỉ xóa `RDesk`/`RCard` trong Realm cục bộ, không gọi `archiveDeck` lên server (và thậm chí để lại entry mồ côi trong `DeckAccountLinks`, khiến ngay sau khi xóa bản cục bộ thì `hasDeviceCopy` mới trả về `false` để bộ thẻ cũ trên tài khoản hiện lại ở mục *"Trên tài khoản"*).
   - **Đứt gãy liên kết với `ReviewSync`:** Khi publish, `POST /api/flashcards/decks` trả về `BJTGeneratedDeckDTO` chỉ gồm `{id, titleVi, cardCount}`, không trả danh sách ID thẻ của server; bộ thẻ trên máy vẫn giữ nguyên `deviceDeckId` và `deviceCardId` tự sinh. Khi người học bấm *"Open on account"* mở `RemoteDeckPresenter(deckId: accountDeckId)`, hàm `offerDeviceRatings()` gọi `reviewSync.pendingCount(deckId: accountDeckId)` → bên trong `ReviewSyncInteractor` (`ReviewSync.swift:96`) gọi `DeskManagement.shared.desk(withId: accountDeckId)` trả về **`nil`**! Hệ quả: **mọi lượt học trên bộ thẻ do chính người dùng tạo ở máy rồi publish không bao giờ được `ReviewSync` nhận diện.**

---

### A.4. Xác minh `ReviewSync` Hiện Có Chạy Thật Không

Kiểm chứng trực tiếp tại `FlashcardApp/Networks/BJTClient/BJTReviewSyncAPI.swift`, `FlashcardApp/Interactors/ReviewSync.swift` và `FlashcardApp/Modules/RemoteDeck/RemoteDeckPresenter.swift` (dòng 314–346):

1. **Ai gọi `syncReviews` và khi nào?**
   - Chỉ có duy nhất `ReviewSyncInteractor.send(deckId:)` gọi `api.syncReviews(batch)` (`ReviewSync.swift:138`).
   - `ReviewSyncInteractor.send(deckId:)` chỉ được gọi duy nhất bởi `RemoteDeckPresenter.sendDeviceRatings()` (`RemoteDeckPresenter.swift:326`), gắn với nút bấm tay trong `RemoteDeckViewController.swift:163`.
   - **Không có bất kỳ trigger tự động nào** khi kết thúc phiên học `CardStudy`, khi mở app, hay ở màn Today / Tab Thẻ.
2. **Điều kiện để nút gửi hiện ra trên UI:**
   - Bộ thẻ phải được nhập từ server về máy (`RDesk.id == serverDeckId` và `RCard.id == serverDeckCardId`).
   - Người học phải học bộ đó ở chế độ lật thẻ `.flip` và bấm tự đánh giá `.remembered` / `.needsReview` trong vòng 30 ngày (`ReviewSyncPlanner.rating(for:)` tại `ReviewSync.swift:10–16` loại bỏ hoàn toàn `.correct`/`.incorrect` của Quiz và `.typedCorrect`/`.typedIncorrect` của Gõ cách đọc).
   - Khi người học mở màn chi tiết `RemoteDeck` của bộ thẻ đó, `offerDeviceRatings()` gọi `reviewSync.isSupported()` → gọi `GET /api/flashcards/reviews/sync-capabilities`.
3. **Xử lý lỗi / 404 / 405 và trạng thái chạy thật:**
   - Trong `ReviewSyncInteractor.isSupported()` (`ReviewSync.swift:117–126`):
     - Nếu server trả `404` (`LearnerAPIError.notFound`), hàm `catch` bắt lại và trả `.just(false)` (nhưng biến `self.capabilities` vẫn là `nil`, nên lần mở sau lại gọi mạng tiếp).
     - **Thực tế trên production hiện nay (xem Phần B.3):** server trả **`HTTP 405`**, được `BJTLearnerAPI.statusError` (`BJTLearnerAPI.swift:227`) ánh xạ thành `LearnerAPIError.server(405)` → lọt qua `catch` thành `.error(.server(405))` → bị `RemoteDeckPresenter.offerDeviceRatings()` nuốt trong `onFailure: { _ in }` (`RemoteDeckPresenter.swift:323`).
   - `state.deviceRatingsToSend` giữ nguyên bằng `0` → nút gửi bị ẩn hoàn toàn.
   - **Kết luận xác minh:** Trên môi trường production hiện tại, **`ReviewSync` hoàn toàn không chạy (0 lượt gọi `/api/flashcards/reviews/batch`)**. Cơ chế chặn bằng `sync-capabilities` đã phát huy đúng vai trò cầu chì an toàn, vì `/api/flashcards/reviews/batch` đang chạy trên production chưa có idempotency và khác hợp đồng JSON.

---

## Phần B — Kiểm kê Hiện trạng Backend Go (CHỈ ĐỌC)

### B.1. Vị trí Repo Backend trên Máy

- **Đã tìm thấy repo chính:** `/Users/thanhnguyen/Documents/Projects/nihongo-bjt`
  - Mã nguồn Go API: `/Users/thanhnguyen/Documents/Projects/nihongo-bjt/apps/api-go` (module `github.com/kiokoto/nihongo-bjt/api-go`).
  - Định nghĩa router & handlers flashcard:
    - `/Users/thanhnguyen/Documents/Projects/nihongo-bjt/apps/api-go/internal/httpserver/server.go`
    - `/Users/thanhnguyen/Documents/Projects/nihongo-bjt/apps/api-go/internal/httpserver/handler_flashcard_deck.go`
    - `/Users/thanhnguyen/Documents/Projects/nihongo-bjt/apps/api-go/internal/httpserver/handler_flashcard_review.go`
    - `/Users/thanhnguyen/Documents/Projects/nihongo-bjt/apps/api-go/internal/flashcarddeck/store.go`
    - `/Users/thanhnguyen/Documents/Projects/nihongo-bjt/apps/api-go/internal/flashcardreview/store.go`
  - Schema cơ sở dữ liệu PostgreSQL: `/Users/thanhnguyen/Documents/Projects/nihongo-bjt/packages/database/prisma/schema.prisma`.
- **Trạng thái worktree cũ:** Đường dẫn worktree `/Users/thanhnguyen/Documents/Projects/nihongo-bjt-ios-k` (được ghi chú từ phiên 2026-11-11 trong `docs/plans/kiokoto-ios-orca-status.md:5`) **không còn tồn tại trên đĩa** (đã xác minh qua `git worktree list` và danh mục `/Users/thanhnguyen/Documents/Projects`).

---

### B.2. Danh mục Endpoint Liên quan & Trạng thái Branch `ios/kiokoto-k10-k18`

#### 1. Trạng thái Git & Branch `ios/kiokoto-k10-k18`

- **`main` & `origin/main`:** Đang ở commit `66be7982` (`Merge pull request #20 from Thanh-D-Nguyen/fix/web-451-polish-leftovers`).
- **Branch `ios/kiokoto-k10-k18`:** **Vẫn còn tồn tại cục bộ** trong `/Users/thanhnguyen/Documents/Projects/nihongo-bjt` tại commit `e9bb0c20` (chưa push lên `origin`, **chưa merge vào `main`**).
- **Phát hiện kiểm toán quan trọng về `IOSK-18`:**
  - Kiểm tra `git show --stat e9bb0c20` và `.git/logs/refs/heads/ios/kiokoto-k10-k18` cho thấy nhánh `ios/kiokoto-k10-k18` **chỉ có duy nhất 1 commit lệch so với gốc là `e9bb0c20`** thuộc task **`IOSK-10`** (*"fix(gamification): learner-local day for streaks and study plan, idempotent study progress"*).
  - Tìm kiếm toàn bộ lịch sử Git trên mọi branch/tag/stash (`git log --all -S "sync-capabilities"`) trả về **rỗng**; file `tasks/IOSK-18.json` không tồn tại.
  - **Kết luận:** Mã nguồn backend của task `IOSK-18` (`GET /api/flashcards/reviews/sync-capabilities` và bản nâng cấp idempotent cho `POST /api/flashcards/reviews/batch`) mới chỉ được viết trên cây làm việc của worktree tạm `nihongo-bjt-ios-k` hôm 2026-11-11 nhưng **chưa được `git commit` trước khi worktree đó bị dọn**. Do đó khi triển khai đồng bộ, cần viết lại phần handler/migration này trực tiếp vào repo backend dựa trên đặc tả đã kiểm chứng trong `BJTReviewSyncAPI.swift` và `ReviewSyncTests.swift`.

#### 2. Bảng kiểm kê các Endpoint liên quan trên Backend (`main`)

| Nhóm | Method & Path | Handler / Store (`apps/api-go/internal/...`) | Đã merge `main`? | Đặc điểm kỹ thuật & Giới hạn đối với Đồng bộ 2 chiều |
| --- | --- | --- | --- | --- |
| **Deck** | `GET /api/flashcards/decks` | `listDecksHandler` → `flashcarddeck.Store.ListDecks` (`store.go:256`) | **Đã merge** | Trả chung cả deck của user lẫn mọi deck `public` của người khác (`LIMIT ≤ 200`, mặc định 80). Lọc cứng `status != 'archived'` nên client **không biết deck nào đã bị xóa trên máy khác**. Không có tham số `scope=mine`, `updatedSince` hay `cursor`. |
| **Deck** | `GET /api/flashcards/decks/{deckId}` | `getDeckHandler` → `Store.GetDeck` (`store.go:293`) | **Đã merge** | Trả `DeckDetail` kèm mảng `cards[]` (`id` = `deck_card.id`, `position`, `card` = `flashcard_variant` + `primaryImage`). Đã hỗ trợ đầy đủ đọc ảnh từ `learning.card_media_link` (`/stream` và `/private-preview`). |
| **Deck** | `POST /api/flashcards/decks` | `createDeckHandler` → `Store.CreateDeck` (`store.go:410`) | **Đã merge** | Tạo `learning.deck`, `flashcard_variant` (`source_type='custom'`), `deck_card`, `user_flashcard` (`state='new'`), `card_media_link`. **Không idempotent** (không nhận UUID từ client / `Idempotency-Key`), chỉ trả `Deck` summary không kèm mảng ID thẻ vừa tạo. Chưa lưu `direction` của bộ thẻ hay `note` mặt sau của thẻ. |
| **Deck** | `PATCH /api/flashcards/decks/{deckId}` | `updateDeckHandler` → `Store.UpdateDeck` (`store.go:604`) | **Đã merge** *(iOS chưa dùng)* | Kiểm tra `owner_user_id` (`FOR UPDATE`), hỗ trợ sửa metadata + mảng `cards` (với `cardId` là **`flashcard_variant.id`**), giữ tiến độ `user_flashcard` khi fork thẻ, gắn/xóa ảnh `primaryImageAssetId`. **NHƯNG có bẫy nghiêm trọng tại `store.go:708`:** chạy `DELETE FROM learning.deck_card WHERE deck_id=$1` rồi `INSERT` lại khiến **mọi `deck_card.id` bị đổi UUID mới** sau mỗi lần sửa! Đồng thời là ghi đè nguyên mảng (full-array LWW), không có `If-Match`/`baseUpdatedAt`. |
| **Deck** | `DELETE /api/flashcards/decks/{deckId}` & `POST .../archive` | `archiveDeckHandler` → `Store.ArchiveDeck` (`store.go:751`) | **Đã merge** | Soft-delete deck (`status = 'archived'`, `updated_at = NOW()`), xóa các dòng `learning.deck_card`, archive các `flashcard_variant` custom mồ côi. Idempotent mức trạng thái (gọi lần 2 trả 403 `ErrNotOwner` vì `status != 'archived'` không còn khớp!). |
| **Deck** | `POST/DELETE .../share`, `GET /api/public/decks/{token}`, `POST .../clone/{token}` | `shareDeckHandler`, `unshareDeckHandler`, `getPublicDeckHandler`, `cloneDeckHandler` | **Đã merge** | Chia sẻ bằng `share_token` 256-bit; `CloneDeck` chép `deck_card` sang deck mới (`source_deck_id`). |
| **Deck** | `POST .../generate`, `.../generate/preview`, `POST /api/flashcards/cards/{suggest,from-content}` | `generateDeckHandler`, `suggestCardsHandler`, `createCardFromContentHandler` | **Đã merge** | Sinh thẻ từ `content.{lexeme,kanji,grammar_point}` hoặc `daily.magazine_vocab_item`. |
| **Review** | `GET /api/flashcards/reviews/due` | `getDueFlashcardsHandler` → `flashcardreview.Store.GetDueFlashcards` (`store.go:91`) | **Đã merge** | Trả tối đa 200 thẻ đến hạn (`uf.due_at <= NOW()`) theo thuật toán **SM-2** trên `learning.user_flashcard`. |
| **Review** | `POST /api/flashcards/reviews/{userFlashcardId}` | `submitReviewHandler` → `Store.SubmitReview` (`store.go:148`) | **Đã merge** | Chấm 1 thẻ theo SM-2 (`again\|hard\|good\|easy`), ghi `learning.review_event`. **Không idempotent.** |
| **Review** | `POST /api/flashcards/reviews/batch` | `batchReviewHandler` (`handler_flashcard_review.go:115`) | **Đã merge (bản cũ)** | **Không tương thích với iOS `BJTReviewSyncAPI`:** (1) Nhận `userFlashcardId` thay vì `deckCardId`; (2) **Không kiểm tra trùng `clientMutationId`** (`learning.review_event` chưa có cột `client_mutation_id`, gửi lại là cộng dồn lịch SM-2 lần nữa!); (3) Trả mảng trần `[...]` thay vì object `{"results": [...]}`. |
| **Review** | `GET /api/flashcards/reviews/sync-capabilities` | *(Không tồn tại)* | **CHƯA CÓ** *(mất cùng worktree tạm)* | Chưa có trên cả `main` lẫn `ios/kiokoto-k10-k18`. |
| **Media** | `POST /api/media/{presign-upload,complete-upload,search-images,image-selections}`, `PUT /api/media/upload/{id}`, `GET /api/media/{id}/{stream,private-preview}` | `handler_media.go`, `handler_image_selection.go`, `handler_image_private_asset.go` | **Đã merge** | Luồng upload ảnh thẻ 3 bước và đọc ảnh có kiểm soát quyền sở hữu đã hoạt động đầy đủ trên `main`. |
| **Lesson** | `GET /api/levels/{code}/lessons`, `GET /api/levels/lessons/{slug}`, `PUT /api/levels/lessons/{slug}/progress` | `levelLessonsHandler` (`handler_levels.go:140`), `getLessonDetailHandler` & `updateLessonProgressHandler` (`handler_lesson_detail.go:53,167`) | **Đã merge** | Hai route `GET` đã bọc `OptionalLearnerGuard`: nếu gửi kèm Bearer token sẽ trả đúng `isCompleted: true/false` từ bảng `curriculum.bjt_lesson_progress`. Route `PUT` idempotent (`ON CONFLICT DO NOTHING`). |
| **Streak** | `GET /api/gamification/streaks`, `POST /api/gamification/streaks/record` | `handler_gamification.go` | Bản cơ bản trên `main`; bản fix múi giờ `IOSK-10` nằm ở `ios/kiokoto-k10-k18` (`e9bb0c20`) | Cần merge `e9bb0c20` vào `main` để ngày học tính đúng theo `timeZone` IANA của thiết bị. |
| **Auth** | `POST /api/auth/delete` | `deleteAccountHandler` (`handler_lifecycle.go:651,751`) | **Đã merge** | Chạy `DELETE FROM profile.user_profile WHERE id = $1`. **Phát hiện rủi ro dữ liệu mồ côi trong `schema.prisma`:** các bảng `learning.deck`, `learning.user_flashcard`, `learning.bookmark`, `media.asset`, `profile.privacy_request` chưa khai báo khóa ngoại `ON DELETE CASCADE` tới `profile.user_profile`, nên xóa tài khoản chưa tự động dọn sạch dữ liệu flashcard trên DB! |

---

### B.3. Kiểm chứng Thực tế trên Production (`sync-capabilities`)

Thực hiện truy vấn `GET` ẩn danh (không đăng nhập, không ghi dữ liệu) tới production lúc `2026-12-02 00:53:46 GMT`:

```http
GET https://kiokoto.com/api/flashcards/reviews/sync-capabilities
→ HTTP/2 405
allow: POST
via: 1.1 Caddy
content-length: 0
```

- **Giải thích nguyên nhân trả `405` (thay vì `404` hay `401`):**
  Trong `apps/api-go/internal/httpserver/server.go` (dòng 1662–1673), nhóm `GET` chỉ đăng ký `/due`, `/comeback-summary` và `/{userFlashcardId}/distractors`, trong khi nhóm `POST` đăng ký `/api/flashcards/reviews/{userFlashcardId}`. Khi gọi `GET /api/flashcards/reviews/sync-capabilities`, bộ định tuyến `chi` khớp `"sync-capabilities"` vào tham số `{userFlashcardId}` của route `POST` và lập tức trả về **`405 Method Not Allowed` (`Allow: POST`)** trước khi chạy `learnerGuard`.
- **Hệ quả đối với thiết kế:**
  1. Xác nhận 100% backend production hiện **chưa có** endpoint đồng bộ của `IOSK-18`.
  2. Phía iOS, `ReviewSyncInteractor.isSupported()` (`FlashcardApp/Interactors/ReviewSync.swift:123`) cần coi cả `404` lẫn `405` là *"server chưa hỗ trợ"* (`.just(false)` và nhớ kết quả trong phiên) thay vì phát lỗi `.server(405)`.
  3. Phía Go router, khi thêm các route tĩnh dưới `/api/flashcards/reviews/...` (như `/sync-capabilities` hay `/attempts`), phải đặt rõ ràng và có test `route_contract_test.go` đảm bảo không bị `/{userFlashcardId}` che khuất.

---

## Phần C — Thiết kế Đồng bộ Toàn diện

### Nguyên tắc Kiến trúc Cốt lõi

1. **Offline-First, Local Realm vẫn là Nguồn Đọc Tức thời cho UI:**
   - Mọi màn hình học (`Today`, `CardStudy`, `CreateDesk`, `OftenMissed`, `DictionaryDeckWriter`, `Magazine`, `LifeLesson`) tiếp tục đọc/ghi trực tiếp vào Realm trên Main Thread với độ trễ < 5 ms. Không bao giờ bắt người học chờ mạng mới được lật thẻ hay lưu từ.
2. **Event-Sourced FSRS-6 cho Tiến độ Học + Cầu nối SM-2 cho Web:**
   - Đồng bộ bảng sự kiện bất biến `RReviewAttempt` hai chiều (Append-only Set Union). Trạng thái `RReviewState` (FSRS-6 cho cả 3 kỹ năng `recognition`, `selfRecall`, `typedRecall`) và hàng đợi `OftenMissedQueue` **không truyền qua mạng** mà được tính lại tất định 100% trên máy bằng `RealmReviewHistoryStore.rebuildSchedules(ownerKey:)` sẵn có.
   - Đồng thời khi server nhận các attempt thuộc kỹ năng `selfRecall` (`remembered` / `needsReview`), server cập nhật luôn bảng `learning.user_flashcard` (SM-2) trong cùng transaction để Web `/flashcards` và mục Ôn tập server giữ lịch tương thích.
3. **Định danh Ổn định Xuyên Thiết bị (Client-Assigned UUID + `clientKey` cho Deck hệ thống):**
   - Khắc phục triệt để lỗi đổi ID sau publish và lỗi `UpdateDeck` xóa `deck_card.id`. Các bộ thẻ hệ thống có khóa chữ cố định (`"dictionary-saved"`, `"lesson-words"`, `"magazine"`, `"life-learning"`) và các thẻ lưu từ nội dung (`"dict:..."`, `"lesson:..."`, `"magazine:..."`, `"life:..."`) giữ nguyên khóa cục bộ khi khôi phục sang máy mới nhờ cột `client_deck_key` / `client_card_key`.
4. **Cô lập Tuyệt đối theo `ownerKey`:**
   - Mở rộng `ownerKey` sang `RDesk` (và gián tiếp `RCard`), đồng nhất với `RReviewAttempt`, `RReviewState`, `RCardExample`, `RLessonProgress`. Không bao giờ để lộ hoặc đẩy nhầm bộ thẻ của tài khoản A sang tài khoản B.

---

### C.1. Bảng Phạm vi Đồng bộ, Khóa Định danh & Chiến lược Xung đột

| # | Dữ liệu / Entity | Đồng bộ? | Hướng | Khóa định danh Client | Khóa định danh Server | Chiến lược Xung đột (Phương án chính đề xuất) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | **Bộ thẻ cá nhân (`RDesk`)** *(tự tạo, bulk import, 4 bộ hệ thống Từ điển/Bài học/Magazine/Life, bộ lưu từ server)* | **CÓ (P1)** | **2 chiều** (Up / Down) | `(ownerKey, id)` trong Realm + `serverDeckId: UUID` + `clientDeckKey` (cho `"dictionary-saved"`, `"lesson-words"`, `"magazine"`, `"life-learning"`) | `learning.deck.id` (UUID) + `UNIQUE (owner_user_id, client_deck_key)` | **Field-level LWW theo `updatedAt` (chuẩn hóa giờ server) + Tombstone (`deletedAt` / `status='archived'`)**: sửa tên/mô tả/chiều thẻ độc lập theo trường; nếu 1 máy xóa deck nhưng máy kia thêm/sửa thẻ có `updatedAt > deck.deletedAt` → **Edit-wins** (khôi phục deck `active` để không mất thẻ mới). |
| 2 | **Thẻ trong bộ (`RCard`)** *(mặt trước, mặt sau, cách đọc, ghi chú mặt sau `note`, thứ tự `position`)* | **CÓ (P1)** | **2 chiều** (Up / Down) | `RCard.id` + `serverDeckCardId: UUID` + `serverCardId: UUID` (`flashcard_variant.id`) + `clientCardKey` (cho `"dict:..."`, `"magazine:..."`…) | `learning.deck_card.id` (UUID cố định, không xóa-tạo-lại) + `UNIQUE (deck_id, client_card_key)` + `learning.flashcard_variant.id` | **Card-level Upsert + Field-level LWW + Tombstone `deck_card.deleted_at`**: 2 máy thêm/sửa các thẻ khác nhau trong cùng 1 bộ → **giữ đủ cả hai**. Nếu sửa cùng 1 thẻ offline → LWW theo `updatedAt` (ở P4 nối bản văn bị đè vào cuối `note` để 0% mất chữ). Sửa mới hơn xóa → thẻ sống lại. |
| 3 | **Lịch sử trả lời FSRS (`RReviewAttempt`)** *(cả 3 kỹ năng: `flip`, `quiz`, `type`)* | **CÓ (P1)** | **2 chiều** (Append-only Up / Cursor Down) | `recordId = ownerKey\|attemptId` (`attemptId = <runUUID>/<pos>`) | `learning.client_review_attempt` với `UNIQUE (user_id, client_mutation_id)` + `server_seq BIGSERIAL` | **Idempotent Set Union (Hợp tập hợp bất biến)**: Không bao giờ sửa hay xóa attempt đã ghi. Mọi lượt học từ mọi thiết bị đều được giữ lại 100%, trùng `client_mutation_id` thì bỏ qua (`duplicate`). |
| 4 | **Trạng thái lịch FSRS (`RReviewState`)** *(`stability`, `difficulty`, `due`, `lapses`)* | **Gián tiếp (P1)** *(Không gửi qua mạng)* | **Tái tạo cục bộ 100%** | `recordId = ownerKey\|cardId\|skill` | *(Dẫn xuất; riêng SM-2 cho Web được cầu nối vào `learning.user_flashcard`)* | **Deterministic Replay**: Mỗi khi nhận batch `RReviewAttempt` mới từ server, gọi `RealmReviewHistoryStore.rebuildSchedules(ownerKey:)` phát lại theo thứ tự `(answeredAt, attemptId)` bằng `ReviewScheduler` (FSRS-6). Hai thiết bị luôn hội tụ về cùng một con số chính xác tuyệt đối, không bao giờ hỏng công thức toán FSRS. |
| 5 | **Hàng đợi Hay nhầm (`OftenMissedQueue`)** | **Gián tiếp (P1)** | **Tái tạo cục bộ 100%** | Tính thuần từ `RDesk` + `RReviewState` (`lapses >= 2`) | *(Không lưu bảng riêng)* | Tự động hội tụ 100% theo `RDesk`/`RCard` và `RReviewState`. |
| 6 | **Ảnh minh họa thẻ (`CardImageStore`)** *(`CardImages/<uuid>.jpg` + `.attribution.json`)* | **CÓ (P2)** | **2 chiều** (Up presign / Down lazy) | `local-image:<uuid>.jpg` + `checksumSha256` + `assetId` | `media.asset.id` + `learning.card_media_link` (`role='primary_image'`) | File ảnh là **immutable blob** (đổi ảnh = tạo `assetId` mới, dedupe theo `(owner_user_id, checksum_sha256)`). Thẻ trỏ tới `assetId` nào tuân theo LWW của trường `primaryImageAssetId` trên `RCard`. |
| 7 | **Tiến độ bài học BJT (`RLessonProgress`)** | **CÓ (P3)** | **2 chiều** (Up `PUT` qua Outbox / Down bulk `GET`) | `recordId = ownerKey\|slug` | `curriculum.bjt_lesson_progress` `(user_id, lesson_id)` | **Monotonic Completion (`completed = true` thắng)**: một khi bài học đã hoàn thành trên bất kỳ máy nào thì giữ trạng thái hoàn thành với `MIN(completed_at)`. Các câu trả lời nháp đang làm dở (`answers`) giữ cục bộ trên máy đang làm. |
| 8 | **Chuỗi ngày học (`AccountStreak`)** | **CÓ (P3)** | **2 chiều** (Up record / Down read) | `account.streak.recordedDay.<accountId>` | `gamification.user_streak` | Server là nguồn sự thật theo ngày lịch IANA của người học (merge commit `e9bb0c20` `IOSK-10` + bổ sung trigger từ `CardStudy`). Idempotent trong ngày. |
| 9 | **Bộ thẻ Công khai của người khác lưu về máy** | **CÓ (P3)** | **Fork 1 lần → 2 chiều trên bản fork** | `RDesk` thuộc `ownerKey` của người học | Tạo bản `private` fork trên `learning.deck` (`source_deck_id = publicDeck.id`) | Biến thành bộ thẻ riêng của người học ngay khi lưu về học, tránh lỗi `403 ErrNotOwner` và bảo toàn tiến độ FSRS sang máy mới. |
| 10 | **Câu ví dụ cá nhân trên thẻ (`RCardExample`)** *(`custom`, `edited`, `hidden`)* | **CÓ (P4)** | **2 chiều** (Up / Down) | `RCardExample.id` (`custom` UUID hoặc `ownerKey\|cardId\|serverId`) | Bảng mới `learning.user_card_example` | LWW theo `updatedAt` trên từng `(user_id, deck_card_id, example_key)` + Tombstone `deleted_at` khi xóa câu custom hoặc khôi phục câu gốc. |
| 11 | **Tuỳ chọn học tập gắn người học** *(`cardStyleSlug`, `today.budget`, `today.selectedDeck`)* | **CÓ (P4)** | **2 chiều** | `StudyPreferences`, `TodayPreferences` | `profile.user_profile` (`flashcard_style_slug`, `daily_study_minutes`, `selected_deck_id`) | LWW theo `updated_at` của hồ sơ học tập. |
| 12 | **Bookmark từ điển (`BJTBookmarkAPI`)** | **Đã có sẵn** | Trực tiếp trên Server | RAM (`DictionarySaved`) | `learner.bookmark` | Giữ nguyên hiện trạng (đăng nhập máy mới thấy ngay). |
| 13 | **Phiên học đang mở (`StudySession`), Bản nháp (`DeckDraft`), Lịch sử gõ tìm kiếm (`DictionaryHistoryStore`), Cài đặt phần cứng/OS (`notification`, `sound`, `analytics`)** | **KHÔNG** | Chỉ cục bộ | RAM / `UserDefaults` | *(Không)* | Gắn chặt với phiên tương tác tức thời hoặc quyền hệ điều hành của từng thiết bị vật lý; đồng bộ không mang lại giá trị và gây phiền (ví dụ bật thông báo trên iPhone không nên tự bật trên iPad). |

#### Lý do chọn Phương án Xung đột trên (So với Deck-level Replace hay CRDT)
- **Vì sao bác bỏ Deck-level LWW (ghi đè cả mảng `cards[]` như `PATCH` hiện tại):** Nếu người học thêm từ mới vào bộ *"Đã lưu từ từ điển"* trên iPad lúc offline rồi thêm một từ khác trên iPhone, Deck-level LWW sẽ làm mất hẳn từ của thiết bị gửi trước. Card-level Upsert + Tombstone bảo toàn cả hai từ.
- **Vì sao bác bỏ CRDT văn bản (Yjs/Automerge):** Thẻ flashcard là các chuỗi ngắn (từ vựng + nghĩa 1–2 dòng) của một cá nhân, không phải tài liệu cộng tác nhiều người gõ cùng lúc. CRDT làm phình kích thước Realm và phức tạp hóa backend Go không cần thiết.
- **Vì sao bác bỏ đồng bộ trực tiếp `RReviewState`:** Hai máy cùng học 1 thẻ offline sẽ tính ra 2 cặp `(stability, difficulty)` khác nhau không thể cộng tuyến tính. Đồng bộ `RReviewAttempt` + replay FSRS-6 giải quyết bài toán này một cách toán học chính xác 100% với code `ReviewScheduler` đã được kiểm chứng bằng vector chuẩn (`FSRSReferenceVectors.swift`).

---

### C.2. Thiết kế Hợp đồng API & Cơ sở Dữ liệu Backend

Thiết kế tận dụng tối đa các endpoint sẵn có (`/api/media/*`, `/api/auth/*`, `/api/flashcards/decks/{id}/share`, `/api/gamification/streaks/*`, `PUT /api/levels/lessons/{slug}/progress`) và chỉ mở rộng/bổ sung những mảnh ghép còn thiếu với tính **idempotent 100%** và **cursor phân trang đơn điệu**.

#### 1. Thay đổi Schema PostgreSQL (Additive Migrations — Không phá vỡ Web hiện tại)

1. **Sửa bảng `learning.deck` & `learning.deck_card` & `learning.flashcard_variant`:**
   - `learning.deck`: thêm `direction VARCHAR(16) NOT NULL DEFAULT 'jp_to_vn'`, `client_deck_key VARCHAR(128) NULL` với unique index cục bộ `UNIQUE (owner_user_id, client_deck_key) WHERE client_deck_key IS NOT NULL AND status != 'archived'`.
   - `learning.deck_card`:
     - Thêm `client_card_key VARCHAR(255) NULL`, `updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()`, `deleted_at TIMESTAMPTZ NULL`.
     - Đổi ràng buộc `uq_deck_card_position` thành partial unique index `WHERE deleted_at IS NULL` để các dòng tombstone không chặn `position` của thẻ đang hoạt động.
     - **Sửa `flashcarddeck.Store.UpdateDeck` (`store.go:708`):** Tuyệt đối **bỏ lệnh `DELETE FROM learning.deck_card WHERE deck_id = $1`**. Thay bằng cập nhật tại chỗ (`INSERT ... ON CONFLICT (deck_id, card_id) DO UPDATE SET position = EXCLUDED.position, deleted_at = NULL, updated_at = NOW()`) và đặt `deleted_at = NOW(), updated_at = NOW()` cho các thẻ bị loại khỏi bộ, đồng thời tăng `learning.deck.updated_at = NOW()`. Nhờ đó `deck_card.id` bất biến suốt vòng đời thẻ!
   - `learning.flashcard_variant`: thêm `note TEXT NULL` (lưu `backExtraText` của iOS).
   - **Sửa lỗ hổng xóa tài khoản (`deleteAccountHandler`):** Thêm dọn dẹp tường minh trong transaction xóa tài khoản cho `learning.deck`, `learning.user_flashcard`, `learning.client_review_attempt`, `learner.bookmark`, `media.asset` của `user_id`.

2. **Thêm bảng `learning.client_review_attempt` (Nhật ký sự kiện học tập đa thiết bị):**
   - Các cột:
     - `server_seq BIGSERIAL PRIMARY KEY` *(con trỏ tăng đơn điệu tuyệt đối theo thứ tự server ghi nhận — chống mất dữ liệu khi một thiết bị offline nhiều ngày mới đẩy attempt cũ lên)*
     - `user_id UUID NOT NULL REFERENCES profile.user_profile(id) ON DELETE CASCADE`
     - `client_mutation_id VARCHAR(128) NOT NULL` *(chính là `attemptId` `<runUUID>/<pos>`)*
     - `deck_id UUID NOT NULL`, `deck_card_id UUID NOT NULL`
     - `skill VARCHAR(24) NOT NULL` (`recognition` | `selfRecall` | `typedRecall`)
     - `result VARCHAR(24) NOT NULL` (`correct` | `incorrect` | `remembered` | `needsReview` | `typedCorrect` | `typedIncorrect`)
     - `hints TEXT[] NOT NULL DEFAULT '{}'`
     - `content_version VARCHAR(64) NOT NULL`
     - `elapsed_ms INT NULL`
     - `answered_at TIMESTAMPTZ NOT NULL`
     - `created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()`
   - Ràng buộc & Index: `UNIQUE (user_id, client_mutation_id)` và `INDEX (user_id, server_seq ASC)`.

#### 2. Đặc tả các Endpoint Đồng bộ

##### (a) Kiểm tra năng lực đồng bộ (Khôi phục & mở rộng `IOSK-18`)
- **Method & Path:** `GET /api/flashcards/reviews/sync-capabilities` *(Learner session guard; đăng ký tĩnh trước `/{userFlashcardId}`)*
- **Idempotent:** Có (Read-only).
- **Response `200 OK`:**
```json
{
  "syncVersion": 2,
  "idempotentBatch": true,
  "deckCardIdentity": true,
  "attemptLogPull": true,
  "deckDeltaSync": true,
  "maxItems": 100,
  "maxAgeDays": 3650
}
```
*(Ghi chú: nâng `maxAgeDays` từ 30 lên 3650 để người học nâng cấp từ bản app cũ có thể đẩy toàn bộ lịch sử học nhiều tháng trước lên tài khoản trong lần đồng bộ đầu tiên!)*

##### (b) Upsert Idempotent một Bộ thẻ & Danh sách Thẻ (`Push Deck`)
- **Method & Path:** `PUT /api/flashcards/sync/decks/{deckId}` *(Learner session + CSRF guard)*
- **Idempotent:** **Có.** `deckId` là UUID do client ấn định (hoặc `serverDeckId` đã biết). Cùng `clientMutationId` hoặc cùng trạng thái gửi lại nhiều lần khi rớt mạng (`.interrupted`) đều cho kết quả như nhau, không bao giờ sinh bộ thẻ trùng thứ 2.
- **Request Body (tóm tắt):**
```json
{
  "clientMutationId": "9f1c2e10-...",
  "clientDeckKey": "dictionary-saved",
  "titleVi": "Đã lưu từ từ điển",
  "descriptionVi": "Từ vựng, chữ Hán và ngữ pháp đã lưu từ từ điển.",
  "direction": "jp_to_vn",
  "visibility": "private",
  "updatedAt": "2026-12-02T09:30:00.123Z",
  "deletedAt": null,
  "baseServerUpdatedAt": "2026-12-01T12:00:00.000Z",
  "cards": [
    {
      "deckCardId": "550e8400-e29b-41d4-a716-446655440000",
      "clientCardKey": "dict:dictionary-saved:vocabulary:123e4567-...",
      "frontText": "確認",
      "backText": "xác nhận",
      "reading": "かくにん",
      "note": " xác nhận lại lịch họp ",
      "position": 0,
      "primaryImageAssetId": "a1b2c3d4-...",
      "updatedAt": "2026-12-02T09:30:00.123Z",
      "deletedAt": null
    }
  ]
}
```
- **Hành vi Hợp nhất phía Server:**
  1. Tìm deck theo `(owner_user_id, id = deckId)` hoặc `(owner_user_id, client_deck_key)`. Nếu deck thuộc user khác → trả `403 not owner`.
  2. Nếu chưa tồn tại → tạo mới với chính `id = deckId`. Nếu đã tồn tại → so sánh từng trường metadata (`titleVi`, `descriptionVi`, `direction`, `deletedAt` ↔ `status='archived'`) theo LWW với `deck.updated_at` hiện tại.
  3. Với từng phần tử trong `cards[]`: tìm `learning.deck_card` theo `(deck_id, id = deckCardId)` hoặc `(deck_id, client_card_key)`.
     - Nếu chưa có và `deletedAt == null` → tạo `flashcard_variant` (`custom`) + `deck_card` (giữ đúng `id = deckCardId`) + `user_flashcard`.
     - Nếu đã có → chỉ áp dụng thay đổi nếu `card.updatedAt >= existing.updated_at` (nếu `deletedAt != null` → đặt `deck_card.deleted_at`; nếu sửa nội dung mới hơn `deleted_at` → khôi phục `deleted_at = NULL`).
     - Các thẻ khác đã có trên server (do thiết bị thứ 2 vừa thêm) **không nằm trong payload của thiết bị 1 sẽ được GIỮ NGUYÊN**, không bị xóa nhầm! (Muốn xóa thẻ, client bắt buộc gửi tường minh `deletedAt != null` cho thẻ đó).
  4. **Response `200 OK`:** Trả về bản `DeckSyncSnapshot` chuẩn hóa sau merge (gồm `serverDeckId`, `serverUpdatedAt` và danh sách thẻ hiện hành của deck kèm `deckCardId`, `cardId`, `primaryImage`) để client cập nhật `lastSyncedServerUpdatedAt` ngay trong 1 vòng gọi.

##### (c) Kéo thay đổi Bộ thẻ & Thẻ theo Con trỏ Watermark (`Pull Deck Delta`)
- **Method & Path:** `GET /api/flashcards/sync/changes?cursor=<opaque_cursor>&limit=50` *(Learner session guard)*
- **Idempotent:** Có (Read-only).
- **Phân trang / Watermark:** `cursor` mã hóa cặp `(updated_at, id)` theo thứ tự tăng dần `ORDER BY d.updated_at ASC, d.id ASC`. Khi khôi phục máy mới truyền `cursor=""` (lấy toàn bộ).
- **Response `200 OK`:**
```json
{
  "decks": [
    {
      "id": "11111111-...",
      "clientDeckKey": "dictionary-saved",
      "titleVi": "Đã lưu từ từ điển",
      "descriptionVi": "...",
      "direction": "jp_to_vn",
      "visibility": "private",
      "status": "active",
      "updatedAt": "2026-12-02T09:30:00.456Z",
      "cards": [
        {
          "deckCardId": "550e8400-...",
          "cardId": "770e8400-...",
          "clientCardKey": "dict:dictionary-saved:vocabulary:...",
          "position": 0,
          "frontText": "確認",
          "backText": "xác nhận",
          "reading": "かくにん",
          "note": "xác nhận lại lịch họp",
          "primaryImage": { "assetId": "...", "mimeType": "image/jpeg", "readUrl": "/api/media/.../private-preview" },
          "updatedAt": "2026-12-02T09:30:00.456Z",
          "deletedAt": null
        }
      ]
    }
  ],
  "nextCursor": "MjAyNi0xMi0wMlQwOTozMDowMC40NTZa...",
  "hasMore": false
}
```
*(Ưu điểm lớn: tách bạch hoàn toàn khỏi public decks, trả kèm cả các deck `status = "archived"` và các thẻ `deletedAt != null` làm tombstone, và gộp sẵn `cards[]` giúp máy mới tải 20 bộ thẻ chỉ trong **1 request duy nhất** thay vì 21 requests!)*

##### (d) Đẩy & Kéo Nhật ký Lịch sử Học tập (`Push / Pull Review Attempts`)
- **Đẩy lên (Push):** `POST /api/flashcards/reviews/attempts:batch` *(Learner session + CSRF guard; 1…100 items/lần)*
  - **Payload:**
    ```json
    {
      "items": [
        {
          "clientMutationId": "c81d4e2e-bcf2-11e6-869b-7df92533d2db/0",
          "deckCardId": "550e8400-e29b-41d4-a716-446655440000",
          "result": "remembered",
          "hints": ["reading"],
          "contentVersion": "a3f5...sha256...",
          "elapsedMs": 2400,
          "answeredAt": "2026-12-02T09:31:10.000Z"
        }
      ]
    }
    ```
  - **Xử lý Idempotent trên Server:**
    1. Tra `deck_card` thuộc deck của `user_id` (nếu thẻ/deck đã archive vẫn cho phép ghi lịch sử nếu thuộc quyền sở hữu user; nếu của người khác → `status: "not_found"`).
    2. `INSERT INTO learning.client_review_attempt ... ON CONFLICT (user_id, client_mutation_id) DO NOTHING RETURNING server_seq`. Nếu không insert được → trả `{ clientMutationId, ok: true, status: "duplicate" }`.
    3. Nếu insert mới thành công **VÀ** `result` là `remembered` / `needsReview`: suy ra rating SM-2 (`needsReview -> "again"`, `remembered + hints rỗng -> "good"`, `remembered + có hints -> "hard"`). Nếu `answeredAt` mới hơn lần review gần nhất của `learning.user_flashcard` thì áp dụng SM-2; nếu cũ hơn thì giữ nguyên lịch SM-2 (`status: "superseded"` cho SM-2 nhưng attempt FSRS vẫn đã được lưu an toàn!).
  - **Response `200 OK`:** `{ "results": [{ "clientMutationId": "...", "ok": true, "status": "applied", "serverSeq": 1042 }] }`. *(Đồng thời giữ hoặc chuyển tiếp `/api/flashcards/reviews/batch` của Web sang cùng tầng idempotent để sửa luôn lỗi cộng dồn trên Web).*

- **Kéo về (Pull):** `GET /api/flashcards/reviews/attempts?afterSeq=<int64>&limit=500` *(Learner session guard)*
  - **Idempotent:** Có (Read-only).
  - **Response `200 OK`:** Trả `{ "items": [...], "lastSeq": 1042, "hasMore": false }` sắp xếp theo `server_seq ASC`, kèm `clientDeckKey` / `clientCardKey` nếu có để khớp ngay về `RCard.id` cục bộ.

##### (e) Đọc Tiến độ Bài học BJT khi Khôi phục (Phase 3)
- **Method & Path:** `GET /api/levels/lessons/progress` *(Learner session guard)*
- **Response `200 OK`:** `{ "items": [{ "lessonId": "...", "slug": "j5-01-greetings-intro", "levelCode": "J5", "sortOrder": 1, "completedAt": "2026-11-11T07:15:00Z" }] }`.

---

### C.3. Kiến trúc Sync Engine phía App iOS

Tuân thủ nghiêm ngặt ranh giới kiến trúc hiện tại của dự án (`AGENTS.md` & `docs/ENGINEERING_GUARDRAILS.md`): giữ nguyên UIKit + VIPER, RxSwift, Alamofire (`BJTLearnerAPI`), Realm (`RealmService`), không thêm thư viện bên thứ ba.

```mermaid
flowchart LR
    UI["Presenters<br/>(CreateDesk / CardStudy / Card / Today / Lesson)"] --> Repo["Realm Repositories<br/>(Main Thread Transaction)"]
    Repo --> RealmDB[("flash_card.realm<br/>Schema 8<br/>+ RSyncOutbox<br/>+ RSyncCursor")]
    Repo -- "notifyChange()" --> Coord["SyncCoordinator<br/>(Debounce + Backoff + Session Guard)"]
    Auth["AuthSession<br/>(Login / Logout / Switch)"] --> Coord
    Net["NWPathMonitor / SceneDelegate<br/>(Online / Foreground)"] --> Coord
    Coord -- "1. Push Outbox<br/>(Idempotent PUT/POST)" --> API["BJTSyncAPI<br/>(Alamofire + Bearer + CSRF Origin)"]
    Coord -- "2. Pull Delta<br/>(Cursor / afterSeq)" --> API
    Coord -- "3. Rebuild FSRS" --> FSRS["RealmReviewHistoryStore<br/>.rebuildSchedules(ownerKey)"]
    Coord -- "4. Lazy Media" --> Img["CardImageStore<br/>(Background QoS)"]
```

#### 1. Thiết kế Outbox, Dirty-Tracking & Migration Realm Schema `7 → 8`

**Có cần nâng schema Realm không? → CÓ (`schemaVersion: 7 → 8`).**
Lý do: Cần (1) cô lập `RDesk` theo `ownerKey` để đảm bảo an toàn đa tài khoản, (2) giữ ánh xạ định danh bền vững `serverDeckId` / `serverDeckCardId` / `serverCardId` và tombstone `deletedAt` ngay trong cùng transaction ACID với dữ liệu thẻ, và (3) lưu hàng đợi `RSyncOutbox` + con trỏ `RSyncCursor` bền vững qua crash/tắt máy.

##### Chi tiết thay đổi Schema 8:
1. **`RDesk` (`FlashcardApp/Storage/Models/RDesk.swift`)** — bổ sung các cột:
   - `@Persisted(indexed: true) var ownerKey: String = ""` (`""` = dữ liệu khách chưa gắn tài khoản; `<userId>` = thuộc tài khoản đó)
   - `@Persisted var serverDeckId: String?` *(UUID trên `learning.deck`; `nil` nếu chưa đẩy lần đầu)*
   - `@Persisted var clientDeckKey: String = ""` *(giữ `"dictionary-saved"`, `"lesson-words"`, `"magazine"`, `"life-learning"` hoặc rỗng)*
   - `@Persisted var updatedAt: Date = Date()`
   - `@Persisted var deletedAt: Date?` *(Tombstone cục bộ: khi người học bấm Xóa bộ thẻ, nếu bộ thẻ đã có `serverDeckId`, đặt `deletedAt = now()` để ẩn khỏi UI ngay lập tức rồi đẩy lệnh archive lên server; sau khi server xác nhận thì xóa cứng hoặc giữ tombstone gọn nhẹ)*
   - `@Persisted var lastSyncedServerUpdatedAt: Date?`
   - `@Persisted var syncStateRaw: String = "pending"` (`"synced"` | `"pending"` | `"failed"`)

2. **`RCard` (`FlashcardApp/Storage/Models/RCard.swift`)** — bổ sung các cột:
   - `@Persisted var serverDeckCardId: String?` *(UUID của `learning.deck_card`)*
   - `@Persisted var serverCardId: String?` *(UUID của `learning.flashcard_variant`)*
   - `@Persisted var clientCardKey: String = ""` *(giữ `"dict:..."`, `"lesson:..."`, `"magazine:..."`, `"life:..."`)*
   - `@Persisted var uploadedImageAssetId: String?` *(ghi nhớ `assetId` đã upload của `imageUrl` hiện tại → sửa chữ của thẻ sẽ tái sử dụng ngay `uploadedImageAssetId`, **không bao giờ upload lại file ảnh cũ**!)*
   - `@Persisted var updatedAt: Date = Date()`
   - `@Persisted var deletedAt: Date?` *(Tombstone khi xóa 1 thẻ khỏi bộ đã đồng bộ: giữ trong một danh sách phụ `RDeletedCard` hoặc cột `deletedAt` cho đến khi `PUT /sync/decks/{id}` được server xác nhận, rồi mới dọn hẳn khỏi Realm)*

3. **Bảng mới `RSyncOutbox` (Hàng đợi các thay đổi cần đẩy lên server):**
   - `@Persisted(primaryKey: true) var mutationId: String` (UUIDv4 sinh một lần cho mỗi mutation — dùng làm `clientMutationId`)
   - `@Persisted(indexed: true) var ownerKey: String`
   - `@Persisted var kind: String` (`"deckUpsert"` | `"reviewAttempts"` | `"lessonProgress"`)
   - `@Persisted(indexed: true) var entityId: String` (`deck.id`, hoặc `"batch"`, hoặc `lesson.slug`)
   - `@Persisted var createdAt: Date`
   - `@Persisted var attempts: Int = 0`
   - `@Persisted(indexed: true) var nextRetryAt: Date = Date()`
   - `@Persisted var lastError: String?`
   - *Tối ưu Coalescing (Gộp thay đổi):* Nếu người học sửa Bộ thẻ D 5 lần liên tiếp khi đang offline, `RSyncOutbox` chỉ giữ **1 dòng `"deckUpsert"` duy nhất** cho `(ownerKey, entityId = D)` (khi đến lượt gửi sẽ đọc trạng thái mới nhất của `RDesk` D từ Realm để tạo payload!). Tương tự, các lượt trả lời `RReviewAttempt` chưa có cờ `isSynced` được gom tự động theo lô ≤ 100 mục!

4. **Bảng mới `RSyncCursor` (Trạng thái con trỏ kéo dữ liệu theo từng tài khoản):**
   - `@Persisted(primaryKey: true) var ownerKey: String`
   - `@Persisted var deckCursor: String = ""`
   - `@Persisted var lastAttemptServerSeq: Int64 = 0`
   - `@Persisted var lessonsHydratedAt: Date?`
   - `@Persisted var lastSuccessfulSyncAt: Date?`
   - `@Persisted var lastKnownSignedInUserId: String?` *(ở bản ghi hệ thống để phân biệt máy mới tinh vs máy vừa đăng xuất từ tài khoản khác)*

5. **Bổ sung 1 cờ nhẹ trên `RReviewAttempt`:**
   - `@Persisted(indexed: true) var isSyncedToServer: Bool = false` *(mặc định `false` cho mọi dòng cũ khi migrate 7 → 8 để lần đồng bộ đầu tiên đẩy toàn bộ lịch sử học cũ lên tài khoản!)*

##### Quy trình Migration `7 → 8` & Đánh giá Rủi ro:
- **Logic trong `RealmService.migrate(migration:oldVersion:)` khi `oldVersion < 8`:**
  - Không bao giờ đọc `Keychain` hay `AuthSession` bên trong `migrationBlock` (để migration hoàn toàn tất định, không phụ thuộc trạng thái runtime khi mở file).
  - Duyệt `migration.enumerateObjects(ofType: RDesk.className())`:
    - Đặt `ownerKey = ""`, `updatedAt = oldObject["date"] as? Date ?? Date()`, `syncStateRaw = "pending"`.
    - Nếu `id` thuộc tập `["dictionary-saved", "lesson-words", "magazine", "life-learning"]` thì đặt `clientDeckKey = id`; nếu `UUID(uuidString: id) != nil` thì giữ `clientDeckKey = ""`.
  - Duyệt `migration.enumerateObjects(ofType: RCard.className())`:
    - Đặt `updatedAt = Date()`. Nếu `id` có tiền tố `"dict:"`, `"lesson:"`, `"magazine:"`, `"life:"` thì đặt `clientCardKey = id`.
  - Duyệt `migration.enumerateObjects(ofType: RReviewAttempt.className())`: đặt `isSyncedToServer = false`.
- **Bước hậu-migration khi khởi động `SyncCoordinator` (Bootstrap một lần trên Main Thread):**
  - Nếu người học đang đăng nhập tài khoản `U` lúc vừa cập nhật app lên bản mới:
    - Tra `DeckAccountLinks` cũ của `U` (xem Ca biên 4 ở Mục C.4) để gắn `serverDeckId` cho các bộ đã từng publish, và gắn `ownerKey = U` cho các bộ thẻ hiện có trên máy của `U`.
- **Rủi ro & Cách phòng vệ:**
  - *Rủi ro 1 (Lọc sót dữ liệu):* `DeskManagement.getAll()` hiện lấy toàn bộ `realm.objects(RDesk.self)`. Phải cập nhật `DeskManagement` lọc `ownerKey == currentOwnerKey AND deletedAt == nil` ở một điểm duy nhất để mọi màn hình (`Card`, `Today`, `OftenMissed`, `DictionaryDeckWriter`, `Magazine`, `LifeLesson`) đều tự động tuân thủ cô lập tài khoản và ẩn tombstone.
  - *Rủi ro 2 (Xóa nhầm ảnh chờ upload):* `CardMediaMaintenance.collectGarbage()` (`CardMediaMaintenance.swift:27`) phải quét cả các thẻ có `deletedAt == nil` của **mọi `ownerKey` còn nằm trong `RSyncOutbox`** để không xóa file JPEG trước khi upload xong.
  - *Rủi ro 3 (Tương thích ngược khi nâng cấp từ Schema 1…7):* Có bài test `RealmServiceTests` mở thật file fixture của từng schema 1, 2, 3, 4, 5, 6, 7 lên schema 8.

#### 2. Các Trigger Đồng bộ, Chu trình Thực thi & Retry / Backoff

- **Chu trình chuẩn 1 vòng đồng bộ (`SyncCycle`) cho `activeUserId` (chỉ chạy 1 vòng tại một thời điểm qua `SerialDisposable` / khóa trạng thái):**
  1. **Kiểm tra điều kiện đầu vào:** Đã đăng nhập (`AuthSession.shared.bearerToken != nil` và `currentUser?.id == activeUserId`). Kiểm tra/lưu cache `sync-capabilities` trong phiên.
  2. **Bước Push (Ưu tiên đẩy trước để tránh kéo dữ liệu cũ đè lên thay đổi vừa gõ):**
     - Upload các ảnh cục bộ còn thiếu `uploadedImageAssetId` của các deck đang `"pending"` (tuần tự trên background queue, ≤ 300 KB/ảnh, kiểm tra `token` không đổi).
     - Đẩy từng `deckUpsert` trong `RSyncOutbox` qua `PUT /api/flashcards/sync/decks/{deckId}`.
     - Đẩy các `RReviewAttempt` có `ownerKey == activeUserId && !isSyncedToServer` theo từng lô ≤ 100 mục qua `POST /api/flashcards/reviews/attempts:batch`, đánh dấu `isSyncedToServer = true` cho các mục server trả `ok == true` (`applied` / `duplicate` / `superseded`).
     - Đẩy các `RLessonProgress` có `completedAt != nil && serverConfirmedAt == nil` qua `PUT /api/levels/lessons/{slug}/progress`.
  3. **Bước Pull (Kéo thay đổi mới từ các thiết bị khác / Web):**
     - Gọi lặp `GET /api/flashcards/sync/changes?cursor=<deckCursor>&limit=50` cho đến khi `hasMore == false`; áp dụng upsert/tombstone vào `RDesk`/`RCard` và cập nhật `deckCursor`.
     - Gọi lặp `GET /api/flashcards/reviews/attempts?afterSeq=<lastAttemptServerSeq>&limit=500` cho đến khi `hasMore == false`; chèn các attempt mới vào `RReviewAttempt` (`isSyncedToServer = true`). Nếu có ít nhất 1 attempt mới được thêm hoặc 1 thẻ đổi chữ → gọi `RealmReviewHistoryStore.rebuildSchedules(ownerKey: activeUserId)` để cập nhật `RReviewState`.
     - Nếu `lessonsHydratedAt == nil` (lần đầu trên máy mới) hoặc quá 15 phút → gọi `GET /api/levels/lessons/progress` cập nhật `RLessonProgress`.
  4. **Bước Media Hydration nền (Không chặn UI):**
     - Đưa các thẻ có URL ảnh server nhưng chưa có bản `local-image:` trên máy vào hàng đợi tải nền ưu tiên thấp (`qos: .utility`), tải tuần tự về `CardImageStore` để học offline được cả ảnh.

- **5 Trigger kích hoạt `SyncCoordinator`:**
  1. **Sau mọi mutation cục bộ (Debounce 2 giây):** Sửa/tạo/xóa deck, lưu từ vựng vào deck, hoàn thành bài học, hoặc kết thúc phiên học / rời màn `CardStudy` (ngoài ra trong phiên dài cứ mỗi 10 câu trả lời đẩy nhẹ 1 batch attempt ngầm).
  2. **Mở app (`SceneDelegate` kích hoạt) & Quay lại Foreground (`willEnterForegroundNotification`, throttle tối thiểu 60 giây giữa 2 lần pull tự động).**
  3. **Ngay khi Đăng nhập thành công (`AuthSession.authStateChanges`).**
  4. **Khi mạng phục hồi (`NWPathMonitor` chuyển từ mất mạng sang `satisfied`).**
  5. **Thao tác tay của người học:** Kéo để làm mới (Pull-to-refresh ở Tab Thẻ / Today) hoặc bấm *"Đồng bộ ngay"* trong Cài đặt (bỏ qua throttle 60 giây và reset `nextRetryAt` của các mục đang backoff).

- **Chính sách Retry / Exponential Backoff & Phân loại lỗi:**
  - Lỗi tạm thời (`.offline`, `.interrupted`, `.rateLimited` 429, `.serviceUnavailable` 503, `.server(5xx)`): giữ nguyên mục trong `RSyncOutbox`, tăng `attempts += 1`, tính `nextRetryAt = now + min(300, pow(2, attempts) * 2) + jitter(0...1)`. *(Nhờ thiết kế idempotent bằng `clientMutationId` và `deckId`, lỗi `.interrupted` được tự động gửi lại an toàn mà không lo nhân đôi dữ liệu!)*
  - Lỗi phiên đăng nhập (`.signInRequired` 401): dừng vòng sync ngay, gọi `AuthSession.shared.refresh()` (tự xóa phiên nếu token hết hạn thật); toàn bộ `RSyncOutbox` được bảo toàn trên đĩa chờ đăng nhập lại.
  - Lỗi đổi phiên giữa chừng (`.staleSession` hoặc `AuthSession.shared.currentUser?.id != activeUserId` trước khi mở `realm.write`): hủy bỏ toàn bộ response ngay lập tức, không ghi bất kỳ byte nào vào Realm.
  - Lỗi dữ liệu không hợp lệ vĩnh viễn (`.invalidRequest` 400, `.forbidden` 403 sau tối đa 3 lần kiểm tra): chuyển mục đó sang trạng thái `syncStateRaw = "failed"` kèm `lastError`, không retry vô hạn gây tốn pin/429, hiển thị dòng thông báo nhỏ trong Cài đặt ▸ Đồng bộ để người học xem hoặc xuất bản sao lưu.

#### 3. Xử lý Dữ liệu Khách (Guest `ownerKey == ""`) Khi Đăng nhập Lần đầu

Khi người học dùng app chưa đăng nhập, mọi `RDesk`, `RReviewAttempt`, `RReviewState`, `RCardExample`, `RLessonProgress` được ghi với `ownerKey == ""`. Khi người học đăng nhập vào tài khoản `U`:

1. **Trường hợp chuẩn (Máy cá nhân — trước đó chưa từng đăng nhập tài khoản nào khác, `lastKnownSignedInUserId == nil` hoặc `== U`):**
   - Chạy **Guest Claim Transaction** ngay trên Realm cục bộ trước khi gọi Pull:
     - Mọi `RDesk` có `ownerKey == ""` chuyển `ownerKey = U`, `syncStateRaw = "pending"` và xếp vào `RSyncOutbox`.
     - Mọi `RReviewAttempt`, `RCardExample`, `RLessonProgress` có `ownerKey == ""` chuyển `ownerKey = U` (cập nhật `recordId` từ `"|<suffix>"` sang `"<U>|<suffix>"`; nếu tài khoản `U` đã có sẵn bản ghi trùng khóa từ lần đăng nhập cũ thì giữ cả hai attempt khác `attemptId`, hoặc giữ bản mới hơn cho example/lesson), rồi gọi `rebuildSchedules(ownerKey: U)`.
     - Chép tuỳ chọn `TodayPreferences` (`today.deck.""`, `today.budget.""`) sang khóa của `U` nếu `U` chưa có.
   - Sau đó chạy `SyncCycle` chuẩn: nếu trên server tài khoản `U` cũng đã có sẵn bộ thẻ `"dictionary-saved"` (từ một máy khác trước đó), endpoint `PUT /api/flashcards/sync/decks/{deckId}` với `clientDeckKey = "dictionary-saved"` sẽ **tự động hợp nhất danh sách thẻ của cả hai bên vào chung một bộ `"Đã lưu từ từ điển"` duy nhất**, không tạo thành 2 bộ trùng tên!
2. **Trường hợp máy dùng chung (`lastKnownSignedInUserId == A`, đăng xuất tạo thêm dữ liệu Guest, nay đăng nhập tài khoản `B != A`):**
   - Nếu có dữ liệu `ownerKey == ""`, hiển thị hộp thoại rõ ràng 1 lần: *"Trên thiết bị này có N bộ thẻ được tạo khi chưa đăng nhập. Bạn muốn gộp chúng vào tài khoản [email B] hay giữ riêng?"* — Chọn *Gộp* mới chạy Guest Claim; chọn *Giữ riêng* thì giữ nguyên dưới `ownerKey == ""` để không đẩy nhầm dữ liệu của người khác vào tài khoản B.

---

### C.4. Luồng Khôi phục trên Máy mới & Xử lý Chi tiết các Ca biên

#### 1. Luồng Khôi phục trên Máy mới (Cold Restore Sequence)

Mục tiêu trải nghiệm: Với một người học điển hình (15 bộ thẻ ≈ 800 thẻ, 3.000 lượt trả lời FSRS, 20 bài học đã xong), **thời gian từ lúc đăng nhập xong đến lúc màn Today hiện đúng số thẻ cần ôn hôm nay phải dưới 3 giây** (không chờ tải xong file ảnh).

```mermaid
sequenceDiagram
    actor U as Người học (Máy mới)
    participant App as AuthSession + SyncCoordinator
    participant DB as Realm (Schema 8)
    participant API as Backend Go (/api)
    participant Img as CardImageStore (Background)

    U->>App: Đăng nhập (Email / Google / Apple)
    App->>API: POST /auth/{login|google|apple} -> GET /auth/me
    API-->>App: Session Token + userId
    App->>API: GET /flashcards/reviews/sync-capabilities
    API-->>App: syncVersion=2, attemptLogPull=true, deckDeltaSync=true
    par Tải song song Metadata & Lịch sử
        App->>API: GET /flashcards/sync/changes?cursor=""&limit=50
        API-->>App: Decks + Cards (khôi phục clientDeckKey & clientCardKey)
    and
        App->>API: GET /flashcards/reviews/attempts?afterSeq=0&limit=500
        API-->>App: Chuỗi ReviewAttempts (flip / quiz / type)
    and
        App->>API: GET /levels/lessons/progress
        API-->>App: Danh sách bài học đã hoàn thành
    end
    App->>DB: Ghi RDesk + RCard + RReviewAttempt + RLessonProgress
    App->>DB: rebuildSchedules(ownerKey: userId) -> Dựng RReviewState (FSRS-6)
    App-->>U: Render ngay TodayPlan + Tab Thẻ + Hay nhầm (Sẵn sàng học < 3s!)
    App->>Img: Xếp hàng tải nền các ảnh primaryImage (ưu tiên deck Today trước)
    Img->>API: GET /media/{id}/stream | /private-preview
    API-->>Img: Lưu local-image:<uuid>.jpg + .attribution.json
```

- **Khôi phục liền mạch các Deck hệ thống:** Khi `GET /flashcards/sync/changes` trả về bộ thẻ có `clientDeckKey == "dictionary-saved"`, máy mới lưu `RDesk.id = "dictionary-saved"`, `RDesk.serverDeckId = dto.id`, và với từng thẻ có `clientCardKey = "dict:..."` lưu `RCard.id = dto.clientCardKey`, `RCard.serverDeckCardId = dto.deckCardId`. Nhờ đó:
  1. Toàn bộ `RReviewAttempt` kéo về khớp chính xác `cardId` 100%.
  2. Ngay phút sau, khi người học tra từ điển và bấm *"Lưu vào bộ thẻ"*, `DictionaryDeckWriter` (`DictionaryDeckWriter.swift:88,102`) nhận ra ngay bộ `"dictionary-saved"` đã tồn tại và không lưu trùng từ cũ! (Tương tự 100% cho `LessonWordSaver`, `MagazineInteractor`, `LifeLessonInteractor`).

#### 2. Xử lý 5 Ca biên Quan trọng

1. **Ca biên 1 — Đăng xuất (Logout):**
   - Khi người học bấm *Đăng xuất* trong Cài đặt:
     - Bước 1: Kiểm tra `RSyncOutbox` và `RReviewAttempt(!isSyncedToServer)` của `userId` hiện tại.
     - Bước 2: Nếu **không còn mục chờ đẩy** (`pending == 0`): thực hiện `AuthSession.logout()`, xóa toàn bộ bản ghi đã đồng bộ (`ownerKey == userId`) trong `RDesk` (cùng `RCard` con), `RReviewAttempt`, `RReviewState`, `RCardExample`, `RLessonProgress`, `RSyncCursor`, xóa cache RAM của `CardPresenter`, chạy `CardMediaMaintenance.collectGarbage()`. Màn hình quay về trạng thái Guest sạch sẽ, không lộ bộ thẻ riêng tư cho người cầm máy sau; khi đăng nhập lại sẽ khôi phục tức thì từ server.
     - Bước 3: Nếu **còn mục chưa đẩy** (`pending > 0`, ví dụ đang mất mạng): thử đẩy nhanh (timeout 3 giây). Nếu vẫn offline, **hiện cảnh báo rõ ràng**: *"Bạn còn N thay đổi chưa đồng bộ lên tài khoản do chưa có mạng. Nếu đăng xuất ngay, các thay đổi này sẽ được cất giữ an toàn trên máy và tự động đồng bộ khi bạn đăng nhập lại tài khoản này."* Khi người học xác nhận đăng xuất: giữ lại các dòng `ownerKey == userId` chưa đồng bộ + `RSyncOutbox` của `userId` trong Realm (nhưng vì UI Guest chỉ đọc `ownerKey == ""`, chúng **ẩn hoàn toàn** trên màn hình Guest!).

2. **Ca biên 2 — Đổi tài khoản (`User A` → `User B` trên cùng thiết bị):**
   - `AuthSession` tăng `generation` → mọi request mạng đang chạy dở của `User A` bị `BJTLearnerAPI` hủy bằng `LearnerAPIError.staleSession` (`BJTLearnerAPI.swift:176`).
   - Nếu `CardStudyPresenter` đang mở dở phiên học của `User A`, cơ chế `ownerKey() != sessionOwner` sẵn có (`CardStudyPresenter.swift:270,283`) tự động đóng phiên an toàn.
   - Mọi truy vấn đọc dữ liệu chỉ lấy `ownerKey == B.id`, nên `User B` tuyệt đối không nhìn thấy bất kỳ thẻ, lịch ôn hay mục outbox bị kẹt offline nào của `User A`, và `SyncCoordinator` chỉ chạy các mục `RSyncOutbox` có `ownerKey == B.id`.

3. **Ca biên 3 — Xóa tài khoản (`POST /api/auth/delete`):**
   - Chỉ thực hiện dọn dẹp cục bộ **sau khi server trả `200 {"ok": true}`** (giữ nguyên quy tắc an toàn của `AuthSession.deleteAccount()` tại `AuthSession.swift:170`).
   - Ngay khi server xác nhận: hủy mọi tiến trình sync, xóa sạch Keychain, xóa toàn bộ dòng dữ liệu `ownerKey == deletedUserId` trên mọi bảng Realm (bao gồm cả `RSyncOutbox` và `RSyncCursor`), xóa `DeckAccountLinks`, xóa file ledger `FileReviewSyncLedger`, xóa key streak trong `UserDefaults`, và chạy `CardMediaMaintenance.collectGarbage()` xóa toàn bộ file ảnh thuộc tài khoản đó.
   - Phía backend: trong cùng transaction `deleteUserProfile` (`handler_lifecycle.go:751`), xóa sạch `learning.client_review_attempt`, `learning.user_flashcard`, `learning.deck` (cascade `deck_card`, archive/xóa `flashcard_variant` custom), `learner.bookmark`, `media.asset` (cùng object trong bucket).

4. **Ca biên 4 — Bộ thẻ đã Publish bằng cơ chế cũ rồi Sửa trên máy trước khi nâng cấp App:**
   - Tình huống thực tế của người dùng hiện hữu: Đã bấm *"Lưu vào tài khoản"* cho Bộ thẻ `D_local` → tạo ra `D_server` lưu trong `DeckAccountLinks[D_local] = D_server`. Sau đó người dùng thêm 5 thẻ mới, sửa nghĩa 2 thẻ cũ và xóa 1 thẻ trên `D_local` (lúc chưa có Sync). Nay người dùng cập nhật lên phiên bản có Sync.
   - **Quy trình Di trú Liên kết Cũ (`LegacyLinkReconciler` — chạy 1 lần cho mỗi mục trong `DeckAccountLinks`):**
     1. Gắn `D_local.serverDeckId = D_server` để **không tạo ra bộ thẻ thứ 2 bị trùng trên tài khoản**.
     2. Tải chi tiết hiện tại của `D_server` (`GET /api/flashcards/decks/{D_server}`).
     3. Ghép cặp các thẻ đang có trong `D_local` với các thẻ của `D_server` theo thứ tự ưu tiên: khớp chính xác `(frontText, backText, reading)` → khớp `(frontText, position)` → khớp `frontText` duy nhất. Gán `serverDeckCardId` và `serverCardId` cho các thẻ ghép được (nhờ đó giữ nguyên cả lịch SM-2 trên Web nếu người dùng từng ôn trên Web!).
     4. Với các thẻ có trên `D_server` nhưng không còn trong `D_local`:
        - Nếu `D_server` chưa từng bị sửa trên Web kể từ lúc tạo (`abs(server.updatedAt - server.createdAt) < 5s`): nghĩa là người học đã chủ động xóa thẻ đó ở trên máy sau khi publish → sinh tombstone `deletedAt = now()` để xóa trên server theo đúng ý người học!
        - Nếu `D_server` cũng đã được sửa trên Web (`server.updatedAt > server.createdAt + 5s`): nghĩa là thẻ đó được thêm trên Web → hợp nhất kéo thẻ đó về `D_local` để không mất dữ liệu phía nào!
     5. Đẩy bản hợp nhất qua `PUT /api/flashcards/sync/decks/{D_server}`, sau khi thành công thì xóa khóa cũ trong `DeckAccountLinks` và gỡ bỏ menu *"Lưu vào tài khoản"* thủ công cũ (vì mọi bộ thẻ nay đã tự động đồng bộ).

5. **Ca biên 5 — Xung đột 2 thiết bị (hoặc iOS + Web) cùng sửa 1 bộ thẻ:**
   - **Khác thẻ trong cùng bộ** *(95% trường hợp thực tế — ví dụ iPhone thêm từ A, iPad thêm từ B hoặc sửa từ C)*: Cả hai thay đổi đều được hợp nhất tự động nhờ Card-level Upsert; thứ tự `position` được chuẩn hóa liên tục `0, 1, 2...` theo `(position, updatedAt, deckCardId)`.
   - **Cùng 1 thẻ, khác trường** *(iPhone thêm ảnh minh họa, Web sửa cách đọc `reading`)*: Hợp nhất giữ cả ảnh mới lẫn cách đọc mới.
   - **Cùng 1 thẻ, cùng sửa văn bản mặt trước/mặt sau khi offline**:
     - Trường có `updatedAt` mới hơn thắng làm nội dung chính trên thẻ (hội tụ tất định trên mọi máy).
     - Để đảm bảo **0% mất chữ người học đã gõ** (triển khai ở Phase 4): nếu chuỗi văn bản bị ghi đè khác rỗng và khác bản thắng, nối dòng bảo toàn `[Bản lưu từ thiết bị khác]: <front cũ> — <back cũ>` vào cuối trường `note` (`backExtraText`) của thẻ đó. Đồng thời vì `StudyCard.contentVersion` được băm từ `front + reading + back` (không băm `note`, xem `StudySession.swift:38–44`), việc ghi chú thích bảo toàn vào `note` không làm nhiễu lịch FSRS của bản thắng!

---

### C.5. Kế hoạch Triển khai theo Phase (4 Phases: P1 → P4)

Kế hoạch được chia thành **4 phase độc lập**, mỗi phase đều có thể build, kiểm thử RED → GREEN và phát hành an toàn mà không làm gãy tính năng đang chạy. **Phase 1 (P1) giải quyết trực diện và trọn vẹn nhất rủi ro "đổi máy mất bộ thẻ & tiến độ học".**

#### Phase 1 (P1) — Đồng bộ Cốt lõi: Bộ thẻ + Thẻ văn bản + Lịch sử FSRS & Khôi phục Máy mới
- **Độ lớn ước lượng:** **L**
- **Giá trị mang lại:** Đạt ngay mục tiêu số 1 của chủ app — mọi bộ thẻ cục bộ (tự tạo, nhập hàng loạt, Từ điển, Bài học, Magazine, Life) và 100% tiến độ học FSRS (`flip`, `quiz`, `type`), kế hoạch Today, danh sách Hay nhầm đều tự động đồng bộ ngầm và khôi phục trọn vẹn khi đăng nhập trên máy mới.
- **Phạm vi công việc:**
  - *Backend Go + DB:*
    1. Migration additive cho `learning.deck` (`direction`, `client_deck_key`), `learning.deck_card` (`client_card_key`, `updated_at`, `deleted_at`), `learning.flashcard_variant` (`note`), và bảng mới `learning.client_review_attempt` (`server_seq BIGSERIAL`, unique `(user_id, client_mutation_id)`).
    2. Sửa `flashcarddeck.Store.UpdateDeck` không xóa-tạo-lại `deck_card.id`.
    3. Mở 5 endpoint: `GET /api/flashcards/reviews/sync-capabilities`, `PUT /api/flashcards/sync/decks/{deckId}`, `GET /api/flashcards/sync/changes`, `POST /api/flashcards/reviews/attempts:batch` (kèm cầu nối SM-2 cho `selfRecall`), `GET /api/flashcards/reviews/attempts`.
  - *iOS App:*
    1. Nâng `RealmService.schemaVersion` từ `7 → 8` (`ownerKey` + cột sync trên `RDesk`/`RCard`, bảng `RSyncOutbox`, `RSyncCursor`, cờ `isSyncedToServer` trên `RReviewAttempt`).
    2. Xây dựng `BJTSyncAPI`, `SyncCoordinator` (Outbox push + backoff + Delta pull + gọi `rebuildSchedules`), tích hợp các trigger (sau mutation, mở app/foreground, `NWPathMonitor`, pull-to-refresh).
    3. Cài đặt luồng Guest Claim khi đăng nhập lần đầu, cô lập `ownerKey` khi Đăng xuất / Đổi tài khoản, và `LegacyLinkReconciler` di trú `DeckAccountLinks` cũ.
- **Tiêu chí nghiệm thu (Tests cụ thể bắt buộc XANH):**
  1. **Go Contract & Store Tests:**
     - `TestUpdateDeckPreservesDeckCardIDs`: sửa tên thẻ và thêm thẻ mới qua `PATCH`/`PUT`, xác nhận các `deck_card.id` cũ giữ nguyên 100%.
     - `TestSyncDeckIdempotentUpsertAndCardMerge`: gửi lại cùng `PUT /sync/decks/{id}` 2 lần không tạo trùng; Thiết bị A thêm thẻ 1 + Thiết bị B thêm thẻ 2 → kết quả có đủ cả 2 thẻ; xóa thẻ sinh tombstone xuất hiện trong `GET /sync/changes`.
     - `TestReviewAttemptsBatchIdempotencyAndMonotonicSeq`: gửi batch 3 attempts (`remembered`, `correct`, `typedCorrect`) 2 lần → lần 2 trả `duplicate`, `server_seq` không tăng thêm, SM-2 `user_flashcard` chỉ cập nhật đúng 1 lần cho `remembered`; thiết bị đẩy attempt có `answeredAt` lùi 3 ngày vẫn nhận `server_seq` mới nhất và kéo về đầy đủ qua `afterSeq`.
     - `TestSyncCapabilitiesRouteNotShadowedByPostParam`: `GET /api/flashcards/reviews/sync-capabilities` trả `401` khi không token (không còn trả `405`!) và `200` khi có token.
  2. **iOS Realm Migration Tests (`RealmServiceTests`):**
     - Tạo file `.realm` thật ở schema 7 chứa đủ 6 bảng (`RDesk` gồm cả `"dictionary-saved"`, `RCard`, `RCardExample`, `RReviewAttempt`, `RReviewState`, `RLessonProgress`), mở bằng cấu hình schema 8 → giữ nguyên 100% dữ liệu, mở lại lần 2 không lỗi.
  3. **iOS Domain & Integration Tests (`SyncCoordinatorTests`, `NewDeviceRestoreTests`):**
     - *Kịch bản Cold Restore End-to-End:* Trên Realm Máy 1 (Guest) tạo 1 bộ tự soạn + lưu 2 từ vào `"dictionary-saved"`, học 8 lượt (`flip`, `quiz`, `type`) tạo ra lịch FSRS và 1 thẻ `OftenMissed` (`lapses == 2`) → đăng nhập tài khoản A → chạy `SyncCoordinator` → khởi tạo Realm Máy 2 rỗng hoàn toàn, đăng nhập tài khoản A → chạy `SyncCoordinator` → xác nhận Máy 2 có đúng 2 bộ thẻ, đúng `RDesk.id == "dictionary-saved"`, đúng từng `RCard`, và `RReviewState` (`stability`, `difficulty`, `due`, `lapses`) + `TodayPlan` + `OftenMissedQueue` khớp tuyệt đối với Máy 1.
     - *Kịch bản Mạng chập chờn & Cô lập Phiên:* Giả lập `.interrupted` giữa chừng → retry tự động không nhân đôi deck/attempt; đổi tài khoản `A → B` khi request đang bay → bị chặn bởi `.staleSession`, dữ liệu của A không xuất hiện ở B.
     - *Kịch bản Nâng cấp từ `DeckAccountLinks` cũ:* Bộ thẻ đã publish cũ rồi sửa local được ghép vào đúng `accountDeckId` sẵn có, không tạo deck thứ 2.
  4. **iOS XCUITest trên 1 Simulator (`FlashcardApp-Local`):**
     - Tạo bộ thẻ → học → đăng nhập → xóa dữ liệu cục bộ mô phỏng cài lại → đăng nhập lại → thấy lại bộ thẻ trên Tab Thẻ và số thẻ đã học trên Today.

---

#### Phase 2 (P2) — Đồng bộ Ảnh Minh họa Thẻ 2 Chiều & Làm sạch Khi Xóa Tài khoản
- **Độ lớn ước lượng:** **M**
- **Phạm vi công việc:**
  - Tích hợp upload ảnh thẻ ngầm vào `SyncCoordinator` (tái sử dụng `presign-upload` → `PUT` → `complete-upload` và `attribution.assetId`, lưu `uploadedImageAssetId` trên `RCard` để sửa chữ không bao giờ upload lại ảnh; dedupe `checksum_sha256` phía server).
  - Bổ sung hàng đợi tải ảnh nền (lazy hydration) về `CardImageStore` khi khôi phục máy mới (ưu tiên bộ thẻ Today và bộ đang mở), giữ nguyên attribution bản quyền.
  - Cập nhật `CardMediaMaintenance.collectGarbage()` bảo vệ các file ảnh đang chờ trong `RSyncOutbox`.
  - Hoàn thiện dọn sạch toàn bộ dữ liệu flashcard + media cả trên PostgreSQL/Bucket (`POST /api/auth/delete`) lẫn trên Realm/đĩa cục bộ khi xóa tài khoản; cho nghỉ hưu luồng popup `DeckPublishInteractor` thủ công cũ.
- **Tiêu chí nghiệm thu (Tests cụ thể bắt buộc XANH):**
  1. **Go Tests:** Gắn/thay/gỡ `primaryImageAssetId` qua `PUT /sync/decks/{id}` cập nhật đúng `learning.card_media_link`; từ chối `assetId` của user khác với `403`; `POST /api/auth/delete` xóa sạch `learning.deck`, `learning.client_review_attempt`, `learning.user_flashcard`, `learner.bookmark`, `media.asset`.
  2. **iOS Tests (`CardImageSyncTests`, `CardMediaMaintenanceTests`):**
     - Tạo thẻ có ảnh khi offline → chạy `collectGarbage()` không mất file ảnh → có mạng tự upload 1 lần và điền `uploadedImageAssetId` → sửa nghĩa tiếng Việt của thẻ → sync lại xác nhận `uploadCount` vẫn bằng `1` (không upload lại ảnh).
     - Trên Máy 2 vừa khôi phục: màn học mở được ngay khi ảnh chưa tải xong, và hiển thị đúng ảnh + dòng credit tác giả sau khi worker nền tải xong.
     - Xóa tài khoản dọn sạch 100% dòng Realm và file JPEG của tài khoản đó trên đĩa.

---

#### Phase 3 (P3) — Đồng bộ Tiến độ Bài học BJT, Chuỗi ngày học (Streak) & Fork Bộ thẻ Công khai
- **Độ lớn ước lượng:** **M**
- **Phạm vi công việc:**
  - *Bài học BJT:* Đưa `markLessonCompleted(slug:)` vào `RSyncOutbox` để hoàn thành bài học lúc offline tự đồng bộ khi có mạng; mở `GET /api/levels/lessons/progress` để máy mới khôi phục toàn bộ `RLessonProgress.completedAt` và ô gợi ý *Bài học tiếp theo* trên Today (`TodayLessonSlot`).
  - *Chuỗi ngày học (Streak):* Merge commit `e9bb0c20` (`IOSK-10`) vào `main` của backend; nối `CardStudyPresenter` gọi `AccountStreakRecorder.recordReview()` khi người học đã đăng nhập hoàn thành ít nhất 1 câu trả lời được lưu trên bộ thẻ cục bộ (hiện tại học bộ cục bộ không được tính streak!).
  - *Bộ thẻ Công khai:* Khi người học đã đăng nhập bấm *"Lưu về máy"* hoặc *"Học"* trên bộ thẻ công khai của người khác, tự động tạo bản fork `private` (`source_deck_id`) trên tài khoản để đồng bộ được cả lịch FSRS lẫn chỉnh sửa cá nhân sang máy mới.
- **Tiêu chí nghiệm thu (Tests cụ thể bắt buộc XANH):**
  1. **Go Tests:** `GET /api/levels/lessons/progress` trả đúng danh sách bài đã hoàn thành của user; toàn bộ test `handler_learner_day_test.go` (`IOSK-10`) xanh trên `main`.
  2. **iOS Tests (`LessonProgressSyncTests`, `AccountStreakTests`, `PublicDeckForkTests`):**
     - Làm xong bài `j5-01-greetings-intro` khi mất mạng → có mạng tự đẩy lên server và gán `serverConfirmedAt` → đăng nhập trên Máy 2 thấy `j5-01` đã hoàn thành và Today gợi ý `j5-02`.
     - Trả lời thẻ trong `CardStudyPresenter` khi đã đăng nhập gọi `streaks/record` đúng 1 lần trong ngày theo múi giờ máy.
     - Lưu bộ công khai của tác giả B về máy A, học 3 thẻ → đăng nhập máy mới của A khôi phục đủ bộ thẻ (bản riêng tư) và lịch ôn của 3 thẻ đó.

---

#### Phase 4 (P4) — Câu ví dụ Cá nhân (`RCardExample`), Tuỳ chọn Học tập & Bảo toàn Xung đột Chữ Chi tiết
- **Độ lớn ước lượng:** **S–M**
- **Phạm vi công việc:**
  - Thêm bảng `learning.user_card_example` và đồng bộ 2 chiều cho `RCardExample` (`custom`, `edited`, `hidden`).
  - Đồng bộ nhẹ các tuỳ chọn gắn người học (`cardStyleSlug` ↔ `/api/flashcards/styles/active`, `today.budget` ↔ `daily_study_minutes`, `today.selectedDeckId`).
  - Bổ sung bảo toàn văn bản khi 2 máy offline cùng sửa mặt trước/mặt sau của cùng 1 thẻ (ghi chú lại bản văn bị đè vào cuối `note`), kèm dòng hiển thị trạng thái đồng bộ minh bạch trong màn Cài đặt (*"Đã đồng bộ vừa xong"* / *"Đang chờ mạng: N mục"* / nút *"Đồng bộ ngay"*).
- **Tiêu chí nghiệm thu (Tests cụ thể bắt buộc XANH):**
  1. **Go & iOS Tests (`CardExampleSyncTests`, `MultiDeviceTextConflictTests`, `SettingSyncStatusTests`):**
     - Thêm 1 câu ví dụ tự viết + sửa 1 câu + ẩn 1 câu từ điển trên Máy 1 → Máy 2 hiển thị giống hệt; bấm *"Khôi phục câu gốc"* đồng bộ ngược về Máy 1.
     - Máy 1 và Máy 2 cùng offline sửa nghĩa của cùng Thẻ #1 thành 2 chuỗi khác nhau → sau khi cả 2 sync, mặt sau hội tụ giống hệt nhau trên cả 2 máy theo `updatedAt` mới hơn và chuỗi nghĩa cũ được giữ an toàn trong phần ghi chú `note` (không mất chữ).
     - Màn Cài đặt hiển thị trung thực các trạng thái `synced`, `syncing`, `pendingOffline(count)` và `failed`.

---

### C.6. Rủi ro Kỹ thuật & Các Điểm Cần Chủ App Quyết định

#### 1. Rủi ro Kỹ thuật Chính & Biện pháp Giảm thiểu

| # | Rủi ro | Mức độ | Biện pháp giảm thiểu đã tích hợp trong thiết kế |
| --- | --- | --- | --- |
| R1 | Lệch đồng hồ thiết bị (người dùng chỉnh tay giờ hệ thống trên iPhone sang năm sau hoặc lùi quá khứ) làm sai lệch LWW hoặc bỏ sót bản ghi khi pull | **Cao** | (1) Pull nhật ký học tập dựa trên `server_seq BIGSERIAL` (đơn điệu trên server), không dựa vào `answeredAt` của client; (2) Pull bộ thẻ dựa trên `updated_at` do server đóng dấu lúc nhận; (3) Khi so sánh LWW từ client, server kẹp trần `clientUpdatedAt <= serverNow + 60s` để một máy sai giờ tương lai không khóa cứng thẻ mãi mãi. |
| R2 | Lộ hoặc trộn bộ thẻ riêng tư khi 2 người dùng chung 1 iPhone / iPad | **Cao** | Bổ sung `ownerKey` vào `RDesk`, lọc chặt tại tầng `DeskManagement`, hủy mọi request in-flight khi đổi token (`staleSession`), xóa bản sao đã đồng bộ khi đăng xuất và hỏi xác nhận nếu gộp dữ liệu Guest trên máy từng đăng nhập tài khoản khác. |
| R3 | Lặp mạng vô hạn gây cạn pin hoặc dính rate-limit `429` của backend | **Trung bình** | Coalescing Outbox (1 mục/deck), debounce 2s sau khi sửa, throttle pull ≥ 60s khi chuyển foreground, exponential backoff tối đa 5 phút, và tách riêng lỗi `400/403` sang trạng thái dừng retry. |
| R4 | Nâng cấp từ bản cũ có nhiều bộ thẻ đã publish thủ công bị nhân đôi thành 2 bộ giống nhau | **Trung bình** | Chạy `LegacyLinkReconciler` đọc `DeckAccountLinks` gắn thẳng `serverDeckId` vào bộ thẻ cục bộ hiện có trước khi bật đẩy tự động lần đầu. |

#### 2. Các Quyết định Sản phẩm Cần Chủ App Chốt

Trước khi bắt tay code Phase 1, cần chủ app xác nhận **6 điểm quyết định** dưới đây (có thể duyệt nhanh theo các phương án đề xuất):

1. **Quyết định 1 — Chiến lược giữa FSRS-6 (iOS) và SM-2 (Web/Server):**
   - **Câu hỏi:** Trên iOS đang dùng FSRS-6 (3 kỹ năng `flip`/`quiz`/`type`), còn Web dùng SM-2 (1 lịch chung). Chủ app muốn giữ mô hình nào khi đồng bộ?
   - **Phương án đề xuất (Khuyến nghị):** **Giữ FSRS-6 làm nguồn lịch chính cho iOS** (đồng bộ qua nhật ký `RReviewAttempt` và tính lại trên máy), đồng thời server tự động cầu nối các lượt tự đánh giá (`selfRecall`) sang bảng SM-2 để Web `/flashcards` tiếp tục chạy bình thường mà không phải viết lại Web ngay.
   - **Phương án thay thế:** Nâng cấp cả backend Go và Web sang FSRS-6 ngay trong P1 *(đồng nhất 100% ngày đến hạn giữa Web và iOS, nhưng tăng độ lớn backend/web của P1 thêm khoảng 1 tuần)*.

2. **Quyết định 2 — Hành vi với dữ liệu trên máy khi người học bấm "Đăng xuất" (Logout):**
   - **Câu hỏi:** Sau khi đã đồng bộ an toàn lên server, khi người học bấm Đăng xuất, các bộ thẻ của tài khoản đó có nên được dọn khỏi màn hình Guest trên máy không?
   - **Phương án đề xuất (Khuyến nghị):** **Xóa bản sao đã đồng bộ khỏi màn hình Guest khi đăng xuất** (kèm cảnh báo nếu đang offline còn mục chưa đẩy xong). Bảo vệ quyền riêng tư tuyệt đối khi cho mượn máy và tránh sinh bản sao trùng nếu đăng nhập tài khoản khác; khi đăng nhập lại sẽ tải về lại trong vài giây.
   - **Phương án thay thế:** Hỏi người học lúc đăng xuất *"Giữ bản sao trên iPhone này hay Xóa khỏi máy?"* giống iCloud Notes *(linh hoạt hơn nhưng dễ gây nhầm lẫn và trùng bộ thẻ nếu sau đó đăng nhập tài khoản khác)*.

3. **Quyết định 3 — Gộp dữ liệu Khách (Guest) khi đăng nhập lần đầu:**
   - **Câu hỏi:** Khi người dùng tạo vài bộ thẻ lúc chưa đăng nhập rồi đăng nhập vào một tài khoản, app xử lý gộp dữ liệu thế nào?
   - **Phương án đề xuất (Khuyến nghị):** **Tự động gộp (Auto-merge)** không hỏi nếu thiết bị này chưa từng đăng nhập tài khoản nào khác trước đó; **chỉ bật hộp thoại hỏi xác nhận** nếu thiết bị vừa đăng xuất từ một tài khoản A khác rồi nay đăng nhập tài khoản B.
   - **Phương án thay thế:** Luôn hiện hộp thoại hỏi xác nhận mỗi khi có dữ liệu Guest lúc đăng nhập.

4. **Quyết định 4 — Quyền riêng tư mặc định (`visibility`) của các bộ thẻ đồng bộ tự động:**
   - **Câu hỏi:** Bộ thẻ tạo trên app khi tự động đồng bộ lên server sẽ mang trạng thái hiển thị nào?
   - **Phương án đề xuất (Khuyến nghị):** Mặc định **100% là `private` (Riêng tư)**. Chỉ khi người học chủ động bật chia sẻ link hoặc đổi sang Công khai thì người khác mới thấy.
   - **Phương án thay thế:** Thêm công tắc chọn *Riêng tư / Công khai* ngay trong màn Tạo/Sửa bộ thẻ cục bộ ở Phase sau.

5. **Quyết định 5 — Xử lý khi 2 thiết bị cùng sửa chữ của CÙNG 1 thẻ lúc offline:**
   - **Câu hỏi:** Khi xảy ra xung đột hiếm gặp (sửa cùng 1 thẻ trên 2 máy khi cả 2 chưa có mạng), có cần giữ lại dòng chữ cũ bị ghi đè không?
   - **Phương án đề xuất (Khuyến nghị):** Ở P1 áp dụng **Last-Write-Wins theo `updatedAt`** cho gọn nhẹ; sang P4 tự động nối dòng chữ cũ bị đè vào cuối ô Ghi chú (`note`) của thẻ (`[Bản từ thiết bị khác]: ...`) để đảm bảo không bao giờ mất chữ mà không làm phức tạp giao diện.
   - **Phương án thay thế:** Chỉ dùng Last-Write-Wins thuần túy (bỏ qua bước ghi chú bản cũ ở P4), hoặc tạo thẻ nhân bản `(xung đột)`.

6. **Quyết định 6 — Trần dung lượng ảnh đồng bộ trên mỗi tài khoản (Phase 2):**
   - **Câu hỏi:** Khi cho phép đồng bộ tự động mọi ảnh thẻ người học chọn từ thư viện Ảnh lên Object Storage của server, áp giới hạn dung lượng như thế nào?
   - **Phương án đề xuất (Khuyến nghị):** Giữ mức nén JPEG tối đa **300 KB/ảnh** (như `DeckPublishInteractor.maximumPictureBytes` hiện tại — sắc nét trên màn iPhone nhưng rất nhẹ: 1.000 thẻ có ảnh chỉ tốn ≤ 300 MB) và áp hạn mức tổng số ảnh theo bảng `monetization.quota_policy` (ví dụ gói Free tối đa 200 ảnh tải lên, gói Pro rộng hơn; vượt hạn mức thì thẻ văn bản vẫn đồng bộ bình thường, chỉ báo rõ ảnh vượt hạn mức lưu trữ).
   - **Phương án thay thế:** Không giới hạn số lượng ảnh tải lên ở giai đoạn đầu (đơn giản nhất nhưng cần theo dõi chi phí ổ cứng/bucket của server).

---

## Phụ lục — Quyết định của chủ app (2026-12-02)

Chủ app đã chốt 6 điểm quyết định ở mục C.6 như sau:

1. **Quyết định 1 — FSRS-6 thống nhất toàn hệ thống (KHÁC phương án đề xuất ban đầu):** Giữ FSRS-6 làm lịch chính cho iOS **và nâng cấp cả backend Go + Web `/flashcards` lên FSRS-6 ngay trong Phase 1**. Không dùng cầu nối SM-2 làm trạng thái cuối. Hệ quả bắt buộc khi triển khai: cần chiến lược chuyển đổi trạng thái SM-2 hiện có của người dùng Web (`learning.user_flashcard`) sang trạng thái FSRS (khởi tạo stability từ interval/EF hiện tại) sao cho không ai bị reset lịch ôn về 0.
2. **Quyết định 2 — Theo đề xuất:** Đăng xuất thì xóa bản sao đã đồng bộ khỏi màn hình Guest trên máy, kèm cảnh báo nếu đang offline và còn mục chưa đẩy xong.
3. **Quyết định 3 — Theo đề xuất:** Tự động gộp dữ liệu Guest khi đăng nhập lần đầu nếu thiết bị chưa từng đăng nhập tài khoản khác; chỉ hỏi xác nhận khi thiết bị vừa đăng xuất từ một tài khoản khác.
4. **Quyết định 4 — Theo đề xuất:** Bộ thẻ đồng bộ tự động mặc định 100% `private`.
5. **Quyết định 5 — Theo đề xuất:** P1 dùng Last-Write-Wins theo `updatedAt`; P4 tự nối dòng chữ cũ bị đè vào cuối ô Ghi chú của thẻ.
6. **Quyết định 6 — Theo đề xuất (áp dụng ở P2):** Ảnh nén tối đa 300 KB/ảnh; gói Free tối đa 200 ảnh tải lên; vượt hạn mức thì thẻ văn bản vẫn đồng bộ bình thường.
