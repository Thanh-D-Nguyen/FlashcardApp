# Review độc lập vòng 4 của Widget

Phạm vi là `e5fd09c` trên `widget-store-2026-12-05`, đối chiếu với `945658f` (vòng 3) và bản cũ `061d0e6`. Kiểm tra với `FlashcardApp-Local` trên Widget Lane iPhone 17, iOS 27.2, dùng signing mặc định của Simulator. Reviewer không sửa mã production.

## Kết luận

**CHƯA ĐẠT. P0 = 0. P1 = 1.** Bản sửa chặn được lần nhắc trùng của [WIDGET_REREVIEW2.md](WIDGET_REREVIEW2.md), nhưng bằng cách luôn coi hôm nay là "đã nhắc" khi gặp lịch lặp cũ. Ca nâng cấp phổ biến nhất (nâng cấp trước giờ nhắc) giờ mất lời nhắc của ngày nâng cấp.

### P1 — Ngày nâng cấp mất lời nhắc khi cập nhật trước giờ nhắc

1. Bản cũ (`061d0e6`) đặt request lặp `com.flashcardapp.study.dailyReminder` theo `preferences.reminderHour`. `restoreIfNeeded` cũ gọi `needsRescheduling` và đặt lại khi giờ khác. Vì vậy, khi nâng cấp thật, giờ của trigger legacy luôn bằng giờ đã lưu (trừ khi đang có race của Settings).
2. `e5fd09c` thêm `restoredHour` và đặt `history.reminded[todayID]` mỗi khi `restoredHour == nil` (đường `schedule` từ Settings) hoặc giờ legacy bằng `restoredHour`. Hai điều kiện này bao trùm mọi lần nâng cấp thực tế. Mốc này được ghi bất kể lần nhắc hôm nay đã đến giờ hay chưa. [Đặt mốc](../../../FlashcardApp/Interactors/SettingInteractor.swift#L349-L358), [truyền giờ](../../../FlashcardApp/Interactors/SettingInteractor.swift#L455-L458)
3. Tái hiện: lịch lặp cũ 19:00, giờ đã lưu 19:00, nâng cấp lúc 12:00 (Tokyo) và chưa giao gì. Sau `restoreIfNeeded`, request lặp đã bị gỡ nhưng **không có** `com.flashcardapp.study.dailyReminder.2027-01-15`. Chỉ còn 13 request (ngày mai trở đi). Người dùng không nhận lời nhắc nào trong ngày nâng cấp.
4. Ca thứ hai: nâng cấp lúc 08:00, sau đó đổi giờ sang 21:00 trong Settings. Hôm nay vẫn không có request, dù chưa có lần giao nào.
5. Test vòng 4 che ca này. `test_upgradeBeforeLegacyFireKeepsOneReplacementForToday` vẫn dùng fixture legacy 19:00 với giờ đã lưu 20:00. Giờ lệch nhau nên đi vào nhánh không đặt mốc. Bản cũ không tạo ra trạng thái đó khi nâng cấp bình thường.

Tác động: mọi người dùng bật nhắc và cập nhật trước giờ nhắc đều mất một lời nhắc. Đây là luồng phổ biến hơn nhiều so với ca trùng của vòng 3, vốn cần đổi giờ trên bản cũ sau khi đã nhận và xoá thông báo trong cùng ngày. Hành vi này cũng vi phạm "đúng một lời nhắc mỗi ngày" theo chiều ngược lại. Comment `shortcut: … reserve the migration day` cho thấy đây là chủ ý. Tuy vậy, vòng 3 đã ghi rằng muốn đánh đổi như vậy thì cần quyết định sản phẩm, và tôi không thấy quyết định đó trong `docs/plans/store-polish-2026-12-05/`. Hướng sửa (không do reviewer thực hiện) có hai lựa chọn. Một là chỉ giữ chỗ cho hôm nay khi mốc legacy đã qua (`occurrence <= now`), cho dù giờ legacy hiện tại có thể đã bị thay. Hai là chủ sở hữu sản phẩm chấp nhận rõ việc mất một lời nhắc trong ngày nâng cấp và ghi lại quyết định đó. Nếu chọn cách hai, test phải dùng fixture có giờ trùng nhau.

## Test vòng 4 có thực sự bắt lỗi cũ?

Có. Tôi chép `SettingInteractor.swift` của `945658f` đè lên tạm thời và chạy `DailyStudyReminderReconciliationTests`. `test_upgradeDoesNotRebookTodayAfterTheOldAppReplacedItsRepeatingReminder` fail ở dòng 428 và 435 với request `…dailyReminder.2027-01-15`, đúng P1 vòng 3. Trên `e5fd09c`, test pass. Sau đó tôi khôi phục tệp bằng `git checkout`.

Ở chiều ngược lại, hai test đối kháng mới **pass trên `945658f`** và **fail trên `e5fd09c`**. Như vậy việc mất lời nhắc là hồi quy do vòng 4 gây ra. Test `deliveries = [...]` rồi `deliveries = []` trong test vòng 4 chỉ để minh hoạ. Stub không ghi lại lần gán đầu nên dòng đó không có tác dụng kiểm tra.

Hai test đối kháng (patch ở `/tmp/fc-widget-rereview3-adversarial.patch`, không commit vì đang fail trên HEAD):

```swift
func test_reviewRealUpgradeBeforeFireWithMatchingHourStillRemindsToday() async throws {
    let (center, preferences, defaults) = try upgradeFixture()          // legacy 19:00, saved 19
    let reminder = DailyStudyReminder(center: center, defaults: defaults, now: { noon }, calendar: { tokyo })
    await restore(reminder, preferences: preferences)
    XCTAssertNil(center.pending[DailyStudyReminder.identifier])
    let trigger = center.pending[todayID]?.trigger as? UNCalendarNotificationTrigger
    XCTAssertEqual(trigger?.dateComponents.hour, 19)                    // HEAD: nil
    XCTAssertEqual(center.pending.count, 14)                            // HEAD: 13
}

func test_reviewMorningUpgradeThenSettingsHourChangeStillRemindsToday() async throws {
    let (center, preferences, defaults) = try upgradeFixture()
    let morning = noon.addingTimeInterval(-4 * 3600)
    let reminder = DailyStudyReminder(center: center, defaults: defaults, now: { morning }, calendar: { tokyo })
    await restore(reminder, preferences: preferences)
    let done = expectation(description: "schedule")
    reminder.schedule(hour: 21, soundEnabled: false, store: MemorySnapshotStore()) { _ in done.fulfill() }
    await fulfillment(of: [done], timeout: 5)
    let trigger = center.pending[todayID]?.trigger as? UNCalendarNotificationTrigger
    XCTAssertEqual(trigger?.dateComponents.hour, 21)                    // HEAD: nil
}
```

## Hồi quy kiểm tra lại

`e5fd09c` chỉ đổi `DailyStudyReminder.update`/`restoreIfNeeded` và thêm một test. Các mục khác được kiểm tra lại qua toàn bộ unit suite.

| Phạm vi | Kết quả |
| --- | --- |
| Làm mới snapshot (`StudySnapshotTests`, `StudySnapshotRefresherTests`) | Pass |
| Restore chen vào lúc đổi giờ (`test_restoreQueuedDuringSettingsAddUsesTheHourCommittedBySettings`) | Pass, 14 trigger đều 20:00 |
| Chống nhắc trùng: xoá thông báo, tắt/bật, lùi đồng hồ, đổi múi giờ, vượt mốc khi gỡ, request đến hạn | Toàn bộ `DailyStudyReminderReconciliationTests` có sẵn pass (11 test cũ và 1 test vòng 4) |
| Đúng một lời nhắc mỗi ngày | Không đạt theo chiều thiếu (P1 ở trên). Chưa thấy ca nào bị trùng. |
| Deep link (`StudyDeepLinkTests`), intent count, `StudyOverviewTests` | Pass |
| vi / en / ja (`LocalizationTests`) | Pass. Vòng 4 không thêm chuỗi người dùng nhìn thấy. |

## Kết quả chạy

- Toàn bộ unit với signing mặc định của Simulator: **1.684 pass / 1.695 tổng**, **2 fail**, **9 skip opt-in** (7 production contract, 1 backend sync, 1 review sync). Hai fail là hai test đối kháng ở trên. Bỏ hai test này thì các test của commit đạt 1.684/1.693. Kết quả ở `/tmp/fc-r4-unit-signed.xcresult`. Lệnh chạy: `xcodebuild test -scheme FlashcardApp-Local -destination id=15D3AC28-… -parallel-testing-enabled NO -only-testing:FlashcardAppTests`.
- Lượt phụ với `CODE_SIGNING_ALLOWED=NO` có 1.679 pass / 1.695 tổng, 2 fail (cùng hai test), 14 skip. Thêm 5 skip `KeychainAuthTokenManagerTests` vì không có entitlement Keychain. Đây là giới hạn hạ tầng, không phải lỗi mã nguồn. Kết quả ở `/tmp/fc-r4-unit.xcresult`.
- Lượt tập trung trên HEAD: 14 tổng, 3 lần assert fail trong 2 test đối kháng (`/tmp/fc-r4-focused.xcresult`). Trên mã của `945658f`: test vòng 4 fail, hai test đối kháng pass (`/tmp/fc-r4-prefix.xcresult`).
- NOT VERIFIED: hệ thống giao hoặc xoá thông báo theo thời gian thực, XCUITest deep link (không đổi ở vòng này), Siri/Spotlight và backend thật.
