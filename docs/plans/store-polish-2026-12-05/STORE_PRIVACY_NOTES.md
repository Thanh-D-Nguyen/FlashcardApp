# STORE-PRIVACY — bằng chứng và khai báo App Store Connect (2026-12-05)

Lane: `store-privacy-2026-12-05`, base `061d0e6`. Phạm vi: STORE-01, 02, 06, 07 trong `AUDIT.md`.
Bằng chứng binary lấy từ build `FlashcardApp-Production` Release cho iOS Simulator (arm64 slice) bằng `nm -u`/`strings`
trên executable và các object SPM (`/tmp/storepriv-dd`). Đây **không** phải archive thiết bị; Privacy Report của
Organizer chưa chạy (cần archive có ký, chỉ có trong Xcode Organizer) — xem GAP-1.

## STORE-01 — `FlashcardApp/Resources/PrivacyInfo.xcprivacy`

Đã có trong target app (Resources, `project.pbxproj:2148`). App không có widget/extension ở base này.

### Tracking
`NSPrivacyTracking = false`, `NSPrivacyTrackingDomains = []`. Code của app không gọi ATT/IDFA (xem STORE-02).

### Dữ liệu thu thập (code của app → backend `https://kiokoto.com/api`)
| Loại | Linked | Tracking | Mục đích | Bằng chứng |
| --- | --- | --- | --- | --- |
| Email Address | có | không | App Functionality | `NativeAuthAPI.swift` `login(email:password:)`, `NativeProfile.email` (dòng 10-14) |
| Name | có | không | App Functionality | `NativeProfile.displayName`; server lấy từ tài khoản email/Google/Apple |
| User ID | có | không | App Functionality | `NativeProfile.id` (UUID backend) |
| Other User Content | có | không | App Functionality | bộ thẻ `BJTSyncAPI.upsertDeck` (:330), bookmark `BJTBookmarkAPI.toggle`, báo cáo bộ thẻ `BJTFlashcardLibraryAPI.reportDeck` (:80) |
| Product Interaction | có | không | App Functionality, Analytics | đánh giá thẻ `submitReview` (:52), `pushReviewAttempts` (:341), streak `recordStreakActivity` (:41); sự kiện dùng ẩn danh **chỉ khi bật** trong Cài đặt `AnalyticsService.swift` (không gắn token/cookie) |

Không khai (có lý do từ code):
- Ảnh quét: OCR trên máy, không tải lên (`DictionaryScanViewController.swift:159`, không có API upload trong module).
- Vị trí: đọc một lần, toạ độ không gửi đi (`LifePlaceProvider.swift:1-6`); feed chỉ gửi `cityID` của danh sách cố định do người học chọn (`BJTLifeFeedAPI.swift:27-28`).
- Ghi âm shadowing: file m4a tạm trên máy, xoá khi rời màn (`ShadowingPresenter.swift` `removeItem(at: directory)`). Giọng nói voice search do Speech framework của Apple xử lý.
- Diagnostics: MetricKit chỉ lưu tóm tắt cục bộ (`AnalyticsService.swift` `LocalMetricsCollector`), không gửi.
- Gia tốc kế Loto: chỉ dùng trong máy (`LotoMotionSampler.swift`).

Dữ liệu do SDK thu thập (Google Mobile Ads, UMP) nằm trong manifest của chính SDK và được Privacy Report gộp; phải khai trên App Store Connect — xem STORE-02.

### Required-reason API (đối chiếu symbol thực tế)
| Category | Reason | Nguồn trong executable app |
| --- | --- | --- |
| UserDefaults | CA92.1 | code app (32 file Swift, ví dụ `UserDefaultsAnalyticsConsent`, `DictionaryHistoryStore`) |
| FileTimestamp | C617.1 | Kingfisher 7.6.2 (`_NSFileCreationDate`, `_NSFileModificationDate`, `_NSURLContentModificationDateKey`, `_NSURLCreationDateKey` — hạn cache ảnh trong container); RealmCore 13.4.1 (`_stat`, `_fstat` — file Realm trong container, `util/file.cpp:1798-1822`) |
| DiskSpace | E174.1 | RealmCore (`_statvfs`, `File::get_free_space` — kiểm còn đủ chỗ trước khi ghi bản backup, `backup_restore.cpp:169`) |
| SystemBootTime | 35F9.1 | Alamofire 5.12.2 (`ProcessInfo.systemUptime` đo thời gian ping WebSocket trong app, `WebSocketRequest.swift:286-296`; manifest của Alamofire để trống) |

Code của app **không** gọi API nào khác trong danh sách: không có file timestamp/disk space/`systemUptime`/`mach_absolute_time`/`activeInputModes` trong các object của target app. Loto dùng `DispatchTime.now().uptimeNanoseconds` và `CACurrentMediaTime()` (không thuộc danh sách symbol Apple) làm entropy cục bộ, không gửi ra ngoài (`LotoPresenter.swift:95-101`) → giữ nguyên.
Google Mobile Ads tự khai SystemBootTime 35F9.1, UserDefaults CA92.1, DiskSpace E174.1; UMP khai UserDefaults CA92.1.

### GAP-1 — SDK trong danh sách Apple chưa có manifest ở pin hiện tại
Không có `PrivacyInfo.xcprivacy` trong checkout: **Kingfisher 7.6.2**, **RealmSwift/Realm 10.36.0 (+ realm-core 13.4.1)**, **RxSwift / RxCocoa / RxRelay 6.5.0**
(`Package.resolved`). Manifest app ở trên phủ các symbol mà các SDK này đưa vào executable, nhưng Apple vẫn yêu cầu bản thân SDK
trong danh sách có manifest. Việc đổi pin (nhất là Realm: đổi format file, phải có migration/fixture test) thuộc lane release riêng theo AUDIT.
Ngoài danh sách Apple nhưng cũng thiếu manifest: app-check (AppCheckCore 12.0.0), interop-ios-for-google-sdks.
Còn phải: archive có ký → Organizer ▸ Generate Privacy Report, xác nhận không còn cảnh báo.

## STORE-02 — Tracking / quảng cáo

### Bằng chứng
- Không có ATT trong code app: không `import AppTrackingTransparency`/`AdSupport`, không `ATTrackingManager`, không `advertisingIdentifier` trong `FlashcardApp/` (rg); `project.pbxproj` không link hai framework này trực tiếp.
- `Info.plist` **không** có `NSUserTrackingUsageDescription` → app không thể hiện hộp thoại ATT; trạng thái luôn `notDetermined`, iOS trả IDFA toàn số 0.
- Executable có link `AdSupport.framework` và chứa chuỗi `ATTrackingManager`, `advertisingIdentifier`, `requestTrackingAuthorizationWithCompletionHandler:` — đến từ Google Mobile Ads 13.12.0 (link tĩnh; cùng chuỗi có trong `GoogleMobileAds.framework`). Không có code app gọi chúng.
- `AdsService.swift:18-36,86-91`: hỏi UMP (`requestConsentInfoUpdate`, `loadAndPresentIfRequired`), chỉ `MobileAds.shared.start()` khi `canRequestAds`; `maxAdContentRating = .general`. Không đặt `npa`/extras, không `tagForChildDirectedTreatment`/`tagForUnderAgeOfConsent`. Banner: `Request()` mặc định (`AdsService.swift:158`).
- `Info.plist:22` `GADApplicationIdentifier`, `:27` `SKAdNetworkItems` (50 ID) — dùng cho SKAdNetwork attribution (không cần ATT).
- Manifest GMA 13.12.0 (`GoogleMobileAds.framework/PrivacyInfo.xcprivacy`): không có `NSPrivacyTracking`/tracking domains ở cấp file; loại dữ liệu: Device ID (linked, **tracking = true**), Coarse Location (linked), Advertising Data (linked), Product Interaction (linked), Performance Data, Crash Data, Other Diagnostic Data (not linked); mục đích Third-Party Advertising, Developer's Advertising, Analytics (Crash: Analytics).
- Manifest UMP 3.1.0: Coarse Location, Performance Data, Product Interaction — not linked, App Functionality.

### Kết luận từ code
Bản build hiện tại **không yêu cầu ATT và không đọc được IDFA**, nên app không tracking qua IDFA theo định nghĩa của Apple.
Không thêm ATT flow (chỉ thêm khi thật sự tracking — AUDIT STORE-02).

### Khai báo App Store Connect (chủ app nhập)
**Data Used to Track You: không khai loại nào** (với cấu hình hiện tại). Không cần trả lời ATT.

Data Linked to You:
| Loại | Mục đích |
| --- | --- |
| Contact Info ▸ Email Address | App Functionality |
| Contact Info ▸ Name | App Functionality |
| Identifiers ▸ User ID | App Functionality |
| Identifiers ▸ Device ID (GMA) | Third-Party Advertising, Developer's Advertising or Marketing, Analytics |
| User Content ▸ Other User Content | App Functionality |
| Usage Data ▸ Product Interaction | App Functionality, Analytics, Third-Party Advertising, Developer's Advertising or Marketing |
| Usage Data ▸ Advertising Data (GMA) | Third-Party Advertising, Developer's Advertising or Marketing, Analytics |
| Location ▸ Coarse Location (GMA linked; UMP not linked) | Third-Party Advertising, Developer's Advertising or Marketing, Analytics, App Functionality |

Data Not Linked to You:
| Loại | Mục đích |
| --- | --- |
| Diagnostics ▸ Crash Data (GMA) | Analytics |
| Diagnostics ▸ Performance Data (GMA, UMP) | Third-Party Advertising, Developer's Advertising or Marketing, Analytics, App Functionality |
| Diagnostics ▸ Other Diagnostic Data (GMA) | Third-Party Advertising, Developer's Advertising or Marketing, Analytics |

Giữ nhất quán với Privacy Report của archive; nếu report khác bảng trên, report thắng và cập nhật file này.

### GAP-2 — cần chủ app xác nhận ngoài repo
1. AdMob console: chế độ quảng cáo cá nhân hoá, đối tác mediation, cài đặt cho iOS 14+ / "Limited ads". Nếu bật mediation hoặc muốn quảng cáo cá nhân hoá dựa trên IDFA → phải thêm `NSUserTrackingUsageDescription` (vi/en/ja), gọi ATT trước request quảng cáo, rồi đổi Device ID (và các loại đối tác dùng để tracking) sang **Used to Track You**.
2. Backend: thời hạn lưu log truy vấn tra cứu (`BJTSearchAPI`) — nếu server lưu truy vấn gắn tài khoản, thêm **Search History** (linked, App Functionality).
3. Xác nhận Privacy Report của archive (GAP-1).

## STORE-06 — Micro
`NSMicrophoneUsageDescription` (`Info.plist:254`, `InfoPlist.xcstrings` vi/en/ja) mô tả cả voice search (không lưu âm thanh) và
shadowing (ghi để nghe lại, chỉ trên máy, xoá khi rời màn) — khớp `ShadowingRecorder.swift:10-29`, `ShadowingPresenter.swift`.

## STORE-07 — Gia tốc kế: **giữ** cảm biến, thêm purpose string
Quyết định: input đang được dùng thật — `LotoLabView.spinTapped()` gọi `motion.start()`, `localFactors()` đưa kết quả `LotoMotionSampler.stop()`
vào hệ hỗn loạn và hiện tóm tắt cho người học (`%d readings, peak %.2f g`); không phải đường chết. Thiếu sensor → `stop()` trả `nil` và
yếu tố bị bỏ qua. Đã thêm `NSMotionUsageDescription` (`Info.plist:256`, vi/en/ja). `CMMotionManager` gia tốc thô không bật hộp thoại
trên iOS hiện tại; key là khai báo mục đích phòng khi hệ thống/App Review yêu cầu.

## Kiểm chứng
- `LocalizationTests.test_everyPermissionPromptHasAPurposeInAllThreeLanguages`: mọi `*UsageDescription` trong Info.plist có bản vi/en/ja không rỗng, có cả micro và motion.
- `LocalizationTests.test_privacyManifestDeclaresTrackingCollectedDataAndRequiredReasons`: manifest trong bundle có tracking=false, mọi loại dữ liệu đủ 4 trường, có UserDefaults CA92.1, không category nào thiếu reason.
