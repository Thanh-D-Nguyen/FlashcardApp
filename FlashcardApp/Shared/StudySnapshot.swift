//
//  StudySnapshot.swift
//  FlashcardApp
//
//  The only data the widget extension and the App Intents read. The app writes it into the App Group when study data changes;
//  nothing here opens Realm or the network. Compiled into the app, the widget extension and (through the app) the tests.
//

import Foundation

/// The App Group shared by the app and the widget extension. The identifier differs per environment (local / production), so it comes
/// from the `AppGroupIdentifier` Info.plist key that `APP_GROUP_IDENTIFIER` (xcconfig) fills in.
enum StudyAppGroup {
    static let infoKey = "AppGroupIdentifier"

    static var identifier: String? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: infoKey) as? String,
              !raw.isEmpty, !raw.contains("$(") else { return nil }
        return raw
    }
}

/// The local study day shared by Day Journey and its completion sources.
enum TodayBusinessDay {
    static let startHour = 4

    /// The calendar date shown on the Date Line and used in persisted keys.
    static func date(for instant: Date, calendar: Calendar) -> Date {
        let midnight = calendar.startOfDay(for: instant)
        guard calendar.component(.hour, from: instant) < startHour else { return midnight }
        let previous = calendar.date(byAdding: .day, value: -1, to: midnight) ?? midnight
        return calendar.startOfDay(for: previous)
    }

    static func range(containing instant: Date, calendar: Calendar) -> Range<Date> {
        let day = date(for: instant, calendar: calendar)
        let nextDay = calendar.date(byAdding: .day, value: 1, to: day) ?? day.addingTimeInterval(86_400)
        func boundary(on date: Date) -> Date {
            calendar.date(bySettingHour: startHour, minute: 0, second: 0, of: date) ?? date
        }
        return boundary(on: day)..<boundary(on: nextDay)
    }
}

/// Cards due today and the ones that come due tomorrow, derived from "due before the end of today / of tomorrow".
struct DueCounts: Equatable {
    /// Due before the end of today (overdue ones included).
    let today: Int
    /// Becoming due tomorrow, in addition to `today`.
    let tomorrow: Int

    init(today: Int, tomorrow: Int) {
        self.today = max(0, today)
        self.tomorrow = max(0, tomorrow)
    }

    /// `byEndOfToday` / `byEndOfTomorrow` are cumulative counts ("due before …"); a clock or data glitch never yields a negative number.
    init(byEndOfToday: Int, byEndOfTomorrow: Int) {
        self.init(today: byEndOfToday, tomorrow: max(0, byEndOfTomorrow) - max(0, byEndOfToday))
    }
}

struct StudySnapshot: Codable, Equatable {
    static let currentSchemaVersion = 1

    /// One stop of the Day Journey, in day order. `name` is already in the app language (`language`).
    struct Station: Codable, Equatable {
        let id: String
        let name: String
        /// Minutes after local midnight when the station starts.
        let startMinute: Int
        let isDone: Bool

        /// `HH:mm`.
        var startTimeText: String { String(format: "%02d:%02d", startMinute / 60, startMinute % 60) }
    }

    var schemaVersion = StudySnapshot.currentSchemaVersion
    var generatedAt: Date
    /// `vi` / `en` / `ja`: the language the app shows, so the widget can follow the app rather than the device.
    var language: String
    var dueToday: Int
    /// Cards that become due tomorrow, in addition to `dueToday`.
    var dueTomorrow: Int
    /// Answers saved in the study day that starts at 04:00.
    var reviewedToday: Int
    /// The account streak as the server reported it; 0 for guests and when it is unknown.
    var streakDays: Int
    /// The server already counted today for that streak.
    var streakCountsToday: Bool
    var lastStudyDate: Date?
    var stations: [Station]
    var tomorrowStations: [Station]? = nil
    /// Present when the review goal was met under this calendar’s time zone.
    var reviewCompletedTimeZone: String? = nil
    var ownerKey: String? = nil
    /// Counts were derived using this time zone. Earlier snapshots may omit it.
    var timeZoneIdentifier: String? = nil

    /// What a surface shows at `now`, which may be later than `generatedAt`: nothing is invented, numbers only roll forward by what is known.
    struct Display: Equatable {
        let dueToday: Int
        /// `nil` when it cannot be known any more (the snapshot is from an earlier day).
        let dueTomorrow: Int?
        let reviewedToday: Int
        let streakDays: Int
        let nextStation: Station?
        let stationsDone: Int
        let stationsTotal: Int
        /// The snapshot was made on an earlier day.
        let isFromEarlierDay: Bool
    }

    func display(at now: Date, calendar: Calendar) -> Display? {
        guard timeZoneIdentifier == nil || timeZoneIdentifier == calendar.timeZone.identifier else { return nil }
        let generatedDay = calendar.startOfDay(for: generatedAt)
        let today = calendar.startOfDay(for: now)
        let dayDelta = calendar.dateComponents([.day], from: generatedDay, to: today).day ?? 0
        guard (0...1).contains(dayDelta) else { return nil }

        let sameCivilDay = dayDelta == 0
        let sameStudyDay = TodayBusinessDay.range(containing: now, calendar: calendar).contains(generatedAt)
        let stations = sameStudyDay ? stations : (tomorrowStations ?? stations)
        let minute = Self.minuteOfDay(now, calendar: calendar)
        // Before 04:00 the learner is still finishing the previous study day.
        let upcoming = minute < TodayBusinessDay.startHour * 60 ? nil : stations.first {
            $0.startMinute > minute && (!sameStudyDay || !$0.isDone)
        }
        return Display(dueToday: sameCivilDay ? dueToday : dueToday + dueTomorrow,
                       dueTomorrow: sameCivilDay ? dueTomorrow : nil,
                       reviewedToday: sameStudyDay ? reviewedToday : 0,
                       streakDays: sameCivilDay || streakCountsToday ? streakDays : 0,
                       nextStation: upcoming, stationsDone: sameStudyDay ? stations.filter(\.isDone).count : 0,
                       stationsTotal: stations.count, isFromEarlierDay: !sameCivilDay)
    }

    /// The next station starts, the next civil day, and the next study day.
    func refreshDates(after now: Date, calendar: Calendar) -> [Date] {
        let startOfToday = calendar.startOfDay(for: now)
        let minute = Self.minuteOfDay(now, calendar: calendar)
        var dates = stations.map(\.startMinute).filter { $0 > minute }.sorted().compactMap {
            calendar.date(bySettingHour: $0 / 60, minute: $0 % 60, second: 0, of: startOfToday)
        }
        if let midnight = calendar.date(byAdding: .day, value: 1, to: startOfToday) { dates.append(midnight) }
        dates.append(TodayBusinessDay.range(containing: now, calendar: calendar).upperBound)
        return dates.sorted()
    }

    private static func minuteOfDay(_ date: Date, calendar: Calendar) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }
}

protocol StudySnapshotStoring: AnyObject {
    func load() -> StudySnapshot?
    @discardableResult func save(_ snapshot: StudySnapshot) -> Bool
    func discard() throws
}

/// Atomically replace a small file in the App Group so other processes always read a complete snapshot.
final class StudySnapshotStore: StudySnapshotStoring {
    private let url: URL?

    init(url: URL? = StudyAppGroup.identifier.flatMap {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0)?.appending(path: "study-snapshot.json")
    }) {
        self.url = url
    }

    func load() -> StudySnapshot? {
        guard let url, let data = try? Data(contentsOf: url),
              let snapshot = try? JSONDecoder().decode(StudySnapshot.self, from: data),
              snapshot.schemaVersion == StudySnapshot.currentSchemaVersion else { return nil }
        return snapshot
    }

    func discard() throws {
        guard let url else { return }
        do {
            try FileManager.default.removeItem(at: url)
        } catch CocoaError.fileNoSuchFile {
            return
        }
    }

    @discardableResult
    func save(_ snapshot: StudySnapshot) -> Bool {
        guard let url else { return false }
        do {
            try JSONEncoder().encode(snapshot).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return true
        } catch {
            return false
        }
    }
}
