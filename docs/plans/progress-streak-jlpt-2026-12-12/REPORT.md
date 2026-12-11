# Kiokoto · Tiến độ, streak và JLPT

Ngày 2026-12-12 JST, lane (d), worktree `fc-progress`. HEAD, main và origin/main cùng ở `36989a2` lúc bắt đầu. Main checkout sạch. Lane Claude trước hết quota lúc 03:54 JST và để lại 7 tệp chưa commit (+63/−18). Đã đọc đầy đủ hai brief trong `/tmp`, `AGENTS.md`, guardrails, báo cáo lane hiệu năng và hướng dẫn kiểm chứng. Worktree có thư mục cấu hình CodeGraph nhưng chưa có index. Dùng index của checkout main tại cùng mốc, và đọc diff tại worktree.

## Kiểm kê trước khi sửa

Đường dẫn trong bảng tính từ repo, số dòng theo bản bàn giao.

| Bề mặt | Đường chạy và nguồn số liệu | Ngày, chủ sở hữu và offline | Kiểm có sẵn |
| --- | --- | --- | --- |
| Today, hero, mục tiêu ngày, Day Journey | `Modules/Today/TodayViewController.swift:132–173` → `TodayPresenter.swift:330–442,722–744` → `Interactors/TodayInteractor.swift:116–143` → `Entities/TodayPlan.swift:165–263`. Realm cung cấp lịch FSRS và lượt trả lời. Mục tiêu dùng mọi lượt đã lưu. Chi tiết bộ thẻ dùng bộ đang chọn. Ngân sách 3/5/10 phút định mẫu số 9/15/30. Tiến độ Journey tính theo số trạm có bằng chứng. | Ngày học bắt đầu 04:00 theo múi giờ thiết bị. Luồng đọc theo owner, hoạt động offline, lỗi lập lịch mở giao diện retry. `DayJourneyReviewProgress` giữ trạm đã hoàn tất qua nửa đêm trong ngày học và cùng bối cảnh. | `TodayInteractorTests`, `TodayPlannerTests`, `TodayPresenterTests`, `TodayPresenterRadarTests`, `TodayDayJourneyTests`. |
| Week trên Today và trang Tuần này | `Modules/Today/TodayStreak.swift:13–75`, `TodayPresenter.swift:422,853–868`, `Interactors/TodayInteractor.swift:221–280`, `Modules/Today/TodaySupplementViews.swift:267–284`. Chấm từ ngày có lượt trả lời hoặc bắt đầu/hoàn tất bài. Báo cáo tuần đếm ID thẻ, slug bài và ngày duy nhất. | Tuần thứ Hai 04:00, múi giờ thiết bị, owner hiện tại, Realm offline. Hai lượt cùng thẻ là hai câu trả lời trong ngày, một thẻ trong thống kê tuần. | `TodayStreakStripTests`, `TodayInteractorTests.test_weekUsesTheFourAMBoundaryAndDeduplicatesCards`, hành trình Today → Tuần này trong XCUITest. |
| Streak tài khoản | `Interactors/AccountStreak.swift:8–38,84–107` → `Modules/Today/TodayStreak.swift:81–153` → badge mục tiêu `TodayPresenter.swift:730–743`. Chuỗi `any` từ máy chủ, gọi ghi khi review máy chủ xác nhận. Strip riêng còn trong mã. Today Focus hiện đặt badge trong thẻ mục tiêu và dùng lịch địa phương độc lập cho hàng tuần. | Ngày dân sự tại múi giờ learner. Có thể duy trì chuỗi nếu hoạt động cuối là hôm qua. Khách, chuỗi đứt và lỗi đọc không có badge. Không cộng dữ liệu Realm vào số máy chủ. | `AccountStreakTests`, `AccountStreakRecorderTests`, `TodayStreakLoaderTests`, `BJTGamificationAPITests`, `TodayStreakStripTests`. |
| Widget, App Intents, reminder | `Interactors/TodayInteractor.swift:166–197` → `Services/StudySnapshotRefresher.swift:15–39,130–153` → `Shared/StudySnapshot.swift:58–121` → `FlashcardWidget/StudyWidgetViews.swift:67–106`. Snapshot App Group mang số đến hạn, số trả lời, trạm và streak. | Hạn ôn và streak chuyển theo nửa đêm. Điều kiện đã đạt mục tiêu cho reminder dùng 04:00. Bản bàn giao vẫn đặt số trả lời và trạm hiển thị theo ngày dân sự ở widget. Lỗi đọc giữ snapshot trước. Widget không gọi network hay Realm. | `StudyOverviewTests`, `StudySnapshotTests`, `StudySnapshotRefresherTests`, `DailyStudyReminderScheduleTests`. Các lớp này ở `WidgetSnapshotTests.swift`. |
| Lộ trình JLPT trên Today và Cài đặt | `Modules/Today/TodayDayJourney.swift:229–238,298–314` chọn level đã lưu theo owner, rồi suy từ bài/bộ thẻ. `Interactors/SettingInteractor.swift:184–195` và `Modules/Setting/SettingPresenter.swift:816–848` hiển thị Study plan từ UserDefaults cấp thiết bị. Profile tài khoản có danh tính, không có số tiến độ học. | Level không reset theo ngày, chọn và đọc offline. Onboarding và Settings hiện ghi cả cấu hình thiết bị lẫn level Journey. | `OnboardingTests`, `TodayDayJourneyTests`, `TodayLessonSlotTests`. |
| Kế hoạch thi trong Tuần này, tiến độ bài học | `Modules/Today/TodaySupplementViews.swift:285–368`, `Interactors/TodayInteractor.swift:283–297,343–354`: ngày thi và bộ chọn ghi theo owner, ước lượng từ thẻ mới/đến hạn và ngân sách. `Interactors/LessonProgressStore.swift:53–110`: một dòng Realm mỗi owner/slug, đáp án đầu và thời điểm hoàn tất bền vững. | Hạn thi là ngày dân sự, hạn thẻ truy vấn theo ngày học. Bài học chạy offline với dữ liệu đã lưu. Xác nhận server là cột riêng, không cộng thêm một lượt hoàn tất. | `TodayInteractorTests.test_examPlanScopesToTheChosenDeckAndAccount`, `LessonProgressStoreTests`, `TodayLessonSlotTests`. |
| Đăng nhập và đồng bộ | `Services/SyncCoordinator.swift:1080–1160,1196–1361` upsert lần trả lời theo owner/mutation ID, gộp khách theo chính sách đăng nhập, gộp hoàn tất bài theo owner/slug. | Lượt có cùng ID được giữ một lần, không cộng guest vào streak máy chủ. Mẫu kiểm local dùng API giả lập và Realm. | `SyncAccountLifecycleTests`, `SyncCoordinatorTests`, `ReviewHistoryStoreTests`, các lớp `ReviewSync*Tests`. |

## Quyết định và đối chiếu RED → GREEN

| Bản sửa | RED đã chạy | Hành vi sau sửa |
| --- | --- | --- |
| Day Journey nhận biết bộ đã thay thẻ với cùng số lượng | `test_journeyDoesNotRestoreReviewProgressForACardReplacedOvernight` khôi phục `doneToday` và 1 lượt cho bộ đã thay thẻ. | Giữ phần sửa bàn giao. Context dùng dấu vân tay ID và phiên bản nội dung thẻ, chỉ trong bộ nhớ. Ca từ lane hiệu năng nay dùng assertion thường, không còn `XCTExpectFailure`. |
| Today khi callback thẻ phụ tới ngay sau 04:00 hoặc đổi owner | `test_aSideCardUpdateAtFourCannotCarryYesterdaysReviewIntoTheNewRadarDay` thấy 19 XP trước khi mở Radar và 34 XP sau khi mở, kỳ vọng 0 và 15. `test_sideCardCallbackAfterSignInReloadsTheAccountPlan` thấy 2 lượt và 19 XP của guest thay vì 0. | Callback và hành động mở Radar làm mới plan khi ngày học hoặc owner đã đổi. Lượt RED thứ hai xác nhận cả hai ca đạt sau thay đổi. |
| Widget tính số trả lời và trạm theo Today | `StudyOverviewTests` thấy 1 thay vì 3 khi đổi bộ, và 1/1/2 thay vì 2/0/1 cho 03:59/04:00/04:01. `StudySnapshotTests` thấy 0 câu trả lời và 0 trạm lúc nửa đêm, và vẫn đọc số tính ở Tokyo khi lịch đổi sang Hà Nội. | Giữ cách đếm mọi lượt từ diff bàn giao và lọc theo ngày học. Widget giữ lượt và trạm qua nửa đêm, rồi reset ở 04:00. Hạn ôn và streak vẫn chuyển ngày dân sự. Snapshot mới ghi múi giờ tính toán và yêu cầu làm mới khi đổi múi giờ. Snapshot JSON cũ vẫn giải mã được. Các ca đạt ở lượt đối chiếu thứ hai. |
| Widget khi đọc lỗi sau đăng nhập | `test_aFailedReadAfterSignInHidesThePreviousOwnersSnapshot` vẫn đọc snapshot của khách và thiếu callback reload WidgetKit. | Chỉ giữ snapshot cũ khi owner khớp. Khi đọc lỗi sau đổi owner, gỡ bản sao dẫn xuất trong App Group và cập nhật timeline. Lượt đọc lỗi không ghi snapshot số 0. |
| Trạm ôn của widget | `test_reviewStationWaitsForTheDeckChoiceJustLikeToday` thấy trạm hoàn tất khi Today còn hỏi chọn bộ. `test_builderDoesNotTreatAnOldManualReviewStampAsACompletedReview` thấy cả `workPM` từ dấu thủ công cũ. | Trạm ôn lấy trạng thái từ plan của bộ Today đang xét. Khi chưa chọn bộ, widget vẫn tính thẻ đến hạn trên các bộ khả dụng. Dấu thủ công cũ không đủ để đánh dấu trạm ôn. |
| Streak khi thiết bị dùng lịch Phật giáo | `test_isoStreakDatesUseTheLearnersTimeZoneEvenWithABuddhistCalendar` mất chuỗi 4 ngày ở cả Hà Nội và Los Angeles. | Đọc ngày Gregorian do server cung cấp theo múi giờ thiết bị. Ở cùng thời điểm, Hà Nội còn giữ được chuỗi và Los Angeles đã tính hôm nay. Các khóa lưu cũ dùng cho reminder và Journey được giữ nguyên. |
| JLPT khi chưa chọn | `test_settingPresenter_showsStudyPlanSectionAfterOnboardingSkipped` thấy N5 dù preference rỗng. | Cài đặt hiện lựa chọn có sẵn “Chưa biết” cho level chưa chọn. Ca chọn N4 rồi đổi N2 sử dụng luồng Settings hiện tại. |
| Phần ghi JLPT từ Today trong bàn giao | Test truyền trực tiếp `selectOnboardingLevel` chứng minh có thể làm đổi preference Settings, nhưng không có caller từ UI của Today Focus. `onSelectLevel` chỉ nằm trong view Journey cũ. | Bỏ phần ghi kép và test gọi phương thức không nối với UI. Sửa trường hợp có thể gặp ở Settings. |

Ca kiểm tuần khi đi từ Tokyo sang Hà Nội đạt ngay trên mốc RED. Ca gửi lại cùng ID giữ một lượt và ca báo cáo tuần gom cùng thẻ về một ID. Tuần, số bài hoàn tất và ước lượng thi giữ định nghĩa trong bảng kiểm kê.

## Build và kiểm chứng

| Lượt chạy | Đạt | Lỗi | Bỏ qua | Lỗi dự kiến |
| --- | ---: | ---: | ---: | ---: |
| Diff bàn giao, trước khi sửa | 107 | 1 | 0 | 0 |
| RED bỏ các sửa production bàn giao, giữ test và thêm ca biên | 1 | 9 | 0 | 0 |
| Đối chiếu lần hai, gồm RED streak lịch Phật giáo và widget đọc lỗi sau đổi owner | 105 | 2 | 0 | 0 |
| Gate trước hai ca bổ sung về trạm ôn | 401 | 0 | 0 | 0 |
| RED hai ca trạm ôn | 0 | 2 | 0 | 0 |
| Gate cuối | 403 | 0 | 0 | 0 |
| `scripts/tests/environment-validation.sh` | 26 | 0 | 0 | 0 |

- XcodeBuildMCP dùng `FlashcardApp-Local`, iPhone 17 iOS 27.2, UUID `AAEE78CE-966D-4502-B637-C4A5C83CDC36`. Test tuần tự, `CODE_SIGNING_ALLOWED=NO` và bật coverage ở hai gate đầy đủ.
- Baseline dùng TodayInteractor, TodayPresenter, TodayPresenterRadar, TodayDayJourney và StudyOverview. Lượt sau chọn đúng các lớp `StudySnapshotTests`, `StudySnapshotRefresherTests`, `StudyDeepLinkTests` và các lớp reminder trong tệp `WidgetSnapshotTests.swift`. Gate cuối bao gồm các lớp đó, Today Planner/Quest/Lesson Slot, các lớp streak, Settings/Onboarding, LessonProgressStore, Review History/Sync và Sync Account Lifecycle/Coordinator.
- Gate cuối có **401 XCTest** và **2 XCUITest**. XCUITest chạy luồng nhắc ôn khi mở nguội và luồng Today tạo bộ kiểm thử, lưu câu trả lời qua lần khởi động lại, kiểm số mục tiêu, mở báo cáo tuần và xem ước tính thi. Các ca lỗi đọc kiểm bằng stub có kiểm soát. Thử lưu lặp cùng ID, gộp khách, logout offline và payload streak chạy qua các lớp test đã nêu.
- Coverage dòng từ bundle gate cuối theo tệp: TodayPlan 144/144, TodayInteractor 313/347, TodayPresenter 851/924, StudySnapshot 112/120, StudySnapshotRefresher 124/133, AccountStreak 71/78 và SettingPresenter 863/952. Đây là phạm vi suite đã chọn. `git diff --check` sạch. App và Widget vẫn dùng membership hiện có.
- Lệnh tái lập, log và kết quả tóm tắt nằm ở `/tmp/fc-progress2-evidence/`. Kết quả gốc nằm trong `~/Library/Developer/XcodeBuildMCP/workspaces/fc-progress-85d65f6c744f/result-bundles/`. Các hậu tố bundle theo thứ tự test trong bảng là `a9c46934`, `b145f546`, `f8b0edac`, `7ed3ea24`, `927fc89d`, `dd541f8a`. Số test được đối chiếu bằng `xcresulttool get test-results summary`.
- Repo có **0 workflow** theo GitHub Actions API và cây Git tại mốc chính. Không có lượt CI đã cấu hình cho lane. Cảnh báo có sẵn nằm ngoài phạm vi (e).

## Bàn giao

- `df2e9b2` sửa đọc ngày streak theo định dạng Gregorian và múi giờ người học.
- `eee6218` sửa tiến độ ở Today và widget, xử lý snapshot cũ khi đổi owner, và sửa giá trị mặc định JLPT ở Cài đặt.
- Diff mã và test trên 13 tệp, +268/−82 dòng. Báo cáo trong commit tài liệu riêng. Tự rà các đường gọi, biên ngày và diff trong lane, kiểm chứng độc lập thuộc coordinator.

### Ảnh Simulator

Cùng iPhone 17, giao diện sáng, tiếng Việt, cỡ chữ mặc định. Ảnh PNG 1206 × 2622 từ app chạy thật nằm tại `/tmp/fc-progress2-evidence/shots/`.

- `01-today.png` và `02-weekly-exam.png` từ XCUITest ở gate cuối. Tuần này hiện 2 thẻ, 0 bài và 1 ngày sau hai câu trả lời của bộ kiểm thử. Ước tính 0 phiên vì bộ này hết thẻ mới và thẻ đến hạn ở thời điểm chụp.
- `03-settings-jlpt.png` từ build Simulator có ký. Dùng cờ Debug mở Settings và hiện mục Kế hoạch học với mức JLPT chưa lưu. Dòng Trình độ hiện “Chưa biết”.
- `04-widget.png` từ widget Medium trên Home Screen. Tệp App Group của build Local cùng lượt ghi `dueToday=4`, `dueTomorrow=0`, `reviewedToday=0`, 0/8 trạm và `Asia/Tokyo`. Đã trả widget về biểu tượng app sau khi chụp.

### NOT_VERIFIED

- iPhone thật, dữ liệu Realm thật và tài khoản thật của owner. Backend local ở cổng 18081 từ chối kết nối. Streak tài khoản, khách chuyển sang tài khoản và retry đồng bộ được kiểm bằng fixture hoặc API giả lập trong XCTest.
- Độ trễ WidgetKit làm mới khi thiết bị thật đi qua 04:00, đổi múi giờ hoặc đổi tài khoản. XCTest kiểm phép chuyển trạng thái; ảnh widget kiểm giá trị nhập từ App Group trên Simulator tại thời điểm chụp.
- Đối chiếu Daily Radar live giữa dấu đọc theo slug trên Today và trạm buổi tối ở widget. Widget hiện lấy dấu trạm cục bộ, bài hoàn tất và trạng thái ôn; báo cáo này chỉ xác minh Radar trong presenter.
