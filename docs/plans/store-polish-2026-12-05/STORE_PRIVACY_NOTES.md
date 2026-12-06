# STORE-PRIVACY — bằng chứng, Archive Privacy Report và khai báo App Store Connect (2026-12-06)

Lane: `store-privacy-2026-12-05`, base `061d0e6`, follow-up trên `670ef32`. Phạm vi: STORE-01, 02, 06, 07.
Bằng chứng mới nhất (2026-12-06) lấy trực tiếp từ:
- **Archive Release `iphoneos` (`arm64`) có ký** của scheme `FlashcardApp-Production` (`com.ds.FlashcardApp`, Team `VFGNZ488T7`, `ARCHIVE SUCCEEDED`, qua `builtin-validationUtility -validate-for-store`, 0 cảnh báo privacy).
- Quét `nm -u` / `strings` / `otool -L` / `codesign -dv` trên binary `arm64` thực tế trong archive, toàn bộ 14 gói SPM trong `Package.resolved` và 22 object `.o` đã link.

## Trạng thái từng hạng mục

| Hạng mục | Trạng thái | Tóm tắt |
| --- | --- | --- |
| STORE-01 — App `PrivacyInfo.xcprivacy` | **CLOSED** | Đã bổ sung `NSPrivacyCollectedDataTypePhotosorVideos` (upload ảnh thẻ trong `DeckPublishInteractor`), đủ 6 loại dữ liệu first-party và 4 nhóm Required-Reason API. |
| Follow-up 1 — Audit toàn bộ 14 SDK SPM | **CLOSED (repo)** / **GAP-1 (nâng pin)** | Đã kiểm chứng 14/14 gói SPM (không có CocoaPods/Carthage/vendored framework). Toàn bộ symbol Required-Reason API đều đã có khai báo; 3 SDK thuộc danh sách Apple thiếu manifest riêng ở pin hiện tại (`Kingfisher 7.6.2`, `RealmSwift 10.36.0`, `RxSwift 6.5.0`) — ghi nhận trung thực ở GAP-1 (không nâng dependency trong lane này). |
| Follow-up 2 — Archive Privacy Report | **CLOSED (archive + tổng hợp 12 manifest)** / **GAP-3 (PDF Organizer GUI)** | Đã build archive `FlashcardApp-Production` (`arm64`, có ký, `ARCHIVE SUCCEEDED`), tổng hợp đầy đủ 12 `PrivacyInfo.xcprivacy` trong `.app` và ghi nhận cảnh báo; `xcodebuild` không có cờ CLI xuất PDF Organizer — đã ghi lệnh tái tạo + bước Organizer GUI ở GAP-3. |
| Follow-up 3 — Khai báo AdMob / Tracking / ASC | **CLOSED (bằng chứng code)** / **GAP-2 (console chủ app)** | Đã lập bảng trả lời App Store Connect App Privacy đầy đủ (gồm cả `Photos or Videos`, `GoogleSignIn 10.1.0`, đối chiếu xung đột `Device ID: Tracking=true` trong manifest GMA vs bản build không gọi ATT). Mọi mục cần console chủ app ghi rõ ở GAP-2. |
| STORE-06 — `NSMicrophoneUsageDescription` | **CLOSED** | Đã mô tả đủ voice search + shadowing cục bộ (`Info.plist:254`, `InfoPlist.xcstrings` vi/en/ja). |
| STORE-07 — `NSMotionUsageDescription` | **CLOSED** | Giữ cảm biến Loto, đã thêm purpose string (`Info.plist:256`, `InfoPlist.xcstrings` vi/en/ja). |

---

## 1. STORE-01 — `FlashcardApp/Resources/PrivacyInfo.xcprivacy` (First-party)

Đã có trong target app (Resources, `project.pbxproj:2148`, `plutil -lint` OK). App không có widget/extension trên nhánh này.

### Tracking
`NSPrivacyTracking = false`, `NSPrivacyTrackingDomains = []`. Code của app không gọi ATT/IDFA (xem Mục 4).

### Dữ liệu thu thập bởi code của app (→ backend `https://kiokoto.com/api`)
| Loại (`PrivacyInfo.xcprivacy`) | Linked | Tracking | Mục đích | Bằng chứng code |
| --- | --- | --- | --- | --- |
| `NSPrivacyCollectedDataTypeEmailAddress` | có | không | App Functionality | `NativeAuthAPI.swift:10-14,85` (`login(email:password:)`, `NativeProfile.email`); `AppleIDTokenProvider.swift:69` (`.email`) |
| `NSPrivacyCollectedDataTypeName` | có | không | App Functionality | `NativeAuthAPI.swift:12` (`NativeProfile.displayName`); `AppleIDTokenProvider.swift:69` (`.fullName`) |
| `NSPrivacyCollectedDataTypeUserID` | có | không | App Functionality | `NativeAuthAPI.swift:11` (`NativeProfile.id` UUID backend) |
| `NSPrivacyCollectedDataTypePhotosorVideos` | có | không | App Functionality | `CreateDeskViewController.swift:382-414` (`PHPickerViewController`) → `DeckPublishInteractor.swift:141-194` → `BJTLearnerAPI.swift:263-280` (`POST /api/media/presign-upload`, `PUT /api/media/upload/{assetId}` kèm Bearer token) |
| `NSPrivacyCollectedDataTypeOtherUserContent` | có | không | App Functionality | `BJTSyncAPI.swift:332` (`upsertDeck`), `BJTLearnerAPI.swift:284` (`createDeck`), `BJTBookmarkAPI.swift` (`toggle`), `BJTFlashcardLibraryAPI.swift:84` (`reportDeck`), `BJTScenarioAPI.swift:41-46` |
| `NSPrivacyCollectedDataTypeProductInteraction` | có | không | App Functionality, Analytics | Đánh giá/tiến độ gắn tài khoản (`Linked=true`, App Functionality): `BJTFlashcardLibraryAPI.swift:56` (`submitReview`), `BJTSyncAPI.swift:344` (`pushReviewAttempts`), `BJTReviewSyncAPI.swift:80`, `BJTGamificationAPI.swift:47` (`recordStreakActivity`), `BJTLessonAPI.swift:108`. Sự kiện dùng ẩn danh **tắt mặc định**, chỉ gửi khi bật trong Cài đặt (`Linked=false`, Analytics): `AnalyticsService.swift:8-40,77-113` (`POST /api/analytics/events`, session ephemeral không bearer/cookie). Gộp conservative `Linked=true` cho cả mục theo quy tắc ASC. |

Không khai trong first-party (có bằng chứng code):
- Ảnh quét từ điển (OCR): xử lý hoàn toàn trên máy bằng Vision (`TextRecognitionService.swift:55` `VNRecognizeTextRequest`, `DictionaryScanViewController.swift:159`), không tải lên server.
- Vị trí: đọc 1 lần khi người học yêu cầu, toạ độ không lưu và không gửi ra ngoài (`LifePlaceProvider.swift:4-6,76`); feed chỉ gửi `cityID` trong danh sách cố định (`BJTLifeFeedAPI.swift:27-35`).
- Âm thanh: ghi âm shadowing lưu tạm `.m4a` trên máy và xoá khi rời màn (`ShadowingPresenter.swift:69,144`); voice search dùng `SFSpeechRecognizer` của Apple, ưu tiên `requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition` (`SpeechRecognitionService.swift:86-89`).
- Diagnostics: MetricKit chỉ ghi tóm tắt cục bộ `Application Support/Metrics/summary.json`, không upload (`AnalyticsService.swift:167-216`).
- Gia tốc kế Loto: chỉ lấy mẫu cục bộ (`LotoMotionSampler.swift:13-16`).
- Purchases / Financial Info: không có StoreKit/IAP trong `FlashcardApp/` (`rg` xác nhận 0 dòng).

---

## 2. Audit đầy đủ 14 SDK bên thứ ba (SPM — `Package.resolved`)

Kiểm tra repo xác nhận không có CocoaPods (`Podfile`), Carthage (`Cartfile`), hay `.framework`/`.xcframework` vendored ngoài SPM.
Đối chiếu với danh sách SDK phổ biến bắt buộc manifest của Apple (`https://developer.apple.com/support/third-party-SDK-requirements/`, kiểm tra trực tiếp 2026-12-06) và quét symbol `nm -u` + `strings` trên từng object `.o` / static archive và binary `arm64` trong archive:

| # | Gói SPM & pin (`Package.resolved`) | Sản phẩm link vào app | Thuộc danh sách Apple? | Có `PrivacyInfo.xcprivacy` trong `.app`? | Chữ ký binary (XCFramework) | Symbol Required-Reason API thực tế | Khai báo phủ API |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | `alamofire` `5.12.2` | `Alamofire` | **Có** | Có (`Alamofire_Alamofire.bundle/PrivacyInfo.xcprivacy`) — nhưng `NSPrivacyAccessedAPITypes` để trống `[]` | Nguồn SPM | `SystemBootTime`: `_objc_msgSend$systemUptime` (`WebSocketRequest.swift:286,296`) | **Đã phủ** bởi app manifest (`35F9.1`) |
| 2 | `appauth-ios` `3.0.0` | `AppAuth`, `AppAuthCore` (transitive `GoogleSignIn`) | **Có** | Có (`AppAuth_AppAuth.bundle`, `AppAuth_AppAuthCore.bundle` — rỗng) | Nguồn SPM | Không có (`nm -u` = NONE) | Đủ (không dùng API) |
| 3 | `gtmappauth` `6.0.0` | `GTMAppAuth` (transitive `GoogleSignIn`) | **Có** | Có (`GTMAppAuth_GTMAppAuth.bundle` — rỗng) | Nguồn SPM | Không có (`nm -u` = NONE) | Đủ (không dùng API) |
| 4 | `gtm-session-fetcher` `5.3.1` | `GTMSessionFetcherCore` (transitive `GoogleSignIn`) | **Có** | Có (`GTMSessionFetcher_GTMSessionFetcherCore.bundle`) | Nguồn SPM | `UserDefaults`: `_OBJC_CLASS_$_NSUserDefaults` | **Đã phủ** bởi SDK (`CA92.1`) |
| 5 | `googlesignin-ios` `10.1.0` | `GoogleSignIn` | **Có** | Có (`GoogleSignIn_GoogleSignIn.bundle`) — khai `UserDefaults CA92.1` + **8 loại dữ liệu thu thập** (xem Mục 3 & 4) | Nguồn SPM | `UserDefaults`: `_OBJC_CLASS_$_NSUserDefaults` | **Đã phủ** bởi SDK (`CA92.1`) |
| 6 | `googleutilities` `8.1.5` | `GoogleUtilities-Environment`, `-Logger`, `-UserDefaults` (transitive) | **Có** | Có (3 bundle: `-Environment`, `-Logger`, `-UserDefaults`) | Nguồn SPM | `UserDefaults` (`-UserDefaults.o`) | **Đã phủ** bởi SDK (`C56D.1`, `1C8F.1`) |
| 7 | `kingfisher` `7.6.2` | `Kingfisher` | **Có** | **KHÔNG** (pin cũ; Kingfisher thêm manifest từ 7.11.0) | Nguồn SPM | `FileTimestamp`: `_NSFileCreationDate`, `_NSFileModificationDate`, `_NSURLContentModificationDateKey`, `_NSURLCreationDateKey` (`DiskStorage.swift:160,162,218,359,395,556-562`) | **Đã phủ API** bởi app manifest (`C617.1`); **GAP-1** cho manifest riêng của SDK |
| 8 | `realm-swift` `10.36.0` | `Realm`, `RealmSwift` | **Có** (`RealmSwift`) | **KHÔNG** (pin cũ; Realm thêm manifest từ 10.49+) | Nguồn SPM | Không có trực tiếp trong `Realm.o`/`RealmSwift.o` (gọi qua `RealmCore`) | **GAP-1** cho manifest riêng của SDK |
| 9 | `realm-core` `13.4.1` | `RealmCore` (transitive `realm-swift`) | Theo `RealmSwift` | **KHÔNG** (đi cùng `realm-swift` 10.36.0) | Nguồn SPM | `FileTimestamp`: `_stat`, `_fstat` (`util/file.cpp:712,850,1388,1524,1549,1567,1819`); `DiskSpace`: `_statvfs` (`util/file.cpp:1844`, `backup_restore.cpp:169`) | **Đã phủ API** bởi app manifest (`C617.1`, `E174.1`); **GAP-1** cho nâng pin |
| 10 | `rxswift` `6.5.0` | `RxSwift`, `RxCocoa`, `RxRelay` | **Có** (`RxSwift`, `RxCocoa`, `RxRelay`) | **KHÔNG** (pin cũ; RxSwift thêm manifest từ 6.7.0) | Nguồn SPM | Không có (`RxSwift.o`, `RxCocoa.o`, `RxCocoaRuntime.o`, `RxRelay.o` = NONE; source scan = NONE) | Không dùng Required-Reason API; **GAP-1** cho manifest riêng của SDK |
| 11 | `swift-package-manager-google-mobile-ads` `13.12.0` | `GoogleMobileAds` | Không nằm trong danh sách tên rút gọn nhưng có manifest + chữ ký | Có (`Frameworks/GoogleMobileAds.framework/PrivacyInfo.xcprivacy`) — 7 loại dữ liệu + 3 nhóm API | **Đã ký** (`TeamIdentifier=EQHXZ8M8AV`, lưu trong `Signatures/GoogleMobileAds.xcframework-ios.signature`) | `DiskSpace` (`_NSFileSystemFreeSize`, `_NSFileSystemSize`), `UserDefaults` (`_OBJC_CLASS_$_NSUserDefaults`), `SystemBootTime` | **Đã phủ** bởi SDK (`35F9.1`, `CA92.1`, `E174.1`) |
| 12 | `swift-package-manager-google-user-messaging-platform` `3.1.0` | `GoogleUserMessagingPlatform` | Không nằm trong danh sách tên rút gọn nhưng có manifest + chữ ký | Có (`Frameworks/UserMessagingPlatform.framework/PrivacyInfo.xcprivacy`) — 3 loại dữ liệu + 1 nhóm API | **Đã ký** (`TeamIdentifier=EQHXZ8M8AV`, lưu trong `Signatures/UserMessagingPlatform.xcframework-ios.signature`) | `UserDefaults` (`_OBJC_CLASS_$_NSUserDefaults`) | **Đã phủ** bởi SDK (`CA92.1`) |
| 13 | `app-check` `12.0.0` | `AppCheckCore` (transitive `GoogleSignIn`) | Không | **KHÔNG** | Nguồn SPM | `UserDefaults` qua `GULUserDefaults` (`AppCheckCoreAppAttestKeyIDStorage.swift:36-40`, `AppCheckCoreDebugProvider.swift:142-231`) | **Đã phủ** bởi `GoogleUtilities-UserDefaults` (`C56D.1`, `1C8F.1`) và app manifest (`CA92.1`) |
| 14 | `interop-ios-for-google-sdks` `101.0.0` | Header/protocol interop (transitive) | Không | **KHÔNG** | Nguồn SPM | Không có (header-only, không có `.o` hay symbol) | Đủ (không có code/API) |

### Đối chiếu toàn bộ symbol Required-Reason API trên binary `arm64` Release của Archive
Quét `nm -u` + `strings` trên `FlashcardApp-Production.xcarchive/Products/Applications/FlashcardApp.app/FlashcardApp` (`arm64`):
- **FileTimestamp**: `_NSFileCreationDate`, `_NSFileModificationDate`, `_NSURLContentModificationDateKey`, `_NSURLCreationDateKey` (Kingfisher), `_stat`, `_fstat` (RealmCore) → **đã khai `C617.1`** trong app manifest.
- **DiskSpace**: `_statvfs` (RealmCore), `_NSFileSystemFreeSize`, `_NSFileSystemSize` (GoogleMobileAds) → **đã khai `E174.1`** trong cả app manifest và GMA manifest.
- **SystemBootTime**: `systemUptime` (Alamofire `WebSocketRequest.swift`, GoogleMobileAds) → **đã khai `35F9.1`** trong cả app manifest và GMA manifest. Không có `mach_absolute_time`.
- **UserDefaults**: `_OBJC_CLASS_$_NSUserDefaults`, `_NSUserDefaultsDidChangeNotification` (app code + GMA + UMP + GoogleSignIn + GTMSessionFetcher + GoogleUtilities) → **đã khai `CA92.1`** (app/GMA/UMP/GoogleSignIn/GTMSessionFetcher) và `C56D.1`, `1C8F.1` (GoogleUtilities).
- **ActiveKeyboards**: **KHÔNG CÓ** (`activeInputModes` = 0 trong cả app và toàn bộ SDK).
- **Code target app (`FlashcardApp.build`)**: không gọi bất kỳ API FileTimestamp / DiskSpace / SystemBootTime / ActiveKeyboards nào (chỉ dùng `UserDefaults`). Loto dùng `DispatchTime.now().uptimeNanoseconds` và `CACurrentMediaTime()` (không thuộc danh sách Apple, `LotoPresenter.swift:95-101`).

---

## 3. Archive & Privacy Report (`FlashcardApp-Production`, `arm64`, Release)

### Kết quả build Archive (2026-12-06)
Lệnh đã chạy thành công trên máy này (Xcode `27.2` / `27B48`):
```sh
xcodebuild archive \
  -project FlashcardApp.xcodeproj \
  -scheme FlashcardApp-Production \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath /tmp/storepriv-archive/FlashcardApp-Production.xcarchive \
  -derivedDataPath /tmp/storepriv-archive-dd \
  -clonedSourcePackagesDirPath /tmp/storepriv-dd/SourcePackages \
  -skipPackageUpdates
```
- **Kết quả**: `** ARCHIVE SUCCEEDED **` (`EXIT=0`).
- **Thông tin archive**: `CFBundleIdentifier = com.ds.FlashcardApp`, `CFBundleShortVersionString = 1.0`, `CFBundleVersion = 1`, `Architectures = [arm64]`, `Team = VFGNZ488T7`, `SigningIdentity = Apple Development: Nguyen Thanh (SP5T3XUS3M)`.
- **Validation**: `builtin-validationUtility ... -validate-for-store` chạy thành công.
- **Signatures**: `Signatures/GoogleMobileAds.xcframework-ios.signature` và `Signatures/UserMessagingPlatform.xcframework-ios.signature` đều có trong archive.
- **Cảnh báo trong log archive**: **0 cảnh báo privacy / manifest / signing**. Cảnh báo duy nhất là `appintentsmetadataprocessor: warning: Metadata extraction skipped, no AppIntents.framework dependency found` (vô hại, app không dùng AppIntents).

### Nội dung Privacy Report tổng hợp từ 12 `PrivacyInfo.xcprivacy` trong Archive
> **Lưu ý kỹ thuật**: `xcodebuild` / `altool` / `ipatool` của Apple **không cung cấp cờ CLI** để xuất file PDF của "Generate Privacy Report" — thao tác xuất PDF chỉ tồn tại trên GUI **Xcode Organizer**. Bảng dưới đây được tổng hợp trực tiếp bằng script đọc toàn bộ **12 file `PrivacyInfo.xcprivacy`** nằm trong `.xcarchive/Products/Applications/FlashcardApp.app/` (cùng dữ liệu đầu vào mà Xcode Organizer hợp nhất khi bấm Generate Privacy Report). Xem GAP-3 để xuất PDF đối chiếu trực quan trong Organizer.

12 manifest được đóng gói trong `FlashcardApp.app`:
1. `PrivacyInfo.xcprivacy` (app — 6 data types, 4 API categories)
2. `Frameworks/GoogleMobileAds.framework/PrivacyInfo.xcprivacy` (7 data types, 3 API categories)
3. `Frameworks/UserMessagingPlatform.framework/PrivacyInfo.xcprivacy` (3 data types, 1 API category)
4. `GoogleSignIn_GoogleSignIn.bundle/PrivacyInfo.xcprivacy` (8 data types, 1 API category)
5. `GTMSessionFetcher_GTMSessionFetcherCore.bundle/PrivacyInfo.xcprivacy` (0 data types, 1 API category)
6. `GoogleUtilities_GoogleUtilities-Environment.bundle/PrivacyInfo.xcprivacy` (0 data types, 1 API category)
7. `GoogleUtilities_GoogleUtilities-UserDefaults.bundle/PrivacyInfo.xcprivacy` (0 data types, 1 API category)
8. `GoogleUtilities_GoogleUtilities-Logger.bundle/PrivacyInfo.xcprivacy` (rỗng)
9. `Alamofire_Alamofire.bundle/PrivacyInfo.xcprivacy` (rỗng)
10. `AppAuth_AppAuth.bundle/PrivacyInfo.xcprivacy` (rỗng)
11. `AppAuth_AppAuthCore.bundle/PrivacyInfo.xcprivacy` (rỗng)
12. `GTMAppAuth_GTMAppAuth.bundle/PrivacyInfo.xcprivacy` (rỗng)

**Tracking (cấp file)**: `NSPrivacyTracking = false` ở mọi manifest có khai báo; `NSPrivacyTrackingDomains = []`.
**Cảnh báo quan trọng khi đối chiếu**: `GoogleMobileAds.framework/PrivacyInfo.xcprivacy` đặt `NSPrivacyCollectedDataTypeTracking = true` cho `Device ID` (mục đích quảng cáo/analytics) — xem giải thích chi tiết ở Mục 4!

**Tổng hợp 15 loại dữ liệu thu thập (union của 12 manifest trong archive):**
| Loại dữ liệu (`NSPrivacyCollectedDataType`) | Linked (union) | Tracking (union) | Mục đích (union) | Nguồn manifest trong archive |
| --- | --- | --- | --- | --- |
| `EmailAddress` | Có | Không | App Functionality | App, GoogleSignIn |
| `Name` | Có | Không | App Functionality | App, GoogleSignIn |
| `PhoneNumber` | Có | Không | App Functionality | **GoogleSignIn** (xem lưu ý scope bên dưới) |
| `UserID` | Có | Không | App Functionality, Analytics | App (AppFunc), GoogleSignIn (AppFunc, Analytics) |
| `DeviceID` | Có | **Có (từ GMA)** | Third-Party Ads, Developer Ads, Analytics | **GoogleMobileAds (`Tracking=true`)**, GoogleSignIn (`Tracking=false`, Analytics) |
| `PhotosorVideos` | Có | Không | App Functionality | App (`DeckPublishInteractor`) |
| `OtherUserContent` | Có | Không | App Functionality | App |
| `ProductInteraction` | Có | Không | App Functionality, Analytics, Third-Party Ads, Developer Ads | App, GoogleMobileAds, UMP (`Linked=false`) |
| `AdvertisingData` | Có | Không | Third-Party Ads, Developer Ads, Analytics | GoogleMobileAds |
| `OtherUsageData` | Có | Không | Analytics | **GoogleSignIn** |
| `CoarseLocation` | Có | Không | App Functionality, Analytics, Third-Party Ads, Developer Ads | GoogleMobileAds, GoogleSignIn, UMP (`Linked=false`) |
| `CrashData` | Không | Không | Analytics | GoogleMobileAds |
| `PerformanceData` | Không | Không | App Functionality, Analytics, Third-Party Ads, Developer Ads | GoogleMobileAds, UMP |
| `OtherDiagnosticData` | Không | Không | Analytics, Third-Party Ads, Developer Ads | GoogleMobileAds |
| `OtherDataTypes` | Có | Không | App Functionality, Analytics | **GoogleSignIn** |

**Tổng hợp 4 nhóm Required-Reason API trong archive:**
| Category | Reasons | Nguồn manifest |
| --- | --- | --- |
| `NSPrivacyAccessedAPICategoryUserDefaults` | `CA92.1`, `C56D.1`, `1C8F.1` | App, GMA, UMP, GoogleSignIn, GTMSessionFetcher (`CA92.1`); GoogleUtilities-Environment (`C56D.1`); GoogleUtilities-UserDefaults (`1C8F.1`, `C56D.1`) |
| `NSPrivacyAccessedAPICategoryFileTimestamp` | `C617.1` | App (phủ Kingfisher + RealmCore) |
| `NSPrivacyAccessedAPICategoryDiskSpace` | `E174.1` | App (phủ RealmCore), GMA |
| `NSPrivacyAccessedAPICategorySystemBootTime` | `35F9.1` | App (phủ Alamofire), GMA |

---

## 4. STORE-02 — Bằng chứng AdMob / ATT / IDFA và bảng trả lời App Store Connect App Privacy

### Bằng chứng từ code & binary `arm64` Release
1. **Không có ATT / IDFA trong code app**:
   - `rg` trên toàn bộ `FlashcardApp/` cho `AppTrackingTransparency`, `ATTrackingManager`, `AdSupport`, `ASIdentifierManager`, `advertisingIdentifier`, `identifierForVendor`, `NSUserTrackingUsageDescription`: **0 kết quả**.
   - `FlashcardApp/Info.plist` **không có** `NSUserTrackingUsageDescription` → app không thể hiển thị hộp thoại ATT; trạng thái hệ thống luôn `.notDetermined`, iOS trả IDFA `00000000-0000-0000-0000-000000000000`.
   - Binary `arm64` Release trong archive link `AdSupport.framework` và chứa `_OBJC_CLASS_$_ASIdentifierManager` cùng chuỗi `ATTrackingManager`, `advertisingIdentifier`, `requestTrackingAuthorizationWithCompletionHandler:` — toàn bộ đến từ `GoogleMobileAds.xcframework` (static archive `13.12.0`). Code app không gọi bất kỳ API nào trong số này.
2. **Khởi tạo quảng cáo & UMP**:
   - `FlashcardApp/Services/AdsService.swift:18-24,39-71`: gọi `ConsentInformation.shared.requestConsentInfoUpdate(with: RequestParameters())` và `ConsentForm.loadAndPresentIfRequired(from:)` trước khi khởi động quảng cáo; cài đặt quyền riêng tư quảng cáo mở qua `presentPrivacyOptions(from:)` (`AdsService.swift:73-84`).
   - `FlashcardApp/Services/AdsService.swift:86-91`: chỉ gọi `MobileAds.shared.start()` khi `ConsentInformation.shared.canRequestAds == true`; đặt `maxAdContentRating = .general`. Không đặt extra `npa=1`, không đặt `tagForChildDirectedTreatment`/`tagForUnderAgeOfConsent`.
   - `FlashcardApp/Services/AdsService.swift:159-160`: tải banner thích ứng bằng `banner.load(Request())` mặc định.
   - `FlashcardApp/Info.plist:22-227`: cấu hình `GADApplicationIdentifier`, `AdMobBannerUnitID` và `SKAdNetworkItems` (50 ID cho SKAdNetwork attribution — hoạt động không cần ATT).
3. **Google Sign-In**:
   - `FlashcardApp/Services/GoogleIDTokenProvider.swift:96-100`: chỉ gọi `GIDSignIn.sharedInstance.signIn(withPresenting:)` với cấu hình mặc định (không truyền `additionalScopes`, không yêu cầu scope số điện thoại/Drive/Calendar), lấy ID token một lần trao đổi với `POST /api/auth/google` (`NativeAuthAPI.swift:92-98`), rồi gọi ngay `signIn.signOut()` để không giữ phiên Google trong Keychain.
   - Tuy nhiên `GoogleSignIn_GoogleSignIn.bundle/PrivacyInfo.xcprivacy` (SDK `10.1.0`) khai báo superset 8 loại dữ liệu (gồm `PhoneNumber`, `OtherDataTypes`, `OtherUsageData`, `DeviceID`, `CoarseLocation` ngoài `Name`/`EmailAddress`/`UserID`) vì SDK dùng chung cho mọi app và trang đăng nhập Google có thể xử lý xác minh tài khoản/chống gian lận.

### Bảng trả lời App Store Connect ▸ App Privacy (gắn từng dòng với bằng chứng code)

> **Quyết định quan trọng về Tracking (bắt buộc xác nhận trước khi bấm Publish trên ASC — xem GAP-2.1):**
> - **Cấu hình code hiện tại (không có ATT)**: Chọn **"No" cho Tracking ở tất cả các loại dữ liệu (Data Used to Track You = không có)**. Nếu chọn "Yes" trên ASC mà app không có hộp thoại ATT (`NSUserTrackingUsageDescription`), Apple App Review sẽ từ chối theo Guideline 5.1.2(i).
> - **Điều kiện để khai "No" hợp lệ với Google AdMob**: chủ app phải xác nhận trên **AdMob console** rằng cấu hình iOS 14+ / mediation không thực hiện cross-app tracking ngoài ATT (ví dụ: không bật đối tác mediation yêu cầu IDFA, tôn trọng trạng thái không có ATT / Limited Ads hoặc Non-Personalized Ads). Nếu chủ app muốn quảng cáo cá nhân hoá dựa trên IDFA hoặc bật mediation tracking → **phải** thêm luồng ATT (`NSUserTrackingUsageDescription` vi/en/ja + `ATTrackingManager.requestTrackingAuthorization`), rồi đổi **Device ID** (và các loại dữ liệu đối tác dùng để track) sang **Used to Track You = Yes**.

#### A. Data Used to Track You
- **Không chọn loại nào** *(với cấu hình không có ATT hiện tại — phụ thuộc xác nhận AdMob console ở GAP-2.1; lưu ý manifest GMA `13.12.0` mặc định gắn `Tracking=true` cho `Device ID`)*.

#### B. Data Linked to You
| Mục trên App Store Connect | Mục đích (Purposes) | Nguồn & bằng chứng code / manifest |
| --- | --- | --- |
| **Contact Info ▸ Email Address** | App Functionality | First-party: `NativeAuthAPI.swift:13,85`, `AppleIDTokenProvider.swift:69`; SDK: `GoogleSignIn` manifest |
| **Contact Info ▸ Name** | App Functionality | First-party: `NativeAuthAPI.swift:12`, `AppleIDTokenProvider.swift:69`; SDK: `GoogleSignIn` manifest |
| **Contact Info ▸ Phone Number** *(xem ghi chú GoogleSignIn)* | App Functionality | **Chỉ có trong `GoogleSignIn 10.1.0` manifest** (`GoogleSignIn_GoogleSignIn.bundle/PrivacyInfo.xcprivacy`). App không gọi scope phone (`GoogleIDTokenProvider.swift:96-100`). Khai nếu muốn khớp 100% Privacy Report của GoogleSignIn; có thể bỏ nếu chủ app xác nhận không thu thập SĐT (nhưng cần sẵn sàng giải thích nếu Review hỏi đối chiếu Privacy Report). |
| **Identifiers ▸ User ID** | App Functionality, Analytics | First-party: `NativeAuthAPI.swift:11` (AppFunc); SDK: `GoogleSignIn 10.1.0` manifest (AppFunc, Analytics) |
| **Identifiers ▸ Device ID** | Third-Party Advertising, Developer's Advertising or Marketing, Analytics | SDK: `GoogleMobileAds 13.12.0` manifest (`AdsService.swift:89-90,160`) + `GoogleSignIn 10.1.0` manifest (`GoogleIDTokenProvider.swift:98`) |
| **User Content ▸ Photos or Videos** | App Functionality | First-party: `CreateDeskViewController.swift:382-414` (`PHPickerViewController`) → `DeckPublishInteractor.swift:141-194` → `BJTLearnerAPI.swift:263-280` (`PUT /api/media/upload/{assetId}`) |
| **User Content ▸ Other User Content** | App Functionality | First-party: `BJTSyncAPI.swift:332`, `BJTLearnerAPI.swift:284`, `BJTBookmarkAPI.swift`, `BJTFlashcardLibraryAPI.swift:84`, `BJTScenarioAPI.swift:41-46` |
| **Usage Data ▸ Product Interaction** | App Functionality, Analytics, Third-Party Advertising, Developer's Advertising or Marketing | First-party: `BJTFlashcardLibraryAPI.swift:56`, `BJTSyncAPI.swift:344`, `BJTReviewSyncAPI.swift:80`, `BJTGamificationAPI.swift:47`, `BJTLessonAPI.swift:108` (Linked, AppFunc); `AnalyticsService.swift:8-40,77-113` (unlinked opt-in, Analytics). SDK: `GoogleMobileAds 13.12.0` (Linked, Ads+Analytics), `UMP 3.1.0` (unlinked, AppFunc). |
| **Usage Data ▸ Advertising Data** | Third-Party Advertising, Developer's Advertising or Marketing, Analytics | SDK: `GoogleMobileAds 13.12.0` manifest (`AdsService.swift:89-90,160`) |
| **Usage Data ▸ Other Usage Data** *(từ GoogleSignIn)* | Analytics | SDK: `GoogleSignIn 10.1.0` manifest (`GoogleSignIn_GoogleSignIn.bundle/PrivacyInfo.xcprivacy`) |
| **Location ▸ Coarse Location** | Third-Party Advertising, Developer's Advertising or Marketing, Analytics, App Functionality | SDK: `GoogleMobileAds 13.12.0` (Linked, Ads+Analytics), `GoogleSignIn 10.1.0` (Linked, AppFunc), `UMP 3.1.0` (unlinked, AppFunc). First-party không gửi toạ độ (`LifePlaceProvider.swift:4-6`). |
| **Other Data ▸ Other Data Types** *(từ GoogleSignIn)* | App Functionality, Analytics | SDK: `GoogleSignIn 10.1.0` manifest (`GoogleSignIn_GoogleSignIn.bundle/PrivacyInfo.xcprivacy`) |

#### C. Data Not Linked to You
| Mục trên App Store Connect | Mục đích (Purposes) | Nguồn & bằng chứng code / manifest |
| --- | --- | --- |
| **Diagnostics ▸ Crash Data** | Analytics | SDK: `GoogleMobileAds 13.12.0` manifest (`AdsService.swift:90`). First-party MetricKit chỉ lưu trên máy (`AnalyticsService.swift:167-216`). |
| **Diagnostics ▸ Performance Data** | Third-Party Advertising, Developer's Advertising or Marketing, Analytics, App Functionality | SDK: `GoogleMobileAds 13.12.0` manifest + `UMP 3.1.0` manifest (`AdsService.swift:19-20,90`) |
| **Diagnostics ▸ Other Diagnostic Data** | Third-Party Advertising, Developer's Advertising or Marketing, Analytics | SDK: `GoogleMobileAds 13.12.0` manifest (`AdsService.swift:90`) |

*(Lưu ý: Nếu mục nào xuất hiện ở cả Linked và Not Linked — ví dụ `Coarse Location`, `Product Interaction` — trên App Store Connect chỉ khai ở **Data Linked to You** theo chuẩn Apple.)*

---

## 5. STORE-06 & STORE-07 (đã đóng ở `670ef32`, kiểm chứng lại)

- **STORE-06 — Micro**: `NSMicrophoneUsageDescription` (`FlashcardApp/Info.plist:254`, `InfoPlist.xcstrings` vi/en/ja) mô tả cả voice search (không lưu âm thanh) và shadowing (ghi để nghe lại, chỉ lưu trên máy, xoá khi rời màn — `ShadowingRecorder.swift:10-29`, `ShadowingPresenter.swift:69,144`).
- **STORE-07 — Gia tốc kế**: Giữ cảm biến (được dùng thật trong `LotoLabView.spinTapped()` → `LotoMotionSampler.swift:13-16`), đã có `NSMotionUsageDescription` (`FlashcardApp/Info.plist:256`, `InfoPlist.xcstrings` vi/en/ja).

---

## 6. GAPs trung thực cần chủ app / lane riêng xử lý (KHÔNG bịa dữ liệu)

### GAP-1 — Nâng pin 3 SDK thuộc danh sách Apple thiếu `PrivacyInfo.xcprivacy` riêng (lane dependency riêng)
- **Thực trạng**: `Kingfisher 7.6.2`, `RealmSwift/Realm 10.36.0 (+ realm-core 13.4.1)` và `RxSwift/RxCocoa/RxRelay 6.5.0` đều nằm trong danh sách commonly-used SDKs của Apple nhưng pin hiện tại chưa kèm `PrivacyInfo.xcprivacy`.
- **Rủi ro App Store**: Dù toàn bộ Required-Reason API của chúng (`FileTimestamp C617.1`, `DiskSpace E174.1`) đã được phủ trong `FlashcardApp/Resources/PrivacyInfo.xcprivacy` (nên không dính ITMS-91053), khi upload lên App Store Connect Apple vẫn kiểm **ITMS-91061** (thiếu manifest riêng của SDK trong danh sách) đối với các SDK phổ biến.
- **Lý do chưa sửa ở lane này**: Guardrail cấm đổi dependency ở lane privacy; đặc biệt nâng `realm-swift` (`10.36.0` → `10.49+`) thay đổi định dạng file Realm, bắt buộc có lane riêng kèm migration + upgrade-fixture test (`AGENTS.md` §7). `Kingfisher` cần `>= 7.11.0`, `RxSwift` cần `>= 6.7.0`.

### GAP-2 — Xác nhận ngoài repo (chủ app thực hiện trên Console / Backend)
1. **AdMob console (bắt buộc trước khi nộp)**: Kiểm tra chế độ quảng cáo cá nhân hoá, danh sách mediation partners, và cài đặt iOS 14+ / Limited Ads. Nếu bật mediation hoặc muốn IDFA personalized ads → phải thêm luồng ATT (`NSUserTrackingUsageDescription` vi/en/ja + `ATTrackingManager`) và chuyển `Device ID` sang **Data Used to Track You = Yes**.
2. **Backend `kiokoto.com/api`**:
   - Xác nhận có lưu log truy vấn `GET /api/search?q=...` (`BJTSearchAPI.swift:47-49`) gắn tài khoản/IP không — nếu có lưu gắn người dùng, bổ sung **Search History** (Linked, App Functionality) vào ASC và `PrivacyInfo.xcprivacy`.
   - Xác nhận chính sách lưu giữ bảng `analytics.analytics_event` và cập nhật trang Chính sách quyền riêng tư trên `kiokoto.com` (xem `docs/privacy/usage-analytics.md` & `docs/privacy/admob-release-draft.md`).
3. **App Store Connect console**: Chủ app nhập trực tiếp bảng Mục 4 vào **App Privacy** (hồ sơ Apple ID `6833736696`, bundle `com.ds.FlashcardApp`), rà soát lại **Age Rating** (UGC + quảng cáo + Loto), và publish.

### GAP-3 — Xuất PDF Privacy Report từ Xcode Organizer GUI (kiểm chứng trực quan của chủ app)
- **Lý do**: `xcodebuild` không có lệnh CLI xuất PDF Privacy Report (Apple chỉ hỗ trợ thao tác này trong GUI **Xcode Organizer**).
- **Lệnh chính xác để chủ app tạo archive thẳng vào Organizer và xuất PDF**:
```sh
ARCHIVE_DIR="$HOME/Library/Developer/Xcode/Archives/$(date +%Y-%m-%d)"
mkdir -p "$ARCHIVE_DIR"
xcodebuild archive \
  -project FlashcardApp.xcodeproj \
  -scheme FlashcardApp-Production \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$ARCHIVE_DIR/FlashcardApp-Production.xcarchive"
open -a Xcode "$ARCHIVE_DIR/FlashcardApp-Production.xcarchive"
```
Sau đó trong **Xcode ▸ Window ▸ Organizer ▸ Archives**: chuột phải `FlashcardApp-Production` ▸ **Generate Privacy Report...**, lưu PDF và đối chiếu với bảng 15 loại dữ liệu & 4 nhóm API ở Mục 3.

---

## 7. Kiểm chứng đã chạy (2026-12-06)
- `plutil -lint FlashcardApp/Resources/PrivacyInfo.xcprivacy`: **OK**.
- `sh scripts/tests/environment-validation.sh`: **26/26 passed**.
- `xcodebuild archive` (`FlashcardApp-Production`, `Release`, `generic/platform=iOS`, `arm64`, có ký): **`ARCHIVE SUCCEEDED`**, `builtin-validationUtility -validate-for-store` qua, 0 cảnh báo privacy.
- Full unit test suite (`xcodebuild test -scheme FlashcardApp-Local -only-testing:FlashcardAppTests -parallel-testing-enabled NO`, Simulator `iPhone 17e` `B62FF190-C72B-45A1-B608-A2D6F7ED5D3E`):
  - **1649 executed, 1633 passed, 14 skipped** (`LiveProductionContractTests` opt-in không có live token).
  - Các suite liên quan trực tiếp đều **100% PASS**: `LocalizationTests` (12/12, gồm `test_everyPermissionPromptHasAPurposeInAllThreeLanguages` và `test_privacyManifestDeclaresTrackingCollectedDataAndRequiredReasons` có kiểm `NSPrivacyCollectedDataTypePhotosorVideos` + đủ 4 nhóm API), `AdsServiceTests` (3/3), `AnalyticsServiceTests` (4/4), `BJTAnalyticsAPITests` (1/1).
  - **2 failure có sẵn từ base `061d0e6` (không liên quan privacy, không sửa ngoài phạm vi)**: `TodayDayJourneyTests.test_adversarial_failedProgressReadMustNotDisplayDayJourneyZeros` và `TodayDayJourneyTests.test_adversarial_userWithZeroDueTwoCardDeckNeverShowsFabricatedFiveCardCount`.
