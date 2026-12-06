# Báo cáo Follow-up Review Độc lập — STORE-PRIVACY (Carbon)

- **Ngày kiểm toán:** 2026-12-06 (JST)
- **Reviewer:** Carbon (Independent Follow-up Reviewer — không chỉnh sửa mã nguồn production)
- **Worktree / Nhánh:** `/Users/thanhnguyen/Documents/Develop/FlashcardApp-store-privacy` (`store-privacy-2026-12-05`)
- **Commits được kiểm toán:** `670ef32` (`fix(privacy): complete privacy manifest, mic/motion purpose strings, tracking evidence (STORE-01/02/06/07)`) và `7a64426` (`fix(privacy): audit all 14 SPM SDKs, archive report, Photos declaration & ASC answers`) trên base `061d0e6`
- **Kết luận tổng quát:** **`VERDICT=ĐẠT`** (`P0=0`, `P1=0`, `P2=3` ghi chú hiệu đính nhỏ không chặn phát hành)

---

## 1. Tóm tắt 5 Hạng mục Kiểm chứng Độc lập

| # | Yêu cầu kiểm chứng | Kết quả | Bằng chứng kiểm chứng độc lập |
|---|---|---|---|
| **1** | **Trạng thái `PrivacyInfo.xcprivacy` của toàn bộ SDK khớp SPM checkouts & bundle thực tế** | **ĐẠT** | Kiểm tra `Package.resolved` (14 pins, `14/14` git revision khớp `/tmp/storepriv-dd/SourcePackages/checkouts`), xác nhận 0 CocoaPods/Carthage/vendored framework, đối chiếu trực tiếp trang `developer.apple.com/support/third-party-SDK-requirements/` (85 SDK), quét 22 file `.o` + 2 XCFramework tĩnh (`GoogleMobileAds`, `UserMessagingPlatform` ký bởi `EQHXZ8M8AV`) và 12 file `.xcprivacy` trong `FlashcardApp-Production.xcarchive`. |
| **2** | **Khai báo Required-Reason API trong `FlashcardApp/Resources/PrivacyInfo.xcprivacy` khớp sử dụng API thực tế** | **ĐẠT** | Grep toàn bộ `FlashcardApp/` + quét `nm -u` / `strings` trên 332 `.o` của target app, 22 `.o` SPM, 2 static archive và thực thi `arm64` cuối cùng: đủ và đúng 4 nhóm (`UserDefaults: CA92.1`, `FileTimestamp: C617.1`, `DiskSpace: E174.1`, `SystemBootTime: 35F9.1`), `ActiveKeyboards` = 0 (không khai thừa). |
| **3** | **Privacy Report khớp artifact thực tế; mọi `GAP` đều có blocker thật** | **ĐẠT** | Đối chiếu bằng script trên `/tmp/storepriv-archive/FlashcardApp-Production.xcarchive/Products/Applications/FlashcardApp.app`: khớp 100% cả 12 file `.xcprivacy`, 15 loại dữ liệu hợp nhất và 4 nhóm API. Cả 3 `GAP` (`GAP-1` nâng pin SPM/Realm format, `GAP-2` console AdMob/backend/ASC, `GAP-3` xuất PDF Organizer GUI vì `xcodebuild` Xcode `27.2` không có cờ CLI) đều là rào cản kỹ thuật/ngoài-repo có thật. |
| **4** | **Câu trả lời App Store Connect khớp bằng chứng code (ATT, IDFA, Ad SDK, First-party); không có câu trả lời khẳng định vô căn cứ (`P1`)** | **ĐẠT (`0 P1`)** | Kiểm tra tự động `77/77` trích dẫn `file:line` trong `STORE_PRIVACY_NOTES.md`, toàn bộ 19 file `Networks/BJTClient/*.swift`, `AdsService.swift`, `GoogleIDTokenProvider.swift`, `AppleIDTokenProvider.swift`, `AnalyticsService.swift`. Xung đột `DeviceID: Tracking=true` của manifest GMA với bản build không có ATT đã được nêu rõ và gắn điều kiện xác nhận AdMob Console (`GAP-2.1`), không hề khẳng định không bằng chứng. |
| **5** | **Purpose strings (`NSMicrophoneUsageDescription`, `NSMotionUsageDescription` và các quyền khác) đầy đủ, chính xác ở mọi ngôn ngữ** | **ĐẠT** | Kiểm tra `knownRegions = (en, Base, vi, ja)`, `FlashcardApp/Info.plist`, `FlashcardApp/Resources/InfoPlist.xcstrings`, các bảng dịch đã biên dịch `en.lproj`/`vi.lproj`/`ja.lproj/InfoPlist.strings` trong `.xcarchive`, và chạy trực tiếp `LocalizationTests` (`12/12 PASS`). Nội dung khớp 100% hành vi thực tế của voice search, shadowing và cảm biến Loto. |

---

## 2. Bằng chứng Chi tiết Từng Hạng mục

### 2.1. Hạng mục 1 — Đối chiếu 14 gói SPM, Checkouts, Chữ ký và Bundle trong `.xcarchive`

1. **Nguồn phụ thuộc duy nhất là SPM (`14` pins):**
   - Quét cây thư mục repo cho `Podfile*`, `Cartfile*`, `*.xcframework`, `*.framework` ngoài SPM trả về rỗng.
   - Trong `FlashcardApp.xcodeproj/project.pbxproj`, `XCSwiftPackageProductDependency` chỉ liên kết 9 sản phẩm trực tiếp (`GoogleMobileAds`, `GoogleUserMessagingPlatform`, `RxCocoa`, `RxSwift`, `Alamofire`, `Kingfisher`, `Realm`, `RealmSwift`, `GoogleSignIn`), kéo theo 5 gói bắc cầu (`appauth-ios`, `gtmappauth`, `gtm-session-fetcher`, `googleutilities`, `app-check`, `interop-ios-for-google-sdks`, `realm-core`).
   - Đối chiếu `git -C <checkout> rev-parse HEAD` trên cả 14 thư mục trong `/tmp/storepriv-dd/SourcePackages/checkouts/` khớp `14/14` commit SHA trong `Package.resolved`.

2. **Đối chiếu từng SDK với checkouts, `.app` bundle và danh sách 85 SDK của Apple:**

| # | Gói SPM & Version | Manifest trong Checkout / Artifact | Manifest trong `FlashcardApp.app` (`.xcarchive`) | Thuộc danh sách 85 SDK của Apple? | Kiểm chứng symbol `nm -u` & chữ ký | Kết luận |
|---|---|---|---|---|---|---|
| 1 | `alamofire` `5.12.2` | `Source/PrivacyInfo.xcprivacy` (rỗng) | `Alamofire_Alamofire.bundle/PrivacyInfo.xcprivacy` | Có (`Alamofire`) | `Alamofire.o`: `_objc_msgSend$systemUptime` → phủ bởi app `35F9.1` | **Khớp 100%** |
| 2 | `appauth-ios` `3.0.0` | `AppAuth`, `AppAuthCore`, `AppAuthTV` (`tvOS` không link) | `AppAuth_AppAuth.bundle`, `AppAuth_AppAuthCore.bundle` (rỗng) | Có (`AppAuth`) | `AppAuth.o`, `AppAuthCore.o`: `{}` | **Khớp 100%** |
| 3 | `gtmappauth` `6.0.0` | `GTMAppAuth/Sources/Resources/PrivacyInfo.xcprivacy` | `GTMAppAuth_GTMAppAuth.bundle/PrivacyInfo.xcprivacy` (rỗng) | Có (`GTMAppAuth`) | `GTMAppAuth.o`: `{}` | **Khớp 100%** |
| 4 | `gtm-session-fetcher` `5.3.1` | `Core`, `Full`, `LogView` (chỉ link `Core`) | `GTMSessionFetcher_GTMSessionFetcherCore.bundle/PrivacyInfo.xcprivacy` (`CA92.1`) | Có (`GTMSessionFetcher`) | `GTMSessionFetcherCore.o`: `_OBJC_CLASS_$_NSUserDefaults` | **Khớp 100%** |
| 5 | `googlesignin-ios` `10.1.0` | `GoogleSignIn`, `GoogleSignInSwift` (chỉ link `GoogleSignIn`) | `GoogleSignIn_GoogleSignIn.bundle/PrivacyInfo.xcprivacy` (8 data types, `CA92.1`) | Có (`GoogleSignIn`) | `GoogleSignIn.o`: `_OBJC_CLASS_$_NSUserDefaults` | **Khớp 100%** |
| 6 | `googleutilities` `8.1.5` | 9 sub-manifests (chỉ link 3 module bắc cầu + `third-party-IsAppEncrypted.o`) | 3 bundle: `-Environment` (`C56D.1`), `-Logger` (rỗng), `-UserDefaults` (`1C8F.1`, `C56D.1`) | Có (`GoogleUtilities`) | `GoogleUtilities-UserDefaults.o`: `_OBJC_CLASS_$_NSUserDefaults`; `-Environment.o`, `-Logger.o`, `third-party-IsAppEncrypted.o`: `{}` | **Khớp 100%** |
| 7 | `kingfisher` `7.6.2` | Không có (`[]`) | Không có (nêu trung thực ở `GAP-1`) | Có (`Kingfisher`) | `Kingfisher.o`: `URLResourceValues.creationDate`, `_NSFileCreationDate`, `_NSFileModificationDate`, `_NSURLContentModificationDateKey`, `_NSURLCreationDateKey` → phủ bởi app `C617.1` | **Khớp 100%** |
| 8 | `realm-swift` `10.36.0` | Không có (`[]`) | Không có (nêu trung thực ở `GAP-1`) | Có (`RealmSwift`) | `Realm.o`, `RealmSwift.o`: `{}` (gọi qua `RealmCore.o`) | **Khớp 100%** |
| 9 | `realm-core` `13.4.1` | Không có (`[]`) | Không có (đi cùng `realm-swift`, `GAP-1`) | Phụ thuộc của `RealmSwift` | `RealmCore.o`: `_fstat`, `_stat` (`FileTimestamp`), `_statvfs` (`DiskSpace`); `Bid.o`: `{}` → phủ bởi app `C617.1`, `E174.1` | **Khớp 100%** |
| 10 | `rxswift` `6.5.0` | Không có (`[]`) | Không có (nêu trung thực ở `GAP-1`) | Có (`RxSwift`, `RxCocoa`, `RxRelay`) | `RxSwift.o`, `RxCocoa.o`, `RxCocoaRuntime.o`, `RxRelay.o`: `{}` | **Khớp 100%** |
| 11 | `swift-package-manager-google-mobile-ads` `13.12.0` | `GoogleMobileAds.xcframework` (`current ar archive`, có manifest) | `Frameworks/GoogleMobileAds.framework/PrivacyInfo.xcprivacy` (7 data types, `35F9.1`, `CA92.1`, `E174.1`) | Không (nhưng có manifest + chữ ký) | `codesign -dvv`: `Developer ID Application: Google LLC (EQHXZ8M8AV)`, lưu tại `Signatures/GoogleMobileAds.xcframework-ios.signature`. Xem thêm `P2-01` về `attributesOfItemAtPath:error:`. | **Khớp (kèm `P2-01` nhỏ)** |
| 12 | `swift-package-manager-google-user-messaging-platform` `3.1.0` | `UserMessagingPlatform.xcframework` (`current ar archive`, có manifest) | `Frameworks/UserMessagingPlatform.framework/PrivacyInfo.xcprivacy` (3 data types, `CA92.1`) | Không (nhưng có manifest + chữ ký) | `codesign -dvv`: `Developer ID Application: Google LLC (EQHXZ8M8AV)`, lưu tại `Signatures/UserMessagingPlatform.xcframework-ios.signature`; `nm -u`: `_OBJC_CLASS_$_NSUserDefaults` | **Khớp 100%** |
| 13 | `app-check` `12.0.0` | Không có (`[]`) | Không có | Không | `AppCheckCore.o`: `{}` trực tiếp (dùng `GULUserDefaults` đã phủ bởi `GoogleUtilities-UserDefaults`) | **Khớp 100%** |
| 14 | `interop-ios-for-google-sdks` `101.0.0` | Không có (`[]`) | Không có | Không | Header-only, không sinh `.o` | **Khớp 100%** |

---

### 2.2. Hạng mục 2 — Đối chiếu Required-Reason API trong `FlashcardApp/Resources/PrivacyInfo.xcprivacy`

Grep toàn bộ `FlashcardApp/` và quét `nm -u` + `strings` trên 332 object `.o` của riêng target `FlashcardApp` cùng binary thực thi `FlashcardApp` (`arm64`):

1. **`NSPrivacyAccessedAPICategoryUserDefaults` (`CA92.1`):**
   - **Trong code app (`FlashcardApp/`):** Dùng `UserDefaults.standard` tại 16 lớp lưu cấu hình cục bộ (`UserDefaultsPreferences`, `UserDefaultsStudyPreferences`, `UserDefaultsDictionaryPreferences`, `UserDefaultsDictionaryHistoryStore`, `UserDefaultsTodayPreferences`, `UserDefaultsLifeLessonPreferences`, `UserDefaultsAnalyticsConsent`, `UserDefaultsLifeHubPreferences`, `UserDefaultsTodayQuestCompletionStore`, `UserDefaultsDayJourneyStore`, `DeckDraftStore`, `AccountStreak`, `DeckPublishInteractor`, `CardPresenter`, `AppLanguage`, `DebugFixtures`). Grep `suiteName` trong `FlashcardApp/` = **0 kết quả** (không có App Group trên nhánh này). Lý do `CA92.1` chính xác tuyệt đối.
2. **`NSPrivacyAccessedAPICategoryFileTimestamp` (`C617.1`):**
   - **Trong code app (`FlashcardApp/`):** 0 lệnh gọi trực tiếp (`FileManager` chỉ tạo/xoá thư mục và kiểm tra `fileExists`).
   - **Trong thực thi `FlashcardApp` (`arm64`) do liên kết tĩnh SPM:** Chứa `_$s10Foundation17URLResourceValuesV12creationDateAA0E0VSgvg`, `_NSFileCreationDate`, `_NSFileModificationDate`, `_NSURLContentModificationDateKey`, `_NSURLCreationDateKey` (từ `Kingfisher.o`), `_fstat`, `_stat` (từ `RealmCore.o`) và selector `attributesOfItemAtPath:error:` (từ `Kingfisher.o` + `GoogleMobileAds` static archive). Vì các thư viện này được link tĩnh thẳng vào binary `FlashcardApp` và chưa khai `FileTimestamp` ở manifest riêng, khai báo `C617.1` ở manifest của app là **bắt buộc và chính xác** để tránh `ITMS-91053`.
3. **`NSPrivacyAccessedAPICategoryDiskSpace` (`E174.1`):**
   - **Trong code app (`FlashcardApp/`):** 0 lệnh gọi trực tiếp.
   - **Trong thực thi `FlashcardApp` (`arm64`) do liên kết tĩnh SPM:** Chứa `_statvfs` (từ `RealmCore.o` `util/file.cpp:1844`, `backup_restore.cpp:169` kiểm tra dung lượng đĩa khi ghi/backup DB, không hiển thị lên UI) và `_NSFileSystemFreeSize`, `_NSFileSystemSize` (từ `GoogleMobileAds`). Khai `E174.1` trong app manifest là chính xác để phủ `RealmCore.o`.
4. **`NSPrivacyAccessedAPICategorySystemBootTime` (`35F9.1`):**
   - **Trong code app (`FlashcardApp/`):** 0 lệnh gọi `ProcessInfo.systemUptime` hay `mach_absolute_time` (`LotoLabView.swift:109,123,466,510` và `LifeSceneView.swift:24,31` chỉ dùng `CACurrentMediaTime()` và `DispatchTime.now().uptimeNanoseconds`, đều không nằm trong danh mục Required-Reason API của Apple — xem `P2-02` về trích dẫn dòng).
   - **Trong thực thi `FlashcardApp` (`arm64`) do liên kết tĩnh SPM:** Chứa selector `systemUptime` từ `Alamofire.o` (`WebSocketRequest.swift:286,296` đo khoảng thời gian kết nối, trong khi `Alamofire_Alamofire.bundle/PrivacyInfo.xcprivacy` để trống `NSPrivacyAccessedAPITypes = []`) và `GoogleMobileAds`. Khai `35F9.1` trong app manifest là chính xác để phủ `Alamofire.o`.
5. **`NSPrivacyAccessedAPICategoryActiveKeyboards`:**
   - Grep `activeInputModes` trong cả `FlashcardApp/` và binary `arm64` = **0 kết quả**. Không khai báo trong manifest (không khai khống).

---

### 2.3. Hạng mục 3 — Kiểm chứng Archive Privacy Report & Tính xác thực của các `GAP`

1. **Đối chiếu trực tiếp với artifact `/tmp/storepriv-archive/FlashcardApp-Production.xcarchive`:**
   - Archive tồn tại thực tế trên đĩa (`CreationDate = 2026-12-06 03:51:01 UTC`, `CFBundleIdentifier = com.ds.FlashcardApp`, `Architectures = [arm64]`, `Team = VFGNZ488T7`, có đủ 2 file chữ ký trong `Signatures/`).
   - Script Python độc lập đọc toàn bộ `.xcprivacy` trong `Products/Applications/FlashcardApp.app` thu được **đúng 12 file**, **đúng 15 loại `NSPrivacyCollectedDataType`** (với từng cờ `Linked`, `Tracking`, `Purposes` và nguồn manifest khớp từng ô với bảng Mục 3 của `STORE_PRIVACY_NOTES.md`, kể cả `NSPrivacyCollectedDataTypePhotosorVideos` trong `PrivacyInfo.xcprivacy` gốc) và **đúng 4 nhóm `NSPrivacyAccessedAPIType`** (`CA92.1`/`C56D.1`/`1C8F.1`, `C617.1`, `E174.1`, `35F9.1`).
   - Ghi chú chi tiết kỹ thuật: `GoogleMobileAds.framework/PrivacyInfo.xcprivacy` và `UserMessagingPlatform.framework/PrivacyInfo.xcprivacy` không đặt khoá `NSPrivacyTracking` / `NSPrivacyTrackingDomains` ở cấp gốc (mặc định tương đương `false` / `[]`), trong khi 10 manifest còn lại khai tường minh `NSPrivacyTracking = false` và `NSPrivacyTrackingDomains = []` — đúng như cách diễn đạt *"ở mọi manifest có khai báo"* tại `STORE_PRIVACY_NOTES.md:119`.

2. **Kiểm chứng tính chân thực của cả 3 `GAP`:**
   - **`GAP-1` (Nâng pin `Kingfisher 7.6.2`, `RealmSwift 10.36.0`, `RxSwift 6.5.0` ở lane dependency riêng) — BLOCKER THẬT:**
     - Không thể tự tạo giả bundle manifest cho SDK bên thứ ba; việc sửa `Package.resolved` nằm ngoài phạm vi lane privacy. Đặc biệt, nâng `realm-swift` từ `10.36.0` (`realm-core 13.4.1`) lên `10.49+` (`realm-core 14.x`) nâng định dạng file `.realm` trên đĩa không đảo ngược được, bắt buộc phải thực hiện ở lane riêng có migration + upgrade-fixture test theo `AGENTS.md` §7. (Lưu ý thêm: vì cả 3 SDK hiện được SPM biên dịch nguồn thành `.o` liên kết tĩnh vào `FlashcardApp` thay vì nhúng `.framework` rời trong `Frameworks/`, `builtin-validationUtility -validate-for-store` lúc archive không báo lỗi, nhưng chính sách Apple vẫn yêu cầu nâng lên bản có manifest cho các SDK trong danh sách 85 SDK).
   - **`GAP-2` (Xác nhận AdMob Console, Backend `kiokoto.com/api` và nhập bảng App Privacy trên App Store Connect) — BLOCKER THẬT:**
     - Cài đặt quảng cáo/mediation của tài khoản AdMob (`ca-app-pub-3369705605881794~7848404031`), chính sách log/retention trên server Go `kiokoto.com/api`, và biểu mẫu web App Store Connect đều nằm ngoài repo iOS, chỉ chủ tài khoản mới kiểm tra và xác nhận được.
   - **`GAP-3` (Xuất PDF Privacy Report qua GUI Xcode Organizer) — BLOCKER THẬT:**
     - Kiểm chứng trực tiếp trên máy (`Xcode 27.2`): `xcodebuild -help | grep -i privacy` và `/Applications/Xcode.app/Contents/Developer/usr/bin/` hoàn toàn **không có** cờ hay công cụ CLI nào xuất PDF Privacy Report của Organizer; tính năng xuất PDF chỉ tồn tại trên giao diện đồ hoạ `Xcode ▸ Window ▸ Organizer ▸ Archives ▸ Generate Privacy Report...`.

---

### 2.4. Hạng mục 4 — Đối chiếu Câu trả lời App Store Connect với Bằng chứng Code & Hành vi SDK (`P1 = 0`)

1. **ATT, IDFA, AdMob (`13.12.0`) và UMP (`3.1.0`):**
   - Grep toàn bộ `FlashcardApp/` cho `AppTrackingTransparency`, `ATTrackingManager`, `AdSupport`, `ASIdentifierManager`, `advertisingIdentifier`, `identifierForVendor`, `NSUserTrackingUsageDescription`: **0 kết quả**.
   - `FlashcardApp/Info.plist` không khai `NSUserTrackingUsageDescription` → trên iOS, trạng thái ATT luôn là `.notDetermined` và IDFA luôn trả `00000000-0000-0000-0000-000000000000`.
   - `AdsService.swift:39-71,86-91,159-160`: luôn chạy UMP (`ConsentInformation.shared.requestConsentInfoUpdate` + `ConsentForm.loadAndPresentIfRequired`) trước; chỉ gọi `MobileAds.shared.start()` khi `ConsentInformation.shared.canRequestAds == true`; đặt `maxAdContentRating = .general`; cung cấp lối mở lại lựa chọn quyền riêng tư qua `presentPrivacyOptions(from:)` (`AdsService.swift:73-84`); cấu hình 50 `SKAdNetworkItems` trong `Info.plist:27-229` (đo lường cài đặt của Apple không cần ATT). Publisher first-party ID (`_GADPAIDManager`) mặc định của GMA chỉ giới hạn trong ứng dụng cùng nhà phát triển nên không cấu thành cross-company tracking theo định nghĩa của Apple.
   - **Không khẳng định thiếu căn cứ (`0 P1`):** Vì `GoogleMobileAds.framework/PrivacyInfo.xcprivacy` bật cứng `NSPrivacyCollectedDataTypeTracking = true` cho `DeviceID` (dùng chung cho mọi publisher) và vì `AdsService.swift:160` gọi `banner.load(Request())` không ép cứng `npa=1`, `STORE_PRIVACY_NOTES.md:169-174` và `GAP-2.1` **không** tự ý kết luận suông mà gắn rõ điều kiện: chỉ khai **Data Used to Track You = None** sau khi chủ app xác nhận trên AdMob Console không bật mediation/cross-app tracking hay UMP IDFA explainer; ngược lại phải bổ sung luồng ATT + `NSUserTrackingUsageDescription` và bật `Tracking = Yes` cho `Device ID`.

2. **Toàn bộ 15 loại dữ liệu trong bảng ASC & các tuyên bố không thu thập First-party:**
   - Kiểm tra tự động `77/77` trích dẫn `file:line` trong `STORE_PRIVACY_NOTES.md`: tất cả đều tồn tại thật và đúng dòng lệnh.
   - Rà soát độc lập cả 19 file trong `FlashcardApp/Networks/BJTClient/`:
     - **Auth & Hồ sơ (`Email Address`, `Name`, `User ID` — Linked, App Functionality):** `NativeAuthAPI.swift:10-14,84-106`, `AppleIDTokenProvider.swift:69` (`.email`, `.fullName`), `GoogleIDTokenProvider.swift:96-100` (chỉ lấy `idToken` mặc định, không xin thêm scope, gọi ngay `signIn.signOut()`). Các loại phụ thêm của `GoogleSignIn 10.1.0` (`Phone Number`, `Other Usage Data`, `Other Data Types`, `User ID: Analytics`, `Device ID: Analytics`, `Coarse Location: AppFunc`) đều được đưa đầy đủ vào bảng ASC kèm ghi chú đối chiếu Privacy Report.
     - **Ảnh thẻ (`Photos or Videos` — Linked, App Functionality):** `CreateDeskViewController.swift:382-414` (`PHPickerViewController`) → `DeckPublishInteractor.swift:141-194` → `BJTLearnerAPI.swift:263-280` (`POST /api/media/presign-upload` + `PUT /api/media/upload/{assetId}` có Bearer token). Trong khi đó, quét OCR từ điển (`DictionaryScanViewController.swift:159`, `TextRecognitionService.swift:55` `VNRecognizeTextRequest`) chạy hoàn toàn trên máy, không upload ảnh.
     - **Nội dung học tập (`Other User Content` — Linked, App Functionality):** Bộ thẻ/thẻ (`BJTSyncAPI.swift:332`, `BJTLearnerAPI.swift:106,284`), bookmark (`BJTBookmarkAPI.swift:48`), báo cáo bộ thẻ (`BJTFlashcardLibraryAPI.swift:84`), trả lời tình huống (`BJTScenarioAPI.swift:41-46`).
     - **Tương tác sản phẩm (`Product Interaction` — Linked, App Functionality + Analytics + Ads):** Đồng bộ lượt ôn/streak/tiến độ bài học gắn tài khoản (`BJTFlashcardLibraryAPI.swift:56`, `BJTReviewSyncAPI.swift:80`, `BJTSyncAPI.swift:344`, `BJTGamificationAPI.swift:47`, `BJTLessonAPI.swift:108`), cộng sự kiện ẩn danh **tắt mặc định** không gửi cookie/bearer (`AnalyticsService.swift:8-40,77-113`), cộng GMA & UMP. Gộp vào **Data Linked to You** đúng quy tắc hợp nhất của App Store Connect.
     - **Vị trí, Âm thanh, Cảm biến, MetricKit, IAP (không thu thập ở first-party):**
       - Vị trí: `LifePlaceProvider.swift:76,131-169` đọc một lần ở độ chính xác 100m, gọi `MKReverseGeocodingRequest` / `MKLocalPointsOfInterestRequest` của Apple và dựng bài học ngay trên máy (`LifeNearbyStory.swift:6,124`); `BJTLifeFeedAPI.swift:35` & `BJTLifeLessonAPI.swift:37` chỉ gửi `cityID` cố định. (`Coarse Location` của SDK bên thứ ba đã khai đầy đủ ở bảng ASC).
       - Âm thanh: Voice search (`SpeechRecognitionService.swift:86-89`) không ghi file, ưu tiên `requiresOnDeviceRecognition`; Shadowing (`ShadowingPresenter.swift:62,69,144`) chỉ ghi tạm `.m4a` trong `temporaryDirectory` và xoá khi rời màn hình, không có API upload âm thanh nào trong `Networks/`.
       - Cảm biến chuyển động: `LotoMotionSampler.swift:20-44` băm SHA-256 trên RAM rồi xoá mảng mẫu ngay trong `stop()`.
       - Chẩn đoán: `LocalMetricsCollector` (`AnalyticsService.swift:167-216`) chỉ lưu tóm tắt đếm cục bộ vào `Application Support/Metrics/summary.json`, không gửi mạng. (`Crash Data`, `Performance Data`, `Other Diagnostic Data` của GMA/UMP đã khai đầy đủ ở mục **Data Not Linked to You**).
       - Thanh toán: 0 tham chiếu `StoreKit` / IAP trong `FlashcardApp/`.
     - **Truy vấn tìm kiếm (`Search History`):** Không tự khẳng định vô căn cứ mà đã tách vào `GAP-2.2` để chủ app xác nhận log lưu giữ trên backend `kiokoto.com/api` (xem thêm ghi chú bổ sung `P2-03` cho endpoint `POST /api/media/search-images`).

---

### 2.5. Hạng mục 5 — Kiểm chứng Purpose Strings (Micro, Motion & Các Quyền Khác) Đa Ngôn Ngữ

1. **Độ phủ ngôn ngữ và tính đồng bộ giữa `Info.plist`, `InfoPlist.xcstrings` và `.xcarchive`:**
   - `project.pbxproj:2112-2117` khai `knownRegions = (en, Base, vi, ja)`.
   - Cả 5 khoá `*UsageDescription` trong `FlashcardApp/Info.plist` (`NSCameraUsageDescription`, `NSLocationWhenInUseUsageDescription`, `NSMicrophoneUsageDescription`, `NSMotionUsageDescription`, `NSSpeechRecognitionUsageDescription`) đều có mặt trong `FlashcardApp/Resources/InfoPlist.xcstrings` với `state = "translated"` cho đủ 3 ngôn ngữ `en`, `vi`, `ja`, chuỗi gốc `Info.plist` trùng khớp tuyệt đối từng ký tự với bản `en`, và đã được biên dịch vào `en.lproj/InfoPlist.strings`, `vi.lproj/InfoPlist.strings`, `ja.lproj/InfoPlist.strings` bên trong `FlashcardApp-Production.xcarchive`.

2. **Độ chính xác nội dung đối chiếu với code thực tế:**
   - **`NSMicrophoneUsageDescription` (`en` / `vi` / `ja`):**
     - Nêu rõ đúng **2** nơi duy nhất dùng micro trong toàn bộ codebase: (1) tìm kiếm bằng giọng nói chuyển tiếng Nhật thành chữ cho từ điển, không lưu âm thanh (`SpeechRecognitionService.swift:71,85-99`), và (2) luyện shadowing ghi âm câu lặp lại để nghe lại tại chỗ, chỉ lưu trên thiết bị và xoá khi rời màn hình (`ShadowingRecorder.swift:10-29`, `ShadowingPresenter.swift:69,144`, gọi từ `ShadowingViewController.swift:37`).
   - **`NSMotionUsageDescription` (`en` / `vi` / `ja`):**
     - Nêu rõ nơi duy nhất dùng `CoreMotion` trong toàn bộ codebase: chỉ đọc cảm biến chuyển động trong lúc lồng quay Loto đang quay (`LotoLabView.swift:470-491` → `LotoMotionSampler.swift:20-44`, 0.2s–1.9s) để trộn số, dữ liệu chỉ ở trên máy, không lưu và không gửi đi.
   - Cả 5 chuỗi đều cụ thể, dễ hiểu với người dùng cuối, không dùng văn mẫu chung chung (tuân thủ App Review Guideline 5.1.1(ii)).

---

## 3. Ghi chú Hiệu đính Nhỏ (`P2` — Không chặn phát hành, Không ảnh hưởng tuân thủ)

1. **`P2-01` — Nguồn symbol `attributesOfItemAtPath:error:` và chuỗi ATT trong thực thi liên kết tĩnh:**
   - Tại `STORE_PRIVACY_NOTES.md:65` (dòng 11 — `GoogleMobileAds 13.12.0`), quét `nm -u` trên static archive `GoogleMobileAds` cho thấy ngoài `DiskSpace`, `UserDefaults`, `SystemBootTime`, GMA còn gọi `_objc_msgSend$attributesOfItemAtPath:error:` (`FileTimestamp`, không có trong manifest riêng của GMA nhưng **đã được phủ hợp lệ** bởi `C617.1` của manifest app). Đồng thời tại `STORE_PRIVACY_NOTES.md:157`, hai chuỗi `NSUserTrackingUsageDescription` và `requestTrackingAuthorizationWithCompletionHandler:` thực chất nằm trong `UserMessagingPlatform.xcframework` (`3.1.0` — phục vụ tính năng UMP IDFA explainer tuỳ chọn) trong khi `_OBJC_CLASS_$_ASIdentifierManager` đến từ `GoogleMobileAds.xcframework`. Không ảnh hưởng tính đúng đắn của khai báo hay kết quả review.
2. **`P2-02` — Vị trí dòng gọi `DispatchTime.now().uptimeNanoseconds` và `CACurrentMediaTime()`:**
   - `STORE_PRIVACY_NOTES.md:77` ghi `LotoPresenter.swift:95-101`; thực tế lời gọi `CACurrentMediaTime()` và `DispatchTime.now().uptimeNanoseconds` nằm tại `LotoLabView.swift:109,123,466,510` (sau đó truyền mảng `localFactors()` sang `LotoPresenter.swift:95-101`). Cả hai API này đều không thuộc danh mục Required-Reason API của Apple nên nhận định kỹ thuật hoàn toàn đúng.
3. **`P2-03` — Bổ sung `POST /api/media/search-images` vào checklist kiểm tra backend ở `GAP-2.2`:**
   - `GAP-2.2` (`STORE_PRIVACY_NOTES.md:220`) đã nhắc chủ app kiểm tra backend `kiokoto.com/api` có lưu log truy vấn `GET /api/search?q=...` (`BJTSearchAPI.swift:47-49`) hay không. Khi rà soát backend, chủ app nên kiểm tra đồng thời endpoint có xác thực Bearer `POST /api/media/search-images` (`BJTLearnerAPI.swift:115-121`, tìm ảnh minh hoạ khi tạo thẻ) để xác nhận truy vấn đó cũng chỉ phục vụ thời gian thực hay có lưu gắn tài khoản.

---

## 4. Kiểm chứng Thực thi Độc lập của Reviewer (2026-12-06)

Không sửa bất kỳ dòng code production hay test nào. Các lệnh kiểm chứng reviewer đã trực tiếp chạy lại:

1. `plutil -lint FlashcardApp/Resources/PrivacyInfo.xcprivacy` → **OK**.
2. `sh scripts/tests/environment-validation.sh` → **26/26 cases passed**.
3. Suite XCTest trọng tâm về Privacy & Localization trên Simulator `iPhone 17e` (`B62FF190-C72B-45A1-B608-A2D6F7ED5D3E`, scheme `FlashcardApp-Local`):
   - `LocalizationTests` (`12/12`), `AdsServiceTests` (`3/3`), `AnalyticsServiceTests` (`4/4`), `BJTAnalyticsAPITests` (`1/1`) → **20/20 passed (0 failures)**.
4. Full unit test suite (`xcodebuild test-without-building -scheme FlashcardApp-Local -only-testing:FlashcardAppTests -parallel-testing-enabled NO`, `iPhone 17e`):
   - **1649 executed: 1638 passed, 9 skipped, 2 pre-existing failures từ base `061d0e6`** (`TodayDayJourneyTests.test_adversarial_failedProgressReadMustNotDisplayDayJourneyZeros` và `TodayDayJourneyTests.test_adversarial_userWithZeroDueTwoCardDeckNeverShowsFabricatedFiveCardCount` — ngoài phạm vi lane privacy).
   - Loại trừ 9 test opt-in `XCTSkip`, tỷ lệ pass trên tổng test thực thi thực tế là **`1638/1640`** (100% các test thuộc phạm vi privacy/localization/network/services đều xanh).
