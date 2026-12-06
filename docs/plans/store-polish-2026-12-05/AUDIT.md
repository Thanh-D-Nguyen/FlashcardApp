# Kiểm toán toàn ứng dụng trước đợt store polish

**Ngày 05/12/2026 JST · nhánh `audit-store-2026-12-05` · mã nguồn `061d0e6`.** Worktree và index sạch lúc bắt đầu. Phạm vi gồm 331 tệp Swift sản phẩm, 31 thư mục module, 4 storyboard, catalog tài nguyên, manifest, entitlements, scheme và đồ thị SwiftPM. Đã rà các tuyến từ Scene/StartUp qua năm tab đến luồng học, chia sẻ bộ thẻ, đăng nhập, cài đặt và các màn phụ. Mã sync được rà ở DUP/DEAD. Luồng xóa tài khoản được rà theo yêu cầu STORE, chuyển phần backend cho lane liên quan.

Rà tĩnh bằng `git ls-files`, `rg`, `jq`, `plistlib` và các phép đối chiếu tự động giữa project, Swift, XML, catalog và checkout SwiftPM. CodeGraph chưa có index ở worktree này nên dùng tìm kiếm nguồn. Ứng viên từ tìm kiếm văn bản được đối chiếu với caller, fixture, selector và cấu hình trước khi kết luận. Không có phiên build, XCTest, Simulator hay thao tác thay đổi backend trong đợt audit này. Các nhận định UI theo cấu trúc mã, trừ bằng chứng lịch sử ghi rõ bên dưới.

Mỗi dòng phát hiện có một ID, mức ưu tiên và cỡ sửa dự kiến **S** (cục bộ), **M** (nhiều caller hoặc có thay đổi luồng), **L** (nhiều module, hợp đồng backend hoặc pipeline phát hành). **P0** chặn việc ký duyệt phát hành cho đến khi sửa hoặc đóng GAP tương ứng, **P1** nên sửa, **P2** dọn khi thuận tiện. **GAP** là đầu việc xác minh còn mở. Totals đếm ID mới, kể cả các GAP độc lập, mỗi ID một lần.

## Đối chiếu các mục đã biết

Nguồn lịch sử là bản review trong worktree `FlashcardApp-sync-today2`, có cùng báo cáo trong base tại [TODAY2_REVIEW.md](../today-dayjourney-2026-12-03/TODAY2_REVIEW.md). Dòng dưới đây trỏ vào source của commit audit. Đưa các lỗi đã biết vào thứ tự ưu tiên nhưng loại khỏi totals.

| Mục | Trạng thái | Bằng chứng hiện tại và hướng xử lý |
| --- | --- | --- |
| TODAY2 P0-01 · P0 · UI · M | VERIFIED | `FlashcardApp/Modules/Today/TodayDayJourney.swift:371-382` vẫn dùng `max(activeCards.count, 5)`, lấy số thẻ trong phiên làm số đến hạn và rơi vào tạo bộ thẻ khi chưa có deck ID. **FIX** phân biệt chọn bộ, số đến hạn và số dành cho phiên. |
| TODAY2 P0-02 · P0 · UI · S | VERIFIED | `FlashcardApp/Modules/Today/TodayPresenter.swift:283-291,319-349` phát `.failed` rồi vẫn lắp journey. `FlashcardApp/Modules/Today/TodayViewController.swift:167-205` hiển thị journey theo nil/non-nil. **FIX** ẩn số tiến độ khi không thể đọc nguồn. |
| TODAY2 P1-01 · P1 · UI · M | VERIFIED | `FlashcardApp/Modules/Today/TodayDayJourney.swift:193-205,242-260` vẫn lưu theo ngày lịch và chọn wind-down trước 04:00, đồng thời đánh dấu missed theo chỉ số trạm dù giờ còn chồng lấn. **FIX** thống nhất ngày nghiệp vụ và quy tắc cửa sổ. |
| TODAY2 P1-02 · P1 · UI · M | VERIFIED | `FlashcardApp/Modules/Today/TodayPresenter.swift:241-244,271-277,303-323,681-715` vẫn có đường tiêu thụ trạm chờ qua reload, hoàn thành thủ công và hai nguồn tiến độ Quest/Journey. **FIX** nối hoàn tất với kết quả nghiệp vụ và dùng cùng sự kiện tiến độ. |
| TODAY2 P1-03 · P1 · DUP/UI · M | VERIFIED | `FlashcardApp/Modules/Today/TodayDayJourneyView.swift:312-321` vẫn tô rail theo vị trí giờ. `FlashcardApp/Modules/Today/TodayViewController.swift:103-114,127-138` vẫn đặt hai hero/CTA trên cùng luồng cuộn và đặt banner phía trên scroll view. Việc CTA bị che trong ảnh là bằng chứng của review trước. **MERGE-INTO TodayDayHeroView + TodayStationActionCardView** cho hero và CTA chính, giữ chức năng chọn deck/ngân sách qua cùng luồng. **FIX** màu rail và vùng cuộn có quảng cáo. |
| Lịch cuối tuần/ngày lễ · P2 · UI · M | STALE một phần | `FlashcardApp/Modules/Today/TodayDayJourney.swift:88-95,284-298,313-317,348-362` đổi tên, nhãn nhịp và copy fallback, với lịch trạm và đích hành động chung. Điều kiện chỉ xét thứ Bảy/Chủ nhật. **FIX** nếu chủ sản phẩm chốt lịch ngày nghỉ/lễ Nhật và nguồn dữ liệu có thể xác minh. |
| Tệp rác 02/12 · P2 · UNUSED · S | VERIFIED | 14 tệp đang track gồm 11 `.DS_Store` và 3 `.pyc`. Dấu vết kỳ trước tại `docs/ui-redesign/overhaul-2026-11-25/REVIEW.md:24`. Danh sách chính xác ở phụ lục. **REMOVE** tệp phát sinh và thêm ignore trong lane dọn. |
| Phạm vi backend sync · DUP/DEAD | VERIFIED | `FlashcardApp/Services/SyncCoordinator.swift:278-305` có điều phối ở iOS, hợp đồng và việc dọn dữ liệu backend thuộc lane sync. **KEEP** link mapping được dùng khi nâng cấp ở dòng 305 và 1465. |

## DUP — mã và giao diện trùng

| ID · mức · cỡ | Bằng chứng và khuyến nghị |
| --- | --- |
| DUP-01 · P1 · M | Ba cụm thông báo lỗi kèm nút thử lại tại `FlashcardApp/Modules/Today/TodayViewController.swift:479-521`, `FlashcardApp/Modules/CardStudy/Views/StudyReviewViews.swift:78-103` và `FlashcardApp/Modules/CardReview/Views/CardReviewViewController.swift:350-387`. **MERGE-INTO StateView** (`FlashcardApp/Commons/Views/StateView.swift:6-24,175-203`) cho biểu tượng, thông điệp và hành động chính. Giữ bố cục inline và hành động rời/bỏ qua riêng của phiên học, cùng ngữ nghĩa thử lại khác nhau của lưu local và rating từ xa. |
| DUP-02 · P1 · M | Cách dựng footer tự đo chiều rộng, inset và nút tải thêm/thử lại giống nhau giữa `FlashcardApp/Modules/Dictionary/DictionaryViewController.swift:389-435` và `FlashcardApp/Modules/DictionarySaved/DictionarySavedViewController.swift:130-173`. **MERGE-INTO footer phân trang của Dictionary** dưới dạng view dùng chung, giữ phân trang và accessibility ID theo màn. |
| DUP-03 · P1 · M | Tám điểm điều hướng đăng nhập rồi gọi hoàn tất tại `FlashcardApp/Modules/Card/CardWireframe.swift:106`, `FlashcardApp/Modules/RemoteDeck/RemoteDeckWireframe.swift:33,103`, `FlashcardApp/Modules/DictionaryEntry/DictionaryEntryWireframe.swift:55`, `FlashcardApp/Modules/DictionarySaved/DictionarySavedWireframe.swift:24`, `FlashcardApp/Modules/CreateDesk/PictureSearchWireframe.swift:25`, `FlashcardApp/Modules/DeckGenerator/DeckGeneratorWireframe.swift:23`, `FlashcardApp/Modules/Scenario/ScenarioWireframe.swift:29` (hai nằm trong cùng tệp RemoteDeck). **MERGE-INTO MailLoginWireframe** cho cấu hình callback/presentation chung, giữ hành vi sau khi đóng của từng caller. |
| DUP-04 · P1 · M | Bốn parser hỗ trợ ISO 8601 có và không có phần lẻ tại `FlashcardApp/Networks/BJTClient/BJTSyncAPI.swift:7-31`, `FlashcardApp/Entities/ServerDeck.swift:153-160`, `FlashcardApp/Interactors/LifeLessonInteractor.swift:202-208`, `FlashcardApp/Modules/Setting/DataExportPresenter.swift:226-230`. Một bộ encode UTC khác tại `FlashcardApp/Networks/BJTClient/BJTReviewSyncAPI.swift:47-51`. **MERGE-INTO BJT timestamp codec** từ `BJTSyncAPI`, khóa bằng fixture cho timezone, phần lẻ và chính xác chuỗi gửi của hai hợp đồng review. |
| DUP-05 · P1 · M | Public GET lặp ghép URL, timeout, Accept, phản hồi và hủy Rx tại `FlashcardApp/Networks/BJTClient/BJTLifeFeedAPI.swift:24-43`, `FlashcardApp/Networks/BJTClient/BJTLifeLessonAPI.swift:25-47`, `FlashcardApp/Networks/BJTClient/BJTMagazineAPI.swift:47-65` và `FlashcardApp/Networks/BJTClient/BJTDailyRadarAPI.swift:163-180`. **MERGE-INTO BJTMagazineAPI.get** làm mẫu cho helper GET công khai trong BJTClient. Giữ timeout khác nhau, dạng Data của Radar, mapping lỗi và hủy. Dùng decoder chung hiện có tại `FlashcardApp/Networks/BJTClient/BJTLearnerAPI.swift:187-205`. |
| DUP-06 · P1 · L | Bốn nơi định danh, tìm/tạo deck đích và chống lưu trùng cho từ đã học tại `FlashcardApp/Interactors/DictionaryDeckWriter.swift:70-128`, `FlashcardApp/Interactors/LessonWordSaver.swift:41-116`, `FlashcardApp/Interactors/LifeLessonInteractor.swift:78-108`, `FlashcardApp/Interactors/MagazineInteractor.swift:75-112`. **MERGE-INTO LessonWordSaver** ở phần thao tác repository sau khi tách các bộ quy tắc ID, dedup và thông báo theo nguồn. Giữ khóa lưu cũ, ownership, thứ tự, lỗi ghi và idempotency hiện hành. |
| DUP-07 · P2 · S | Action sheet chọn bộ thẻ đích lặp loop, cancel và iPad popover ở `FlashcardApp/Modules/LifeLesson/LifeLessonWireframe.swift:24-47` và `FlashcardApp/Modules/Magazine/MagazineArticleWireframe.swift:23-47`. **MERGE-INTO BaseWireframe** cho cách trình bày sheet lựa chọn. Giữ danh sách choice và handler tại wireframe gọi. |
| DUP-08 · P2 · S | Stack trong thẻ với bốn cạnh giống nhau tại `FlashcardApp/Modules/LifeLesson/LifeLessonViewController.swift:166-180`, `FlashcardApp/Modules/Scenario/ScenarioPlayViewController.swift:117-137` và `FlashcardApp/Modules/Magazine/MagazineArticleViews.swift:30-44`. **MERGE-INTO CardSurfaceView** (`FlashcardApp/Commons/Views/CardSurfaceView.swift:6-43`) cho việc bọc nội dung và inset, giữ loại tint có ý nghĩa nghiệp vụ. |
| DUP-09 · P2 · S | Cấu hình capsule rating và hằng số layout của mặt thẻ trùng giữa `FlashcardApp/Modules/CardReview/Views/CardReviewViewController.swift:115-122,181-196` và `FlashcardApp/Modules/CardStudy/Views/CardStudyViewController.swift:145-152`, `FlashcardApp/Modules/CardStudy/Views/StudyReviewViews.swift:54-70`. **MERGE-INTO Design.Button** cho cấu hình rating và thành phần study card đang dùng chung cho constraint nếu cùng contract. Giữ các nhãn, trạng thái rating và callback riêng. |
| DUP-10 · P2 · S | Dismiss rồi chuyển kết quả tra từ giống nhau tại `FlashcardApp/Modules/DictionaryScan/DictionaryScanWireframe.swift:43-51` và `FlashcardApp/Modules/DictionaryVoice/DictionaryVoiceWireframe.swift:21-29`. Handwriting có biến thể tại `FlashcardApp/Modules/DictionaryHandwriting/DictionaryHandwritingWireframe.swift:21-25`. **MERGE-INTO helper điều hướng Dictionary** cho đường trả một text, giữ hủy/tra tiếp và tùy chọn full-screen. |
| DUP-11 · P2 · S | Cùng thuật toán RGB hex trong `FlashcardApp/Commons/Utils/DesignSystem.swift:106-110`, `FlashcardApp/Commons/Views/LifeSceneView.swift:548-553`, `FlashcardApp/Modules/Loto/LotoAppearance.swift:45-47`, `FlashcardApp/Modules/MailLogin/MailLoginViewController.swift:175-178`. Palette rail/stamp lại lặp chính nó tại `FlashcardApp/Modules/Today/TodayDayJourneyView.swift:209-210,353-354`. **MERGE-INTO Design.Color** cho phép chuyển đổi và token, giữ màu thương hiệu/art direction theo màn khi có chủ ý. |
| DUP-12 · P2 · S | Bản sao `UIFont.withTraits` tại `FlashcardApp/Modules/KanjiBrowse/KanjiBrowseViewController.swift:161-165` và `FlashcardApp/Modules/KanjiBrowse/Views/KanjiCardCell.swift:166-171`. **MERGE-INTO DesignSystem UIFont extension** (`FlashcardApp/Commons/Utils/DesignSystem.swift:451-456`) hoặc dùng trực tiếp `Design.TextRole.weighted` cho hai caller chỉ cần bold. |
| DUP-13 · P2 · M | Hai thuật toán đo/xuống dòng tag tại `FlashcardApp/Modules/Discover/DiscoverViewController.swift:335-425` và `FlashcardApp/Modules/Loto/LotoAppearance.swift:174-209`. **MERGE-INTO flow layout của Loto** cho đo và xếp hàng, giữ giới hạn chiều rộng và khả năng reflow khi đổi Dynamic Type của Discover. |
| DUP-14 · P2 · M | Lesson List và Reader lặp setup table, state nền, lifecycle điều hướng tại `FlashcardApp/Modules/LessonList/LessonListViewController.swift:10-47` và `FlashcardApp/Modules/LessonReader/LessonReaderViewController.swift:14-56`. **MERGE-INTO cấu hình table của LessonList** cho phần thật sự giống nhau, giữ delegate, audio và hành vi refresh riêng. Không tạo cây controller mới chỉ để gom vài constraint. |
| DUP-15 · P2 · S | Trình bày tab lưu tên/icon tại `FlashcardApp/Commons/Utils/Enums.swift:10-74` và thứ tự/ID riêng tại `FlashcardApp/Modules/Main/MainPresenter.swift:20-27,55-75`. **MERGE-INTO MainTab** cho đúng năm tuyến, chỉ đưa `Home` về metadata của màn cấp độ. Giữ raw index và ID phục vụ điều hướng hiện hành. |
| DUP-16 · P2 · S | Khung launch tĩnh rất giống nhau tại `FlashcardApp/Base.lproj/LaunchScreen.storyboard:14-29` và `FlashcardApp/Modules/StartUp/StartUp.storyboard:14-29`. **KEEP** tài nguyên LaunchScreen do hệ thống yêu cầu và controller StartUp có retry/loading. Dùng cùng `LaunchBackground` như hiện tại. Nếu dọn XML, giữ một định nghĩa token và tiếp nối hình ảnh từ hệ thống sang root thật. |

## DEAD — code và tuyến điều hướng dư

| ID · mức · cỡ | Bằng chứng và khuyến nghị |
| --- | --- |
| DEAD-01 · P1 · S | `FlashcardApp/Interactors/MainInteractor.swift:10-20` có protocol/class rỗng. `FlashcardApp/Modules/Main/MainWireframe.swift:18-27` tạo để truyền vào `FlashcardApp/Modules/Main/MainPresenter.swift:29-45`, nơi cả interactor và wireframe chỉ được khai báo/gán. **REMOVE** hai injection không đọc và interactor rỗng, giữ luồng dựng tab và storyboard. |
| DEAD-02 · P2 · S | Tìm toàn tracked Swift/test/IB theo tên đầy đủ chỉ thấy định nghĩa `CreateDeskEntity` tại `FlashcardApp/Entities/DeskEntity.swift:60` và `BJTLifeFeedDTO.Headline` tại `FlashcardApp/Networks/BJTClient/Models/BJTLifeFeedDTO.swift:7-10`. Card DTO thực nằm tại dòng 49 và dùng headline phẳng. **REMOVE** hai value type dư. |
| DEAD-03 · P2 · S | Caller scan chỉ thấy khai báo `actionBag` của entry, `widthConstraints` của card library và `wantsMotion` của LifeScene tại `FlashcardApp/Modules/DictionaryEntry/DictionaryEntryPresenter.swift:89`, `FlashcardApp/Modules/Card/Views/CardLibraryViews.swift:27`, `FlashcardApp/Commons/Views/LifeSceneView.swift:85`. **REMOVE** các property riêng chưa đọc hoặc ghi. |
| DEAD-04 · P2 · S | Helper không có người gọi gồm `sfProFont`/enum weight tại `FlashcardApp/Commons/Extensions/Font.swift:12-22`, `withBorder` tại `FlashcardApp/Commons/Extensions/Image.swift:11`, `Constants.mainView` tại `FlashcardApp/Commons/Utils/Constants.swift:14`, `presentWireframe` tại `FlashcardApp/Commons/ViperBase/BaseWireframe.swift:73`, `removeAllArrangedSubviews` tại `FlashcardApp/Commons/Extensions/StackView.swift:11`. **REMOVE** symbol, giữ các extension UIKit khác có caller. |
| DEAD-05 · P2 · S | Các helper register/dequeue dư tại `FlashcardApp/Commons/Extensions/CollectionView.swift:35,39,58,83` và `equalSize` tại `FlashcardApp/Commons/Extensions/View.swift:65` chỉ có định nghĩa trong truy vấn tên qua app/test/IB. **REMOVE** overload không dùng theo chữ ký. |
| DEAD-06 · P2 · S | `FlashcardApp/Commons/Utils/AppImages.swift:11-14,17` có năm static property không được đọc. `FlashcardApp/Entities/CardEntity.swift:52` còn helper set ảnh không ai gọi, trong khi ảnh thẻ đi qua `FlashcardApp/Commons/Views/CardImageView.swift:72-117`. **REMOVE** helper và các symbol dư. Giữ `viFlag` và `jaFlag`. Tài nguyên NoImage được ghi riêng ở UNUSED-02. |
| DEAD-07 · P2 · S | `FlashcardApp/Services/SyncCoordinator.swift:74-75,392-393,1362-1363,1441-1442,1459-1460` phát cùng sự kiện qua relay và NotificationCenter. Tìm `didSyncData` thấy duy nhất khai báo. Today/Card quan sát notification ở `FlashcardApp/Modules/Today/TodayPresenter.swift:241` và `FlashcardApp/Modules/Card/CardPresenter.swift:214`. **REMOVE** relay và giữ notification đang có consumer. |
| DEAD-08 · P2 · S | `FlashcardApp/Commons/Utils/Enums.swift:11-17,23-26,42-45,62-65` còn case `.desk` không được chọn qua bất kỳ route hoặc test nào của enum. Tìm raw-value init của enum cũng không thấy caller. **REMOVE** case khi cùng sửa DUP-15, kiểm tra vị trí tab thực trong `FlashcardApp/Modules/Main/MainPresenter.swift:73-75`. |
| DEAD-09 · P2 · S | `FlashcardApp/SceneDelegate.swift:37-42,62-66` và `FlashcardApp/AppDelegate.swift:32-36` có callback chỉ gồm comment template. `FlashcardApp/Modules/StartUp/StartUpInteractor.swift:12-14` còn mô tả cài database bundled dù mở store hiện hữu ở `FlashcardApp/Services/RealmService.swift:30-49`. **REMOVE** callback rỗng và sửa comment ở declaration đang dùng. |
| DEAD-10 · P2 · S | `FlashcardApp/Modules/Home/HomeWireframe.swift:14` cấu hình `tabBarItem` cho màn Cấp độ dù đây là màn điều hướng từ Today theo `FlashcardApp/Modules/Today/TodayWireframe.swift:100-102` và mảng tab ở `FlashcardApp/Modules/Main/MainPresenter.swift:73`. **REMOVE** wiring tab item ngoài tab nếu tìm trong lane sửa xác nhận không có consumer runtime. Giữ module Home và title màn cấp độ. |

Đã đối chiếu class custom, outlet và storyboard ID ở `FlashcardApp/Modules/Main/Main.storyboard:14-35`, `FlashcardApp/Modules/Setting/Setting.storyboard:15-39`, `FlashcardApp/Modules/StartUp/StartUp.storyboard:14-29` và các wireframe tương ứng. Main còn được chỉ định bởi `FlashcardApp/Info.plist:267-276` và Xcode. LaunchScreen được chọn ở dòng 283-284. Không có VC/module hoặc outlet storyboard nào đủ bằng chứng để xóa. `FixedDaypartProvider` ở `FlashcardApp/Modules/Today/TodayDayJourney.swift:11` có caller XCTest (`FlashcardAppTests/TodayDayJourneyTests.swift:61,210,252,294,379`), có thể chuyển test target nếu lane sau cần siết production surface. Stub bảng Realm cũ được giữ để đọc fixture nâng cấp (`FlashcardApp/Services/RealmService.swift:22-25,53-56`, `FlashcardAppTests/RealmServiceTests.swift:482-486,553-566`). Selector, delegate UIKit và symbol Xcode sinh được xem theo đường gọi tương ứng, không suy ra dead từ số lần hiện tên.

## UNUSED — tài nguyên, bản dịch và dependencies

| ID · mức · cỡ | Bằng chứng và khuyến nghị |
| --- | --- |
| UNUSED-01 · P2 · S | 20 named colors không có consumer asset trong Swift, IB hoặc build config. `FlashcardApp/Commons/Utils/DesignSystem.swift:35-110` định nghĩa semantic colors bằng UIKit/RGB, kể cả tên trùng dạng Design.Color.textPrimary. Danh sách manifest asset ở phụ lục. **REMOVE** sau khi build kiểm symbol do Xcode sinh. Giữ AppIcon và AccentColor theo `FlashcardApp.xcodeproj/project.pbxproj:2840-2841`, LaunchBackground theo `FlashcardApp/Base.lproj/LaunchScreen.storyboard:18,28`. |
| UNUSED-02 · P2 · S | `FlashcardApp/Assets.xcassets/Images/Welcome/dot.imageset/Contents.json:1` và `FlashcardApp/Assets.xcassets/Images/icSearch.imageset/Contents.json:1` thiếu caller kể cả tên symbol sinh. `FlashcardApp/Assets.xcassets/Images/NoImage.imageset/Contents.json:4` chỉ có lớp bọc chết `FlashcardApp/Commons/Utils/AppImages.swift:17`. **REMOVE** cả ba cùng DEAD-06. JP/VN và Google Logo còn caller tại `FlashcardApp/Commons/Utils/AppImages.swift:15-16`, `FlashcardApp/Services/LifePlaceProvider.swift:143` và `FlashcardApp/Modules/MailLogin/MailLoginViewController.swift:195`. |
| UNUSED-03 · P1 · S | **6 khóa Kanji** thiếu qua **7 điểm gọi** ở `FlashcardApp/Modules/Dictionary/DictionaryViewController.swift:112`, `FlashcardApp/Modules/KanjiBrowse/KanjiBrowseWireframe.swift:14`, `FlashcardApp/Modules/KanjiBrowse/KanjiBrowseViewController.swift:62,71,155,157` và `FlashcardApp/Modules/KanjiBrowse/Views/KanjiCardCell.swift:70`. Khóa thứ bảy ở `FlashcardApp/Modules/LevelEntryDetail/LevelEntryDetailViewController.swift:110` dùng “Read & Speak”, “Spoken Content” vẫn được Dictionary dùng tại `FlashcardApp/Modules/DictionaryEntry/DictionaryEntryViewController.swift:295` và có trong catalog tại `FlashcardApp/Resources/Localizable.xcstrings:20425`. **FIX** thêm hoặc đổi các khóa có vi/en/ja. Với “Loading” dùng lại “Loading…” tại catalog dòng 4500. |
| UNUSED-04 · P2 · M | 51 ứng viên trong 1.256 khóa không khớp literal Swift/IB/plist sản phẩm theo phép so sánh bảo thủ. Bằng chứng theo dòng ở phụ lục. **REMOVE** sau khi loại trừ tra cứu động và xuất từ storyboard. Khi sửa UNUSED-03, cập nhật cả hai màn dùng lời hướng dẫn giọng đọc hoặc giữ riêng khóa vẫn có caller. |
| UNUSED-05 · P2 · S | `FlashcardApp.xcodeproj/project.pbxproj:2034-2044,3077-3083` liên kết cả Realm và RealmSwift. App/test import RealmSwift, product này đã phụ thuộc target Realm ở manifest của pin 10.36.0 (`FlashcardApp.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved:95`). **REMOVE** liên kết trực tiếp Realm nếu build xác nhận product bắc cầu đủ. Giữ pin Realm Swift và Realm Core. |
| UNUSED-06 · P2 · S | `FlashcardApp/FlashcardApp.entitlements:5-8` có keychain-access-groups rỗng. `FlashcardApp/Services/AuthSession.swift:20-27` sử dụng token manager. **REMOVE** mảng rỗng sau khi so entitlement thực của bản ký và kiểm tra giữ session khi cập nhật. **KEEP** entitlement Apple Sign-In được dùng ở `FlashcardApp/Services/AppleIDTokenProvider.swift:59-91`. |

Tám product trực tiếp còn lại có consumer. Alamofire và RxSwift ở API, RxCocoa trong binding UI, RealmSwift ở store, Kingfisher ở ảnh, GoogleSignIn ở auth, GoogleMobileAds và GoogleUserMessagingPlatform ở AdsService. RxRelay được dùng qua Rx. AppAuth, AppCheck, GoogleUtilities, GTMAppAuth, GTMSessionFetcher, interop và Realm Core là dependency bắc cầu trong cache đúng revision. Danh sách product ở `FlashcardApp.xcodeproj/project.pbxproj:2034-2044,3043-3088`. Không có tệp font ttf/otf/ttc hoặc UIAppFonts được track. Hiragino được chọn theo tên font hệ thống ở `FlashcardApp/Commons/Utils/DesignSystem.swift:219-235`. 331 tệp Swift đều có tên trong Sources phase. Không thấy backup, swap, archive, IPA hoặc file merge bị track theo bộ lọc phụ lục. Tài liệu và ảnh kiểm thử đã có các thư mục theo đợt, ví dụ `docs/ui-redesign/overhaul-2026-11-25/REVIEW.md:44`, và nằm ngoài Resources phase. Danh sách 14 tệp rác nằm ở phụ lục.

## PERF — công việc trên main, cập nhật và kích thước

| ID · mức · cỡ | Bằng chứng và khuyến nghị |
| --- | --- |
| PERF-01 · P1 · L | Cold start gọi prepareDatabase đồng bộ từ controller qua `FlashcardApp/Modules/StartUp/StartUpPresenter.swift:54-71`, `FlashcardApp/Modules/StartUp/StartUpInteractor.swift:26-33` đến `FlashcardApp/Services/RealmService.swift:34-46,53-93`. Realm có migration duyệt nhiều bảng và có thể compact lúc open. Timer grace dùng MainScheduler nên không vẽ trong lúc open chặn main. **FIX** đo cold/upgraded store rồi chuyển phần chuẩn bị tốn thời gian khỏi main nếu cần, mở lại Realm trên thread dùng và giữ fixture nâng cấp. |
| PERF-02 · P1 · M | Today reload đồng bộ trên appearance/notification, gọi deckChoices rồi plan. Cả hai gọi getAll, chuyển mọi thẻ thành entity và sort. Tiến độ tuần và weak skill đọc attempts riêng. `FlashcardApp/Modules/Today/TodayPresenter.swift:241-244,259-269,508-510`, `FlashcardApp/Interactors/TodayInteractor.swift:50-69,84-111`, `FlashcardApp/Storage/Managements/DeskManagement.swift:55-58`, `FlashcardApp/Storage/Models/RDesk.swift:33-41`. **FIX** đọc một snapshot tối thiểu, giữ value type khi qua thread và đo thư viện lớn. |
| PERF-03 · P1 · M | Callback Life/Radar/Streak gọi publish tại `FlashcardApp/Modules/Today/TodayPresenter.swift:238-254,295-350`, lắp lại Quest/Journey và render toàn tab. Render cấu hình cả rail, footer và hub, trong đó hub có đường remove/add stack ở `FlashcardApp/Modules/Today/TodayViewController.swift:167-216` và `FlashcardApp/Modules/Today/TodayLifeHubView.swift:398-414,558-576`. **FIX** bỏ render dư theo section, giữ cập nhật giờ và confetti. |
| PERF-04 · P1 · M | Radar đọc và giải mã cache đồng bộ tại caller Today. Kết quả mạng quan sát trên main rồi ghi cache và decode. `FlashcardApp/Modules/Today/TodayRadar.swift:49-70`, `FlashcardApp/Interactors/DailyRadar.swift:144-153`, `FlashcardApp/Modules/Today/TodayPresenter.swift:279-282`. **FIX** đẩy file I/O và decode khỏi main, tái sử dụng snapshot khi cache chưa đổi, vẫn cập nhật ngày và ngôn ngữ. |
| PERF-05 · P1 · M | Mỗi render Cards dựng lại section và reload table kể cả khi tìm kiếm tại `FlashcardApp/Modules/Card/CardPresenter.swift:380-418,489-493` và `FlashcardApp/Modules/Card/Views/CardViewController.swift:137-204,278-289`. Dictionary và Saved reload toàn table cho pagination ở `FlashcardApp/Modules/Dictionary/DictionaryViewController.swift:234-250` và `FlashcardApp/Modules/DictionarySaved/DictionarySavedViewController.swift:92-102`. **FIX** cập nhật hàng thay đổi, tránh render state không đổi và giữ scroll/focus. |
| PERF-06 · P2 · S | CardStudy đọc attribution JSON đồng bộ lần đầu cho từng ảnh khi dựng state đổi thẻ, memoize theo phiên. `FlashcardApp/Modules/CardStudy/CardStudyPresenter.swift:314-339` và `FlashcardApp/Services/CardImageStore.swift:202-205`. **FIX** nạp metadata cùng ảnh hoặc preload giá trị nhẹ. Đường tải ảnh chính có worker tại `FlashcardApp/Commons/Views/CardImageView.swift:82-97`, encode ảnh người dùng chạy nền tại `FlashcardApp/Interactors/CreateDeskInteractor.swift:107-113`. |
| PERF-07 · P2 · M | Kanji grid dùng cacheOriginalImage thiếu downsampling ở `FlashcardApp/Modules/KanjiBrowse/Views/KanjiCardCell.swift:126-145`, ảnh chỉ chiếm 45% bề ngang cell ở dòng 103. **FIX** downsample theo kích thước hiển thị như `FlashcardApp/Commons/Views/CardImageView.swift:101-107`, đo bộ nhớ theo ảnh thực và giữ reset reuse. |
| PERF-08 · P2 · S | CADisplayLink giữ drum trong lúc spin, drum giữ link. Có đường giải phóng khi rời window và hết spin ở `FlashcardApp/Modules/Loto/LotoLabView.swift:73-83,105-132,486-498`. Chưa có bằng chứng leak sau dismissal. **MERGE-INTO mẫu weak target của StrokeOrderView** (`FlashcardApp/Modules/DictionaryEntry/Views/StrokeOrderView.swift:73-91`) và giữ stop khi hủy. |
| PERF-09 · P2 · M | Spin Loto lấy accelerometer qua callback main, đồng thời UIKit Dynamics cấp phát push mỗi frame tại `FlashcardApp/Services/LotoMotionSampler.swift:20-43`, `FlashcardApp/Modules/Loto/LotoLabView.swift:122-132,463-484`. **FIX** đo frame time khi spin rồi chỉ lấy/chuyển mẫu tối thiểu. Giữ hiệu ứng và Reduce Motion. |
| PERF-10 · P1 · M · GAP | Chưa có app bundle hoặc archive khớp 061d0e6 trong các vị trí build/cache đã tìm. Payload nguồn lớn nằm ở phase tài nguyên `FlashcardApp.xcodeproj/project.pbxproj:2140-2151`. **FIX** lấy archive thực, đo tổng và phân rã app executable, Frameworks, Assets.car, bundle SDK, lproj và dữ liệu. Dùng App Thinning Size Report cho tải/cài. |

| Thành phần | Byte nguồn | Bằng chứng |
| --- | ---: | --- |
| Mẫu nét chữ | 1.942.275 | `FlashcardApp.xcodeproj/project.pbxproj:2144` và `FlashcardApp/Services/HandwritingRecognitionService.swift:163-165`. |
| Logo nguồn AppIcon | 1.482.049 | `FlashcardApp/Assets.xcassets/AppIcon.appiconset/Contents.json:1-8`. Asset compiler có thể biên dịch lại. |
| Catalog nội dung | 770.188 | `FlashcardApp/Resources/Localizable.xcstrings:1-3` và `FlashcardApp.xcodeproj/project.pbxproj:2147`. Bundle chứa đầu ra theo ngôn ngữ. |
| Tổng ba tệp nguồn | 4.194.512 | Tổng byte logic trước biên dịch/thinning, chưa gồm mã và SDK. |
| Tổng .app và phân rã bundle | GAP | Cần archive đúng commit và variant. Kích thước checkout hoặc SDK đa kiến trúc chỉ dùng để rà nguồn. |

## UI — tính nhất quán, khả năng tiếp cận và iOS 26

| ID · mức · cỡ | Bằng chứng và khuyến nghị |
| --- | --- |
| UI-01 · P1 · M | Trục ngày dùng font cố định 10–11 pt và node kích thước cố định tại `FlashcardApp/Modules/Today/TodayDayJourneyView.swift:229-230,265-267,357-395`. **FIX** dùng font semantic và mở chiều cao ở cỡ trợ năng, ưu tiên giờ, tên và trạng thái đọc được. |
| UI-02 · P1 · S | Node Today là accessibility element dạng button, nhãn chỉ có tên/giờ. Dấu, vòng và tint riêng biểu diễn current/done/missed/focus. `FlashcardApp/Modules/Today/TodayDayJourneyView.swift:359-361,405-438`. **FIX** thêm giá trị trạng thái bản địa hóa và selected trait, tránh lặp tiêu đề khi chọn JA. |
| UI-03 · P1 · M | Lưới Kanji cố định hai cột tỉ lệ 4:5, header 40 pt, badge 24 pt, gloss hai dòng. `FlashcardApp/Modules/KanjiBrowse/KanjiBrowseViewController.swift:25-35,108-114,126-148`, `FlashcardApp/Modules/KanjiBrowse/Views/KanjiCardCell.swift:43-55,98-104`. **FIX** một cột hoặc chiều cao theo nội dung ở cỡ trợ năng, kiểm tra tiêu đề dài và VoiceOver. |
| UI-04 · P1 · S | Header và thẻ Kanji luôn ưu tiên titleVi, glossVi, meaningVi. `FlashcardApp/Modules/KanjiBrowse/KanjiBrowseViewController.swift:154-157`, `FlashcardApp/Modules/KanjiBrowse/Views/KanjiCardCell.swift:126-134`. **FIX** dùng dữ liệu backend theo ngôn ngữ có thật, ưu tiên JA cho app JA và xác minh contract EN trước khi hiển thị. |
| UI-05 · P2 · S | Kanji cell có nền trắng và màu chữ cố định, border CGColor lấy lúc setup. `FlashcardApp/Modules/KanjiBrowse/Views/KanjiCardCell.swift:24-40,57-70`. **FIX** kiểm tra nền poster sáng trong Dark Mode, dùng border thích ứng cho chrome và resolve lại khi đổi trait. |
| UI-06 · P2 · S | Rail Today lấy CGColor cho selected/upcoming lúc render. Action card resolve lúc configure. `FlashcardApp/Modules/Today/TodayDayJourneyView.swift:352-395,418-437,505-507`. **FIX** áp dụng lại màu khi đổi Light/Dark, theo mẫu `FlashcardApp/Modules/DictionaryEntry/Views/StrokeOrderView.swift:59,170-181`. |
| UI-07 · P1 · S | Voice Search gắn nhãn trên UIImage của bookmark slot tại `FlashcardApp/Modules/Dictionary/DictionaryViewController.swift:90-99,152-154`. Các action khác đặt nhãn trên bar item ở dòng 102-113. **FIX** bảo đảm tên “Voice search” đến được điều khiển có thể bấm. Tên thực VoiceOver công bố cần kiểm trên thiết bị. |
| UI-08 · P2 · M | Review/Study dùng capsule, chiều cao nút 56 và panel hành động đi cùng card min 320 pt. `FlashcardApp/Modules/CardReview/Views/CardReviewViewController.swift:115-122,181-200,350-378`, `FlashcardApp/Modules/CardStudy/Views/CardStudyViewController.swift:145-151`, `FlashcardApp/Modules/CardStudy/Views/StudyReviewViews.swift:55-99`. **FIX** dùng hit target/corner token thích ứng, bố cục dọc khi chữ lớn và giữ rating dùng được khi bàn phím mở. Audit không thấy banner ở hai màn này. |
| UI-09 · P2 · M | Discover hero có gold và tile opacity riêng, các thẻ khác dùng surface chung. `FlashcardApp/Modules/Discover/DiscoverViewController.swift:148-169,211-216,239-287`. **FIX** dùng token chrome chung, giữ nhận diện tính năng và reflow ở dòng 219-235, kiểm tra Increase Contrast. |
| UI-10 · P2 · M | New Deck dùng pageSheet/detent riêng, Saved có medium/large, Scan full-screen. Settings giữ table storyboard với hairline inset 56 pt. `FlashcardApp/Modules/Card/Views/NewDeckOptionsViewController.swift:9-32`, `FlashcardApp/Modules/Dictionary/DictionaryWireframe.swift:54-72`, `FlashcardApp/Modules/Setting/SettingViewController.swift:44-61`. **FIX** thống nhất grabber, nút đóng và cuộn ở các sheet tương đương, giữ full-screen camera. Panel rating, grouped Settings và CTA tự vẽ là các khu vực còn dùng bố cục UIKit quen thuộc từ iOS 16. Kiểm tra ảnh iOS 26 trước khi chốt mức polish. |
| UI-11 · P2 · S | Tab bar dùng mặc định native tại `FlashcardApp/Modules/Main/MainTabbarController.swift:10-20`, với năm route ở `FlashcardApp/Modules/Main/MainPresenter.swift:55-75`. **KEEP** renderer native và kiểm tra nhãn trên iPhone/iPad khi có archive. Comment “four tabs” lỗi thời, Today còn ID tab_levels dùng bởi test. [Apple HIG về tab bar](https://developer.apple.com/design/human-interface-guidelines/tab-bars). |
| UI-12 · P1 · M | Trạng thái idle/loading/error của năm tab triển khai theo bảng dưới. **MERGE-INTO StateView** cho cách thể hiện loading, retry và accessibility dùng chung. Giữ lỗi cạnh phần dữ liệu bị ảnh hưởng và để nội dung local tiếp tục dùng được. |

| Tab | Idle/empty | Loading/error | Bằng chứng đối chiếu |
| --- | --- | --- | --- |
| Today | Onboarding/không có deck và section tùy dữ liệu | Failure panel và trạng thái phụ từ loader | `FlashcardApp/Modules/Today/TodayPresenter.swift:95-101,283-291,362-408`, `FlashcardApp/Modules/Today/TodayViewController.swift:167-216,479-521` |
| Dictionary | Home lookup, history và kết quả | StateView chính, spinner và retry phân trang ở footer | `FlashcardApp/Modules/Dictionary/DictionaryViewController.swift:170-225,389-435` |
| Cards | Theo scope, tài khoản hoặc local | StateView toàn list hoặc footer lỗi của deck tài khoản | `FlashcardApp/Modules/Card/Views/CardViewController.swift:137-198,233-267` |
| Discover | Registry tuyến cố định và card phụ theo state | Discover ẩn dữ liệu phụ rỗng, màn con tự xử lý lỗi | `FlashcardApp/Modules/Discover/DiscoverPresenter.swift:30-76`, `FlashcardApp/Modules/Discover/DiscoverViewController.swift:18-42,300-326`, `FlashcardApp/Modules/Magazine/MagazineViewController.swift:100-147` |
| Settings | Table theo section guest/account | Lỗi tác vụ qua alert, Data Export có StateView | `FlashcardApp/Modules/Setting/SettingViewController.swift:64-69,96-146`, `FlashcardApp/Modules/Setting/SettingPresenter.swift:418-445`, `FlashcardApp/Modules/Setting/DataExportViewController.swift:124-144` |

## STORE — điều kiện phát hành

| ID · mức · cỡ | Bằng chứng và khuyến nghị |
| --- | --- |
| STORE-01 · P0 · L | **Manifest SDK thiếu ở pin hiện tại.** Apple liệt kê Kingfisher, RealmSwift, RxCocoa và RxSwift. Đã so SHA của toàn bộ 14 checkout với lockfile. Các pin Kingfisher 7.6.2, Realm Swift 10.36.0/Realm Core 13.4.1, RxSwift 6.5.0 không có file xcprivacy trong checkout, nhưng product đều được link ở `FlashcardApp.xcodeproj/project.pbxproj:2038-2043`, lockfile `FlashcardApp.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved:77-111`. Manifest app được copy ở `FlashcardApp.xcodeproj/project.pbxproj:2148` và chỉ khai UserDefaults, không cung cấp manifest cấp SDK. **FIX** xử lý các pin trong lane release riêng và xác minh từng SDK trong archive, bảo toàn dữ liệu khi đổi Realm. Mức P0 áp dụng cho bản gửi mới hoặc update bổ sung SDK thuộc danh sách, tình trạng submission thực là GAP. [Yêu cầu third-party SDK của Apple](https://developer.apple.com/support/third-party-SDK-requirements/). |
| STORE-02 · P0 · M · GAP | **AdMob/ATT và khai báo dữ liệu.** AdsService kiểm UMP và gọi Mobile Ads trước banner request, không tìm thấy request ATT hay key NSUserTrackingUsageDescription trong app. `FlashcardApp/Services/AdsService.swift:18-36,58-90,146-160` và `FlashcardApp/Info.plist:252-261`. Manifest binary iOS của Google Mobile Ads 13.12.0 có 7 loại dữ liệu, trong đó Device ID đánh dấu tracking ở cấp loại. UMP có 3 loại. Bản nháp repo ghi App Privacy chưa chốt ở `docs/privacy/admob-release-draft.md:31-41`. **FIX** đối chiếu cấu hình UMP/mediation thực và tracking theo định nghĩa Apple, xác minh trước/sau consent, hoàn thiện policy và App Privacy theo hành vi thực. Chỉ thêm ATT flow trước tracking nếu build thực sự tracking. UMP consent một mình chưa chứng minh tình trạng ATT. [Apple 5.1.2](https://developer.apple.com/app-store/review/guidelines/#data-use-and-sharing), [Google Mobile Ads data disclosure](https://developers.google.com/admob/ios/privacy/data-disclosure). |
| STORE-03 · P0 · M | **UGC qua link thiếu thao tác báo cáo/chặn trong chính preview.** Public detail có nút và guard cho người dùng khác ở `FlashcardApp/Modules/RemoteDeck/Views/RemoteDeckViewController.swift:180-191`, `FlashcardApp/Modules/RemoteDeck/RemoteDeckPresenter.swift:220-264`, endpoint ở `FlashcardApp/Networks/BJTClient/BJTFlashcardLibraryAPI.swift:80-91`. Public link mở từ Cards rồi hiển thị title, số thẻ và samples với một CTA lưu, kể cả đối với deck chỉ chia sẻ bằng link. `FlashcardApp/Modules/Card/CardWireframe.swift:102-104`, `FlashcardApp/Modules/RemoteDeck/Views/SharedDeckViewController.swift:49-55,84-117`, `FlashcardApp/Modules/RemoteDeck/SharedDeckPresenter.swift:40-46,73-91`. **FIX** cung cấp report và block phù hợp link, kiểm tra cả guest và signed-in, giữ hiệu lực chặn ở các entry point. Hợp đồng moderation theo share token là GAP, không dùng endpoint public ID khi chưa có hỗ trợ. [Apple 1.2](https://developer.apple.com/app-store/review/guidelines/#user-generated-content). |
| STORE-04 · P0 · L · GAP | **Thực thi moderation.** Private deck có thể chia sẻ link qua `FlashcardApp/Modules/RemoteDeck/RemoteDeckPresenter.swift:268-296`. Các hook report/block và đường hỗ trợ ở `FlashcardApp/Networks/BJTClient/BJTFlashcardLibraryAPI.swift:80-91`, `FlashcardApp/Modules/Setting/SettingWireframe.swift:162-174` chưa chứng minh server lọc objectionable text/ảnh trước khi công khai, bảo đảm SLA xử lý, hoặc block thực sự làm mất nội dung trên mọi feed. iOS chỉ thấy Terms trong Settings tại `FlashcardApp/Modules/Setting/SettingPresenter.swift:638-647`, chưa có nút đồng ý trong luồng đăng nhập `FlashcardApp/Modules/MailLogin/MailLoginViewController.swift:275-297`. **FIX** xác nhận filter, quy trình tiếp nhận/xử lý, contact và hiệu lực block bằng fixture server/thiết bị, đối chiếu UGC Terms và Review Notes. [Apple 1.2](https://developer.apple.com/app-store/review/guidelines/#user-generated-content). |
| STORE-05 · P0 · L · GAP | **Xóa tài khoản và Apple credential.** Settings có confirm rồi gọi xóa, API dùng POST auth/delete, thành công clear local session. `FlashcardApp/Modules/Setting/SettingWireframe.swift:106-117`, `FlashcardApp/Modules/Setting/SettingPresenter.swift:418-440`, `FlashcardApp/Services/AuthSession.swift:170-186`, `FlashcardApp/Networks/BJTClient/NativeAuthAPI.swift:120-124`. Apple sign-in chỉ chuyển idToken/nonce tại `FlashcardApp/Services/AppleIDTokenProvider.swift:82-90` và `FlashcardApp/Networks/BJTClient/NativeAuthAPI.swift:100-101`. Success alert hướng dẫn thu hồi bằng Settings. Không tìm thấy observer credentialRevokedNotification hoặc getCredentialState trong app. Hồ sơ server cũ ghi email xóa xong ở `docs/plans/kiokoto-ios-orca-status.md:19`, còn kế hoạch sync ghi rủi ro dữ liệu liên quan tại `docs/plans/sync-2026-12-02/SYNC_DESIGN.md:177,647-649`. **FIX** xác minh xóa payload liên quan/UGC và trạng thái sau revoke, hỗ trợ code exchange/revoke cho tài khoản mới theo TN3194. Apple cho phép thủ công nếu không còn token/code và yêu cầu xử lý revoke. Thiếu bằng chứng backend hiện tại, chưa kết luận dữ liệu mồ côi đang xảy ra. [Apple 5.1.1(v)](https://developer.apple.com/help/app-review/guideline-reference/5-1-1-account-deletion), [TN3194](https://developer.apple.com/documentation/technotes/tn3194-handling-account-deletions-and-revoking-tokens-for-sign-in-with-apple). |
| STORE-06 · P0 · S | **Mô tả mic không khớp Shadowing.** Plist và vi/en/ja mô tả chỉ Voice Search và audio không lưu, nhưng Shadowing yêu cầu mic và ghi m4a cục bộ để nghe lại, xóa thư mục khi rời. `FlashcardApp/Info.plist:254-255`, `FlashcardApp/Resources/InfoPlist.xcstrings:76-98`, `FlashcardApp/Services/ShadowingRecorder.swift:10-29`, `FlashcardApp/Modules/LessonReader/ShadowingPresenter.swift:69,86-112,140-145`. **FIX** mô tả cả hai tác vụ và vòng đời tệp tạm ở ba locale. [Apple 5.1.1(ii)](https://developer.apple.com/app-store/review/guidelines/#data-collection-and-storage). |
| STORE-07 · P0 · S | **Thiếu NSMotionUsageDescription.** Loạt quay Loto khởi động lấy accelerometer trên thiết bị hỗ trợ tại `FlashcardApp/Modules/Loto/LotoLabView.swift:463-472`, `FlashcardApp/Services/LotoMotionSampler.swift:13-32`. Key vắng trong `FlashcardApp/Info.plist:252-259` và `FlashcardApp/Resources/InfoPlist.xcstrings:28-123`. **FIX** khai mục đích cho vi/en/ja nếu giữ cảm biến, hoặc bỏ nguồn cảm biến. Xác minh khi cấp, từ chối hoặc không có sensor trên thiết bị. Phạm vi crash/prompt của API thô là GAP. [Apple Core Motion](https://developer.apple.com/documentation/coremotion/), [NSMotionUsageDescription](https://developer.apple.com/documentation/bundleresources/information-property-list/nsmotionusagedescription). |
| STORE-08 · P1 · M · GAP | **Required Reason API / dữ liệu của app.** Manifest `FlashcardApp/Resources/PrivacyInfo.xcprivacy:4-16` chỉ khai CA92.1 cho UserDefaults. Analytics opt-in gửi event ở `FlashcardApp/Services/AnalyticsService.swift:94-112,138-158`. Auth gửi thông tin tài khoản ở `FlashcardApp/Networks/BJTClient/NativeAuthAPI.swift:83-119`. Loto dùng uptime ns làm entropy local tại `FlashcardApp/Modules/Loto/LotoLabView.swift:501-518`. Apple liệt kê các API boot time cụ thể. DispatchTime dựa vào đồng hồ Mach nhưng call site này không gọi trực tiếp hai symbol được liệt kê. **FIX** lập bản đồ dữ liệu app/backend theo Privacy Report, xác minh binary symbols và lý do phù hợp. Cân nhắc bỏ uptime thô khỏi entropy thay vì chọn reason không khớp mục đích. [Apple Required Reason API](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api), [Apple DispatchTime](https://developer.apple.com/documentation/dispatch/dispatchtime). |
| STORE-09 · P1 · S · GAP | **Export compliance.** Key ITSAppUsesNonExemptEncryption vắng trong `FlashcardApp/Info.plist:4-24,252-285` và build settings Release ở `FlashcardApp.xcodeproj/project.pbxproj:2837-2863`. App dùng HTTPS và CryptoKit (Apple nonce ở `FlashcardApp/Services/AppleIDTokenProvider.swift:4-6,59-72`, chữ ký băm Loto). **FIX** chốt câu trả lời export compliance với chủ release theo mã/SDK và quốc gia, điền key hoặc hồ sơ đúng kết quả. [Apple App Store Connect về encryption](https://developer.apple.com/help/app-store-connect/manage-app-information/determine-and-upload-app-encryption-documentation/). |
| STORE-10 · P1 · S · GAP | **Version/build.** Release cấu hình 1.0 (1), target iOS 26.0. Scheme Production Archive dùng Release tại `FlashcardApp.xcodeproj/project.pbxproj:2844,2853,2858`, `FlashcardApp.xcodeproj/xcshareddata/xcschemes/FlashcardApp-Production.xcscheme:105-108`. **FIX** kiểm số build đã upload và chọn build tiếp theo nếu 1 đã dùng. So plist/SDK/bundle ID của archive thực với cấu hình source. |
| STORE-11 · P2 · S | **Launch argument test có mặt trong Release.** Seed data, fixture search/Discover/Loto và chọn tab đều có DEBUG guard (`FlashcardApp/Services/DebugFixtures.swift:1-14`, `FlashcardApp/Networks/BJTClient/BJTSearchAPI.swift:37-45`, `FlashcardApp/Modules/Discover/DiscoverViewController.swift:60-79`, `FlashcardApp/Modules/Loto/LotoWireframe.swift:23-35`, `FlashcardApp/Modules/Main/MainPresenter.swift:76-83`). AdsService đọc -disableAds và XCTest environment không có guard tại `FlashcardApp/Services/AdsService.swift:26-29`. **FIX** giới hạn override cho test/Debug nếu không có chủ đích production. Giữ behavior consent thật. |
| STORE-12 · P2 · S | **Endpoint và định danh.** `FlashcardApp/Environments/ReleaseConfig.xcconfig:2-11` dùng HTTPS production và public AdMob/OAuth identifiers, `FlashcardApp/Environments/BaseConfig.xcconfig:13-25` tạo redirect từ client ID, `FlashcardApp/Modules/Setting/SettingWireframe.swift:170-175` dùng host legal cố định. Quét theo loại key/credential trong tracked config/source không thấy secret nhúng được xác nhận. Plist chung vẫn cho phép hai loopback HTTP tại `FlashcardApp/Info.plist:231-251`. **KEEP** public IDs/endpoints và các guard, **FIX** chuyển ngoại lệ loopback sang config local nếu việc đóng gói xác nhận cần. Tệp production.local.xcconfig bị ignore và không thuộc phạm vi quét secret. |
| STORE-13 · P1 · M · GAP | **Age rating, listing và Loto.** Màn đưa cảnh báo xác suất trước số và mở trang kết quả HTTPS từ backend, không thấy đặt cược hoặc thanh toán trong luồng (`FlashcardApp/Modules/Loto/LotoViewController.swift:104-135,176-185`, `FlashcardApp/Modules/Loto/LotoViews.swift:240-260`, `FlashcardApp/Modules/Loto/LotoWireframe.swift:40-43`). Repo ghi age rating còn nháp tại `docs/privacy/admob-release-draft.md:39-41`. **FIX** hoàn thiện age rating/Review Notes theo Loto, public deck và ads thực. Xác minh đích URL theo storefront có phân phối. Kết luận về phân loại của Apple và metadata thực là GAP. [Apple 2.3.6 và 5.3](https://developer.apple.com/app-store/review/guidelines/). |

**Các control hiện diện.** Email/Google/Apple và dùng không đăng nhập được wired qua `FlashcardApp/Modules/MailLogin/MailLoginViewController.swift:140-157,275-297`. Sign in with Apple có button hệ thống, entitlement tại `FlashcardApp/FlashcardApp.entitlements:5-6`. Camera, mic, speech và location đều có key và vi/en/ja tại `FlashcardApp/Info.plist:252-259`, `FlashcardApp/Resources/InfoPlist.xcstrings:28-123`. Chọn ảnh qua PHPicker (`FlashcardApp/Modules/DictionaryScan/DictionaryScanViewController.swift:251-258`), không thấy yêu cầu truy cập đầy đủ thư viện ảnh. Settings có Privacy Policy, Terms, Support và Report an ad (`FlashcardApp/Modules/Setting/SettingPresenter.swift:638-659`). Bản cache đúng revision có manifest ở Alamofire, GoogleSignIn, AppAuth, GoogleUtilities, GTMAppAuth, GTMSessionFetcher và binary arm64 Google Mobile Ads/UMP. Không có manifest trong source checkout app-check và interop. Kiểm đúng target được kéo vào archive và required API thực tại STORE-01/08. Tình trạng chữ ký, privacy report gộp, link policy thực tế, Review Notes/demo account và trạng thái upload cần kiểm bằng archive/App Store Connect.

## Phụ lục kiểm kê có thể chạy lại

Sử dụng danh sách track ở commit audit. Các vị trí kiểm bundle gồm worktree, Xcode DerivedData/Build/Products, Xcode Archives và bundle app đã cài trong CoreSimulator. Archive Xcode hiện diện thuộc dự án khác. Lệnh dưới đây xác định rác, thành phần tài nguyên, framework trực tiếp và ba tệp nguồn lớn. Scan dependency đối chiếu mỗi pin revision với git HEAD của checkout có sẵn trước khi tìm manifest.

```sh
git ls-files | rg -i '(^|/)(\.ds_store|__pycache__/[^/]+|.*\.(pyc|pyo|bak|orig|rej|swp|ipa)|.*~)$'
git ls-files 'FlashcardApp/Assets.xcassets/*/Contents.json'
rg -n 'in Resources|packageProductDependencies|productName =' FlashcardApp.xcodeproj/project.pbxproj
jq -r '.pins[] | [.identity,.state.version,.state.revision] | @tsv' \
  FlashcardApp.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved
wc -c FlashcardApp/Resources/HandwritingTemplates.bin \
  FlashcardApp/Assets.xcassets/AppIcon.appiconset/FlashcardLogo.png \
  FlashcardApp/Resources/Localizable.xcstrings
```

### Tệp rác và tài nguyên catalog

Tệp nhị phân dưới đây được dẫn theo path đầy đủ trong index Git.

- `.DS_Store`
- `.claude/skills/ui-ux-pro-max/scripts/__pycache__/core.cpython-314.pyc`
- `.claude/skills/ui-ux-pro-max/scripts/__pycache__/design_system.cpython-314.pyc`
- `.claude/skills/ui-ux-pro-max/scripts/__pycache__/search.cpython-314.pyc`
- `FlashcardApp/.DS_Store`
- `FlashcardApp/Assets.xcassets/.DS_Store`
- `FlashcardApp/Assets.xcassets/Colors/.DS_Store`
- `FlashcardApp/Assets.xcassets/Images/.DS_Store`
- `FlashcardApp/Assets.xcassets/Images/Flags/.DS_Store`
- `FlashcardApp/Assets.xcassets/Images/Welcome/.DS_Store`
- `FlashcardApp/Commons/.DS_Store`
- `FlashcardApp/Modules/.DS_Store`
- `FlashcardApp/Networks/.DS_Store`
- `FlashcardApp/Vendors/.DS_Store`

20 color assets ứng viên UNUSED-01. AccentColor nằm ngoài thư mục Colors và được giữ theo cấu hình target.

- `FlashcardApp/Assets.xcassets/Colors/AccentGreen.colorset/Contents.json:1`
- `FlashcardApp/Assets.xcassets/Colors/AccentRed.colorset/Contents.json:1`
- `FlashcardApp/Assets.xcassets/Colors/AppDarkGray.colorset/Contents.json:1`
- `FlashcardApp/Assets.xcassets/Colors/AppLightGray.colorset/Contents.json:1`
- `FlashcardApp/Assets.xcassets/Colors/AppPlaceholderText.colorset/Contents.json:1`
- `FlashcardApp/Assets.xcassets/Colors/AppPrimary.colorset/Contents.json:1`
- `FlashcardApp/Assets.xcassets/Colors/AppSecondary.colorset/Contents.json:1`
- `FlashcardApp/Assets.xcassets/Colors/Background.colorset/Contents.json:1`
- `FlashcardApp/Assets.xcassets/Colors/CardBackground.colorset/Contents.json:1`
- `FlashcardApp/Assets.xcassets/Colors/DictionaryBackground.colorset/Contents.json:1`
- `FlashcardApp/Assets.xcassets/Colors/HighlightYellow.colorset/Contents.json:1`
- `FlashcardApp/Assets.xcassets/Colors/ImageBackground.colorset/Contents.json:1`
- `FlashcardApp/Assets.xcassets/Colors/InteractivePurple.colorset/Contents.json:1`
- `FlashcardApp/Assets.xcassets/Colors/NotificationOrange.colorset/Contents.json:1`
- `FlashcardApp/Assets.xcassets/Colors/QuizCorrect.colorset/Contents.json:1`
- `FlashcardApp/Assets.xcassets/Colors/QuizIncorrect.colorset/Contents.json:1`
- `FlashcardApp/Assets.xcassets/Colors/SeparatorLine.colorset/Contents.json:1`
- `FlashcardApp/Assets.xcassets/Colors/Shadow.colorset/Contents.json:1`
- `FlashcardApp/Assets.xcassets/Colors/TextPrimary.colorset/Contents.json:1`
- `FlashcardApp/Assets.xcassets/Colors/TextSecondary.colorset/Contents.json:1`

### Localization

Quét 1.256 khóa bằng phân tích JSON, đối chiếu literal Swift/IB và các helper text/t nhận khóa. Giữ cả literal trùng trong ngữ cảnh khác để giảm xóa nhầm. 51 ứng viên bên dưới không có literal tương ứng. Ứng viên thiếu hoàn toàn vi/en/ja gồm 16 khóa có nội dung và mục rỗng tại dòng 1667. Mục rỗng là dữ liệu xuất catalog, giữ cho đến khi xác định nguồn sinh.

- `FlashcardApp/Resources/Localizable.xcstrings:1692` · `%@\nTap refresh to try again.`
- `FlashcardApp/Resources/Localizable.xcstrings:1764` · `%1$lld of %2$lld correct (%3$@)`
- `FlashcardApp/Resources/Localizable.xcstrings:1836` · `%lld decks`
- `FlashcardApp/Resources/Localizable.xcstrings:2244` · `And more…`
- `FlashcardApp/Resources/Localizable.xcstrings:2316` · `Audio Feedback`
- `FlashcardApp/Resources/Localizable.xcstrings:2584` · `cards reviewed`
- `FlashcardApp/Resources/Localizable.xcstrings:2612` · `Characters`
- `FlashcardApp/Resources/Localizable.xcstrings:2948` · `Couldn't prepare the offline data. Existing data was kept.`
- `FlashcardApp/Resources/Localizable.xcstrings:3092` · `day streak`
- `FlashcardApp/Resources/Localizable.xcstrings:3120` · `Deck complete`
- `FlashcardApp/Resources/Localizable.xcstrings:3312` · `Description`
- `FlashcardApp/Resources/Localizable.xcstrings:3696` · `Enter a description`
- `FlashcardApp/Resources/Localizable.xcstrings:3720` · `Enter a keyword`
- `FlashcardApp/Resources/Localizable.xcstrings:3768` · `Enter a keyword to look up.`
- `FlashcardApp/Resources/Localizable.xcstrings:3792` · `Enter a name`
- `FlashcardApp/Resources/Localizable.xcstrings:3960` · `Flashcard v%@`
- `FlashcardApp/Resources/Localizable.xcstrings:4084` · `Guest Learner`
- `FlashcardApp/Resources/Localizable.xcstrings:4208` · `Japanese - Vietnamese`
- `FlashcardApp/Resources/Localizable.xcstrings:4352` · `learner level`
- `FlashcardApp/Resources/Localizable.xcstrings:4356` · `Leave`
- `FlashcardApp/Resources/Localizable.xcstrings:5028` · `No results found.`
- `FlashcardApp/Resources/Localizable.xcstrings:7980` · `Sign in for full features`
- `FlashcardApp/Resources/Localizable.xcstrings:7984` · `Sign in to sync your progress`
- `FlashcardApp/Resources/Localizable.xcstrings:7988` · `Sign Out`
- `FlashcardApp/Resources/Localizable.xcstrings:8304` · `Study Preferences`
- `FlashcardApp/Resources/Localizable.xcstrings:8308` · `Study Reminders`
- `FlashcardApp/Resources/Localizable.xcstrings:8336` · `Support & Legal`
- `FlashcardApp/Resources/Localizable.xcstrings:8364` · `Tap to create a deck…`
- `FlashcardApp/Resources/Localizable.xcstrings:8388` · `Tap to sign in or create an account`
- `FlashcardApp/Resources/Localizable.xcstrings:8512` · `The bundled offline data was not found.`
- `FlashcardApp/Resources/Localizable.xcstrings:8968` · `Vietnamese - Japanese`
- `FlashcardApp/Resources/Localizable.xcstrings:9064` · `Warning`
- `FlashcardApp/Resources/Localizable.xcstrings:9088` · `Welcome`
- `FlashcardApp/Resources/Localizable.xcstrings:9140` · `You went through %@.`
- `FlashcardApp/Resources/Localizable.xcstrings:9164` · `You're in the middle of entering data. Stop and go back?`
- `FlashcardApp/Resources/Localizable.xcstrings:9212` · `Your learning activity this month`
- `FlashcardApp/Resources/Localizable.xcstrings:10439` · `No example sentences found for this card yet.`
- `FlashcardApp/Resources/Localizable.xcstrings:11175` · `Preview`
- `FlashcardApp/Resources/Localizable.xcstrings:11198` · `Picture preview`
- `FlashcardApp/Resources/Localizable.xcstrings:11221` · `Source: %@`
- `FlashcardApp/Resources/Localizable.xcstrings:11244` · `Use this picture`
- `FlashcardApp/Resources/Localizable.xcstrings:13494` · `Today's progress`
- `FlashcardApp/Resources/Localizable.xcstrings:13897` · `FROM THE DATA SOURCE`
- `FlashcardApp/Resources/Localizable.xcstrings:15097` · `Worked out on this device`
- `FlashcardApp/Resources/Localizable.xcstrings:18123` · `Search and look up`
- `FlashcardApp/Resources/Localizable.xcstrings:18192` · `Words, meanings, readings and examples`
- `FlashcardApp/Resources/Localizable.xcstrings:18215` · `Look up kanji by reading, meaning and JLPT level`
- `FlashcardApp/Resources/Localizable.xcstrings:18238` · `Japanese grammar patterns by level`
- `FlashcardApp/Resources/Localizable.xcstrings:19572` · `Countdown`
- `FlashcardApp/Resources/Localizable.xcstrings:25697` · `Read in Magazine`
- `FlashcardApp/Resources/Localizable.xcstrings:25743` · `Today's find: %@. Double tap to read it in Magazine.`

Bảy khóa thiếu tại tám điểm gọi trực tiếp.

- `FlashcardApp/Modules/Dictionary/DictionaryViewController.swift:112` · `Kanji by theme`
- `FlashcardApp/Modules/KanjiBrowse/KanjiBrowseViewController.swift:62` · `Loading`
- `FlashcardApp/Modules/KanjiBrowse/KanjiBrowseViewController.swift:71` · `No kanji groups yet`
- `FlashcardApp/Modules/KanjiBrowse/KanjiBrowseViewController.swift:155` · `Day %lld`
- `FlashcardApp/Modules/KanjiBrowse/KanjiBrowseViewController.swift:157` · `%lld characters`
- `FlashcardApp/Modules/KanjiBrowse/KanjiBrowseWireframe.swift:14` · `Kanji by theme`
- `FlashcardApp/Modules/KanjiBrowse/Views/KanjiCardCell.swift:70` · `Illustration coming soon`
- `FlashcardApp/Modules/LevelEntryDetail/LevelEntryDetailViewController.swift:110` · `Download a Japanese voice in Settings ▸ Accessibility ▸ Read & Speak ▸ Voices.`

### Các tuyến đã rà

| Tuyến | Module đã kiểm kê |
| --- | --- |
| Khởi động và container | StartUp, Main. Nguồn route ở `FlashcardApp/SceneDelegate.swift:15-28` và `FlashcardApp/Modules/Main/MainPresenter.swift:55-75`. |
| Today và bài học | Today, Home, LessonList, LessonReader, LessonPractice, LevelEntryDetail, LifeLesson, Scenario. Các đường vào qua `FlashcardApp/Modules/Today/TodayWireframe.swift:46-136`, `FlashcardApp/Modules/Home/HomeWireframe.swift:9-42` và các wireframe bài học. |
| Tra cứu | Dictionary, DictionaryEntry, DictionaryHandwriting, DictionarySaved, DictionaryScan, DictionaryVoice, KanjiBrowse. Kiểm đường mở trong `FlashcardApp/Modules/Dictionary/DictionaryWireframe.swift:20-83`. |
| Bộ thẻ và luyện tập | Card, CardReview, CardStudy, CardStyle, CreateDesk, DeckGenerator, ExampleEditor, OftenMissed, RemoteDeck. Kiểm card library và wireframe ở `FlashcardApp/Modules/Card/CardWireframe.swift:37-131`, gồm preview link, luồng ảnh, editor và chữ viết qua các wireframe phụ. |
| Khám phá | Discover, Magazine, Loto. Kiểm qua registry và wireframe ở `FlashcardApp/Modules/Discover/DiscoverWireframe.swift:8-32`. |
| Cài đặt và tài khoản | Setting, MailLogin. Kiểm qua `FlashcardApp/Modules/Setting/SettingWireframe.swift:36-182` và `FlashcardApp/Modules/MailLogin/MailLoginWireframe.swift:27-65`. |

## Top 20 ưu tiên

1. **STORE-01** · Xử lý manifest của SDK bị khóa phiên bản và lấy Privacy Report của archive.
2. **STORE-03** · Bổ sung report/block tại preview nhận link.
3. **STORE-04** · Chứng minh kiểm duyệt, tiếp nhận và hiệu lực block end-to-end.
4. **STORE-05** · Đóng GAP xóa dữ liệu tài khoản/UGC và vòng đời credential Apple.
5. **STORE-02** · Xác minh tracking của build sản xuất và hoàn thiện khai báo ads.
6. **STORE-06** · Sửa mục đích microphone cho cả Voice Search và Shadowing.
7. **STORE-07** · Bổ sung mục đích dùng accelerometer hoặc bỏ đầu vào này.
8. **TODAY2 P0-01, đã biết** · Hiển thị số thẻ đúng với deck và phiên FSRS.
9. **TODAY2 P0-02, đã biết** · Giữ trạng thái không đọc được thay cho số 0.
10. **STORE-08** · Đối chiếu Required Reason API và dữ liệu first-party với archive.
11. **STORE-09** · Chốt khai báo export compliance.
12. **STORE-10** · Xác nhận build number và cấu hình archive.
13. **STORE-13** · Chốt age rating, Review Notes và phạm vi Loto.
14. **PERF-01** · Đo cold launch trên store nâng cấp, ưu tiên đường Realm chặn main.
15. **PERF-10** · Lấy tổng và phân rã dung lượng archive đúng commit cùng đợt đo release.
16. **TODAY2 P1-03, đã biết** · Gộp hero/CTA, chỉnh rail và tránh banner che thao tác.
17. **TODAY2 P1-01/P1-02, đã biết** · Thống nhất ngày nghiệp vụ và gắn dấu hoàn thành với tiến độ thực.
18. **PERF-02** · Bỏ đọc Realm lặp và chuyển khối lập kế hoạch nặng khỏi main nếu profile xác nhận.
19. **UNUSED-03** · Sửa bảy khóa localization thiếu để hoàn chỉnh VI/EN/JA.
20. **UI-03** · Làm Kanji Browse đọc được ở Dynamic Type trợ năng.

## Tổng theo chiều

| Chiều | P0 | P1 | P2 | Tổng |
| --- | ---: | ---: | ---: | ---: |
| DUP | 0 | 6 | 10 | 16 |
| DEAD | 0 | 1 | 9 | 10 |
| UNUSED | 0 | 1 | 5 | 6 |
| PERF | 0 | 6 | 4 | 10 |
| UI | 0 | 6 | 6 | 12 |
| STORE | 7 | 4 | 2 | 13 |
| **Tổng** | **7** | **24** | **36** | **67** |

Trạng thái phát hành còn mở cho các P0 và GAP nêu trên. Totals không cộng lại các mục lịch sử VERIFIED/STALE.
