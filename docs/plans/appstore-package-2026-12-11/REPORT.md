# Kiokoto · Rà soát gói App Store

Ngày 2026-12-11 JST · nhánh `fc-appstore` · base `603ad27`. Đã đọc brief, [báo cáo phiên và ảnh](../session-img-2026-12-11/REPORT.md) và [báo cáo polish2](../polish2-2026-12-11/REPORT.md). CodeGraph chưa có index trong worktree, nên dùng truy vết mã nguồn, tài nguyên và sản phẩm Xcode. Phạm vi xác minh gồm repo, Simulator riêng và GET công khai.

**Trạng thái bàn giao.** Giữ hồ sơ ở bản nháp. Cần chốt manifest SDK, cấu hình quảng cáo và chính sách công khai, Associated Domains, ký phân phối, export compliance và các mục của chủ tài khoản trong App Store Connect. **PASS** áp dụng cho bằng chứng cụ thể trong hàng. **FIXED** là phần đã sửa trong lane. **NOT_VERIFIED** là phần chưa xác minh hoặc có lỗi quan sát được. **OWNER** cần quyền hoặc quyết định của chủ release.

## 1. Gói ứng dụng

| Hạng mục | Trạng thái | Bằng chứng |
| --- | --- | --- |
| Phiên bản, build và bundle ID | **PASS** | Release `1.0 (1)`, `com.ds.FlashcardApp`. Widget `com.ds.FlashcardApp.widget`, cũng `1.0 (1)`. `FlashcardApp.xcodeproj/project.pbxproj:3074-3097,3203-3217`. |
| Số build được ASC chấp nhận | **OWNER** | Đối chiếu phiên bản và số build đã tải lên trước đó trong ASC. |
| Tên và hệ điều hành | **PASS** | `Kiokoto` trong `FlashcardApp/Environments/ReleaseConfig.xcconfig:3`, `FlashcardApp/Info.plist:295` và các locale của `FlashcardApp/Resources/InfoPlist.xcstrings:4`. Deployment target iOS và iPadOS 26.0, device family `1,2` trong `project.pbxproj:3087-3097`. |
| Hướng xoay | **PASS** | `project.pbxproj:3085-3086`: iPhone dọc và hai hướng ngang. iPad bốn hướng. **NOT_VERIFIED** cho bố cục khi xoay và chạy trên iPad. |
| Icon | **PASS** | `FlashcardApp/Assets.xcassets/AppIcon.appiconset/Contents.json:2-8` dùng nguồn iOS universal, từ đó Xcode biên dịch các cỡ theo thiết bị. `sips -g pixelWidth -g pixelHeight -g hasAlpha …/FlashcardLogo.png`: 1024 × 1024, `hasAlpha: no`. Kiểm tra sản phẩm biên dịch ở §6. |
| Launch screen | **PASS** | `FlashcardApp/Info.plist:297-298` và `FlashcardApp/Base.lproj/LaunchScreen.storyboard:2`. Target Resources ở `project.pbxproj:2326`. |

## 2. Quyền, quyền riêng tư và SDK

| Hạng mục | Trạng thái | Bằng chứng |
| --- | --- | --- |
| Camera và ảnh | **PASS** | `FlashcardApp/Info.plist:264-265` có mục đích quét chữ. `DictionaryScanWireframe.swift:34-46` mở camera hoặc `PHPickerViewController`. Tạo thẻ cũng dùng picker hệ thống `CreateDeskViewController.swift:385`. Hai đường chọn ảnh này nhận ảnh người dùng chọn, nên không cần quyền đọc thư viện ảnh. Ảnh OCR xử lý bằng Vision. Upload ảnh thẻ là luồng riêng, trong `BJTLearnerAPI.swift:316-326`. |
| Mic và Speech | **PASS** | `Info.plist:266-271` và `InfoPlist.xcstrings:100,148` có VI/EN/JA. `SpeechRecognitionService.swift:61-89` xin quyền mic và speech, ưu tiên nhận dạng trên máy. `ShadowingRecorder.swift:10-25` ghi âm luyện nói để phát lại, `ShadowingPresenter.swift:140-145` dọn tệp tạm. |
| Vị trí | **FIXED** | Purpose string mặc định và VI/EN/JA cùng dòng giải thích Nearby nay nêu Apple Maps. `Info.plist:272-273`, `InfoPlist.xcstrings:76-98`, `TodayLifeHub.swift:269-271`. `LifePlaceProvider.swift:79-83,130-157` dùng vị trí khi ứng dụng đang mở và chuyển vị trí cho MapKit tra cứu. Loader có thể tra cứu lại sau khi người dùng đã đồng ý (`TodayLifeHub.swift:127-132`). |
| Vị trí trên bản cài mới | **NOT_VERIFIED** | `TodayLifeHubView.swift:455` còn trong mã nhưng không tìm thấy nơi khởi tạo view trong Release. `TodayDayJourney.swift:379` chỉ lấy các thẻ Life ở trạng thái sẵn sàng. Usage key còn đi cùng provider và nhánh opt-in cũ. Chưa quan sát hộp thoại vị trí trong app. |
| Motion | **PASS** | Usage string VI/EN/JA có sẵn (`Info.plist:268-269`, `InfoPlist.xcstrings:124-145`). Sampler Loto ở `LotoMotionSampler.swift:28-54`. Loto và mục Tử vi mặc định tắt trong iOS Release (`FeatureFlags.swift:18-19,35-42`). Motion là quyền kèm tính năng tắt ở bản này. |
| Thông báo | **PASS** | `OnboardingInteractor.swift:81`, `SettingInteractor.swift:159,553` dùng quyền và lịch thông báo cục bộ qua UserNotifications. Không có usage description tùy chỉnh hay entitlement push cho luồng này. |
| ATT | **NOT_VERIFIED / OWNER** | Không có `NSUserTrackingUsageDescription` trong `FlashcardApp/Info.plist`, cũng không có lời gọi ATT trong mã app. UMP có hỗ trợ luồng IDFA tùy cấu hình. GMA manifest đánh dấu Device ID ở cấp dữ liệu là tracking. Cần chủ app xác minh IDFA message, consent vùng, cấu hình mediation và tracking thực tế trước khi khai ASC. Luồng UMP và vị trí quảng cáo ở §4. [Apple về tracking](https://developer.apple.com/app-store/user-privacy-and-data-use/) · [Google về IDFA message](https://developers.google.com/admob/ios/privacy/idfa) |
| Manifest first-party | **PASS** cho tệp và target | `FlashcardApp/Resources/PrivacyInfo.xcprivacy:5-84` khai sáu loại dữ liệu, có trong Resources ở `project.pbxproj:2329`. Mẫu luồng thật gồm tài khoản (`NativeAuthAPI.swift:11-17,83-125`), upload ảnh thẻ (`BJTLearnerAPI.swift:316-326`), tài liệu do người dùng tạo và tiến độ (`BJTSyncAPI.swift:332,344`), analytics opt-in (`AnalyticsService.swift:87,111,192`). Manifest first-party có `NSPrivacyTracking=false`. |
| Dữ liệu và nhãn ASC | **OWNER** | Đối chiếu dữ liệu lưu phía server, kể cả log truy vấn, retention và dữ liệu quảng cáo. Pro đọc xác minh và lưu entitlement cục bộ (`ProEntitlementService.swift:98-126,245-286`). Các vị trí từ provider dùng API Apple Maps. Báo cáo hiện tại chỉ xác nhận dữ liệu app gửi theo đường mã đã rà. Apple hướng dẫn khai dữ liệu nhà phát triển thu thập qua dịch vụ Apple. [App Privacy Details](https://developer.apple.com/app-store/app-privacy-details/) |

### Required Reason APIs

| Hạng mục | Trạng thái | Bằng chứng và phạm vi |
| --- | --- | --- |
| UserDefaults | **PASS** | `CA92.1` trong manifest app, ví dụ tùy chọn và opt-in tại `TodayLifeHub.swift:64-66`. Dữ liệu widget là tệp JSON App Group (`FlashcardApp/Shared/StudySnapshot.swift:136-154`), không dùng shared `UserDefaults(suiteName:)`. |
| File Timestamp | **PASS** | `C617.1` trong manifest app. `FlashcardApp/Services/LessonCache.swift:76-82` đọc mốc sửa tệp để dọn cache nội bộ. Kingfisher đọc mốc tạo và sửa ở `Sources/Cache/DiskStorage.swift`. Realm Core đọc metadata tệp trong `src/realm/util/file.cpp`. |
| Disk Space | **PASS** cho khai báo đã có | `E174.1` trong manifest app và manifest Google Mobile Ads. Realm Core dùng `statvfs` trong `src/realm/util/file.cpp`, có symbol tương ứng trong sản phẩm. Không tìm thấy call site kiểm dung lượng trong Swift first-party. |
| System Boot Time | **PASS** cho khai báo đã có | `35F9.1` trong manifest app và Google Mobile Ads. Alamofire có `ProcessInfo.processInfo.systemUptime` trong `Source/Core/WebSocketRequest.swift:286,296` của pin hiện tại. Không tìm thấy lời gọi `systemUptime` trực tiếp trong Swift first-party. |
| Active Keyboards và widget | **PASS** cho kiểm tra phạm vi | Tìm `activeInputModes` trong app, widget và symbol đã kiểm. Widget đọc snapshot và lập timeline (`FlashcardWidget/StudyWidget.swift:17-34`), không thấy call site thuộc nhóm Required Reason. App Group lưu tệp JSON. [Apple Required Reason APIs](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api) |

### Đóng gói SDK

| SDK từ `Package.resolved` | Trạng thái | Bằng chứng |
| --- | --- | --- |
| Google Mobile Ads 13.12.0 và UMP 3.1.0 | **PASS** cho manifest | `Frameworks/GoogleMobileAds.framework/PrivacyInfo.xcprivacy` và `Frameworks/UserMessagingPlatform.framework/PrivacyInfo.xcprivacy`. Có khai báo dữ liệu và API. Xác minh cấu hình console là mục ATT riêng. |
| Google Sign-In 10.1.0 và phụ thuộc | **PASS** cho manifest của các SDK được liệt kê ở đây | Bundle manifest của GoogleSignIn, AppAuth, AppAuthCore, GTMAppAuth, GTMSessionFetcherCore, GoogleUtilities Environment/Logger/UserDefaults. AppCheckCore là nguồn bắc cầu, dùng UserDefaults qua GoogleUtilities. Interop chỉ cung cấp khai báo cho SDK Google. |
| Alamofire 5.12.2 | **PASS** cho manifest | `Alamofire_Alamofire.bundle/PrivacyInfo.xcprivacy`. |
| Kingfisher 7.6.2, RealmSwift 10.36.0/Realm Core 13.4.1, RxSwift 6.5.0 | **NOT_VERIFIED / OWNER** | Pin và sản phẩm build xác nhận thiếu manifest riêng của ba nhóm. Apple liệt kê Kingfisher, RealmSwift, RxSwift, RxCocoa và RxRelay trong yêu cầu cho app mới hoặc bản cập nhật bổ sung SDK. Cần lane dependency riêng. Nâng Realm phải kiểm tra dữ liệu đã cài và migration. Khai báo first-party hiện có không giải quyết yêu cầu dành cho từng SDK. `Package.resolved:73-109`. [Danh sách SDK của Apple](https://developer.apple.com/support/third-party-SDK-requirements/) |

**NOT_VERIFIED** cho Privacy Report PDF của Organizer và kết quả kiểm manifest/chữ ký SDK khi ASC nhận bản phân phối. Đối chiếu inventory từ sản phẩm cục bộ tại §6.

## 3. Entitlements và cấu hình hệ thống

| Hạng mục | Trạng thái | Bằng chứng |
| --- | --- | --- |
| Sign in with Apple | **PASS** cho source | `FlashcardApp/FlashcardApp.entitlements:7-8` có `Default`. `AppleIDTokenProvider.swift:74-82` dựng yêu cầu và nonce. **NOT_VERIFIED** cho đăng nhập, hồ sơ ký phân phối và xóa tài khoản Apple trên server thật. |
| Push / chế độ nền | **PASS** | Không có `aps-environment`, `UIBackgroundModes`, `BGTaskSchedulerPermittedIdentifiers` hoặc đăng ký APNs trong app/widget. Các reminder dùng thông báo cục bộ. |
| App Group / widget | **PASS** cho gói | Cùng biến `APP_GROUP_IDENTIFIER` của Release trong `FlashcardApp.entitlements:9-12` và `FlashcardWidget/FlashcardWidget.entitlements:5-8`. WidgetKit extension tại `FlashcardWidget/Info.plist:9-12`. `StudySnapshot.swift:136-154` đọc/ghi snapshot vào group. `StudyWidgetViews.swift:34` gắn URL mở bài ôn. **NOT_VERIFIED** cho profile ký, chia sẻ container và tap widget trên build có ký. |
| Associated Domains | **OWNER** | `FlashcardApp.entitlements:5-6` khai `applinks:kiokoto.com`. `SceneDelegate.swift:45-48` nhận link bộ thẻ. Cả `/.well-known/apple-app-site-association` và `/apple-app-site-association` trên host trả **404**. Phần publish AASA và test Universal Links cần chủ website/release. |
| Export compliance | **OWNER** | Không thấy `ITSAppUsesNonExemptEncryption` trong plist/build settings. App dùng HTTPS, SHA-256 cho nonce và hash, và Keychain (`AppleIDTokenProvider.swift:77`, `KanjiStrokeDrawing.swift:54`, `AuthTokenManager.swift`). `RealmService.swift:34-37` không cấu hình khóa Realm. Pin Realm vẫn biên dịch `REALM_ENABLE_ENCRYPTION=1` và bản phát hành link SDK binary. Chủ release đối chiếu câu trả lời export của app cùng các SDK và quốc gia trước khi khai key. [Hướng dẫn của Apple](https://developer.apple.com/documentation/security/complying-with-encryption-export-regulations) |
| ATS | **PASS** cho cấu hình | `Info.plist:242-263` chỉ bật local networking và ngoại lệ loopback `localhost` / `127.0.0.1`. Không có `NSAllowsArbitraryLoads`. Endpoint Release HTTPS, môi trường dùng chung plist. |
| URL schemes | **PASS** cho cấu hình | `Info.plist:5-27` có callback Google do build resolve và `kiokoto` cho deep link. `SceneDelegate.swift:38-42` chuyển callback hoặc deep link đến handler. **NOT_VERIFIED** cho callback Google OAuth đăng nhập thật. |

## 4. Scheme Production và các đường dẫn review

| Hạng mục | Trạng thái | Bằng chứng |
| --- | --- | --- |
| Production | **PASS** cho cấu hình | `FlashcardApp-Production.xcscheme:26,57-58,105-106` dùng Debug cho Test và Release cho Run/Archive. `FlashcardApp/Environments/ReleaseConfig.xcconfig:6` trỏ `https://kiokoto.com/api`. AdMob app/banner trong plist Release là cấu hình **thật**. Kiểm tra trên plist đã resolve ở §6. |
| UMP | **PASS** cho mã | `AdsService.swift:20-23,50-79,84-101` cập nhật consent, hiện form nếu cần và chỉ bắt đầu Mobile Ads khi `canRequestAds`. Trường hợp cập nhật lỗi có thể dùng quyết định cache mà UMP cho phép. `SettingPresenter.swift:737-744` có lựa chọn riêng tư khi UMP yêu cầu. **NOT_VERIFIED** cho form theo vùng và request thực với cấu hình console. |
| Phạm vi banner | **PASS** cho mã | Chỉ tạo `AdsBannerView` ở `TodayViewController.swift:44,107-114` và `HomeViewController.swift:58-60,106-108` khi `!presenter.isContent`. Settings có thể khởi tạo UMP (`SettingViewController.swift:39-42`). `AdsService.swift:42-47,157-171` chặn tải nếu Pro hoặc chưa được UMP cho phép. |
| Kiokoto Pro | **PASS** cho mã | `SettingPresenter.swift:617-630` mở Kiokoto Pro. StoreKit 2 tải giá theo storefront và xác minh transaction trong `ProEntitlementService.swift:182-204,212-245`. ID `com.ds.FlashcardApp.pro.monthly` và `com.ds.FlashcardApp.pro.yearly` tại dòng 9-10. **NOT_VERIFIED / OWNER** cho giá, trial, subscription group, trạng thái ASC, khả năng mua trên sandbox, và gắn IAP vào bản gửi đầu tiên. |
| Restore Purchases | **PASS** cho mã | Nút ở `PaywallViewController.swift:226-232`, presenter ở `PaywallPresenter.swift:181-208`, `AppStore.sync()` và kiểm entitlement ở `ProEntitlementService.swift:246-255`. **NOT_VERIFIED** cho giao dịch StoreKit thật. |
| Xóa tài khoản | **PASS** cho mã | Settings khi đã đăng nhập có **Delete Account** (`SettingPresenter.swift:790-807`). Xác nhận hủy tài khoản, Apple reauth nếu phù hợp, rồi gọi API native (`SettingPresenter.swift:454-489`, `AuthSession.swift:205-257`, `NativeAuthAPI.swift:140-152`). Chỉ dọn local sau server xác nhận. **NOT_VERIFIED** cho xóa trên Production, thu hồi token Apple và trạng thái phiên từ bản cũ. [Hướng dẫn của Apple](https://developer.apple.com/help/app-review/guideline-reference/5-1-1-account-deletion) |
| Privacy Policy trong app | **PASS** cho điều hướng và HTTP | Settings và paywall mở `https://kiokoto.com/{locale}/privacy` trong Safari view (`SettingWireframe.swift:186-214`, `PaywallWireframe.swift:41-42,64-70`). VI, EN và JA đều **200**. |
| Support URL trong app | **PASS** cho điều hướng và HTTP | **Contact** hiện địa chỉ hỗ trợ và mở `https://kiokoto.com/{locale}/feedback` qua **Send website feedback** (`SettingWireframe.swift:197-214`). Cả ba locale **200**. `/{locale}/terms` cũng **200**. Kiểm bằng GET. |
| Nội dung Privacy Policy, support và điều khoản đăng ký | **OWNER** | Bản policy công khai EN mô tả dữ liệu đăng ký và học tập. Chưa thấy phần mô tả AdMob/UMP và dữ liệu quảng cáo. Cần cập nhật theo cấu hình thực và khai App Privacy. Trang feedback mở được công khai và hiển thị form. Owner chốt Support URL có thông tin liên hệ cần thiết ngay trên trang. Paywall mở điều khoản dịch vụ chung, cần owner xác nhận EULA và thông tin thuê bao trong ASC. [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) · [Yêu cầu Support URL](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/) |
| Deck chia sẻ và App Review | **PASS** cho mã báo cáo/chặn | Luồng public và shared link có report deck, report card, block author (`RemoteDeckPresenter.swift:227-296`, `SharedDeckPresenter.swift:176-247`). `ContentTermsViewController.swift:56-65,108-123` giải thích lọc khi chia sẻ và có đồng ý trước khi tạo link. **NOT_VERIFIED / OWNER** cho moderation live và hoàn thành age-rating trên ASC theo UGC, quảng cáo và tính năng Release. |

Lệnh HTTP ngày 2026-12-11 JST. GET theo redirect, in mã cuối, quyền riêng tư và Terms là các trang ở cùng host. Đã kiểm tiêu đề và nội dung HTML EN. Mailbox và gửi form chưa được xác minh.

```sh
for lang in vi en ja; do
  for page in privacy feedback terms; do
    curl -sS -L --max-time 20 -o /dev/null -w '%{http_code} %{url_effective}\n' "https://kiokoto.com/$lang/$page"
  done
done
curl -sS -L --max-time 20 -o /dev/null -w '%{http_code} %{url_effective}\n' https://kiokoto.com/.well-known/apple-app-site-association
curl -sS -L --max-time 15 -o /dev/null -w '%{http_code} %{url_effective}\n' https://kiokoto.com/apple-app-site-association
```

## 5. Hồ sơ nháp và ảnh

- [METADATA.md](METADATA.md) có VI + EN, giới hạn Apple và số ký tự đã đo. Từ khóa đo cả byte UTF-8.
- [REVIEW-NOTES.md](REVIEW-NOTES.md) có đường dẫn chức năng và các trường demo do owner cung cấp.
- **PASS** cho ảnh đối chiếu từ app thật. Bản Release unsigned trên iPhone 17, VI, Light, cỡ chữ mặc định, ở chế độ khách. Bỏ qua onboarding bằng nút của app, dùng cờ có sẵn `-disableAds` khi chạy để ảnh ổn định. Chụp PNG gốc 1206 × 2622 bằng `rtk proxy xcrun simctl io "$sim" screenshot …` và đã kiểm trực quan cả năm ảnh.
  1. [Hôm nay](shots/01-today-vi.png) hiển thị CTA học và hành trình theo giờ của Simulator.
  2. [Từ điển](shots/02-dictionary-vi.png) mở bằng `kiokoto://dictionary/search?q=%E6%97%A5%E6%9C%AC`, có kết quả thật cho `日本` từ Production. Đã gỡ riêng app Debug mà XCTest vừa cài trên Simulator lane vì hai bundle dùng chung URL scheme và hệ điều hành chọn bản Debug ở lần đầu.
  3. [Thẻ](shots/03-cards-vi.png) ở mục Của tôi, với trạng thái thư viện trống của khách.
  4. [Khám phá](shots/04-discover-vi.png) có Bài đọc hôm nay từ Production và lối vào Kanji theo chủ đề.
  5. [Cài đặt](shots/05-settings-vi.png) có nút đăng nhập và đường dẫn Kiokoto Pro.
- **NOT_VERIFIED** cho ảnh của phiên đăng nhập, tài khoản có dữ liệu ôn và các mục phía máy chủ. Các tab chính có đường vào khách. Luồng tài khoản cần demo do owner cung cấp.
- **PASS** cho thao tác mở paywall từ Cài đặt và nhìn thấy nút **Khôi phục giao dịch mua** ở cuối màn. **NOT_VERIFIED** cho danh mục StoreKit. Bản unsigned hiển thị “Kiokoto Pro sắp ra mắt” và chưa có giá/gói để chọn. Đã xem ảnh kiểm tra cục bộ `/tmp/fc-appstore-paywall.png`. Chưa gọi restore hay mua.
- **OWNER** cho ảnh storefront. Dùng bản Production đã ký trên kích cỡ iPhone được ASC chấp nhận và iPad 13 inch. Thứ tự đề xuất là Today có hoạt động, Dictionary với từ và chi tiết, Cards với bộ thẻ đã có, Discover có Bài đọc hôm nay, Settings. Nếu cần minh họa mua hàng, chụp Pro sau khi StoreKit trả sản phẩm. Dùng dữ liệu được phép công bố trong tài khoản demo. [Kích thước ảnh theo Apple](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/)

## 6. Xác minh

Xcode 27.2 (27B48), iOS Simulator 27.2 (24B114), iPhone 17 riêng `5C225E9D-0D5B-42A2-B450-C147C84E5AD3`. Test dùng scheme Production, cấu hình Debug theo scheme. Build Simulator và archive dùng Release.

```zsh
sim=5C225E9D-0D5B-42A2-B450-C147C84E5AD3
common=(--project-path FlashcardApp.xcodeproj --scheme FlashcardApp-Production
  --simulator-id "$sim" --prefer-xcodebuild)
test_common=("${common[@]}" --configuration Debug --derived-data-path /tmp/fc-appstore-dd)

# RED khi purpose string cũ còn trong bundle
rtk proxy xcodebuildmcp simulator test "${test_common[@]}" \
  --json '{"extraArgs":["CODE_SIGNING_ALLOWED=NO","-only-testing:FlashcardAppTests/LocalizationTests/test_locationPermissionNamesTheMapsServiceInEveryLanguage","-parallel-testing-enabled","NO","-clonedSourcePackagesDirPath","/tmp/fc-appstore-packages","-disableAutomaticPackageResolution"]}' \
  > /tmp/fc-appstore-red.log 2>&1

rtk proxy xcodebuildmcp simulator test "${test_common[@]}" \
  --json '{"extraArgs":["CODE_SIGNING_ALLOWED=NO","-only-testing:FlashcardAppTests/LocalizationTests","-only-testing:FlashcardAppTests/TodayLifeHubLoaderTests","-parallel-testing-enabled","NO","-clonedSourcePackagesDirPath","/tmp/fc-appstore-packages","-disableAutomaticPackageResolution"]}' \
  > /tmp/fc-appstore-focused.log 2>&1

rtk proxy xcodebuildmcp simulator test "${test_common[@]}" \
  --json '{"extraArgs":["CODE_SIGNING_ALLOWED=NO","-only-testing:FlashcardAppTests","-parallel-testing-enabled","NO","-clonedSourcePackagesDirPath","/tmp/fc-appstore-packages","-disableAutomaticPackageResolution"]}' \
  > /tmp/fc-appstore-full.log 2>&1

rtk proxy xcodebuildmcp simulator build "${common[@]}" \
  --configuration Release --derived-data-path /tmp/fc-appstore-release-dd \
  --json '{"extraArgs":["CODE_SIGNING_ALLOWED=NO","-clonedSourcePackagesDirPath","/tmp/fc-appstore-release-packages","-disableAutomaticPackageResolution","-jobs","4"]}' \
  > /tmp/fc-appstore-release.log 2>&1

rtk proxy xcodebuild archive -project FlashcardApp.xcodeproj \
  -scheme FlashcardApp-Production -configuration Release -destination 'generic/platform=iOS' \
  -archivePath /tmp/fc-appstore-production.xcarchive -derivedDataPath /tmp/fc-appstore-archive-dd \
  -clonedSourcePackagesDirPath /tmp/fc-appstore-archive-packages -disableAutomaticPackageResolution \
  -jobs 3 CODE_SIGNING_ALLOWED=NO > /tmp/fc-appstore-archive.log 2>&1

rtk proxy sh scripts/tests/environment-validation.sh
rtk proxy plutil -lint FlashcardApp/Info.plist FlashcardApp/Resources/PrivacyInfo.xcprivacy \
  FlashcardApp/FlashcardApp.entitlements FlashcardWidget/FlashcardWidget.entitlements
```

Các lệnh trên dùng chung pin đã resolve. Hai thư mục checkout cho build song song là bản sao cục bộ của `/tmp/fc-appstore-packages`. Lấy số test từ `rtk proxy xcrun xcresulttool get test-results summary --path <result-bundle>`.

| Lượt | Trạng thái | Pass | Fail | Skip | Fail dự kiến | Bằng chứng |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| RED | **FIXED** | 0 | 1 | 0 | 0 | Bản cũ thiếu Apple Maps trong fallback và ba locale. `test_sim_2026-12-11T13-32-53-021Z_pid74403_71778f6f.xcresult`. |
| Focused | **PASS** | 32 | 0 | 0 | 0 | Localization và Today Life Hub. `test_sim_2026-12-11T13-36-21-809Z_pid82178_106f8a23.xcresult`. |
| Full `FlashcardAppTests` | **PASS** | 1.912 | 0 | 15 | 2 | 1.929 ca, kết quả `Passed`. `test_sim_2026-12-11T13-39-06-806Z_pid88536_cd827fa6.xcresult`. |
| Environment validator | **PASS** | 26 | 0 | 0 | 0 | `scripts/tests/environment-validation.sh`. |
| Plist lint | **PASS** | 4 | 0 | 0 | 0 | App plist, manifest và hai entitlements. |

Các bundle nằm ở `~/Library/Developer/XcodeBuildMCP/workspaces/fc-appstore-23b71fd0bf09/result-bundles/`. Skip gồm 6 ca Keychain trong build không ký và 9 ca tích hợp backend live/local. Hai expected failure có sẵn ở Today Interactor và Today Presenter Radar. Lượt full có cảnh báo runtime Simulator về audio ở PronunciationPlayerTests. Những cảnh báo đó không làm test thất bại. Thay đổi là nội dung xin quyền và bản dịch. Lượt này không đo coverage domain.

| Sản phẩm | Trạng thái | Bằng chứng |
| --- | --- | --- |
| Production Release Simulator | **PASS** | Build thành công trong 270,9 giây. `/tmp/fc-appstore-release-dd/Build/Products/Release-iphonesimulator/FlashcardApp.app`. XcodeBuildMCP log `build_sim_2026-12-11T13-36-38-240Z_pid83114_f6aa7a18.log`. |
| Production Release archive arm64 | **PASS** cho archive unsigned | `** ARCHIVE SUCCEEDED **` trong `/tmp/fc-appstore-archive.log`. `/tmp/fc-appstore-production.xcarchive`. `codesign -dv …/FlashcardApp.app` xác nhận unsigned. **NOT_VERIFIED** cho profile, export phân phối và validation App Store Connect. |
| Info.plist và widget đã resolve | **PASS** | Đọc bằng Python `plistlib` từ `.app/Info.plist` và `.app/PlugIns/FlashcardWidget.appex/Info.plist` trên cả hai sản phẩm. Xác nhận bundle ID, 1.0 (1), Kiokoto, iOS 26.0, family và orientations ở §1, endpoint, App Group, widget, launch storyboard và URL schemes. Hai giá trị AdMob khớp định dạng cấu hình **thật**, khác publisher demo của Google. |
| Icon biên dịch | **PASS** | `rtk proxy xcrun assetutil --info …/FlashcardApp.app/Assets.car` trong archive có `AppIcon` phone và pad, 1024 × 1024, `Opaque=true`. `sips` kiểm hai PNG do Xcode sinh là 120 × 120 cho iPhone và 152 × 152 cho iPad, cả hai `hasAlpha: no`. |
| Inventory privacy | **PASS** cho phép đo | `find …/FlashcardApp.app -name PrivacyInfo.xcprivacy` và parse plist trên cả hai sản phẩm cho 12 manifest, gồm 1 first-party và 11 manifest SDK. `nm -u …/FlashcardApp.app/FlashcardApp` cho UserDefaults, creation/modification date và `statvfs`. `strings` cho `systemUptime` và selector ATT của SDK UMP trong executable. Không thấy `activeInputModes` trong lần quét app và widget. |

**Ngoài phạm vi xác minh.** Ký Distribution, TestFlight, kết quả ASC, chạy iPad/thiết bị thật, phiên tài khoản Production, mua/restore trên sandbox và xóa thật. Ảnh ngữ pháp và câu ví dụ từ backend vẫn **NOT_VERIFIED** như [báo cáo session-img](../session-img-2026-12-11/REPORT.md). Nháp “Có gì mới” chỉ mô tả khả năng hiện ảnh khi nội dung có ảnh.
