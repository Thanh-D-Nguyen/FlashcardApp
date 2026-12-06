import Foundation

// MARK: - Clock & Daypart

/// Injectable clock for Today's Day Journey so time-of-day mapping is deterministic and testable.
protocol DaypartProvider {
    func now() -> Date
    var calendar: Calendar { get }
}

struct FixedDaypartProvider: DaypartProvider {
    let date: Date
    let calendar: Calendar
    init(date: Date, calendar: Calendar = .autoupdatingCurrent) { self.date = date; self.calendar = calendar }
    func now() -> Date { date }
}

struct SystemDaypartProvider: DaypartProvider {
    let calendar: Calendar
    init(calendar: Calendar = .autoupdatingCurrent) { self.calendar = calendar }

    func now() -> Date {
#if DEBUG
        if let override = Self.debugOverrideDate(calendar: calendar) { return override }
#endif
        return Date()
    }

#if DEBUG
    /// Debug builds only: `-DayJourneyTime HH:mm` (and optional `-DayJourneyDate yyyy-MM-dd`) overrides the clock.
    private static func debugOverrideDate(calendar: Calendar) -> Date? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-DayJourneyTime"), args.indices.contains(i + 1) else { return nil }
        let parts = args[i + 1].split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2, (0...23).contains(parts[0]), (0...59).contains(parts[1]) else { return nil }
        var base = calendar.dateComponents([.year, .month, .day], from: Date())
        if let d = args.firstIndex(of: "-DayJourneyDate"), args.indices.contains(d + 1) {
            let dp = args[d + 1].split(separator: "-").compactMap { Int($0) }
            if dp.count == 3 { base.year = dp[0]; base.month = dp[1]; base.day = dp[2] }
        }
        base.hour = parts[0]; base.minute = parts[1]; base.second = 0
        return calendar.date(from: base)
    }
#endif
}

enum Daypart: String, Equatable, CaseIterable {
    case dawn, day, dusk, night

    static func from(date: Date, calendar: Calendar) -> Daypart {
        switch calendar.component(.hour, from: date) {
        case 5..<9: return .dawn
        case 9..<17: return .day
        case 17..<20: return .dusk
        default: return .night
        }
    }
}

// MARK: - Stations & Personalization

enum DayStationID: String, Equatable, CaseIterable, Hashable {
    case wake, commute, workAM, lunch, workPM, shopping, evening, windDown

    struct Spec { let start: Int; let end: Int; let ja: String; let rail: String; let symbol: String }

    var spec: Spec {
        switch self {
        case .wake:     return Spec(start: 360,  end: 510,  ja: "起床",        rail: "起床",    symbol: "sunrise.fill")
        case .commute:  return Spec(start: 420,  end: 570,  ja: "通勤",        rail: "通勤",    symbol: "tram.fill")
        case .workAM:   return Spec(start: 570,  end: 720,  ja: "午前",        rail: "午前",    symbol: "laptopcomputer")
        case .lunch:    return Spec(start: 720,  end: 810,  ja: "昼ごはん",     rail: "昼ごはん", symbol: "fork.knife")
        case .workPM:   return Spec(start: 810,  end: 1050, ja: "午後",        rail: "午後",    symbol: "rectangle.stack.fill")
        case .shopping: return Spec(start: 1050, end: 1170, ja: "買い物",       rail: "買い物",   symbol: "bag.fill")
        case .evening:  return Spec(start: 1170, end: 1290, ja: "夕ごはん・帰宅", rail: "夕ごはん", symbol: "house.fill")
        case .windDown: return Spec(start: 1290, end: 1440, ja: "お風呂・就寝前", rail: "就寝前",   symbol: "moon.stars.fill")
        }
    }

    var startMinute: Int { spec.start }
    var endMinute: Int { spec.end }
    var japaneseTitle: String { spec.ja }
    var railLabel: String { spec.rail }
    var symbolName: String { spec.symbol }
    var startTimeText: String { String(format: "%02d:%02d", startMinute / 60, startMinute % 60) }
    var timeRangeText: String { String(format: "%02d:%02d–%02d:%02d", startMinute / 60, startMinute % 60, endMinute / 60, endMinute % 60) }

    func nonWorkdayNameKey() -> String? {
        switch self {
        case .commute: return "Outing"
        case .workAM: return "Morning study"
        case .workPM: return "Afternoon review"
        default: return nil
        }
    }

    func localizedName(isNonWorkday: Bool) -> String {
        if isNonWorkday, let key = nonWorkdayNameKey() { return NSLocalizedString(key, comment: "") }
        switch self {
        case .wake:     return NSLocalizedString("Wake up", comment: "")
        case .commute:  return NSLocalizedString("Commute", comment: "")
        case .workAM:   return NSLocalizedString("Work & Study AM", comment: "")
        case .lunch:    return NSLocalizedString("Lunch", comment: "")
        case .workPM:   return NSLocalizedString("Work & Study PM", comment: "")
        case .shopping: return NSLocalizedString("Shopping", comment: "")
        case .evening:  return NSLocalizedString("Dinner & Home", comment: "")
        case .windDown: return NSLocalizedString("Wind-down", comment: "")
        }
    }
}

enum DayStationStatus: Equatable { case done, current, upcoming, missed }
enum DayStationSource: Equatable { case realmFSRS, lessonProgress, lifeHub, dailyRadar, bundledPhrases, onboarding }

enum DayStationAction: Equatable {
    case study(deckID: String, cardIDs: [String]?)
    case openLesson(slug: String, title: String)
    case openLifeLesson(cardID: String)
    case openBundledLesson(DayStationID)
    case openRadar, openLevels, createDeck, chooseDeck
}

enum LearnerWeakSkill: String, Equatable {
    case listening, reading, recall

    var targetStation: DayStationID {
        switch self {
        case .listening: return .commute
        case .reading:   return .workAM
        case .recall:    return .workPM
        }
    }

    var badgeText: String {
        switch self {
        case .listening: return NSLocalizedString("Boost listening", comment: "")
        case .reading:   return NSLocalizedString("Boost reading", comment: "")
        case .recall:    return NSLocalizedString("Boost recall", comment: "")
        }
    }

    /// Derives the weakest skill purely from real recorded attempts (at least 3 attempts required).
    static func infer(from attempts: [ReviewAttempt]) -> LearnerWeakSkill? {
        guard attempts.count >= 3 else { return nil }
        let total = Double(attempts.count)
        let rates: [(LearnerWeakSkill, Double)] = [
            (.listening, Double(attempts.filter { $0.hints.contains(.audio) }.count) / total),
            (.reading, Double(attempts.filter { $0.hints.contains(.reading) || $0.result == .typedIncorrect }.count) / total),
            (.recall, Double(attempts.filter { $0.result == .incorrect || $0.result == .needsReview }.count) / total)
        ]
        guard let top = rates.max(by: { $0.1 < $1.1 }), top.1 >= 0.25 else { return nil }
        return top.0
    }
}

struct DayStationItem: Equatable {
    let id: DayStationID
    let status: DayStationStatus
    let japaneseTitle, railLabel, localizedTitle, timeRange, startTime, symbolName: String
    let microGoal, subtitle, ctaTitle: String
    let estimatedMinutes: Int?
    let recommendationTag: String?
    let source: DayStationSource
    let action: DayStationAction
}

struct DayJourneyState: Equatable {
    static let onboardingLevels = ["N5", "N4", "N3", "N2", "N1"]

    let daypart: Daypart
    let isWeekend: Bool
    let isHoliday: Bool
    let holidayName: String?

    var showsHolidayIdentity: Bool { isHoliday && !isWeekend }
    let greetingJapanese, greetingLocalized, dateLine, seasonBadge, rhythmBadge: String
    let inferredLevel: String?
    let showsLevelOnboarding: Bool
    let stations: [DayStationItem]
    let currentStationID, focusedStationID: DayStationID
    let completedCount, totalCount, completionPercent, dailyXP: Int
    let isEndOfDaySummary: Bool
    let streakDays: Int?
    let streakProtectedToday: Bool
    let footerHeadline, footerHint: String
    var justCompletedStationID: DayStationID?

    var focusedStation: DayStationItem {
        stations.first { $0.id == focusedStationID } ?? stations.first { $0.id == currentStationID } ?? stations[0]
    }
}

// MARK: - Persistence (UserDefaults, zero Realm schema change)

protocol DayJourneyStoreInterface: AnyObject {
    func completedStations(ownerKey: String, on date: Date, calendar: Calendar) -> Set<DayStationID>
    func markCompleted(_ station: DayStationID, ownerKey: String, on date: Date, calendar: Calendar)
    func selectedOnboardingLevel(ownerKey: String) -> String?
    func setSelectedOnboardingLevel(_ level: String?, ownerKey: String)
}

final class UserDefaultsDayJourneyStore: DayJourneyStoreInterface {
    static let shared = UserDefaultsDayJourneyStore()
    private static let morningPracticeStamp = "workAM:practice"
    private let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    private func doneKey(_ owner: String, _ date: Date, _ cal: Calendar) -> String {
        "com.flashcardapp.today.dayjourney.done.\(owner).\(AccountStreak.dayKey(TodayBusinessDay.date(for: date, calendar: cal), calendar: cal))"
    }
    private func levelKey(_ owner: String) -> String { "com.flashcardapp.today.dayjourney.level.\(owner)" }

    func completedStations(ownerKey: String, on date: Date, calendar: Calendar) -> Set<DayStationID> {
        let stamps = defaults.stringArray(forKey: doneKey(ownerKey, date, calendar)) ?? []
        return Set(stamps.compactMap { stamp in
            // The old morning stamp could be set without completing the lesson.
            if stamp == DayStationID.workAM.rawValue { return nil }
            return stamp == Self.morningPracticeStamp ? .workAM : DayStationID(rawValue: stamp)
        })
    }

    func markCompleted(_ station: DayStationID, ownerKey: String, on date: Date, calendar: Calendar) {
        let key = doneKey(ownerKey, date, calendar)
        var raw = defaults.stringArray(forKey: key) ?? []
        let stamp = station == .workAM ? Self.morningPracticeStamp : station.rawValue
        if !raw.contains(stamp) { raw.append(stamp); defaults.set(raw, forKey: key) }
    }

    func selectedOnboardingLevel(ownerKey: String) -> String? {
        guard let v = defaults.string(forKey: levelKey(ownerKey)), DayJourneyState.onboardingLevels.contains(v) else { return nil }
        return v
    }

    func setSelectedOnboardingLevel(_ level: String?, ownerKey: String) {
        if let level, DayJourneyState.onboardingLevels.contains(level) { defaults.set(level, forKey: levelKey(ownerKey)) }
        else { defaults.removeObject(forKey: levelKey(ownerKey)) }
    }
}

// MARK: - Assembler

struct DayJourneyInput {
    let now: Date
    let calendar: Calendar
    let language: AppLanguage
    let displayName: String?
    let plan: TodayPlan?
    let deckChoices: [TodayDeckChoice]
    let lessonSlot: TodayLessonSlot?
    let lessonCompletedToday: Bool
    let radar: DailyRadarItem?
    let radarCompletedToday: Bool
    let lifeSection: TodayHubSection?
    let streak: AccountStreak?
    let onboardingLevel: String?
    let weakSkill: LearnerWeakSkill?
    let storedCompleted: Set<DayStationID>
    let selectedStationID: DayStationID?
    let justCompletedStationID: DayStationID?
}

enum DayJourneyAssembler {
    private static func isNonWorkday(_ date: Date, calendar: Calendar) -> Bool {
        let dayDate = TodayBusinessDay.date(for: date, calendar: calendar)
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let weekday = gregorian.component(.weekday, from: dayDate)
        return weekday == 1 || weekday == 7 || JapaneseCalendar.holidayName(on: dayDate, calendar: gregorian) != nil
    }

    static func snapshotStations(on date: Date, calendar: Calendar, completed: Set<DayStationID>) -> [StudySnapshot.Station] {
        let nonWorkday = isNonWorkday(date, calendar: calendar)
        return DayStationID.allCases.map {
            StudySnapshot.Station(id: $0.rawValue, name: $0.localizedName(isNonWorkday: nonWorkday),
                                  startMinute: $0.startMinute, isDone: completed.contains($0))
        }
    }

    static func currentStationID(at date: Date, calendar: Calendar, completed: Set<DayStationID> = []) -> DayStationID {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        let m = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        if m < TodayBusinessDay.startHour * 60 { return .windDown }
        if m < 360 { return .wake }
        if m >= 420 && m < 510 { return (completed.contains(.wake) || m >= 450) ? .commute : .wake }
        return DayStationID.allCases.first { m >= $0.startMinute && m < $0.endMinute } ?? .windDown
    }

    static func stationStatus(for station: DayStationID, current: DayStationID, at date: Date,
                              calendar: Calendar, completed: Set<DayStationID>) -> DayStationStatus {
        if completed.contains(station) { return .done }
        if station == current { return .current }
        let c = calendar.dateComponents([.hour, .minute], from: date)
        let m = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        if m < TodayBusinessDay.startHour * 60 || m >= station.endMinute { return .missed }
        return .upcoming
    }

    static func inferLevel(onboardingLevel: String?, lessonSlot: TodayLessonSlot?, deckChoices: [TodayDeckChoice]) -> String? {
        if let lvl = onboardingLevel, DayJourneyState.onboardingLevels.contains(lvl) { return lvl }
        if let slot = lessonSlot {
            switch slot {
            case .continueLesson(_, _, let lvl, _, _), .next(_, _, let lvl):
                if let mapped = normalizeLevel(lvl) { return mapped }
            case .start, .finishedOpened: break
            }
        }
        return deckChoices.compactMap { normalizeLevel($0.name) }.first
    }

    private static func normalizeLevel(_ raw: String?) -> String? {
        guard let upper = raw?.uppercased() else { return nil }
        for n in ["N5", "N4", "N3", "N2", "N1"] where upper.contains(n) { return n }
        for (j, n) in [("J5", "N5"), ("J4", "N4"), ("J3", "N3"), ("J2", "N2"), ("J1", "N1")] where upper.contains(j) { return n }
        return nil
    }

    static func assemble(_ input: DayJourneyInput) -> DayJourneyState {
        let cal = input.calendar, daypart = Daypart.from(date: input.now, calendar: cal)
        let dayDate = TodayBusinessDay.date(for: input.now, calendar: cal)
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = cal.timeZone
        let comps = gregorian.dateComponents([.year, .month, .day, .weekday], from: dayDate)
        let weekdayNum = comps.weekday ?? 2, isWeekend = weekdayNum == 1 || weekdayNum == 7
        let month = comps.month ?? 12, day = comps.day ?? 1, year = comps.year ?? 2026
        let holidayName = JapaneseCalendar.holidayName(on: dayDate, calendar: gregorian)
        let isNonWorkday = isWeekend || holidayName != nil

        var completed = input.storedCompleted
        // The main review and Radar use Quest evidence even if an earlier build stored a manual stamp.
        completed.remove(.workPM)
        if input.radar != nil { completed.remove(.evening) }
        if input.plan?.kind == .doneToday { completed.insert(.workPM) }
        if input.lessonCompletedToday { completed.insert(.workAM) }
        if input.radarCompletedToday { completed.insert(.evening) }

        let currentID = currentStationID(at: input.now, calendar: cal, completed: completed)
        let level = inferLevel(onboardingLevel: input.onboardingLevel, lessonSlot: input.lessonSlot, deckChoices: input.deckChoices)
        let hasDeck = !input.deckChoices.isEmpty || input.plan?.deckID != nil
        let stations = DayStationID.allCases.map {
            buildStation($0, status: stationStatus(for: $0, current: currentID, at: input.now, calendar: cal, completed: completed),
                         isNonWorkday: isNonWorkday, level: level, input: input)
        }

        let doneCount = stations.filter { $0.status == .done }.count, total = stations.count
        let percent = total > 0 ? Int((Double(doneCount) / Double(total) * 100.0).rounded()) : 0
        let savedCards = input.plan?.progress.saved ?? 0
        let dailyXP = doneCount * 15 + savedCards * 2
        let isEndOfDay = daypart == .night || doneCount == total
        let (greetJa, greetLoc) = greeting(daypart: daypart, displayName: input.displayName, language: input.language)
        let w = JapaneseCalendar.weekday(weekdayNum).map { String($0.japanese.prefix(1)) } ?? ""
        let era = JapaneseCalendar.reiwa(gregorianYear: year)?.text ?? "\(year)年"
        let (footerH, footerHint) = buildFooter(stations: stations, completedCount: doneCount, total: total,
                                                dailyXP: dailyXP, streak: input.streak, isEndOfDay: isEndOfDay)

        return DayJourneyState(
            daypart: daypart, isWeekend: isWeekend, isHoliday: holidayName != nil, holidayName: holidayName,
            greetingJapanese: isWeekend ? greetJa : holidayName.map { "\(greetJa)\n\($0)" } ?? greetJa,
            greetingLocalized: greetLoc,
            dateLine: "\(month)月\(day)日（\(w)）· \(era)", seasonBadge: seasonalContext(month: month),
            rhythmBadge: NSLocalizedString(isWeekend ? "Weekend rhythm" : (isNonWorkday ? "Holiday rhythm" : "Weekday rhythm"), comment: ""),
            inferredLevel: level, showsLevelOnboarding: !hasDeck && level == nil,
            stations: stations, currentStationID: currentID, focusedStationID: input.selectedStationID ?? currentID,
            completedCount: doneCount, totalCount: total, completionPercent: percent, dailyXP: dailyXP,
            isEndOfDaySummary: isEndOfDay, streakDays: input.streak?.days,
            streakProtectedToday: input.streak?.countsToday ?? (savedCards > 0 || doneCount > 0),
            footerHeadline: footerH, footerHint: footerHint, justCompletedStationID: input.justCompletedStationID
        )
    }

    private static func buildStation(_ id: DayStationID, status: DayStationStatus, isNonWorkday: Bool,
                                     level: String?, input: DayJourneyInput) -> DayStationItem {
        let t = { (k: String) in NSLocalizedString(k, comment: "") }
        let recTag = (input.weakSkill?.targetStation == id ? input.weakSkill?.badgeText : nil)
            ?? ((id == .workAM || id == .workPM) ? level.map { String(format: t("For %@"), $0) } : nil)
        let deckID = input.plan?.deckID
        let sessionCards = input.plan?.sessionCardIDs ?? []
        let activeCards = !sessionCards.isEmpty ? sessionCards : (input.plan?.practiceCardIDs ?? [])
        let liveCard: (LifeTopic) -> LifeFeedCard? = { topic in
            input.lifeSection?.cards.first { $0.topic == topic && $0.status == .ready && $0.provenance == .live }
        }

        let goal: String, sub: String, cta: String, mins: Int?, src: DayStationSource, act: DayStationAction
        let format = { (key: String, values: [CVarArg]) in
            String(format: t(key), locale: input.language.locale, arguments: values)
        }
        switch id {
        case .wake:
            if let deckID, !activeCards.isEmpty {
                let ids = Array(activeCards.prefix(3))
                let m = TodayBudget.estimatedMinutes(forItems: ids.count)
                (mins, goal, sub, cta, src, act) = (m, format("%1$lld min · %2$lld warm-up cards", [m, ids.count]),
                                                    input.plan?.deckName ?? t("Gentle start from your active deck"), t("Warm up now"), .realmFSRS, .study(deckID: deckID, cardIDs: ids))
            } else {
                (mins, goal, sub, cta, src, act) = (2, t("2 min · Seasonal morning greeting"), t("おはようございます + winter morning phrase"),
                                                    t("Start morning phrase"), .bundledPhrases, .openBundledLesson(.wake))
            }
        case .commute:
            if isNonWorkday {
                let dueIDs = (input.plan?.dueCount ?? 0) > 0 ? sessionCards : []
                let weakIDs = input.plan?.weakCardIDs ?? []
                let ids = Array((dueIDs.isEmpty ? weakIDs : dueIDs).prefix(5))
                if let deckID, !ids.isEmpty {
                    let m = TodayBudget.estimatedMinutes(forItems: ids.count)
                    let key = dueIDs.isEmpty ? "Outing · %lld cards to revisit" : "Outing · %lld due cards"
                    (mins, goal, sub, cta, src, act) = (m, format(key, [ids.count]),
                        input.plan?.deckName ?? t("Study deck"), t("Start review"), .realmFSRS, .study(deckID: deckID, cardIDs: ids))
                } else if input.plan?.kind == .chooseDeck {
                    (mins, goal, sub, cta, src, act) = (nil, t("Choose the deck to study."), t("You have several decks. Choose one to see what is due."),
                        t("Choose a deck"), .onboarding, .chooseDeck)
                } else {
                    (mins, goal, sub, cta, src, act) = (nil, t("No cards to review on this outing"), t("Study by level"),
                        t("Choose a level"), .onboarding, .openLevels)
                }
            } else if let card = liveCard(.transit) {
                (mins, goal, sub, cta, src, act) = (card.lesson?.estimatedMinutes, t("Live train Japanese"), card.headlineJapanese, t("Listen & shadow"), .lifeHub, .openLifeLesson(cardID: card.id))
            } else {
                (mins, goal, sub, cta, src, act) = (3, t("3 min · Yamanote announcement shadowing"),
                    "次は〜、まもなくドアが開きます", t("Shadow on train"), .bundledPhrases, .openBundledLesson(.commute))
            }
        case .workAM:
            if case .continueLesson(let slug, let title, let lvl, _, _) = input.lessonSlot {
                (mins, goal, sub, cta, src, act) = (nil, String(format: t("Continue %@ lesson"), lvl), title ?? slug, t("Continue"), .lessonProgress, .openLesson(slug: slug, title: title ?? slug))
            } else if case .next(let slug, let title, let lvl) = input.lessonSlot {
                (mins, goal, sub, cta, src, act) = (nil, String(format: t("Next %@ lesson"), lvl), title, t("Start lesson"), .lessonProgress, .openLesson(slug: slug, title: title))
            } else {
                (mins, goal, sub, cta, src, act) = (2, t(isNonWorkday ? "2 min · Focused vocabulary" : "2 min · Workplace keigo"),
                                                    "お疲れ様です · ご確認いただけますか", t("Practise phrases"), .bundledPhrases, .openBundledLesson(.workAM))
            }
        case .lunch:
            if let card = liveCard(.food) {
                (mins, goal, sub, cta, src, act) = (card.lesson?.estimatedMinutes, t("Today's food phrase"), card.headlineJapanese, t("Learn phrase"), .lifeHub, .openLifeLesson(cardID: card.id))
            } else {
                (mins, goal, sub, cta, src, act) = (2, t("2 min · Konbini & lunch ordering"), "温めますか · こちらでお召し上がりですか",
                                                    t("Order at konbini"), .bundledPhrases, .openBundledLesson(.lunch))
            }
        case .workPM:
            switch input.plan?.kind {
            case .chooseDeck:
                (mins, goal, sub, cta, src, act) = (nil, t("Which deck today?"), t("You have several decks. Choose one to see what is due."),
                    t("Choose a deck"), .onboarding, .chooseDeck)
            case .noDeck, nil:
                (mins, goal, sub, cta, src, act) = (nil, t("Start with your own deck"), t("Save words from Japan daily life to review here"),
                    t("Create a deck"), .onboarding, .createDeck)
            case .practice, .due, .returning, .nothingDue, .doneToday:
                guard let deckID, let plan = input.plan else {
                    (mins, goal, sub, cta, src, act) = (nil, t("Which deck today?"), t("Choose the deck to study."),
                        t("Choose a deck"), .onboarding, .chooseDeck)
                    break
                }
                let isReview = plan.kind == .due || plan.kind == .returning
                let ids = isReview ? sessionCards : activeCards
                let count = ids.isEmpty && !isReview ? plan.cardCount : ids.count
                let m = count > 0 ? TodayBudget.estimatedMinutes(forItems: count) : nil
                let summary: String
                if isReview && plan.backlog > 0 {
                    let counts = format("%1$lld of %2$lld due cards", [sessionCards.count, plan.dueCount])
                    summary = [m.map { format("%lld minutes", [$0]) }, counts].compactMap { $0 }.joined(separator: " · ")
                } else if let m {
                    summary = format(isReview ? "%1$lld min · %2$lld FSRS cards due" : "%1$lld min · Practise %2$lld cards",
                                     [m, isReview ? plan.dueCount : count])
                } else {
                    summary = t("Practise this deck")
                }
                (mins, goal, sub, cta, src, act) = (m, summary, plan.deckName ?? t("Study deck"),
                    t(isReview ? "Start review" : "Practise this deck"), .realmFSRS, .study(deckID: deckID, cardIDs: ids.isEmpty ? nil : ids))
            }
        case .shopping:
            if let card = liveCard(.shopping) {
                (mins, goal, sub, cta, src, act) = (card.lesson?.estimatedMinutes, t("Checkout Japanese"), card.headlineJapanese, t("Practise checkout"), .lifeHub, .openLifeLesson(cardID: card.id))
            } else {
                (mins, goal, sub, cta, src, act) = (2, t("2 min · Checkout keigo & prices"), "ポイントカードはお持ちですか · 税込",
                                                    t("Practise checkout"), .bundledPhrases, .openBundledLesson(.shopping))
            }
        case .evening:
            if let radar = input.radar, let expr = radar.expressions.first?.japanese {
                let goalText = radar.minutes.map { format("%lld min · Daily Radar expression", [$0]) } ?? t("Daily Radar expression")
                (mins, goal, sub, cta, src, act) = (radar.minutes, goalText,
                                                    "\(expr) — \(radar.title)", t("Read the card"), .dailyRadar, .openRadar)
            } else {
                (mins, goal, sub, cta, src, act) = (2, t("2 min · Evening home phrases"), "ただいま · おかえりなさい · お風呂が沸きました",
                                                    t("Practise evening"), .bundledPhrases, .openBundledLesson(.evening))
            }
        case .windDown:
            if let deckID, !activeCards.isEmpty {
                let ids = Array(activeCards.prefix(5))
                let m = TodayBudget.estimatedMinutes(forItems: ids.count)
                (mins, goal, sub, cta, src, act) = (m, format("%1$lld min · %2$lld bedtime recap cards", [m, ids.count]),
                                                    t("Seal today's memory and protect your streak"), t("Quick bedtime review"), .realmFSRS, .study(deckID: deckID, cardIDs: ids))
            } else {
                (mins, goal, sub, cta, src, act) = (2, t("2 min · Bedtime recap & streak"), "今日もお疲れ様でした · おやすみなさい",
                                                    t("Wind down now"), .bundledPhrases, .openBundledLesson(.windDown))
            }
        }
        let finalCTA = status == .missed && src != .onboarding ? t("Catch up now") : (status == .done && src != .onboarding ? t("Review again") : cta)
        let nonWorkdayTitle = isNonWorkday ? id.nonWorkdayNameKey().map(JapaneseCalendar.japaneseText) : nil
        return DayStationItem(id: id, status: status, japaneseTitle: nonWorkdayTitle ?? id.japaneseTitle, railLabel: nonWorkdayTitle ?? id.railLabel,
                              localizedTitle: id.localizedName(isNonWorkday: isNonWorkday), timeRange: id.timeRangeText,
                              startTime: id.startTimeText, symbolName: id.symbolName, microGoal: goal, subtitle: sub,
                              ctaTitle: finalCTA, estimatedMinutes: mins, recommendationTag: recTag, source: src, action: act)
    }

    private static func greeting(daypart: Daypart, displayName: String?, language: AppLanguage) -> (String, String) {
        let name = displayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let (jaBase, key): (String, String) = {
            switch daypart {
            case .dawn:  return ("おはようございます", "Good morning")
            case .day:   return ("こんにちは", "Good afternoon")
            case .dusk:  return ("お疲れ様です", "Good evening")
            case .night: return ("こんばんは", "Good night")
            }
        }()
        let jaText = name.isEmpty ? jaBase : "\(jaBase)、\(name)さん"
        guard language != .japanese else { return (jaText, "") }
        let loc = NSLocalizedString(key, comment: "")
        return (jaText, name.isEmpty ? loc : "\(loc), \(name)")
    }

    private static func seasonalContext(month: Int) -> String {
        switch month {
        case 12:    return "冬 · 忘年会・年賀状・初詣"
        case 1:     return "冬 · 新年・初詣・書き初め"
        case 2:     return "冬 · 節分・梅の季節"
        case 3...5: return "春 · 花見・新生活"
        case 6...8: return "夏 · 梅雨・花火・夏祭り"
        default:    return "秋 · 紅葉・月見・読書の秋"
        }
    }

    private static func buildFooter(stations: [DayStationItem], completedCount: Int, total: Int,
                                    dailyXP: Int, streak: AccountStreak?, isEndOfDay: Bool) -> (String, String) {
        let t = { (k: String) in NSLocalizedString(k, comment: "") }
        let remaining = max(0, total - completedCount)
        if remaining == 0 {
            return (t("Full day in Japan complete!"), String.localizedStringWithFormat(t("%1$lld/%2$lld stations · +%3$lld XP"), completedCount, total, dailyXP))
        }
        let headline = isEndOfDay
            ? String.localizedStringWithFormat(t("Today's wrap-up: %1$lld/%2$lld stations · +%3$lld XP"), completedCount, total, dailyXP)
            : String.localizedStringWithFormat(t("%lld stations left for a full day"), remaining)
        if let next = stations.first(where: { $0.status == .upcoming }) {
            return (headline, String(format: t("Next golden hour: %1$@ · %2$@"), next.startTime, next.japaneseTitle))
        }
        if let streak, streak.days > 0, !streak.countsToday {
            return (headline, String.localizedStringWithFormat(t("Keep your %lld-day streak alive tonight"), streak.days))
        }
        let hasShortStation = stations.contains { station in
            guard station.status != .done, let minutes = station.estimatedMinutes else { return false }
            return (1...2).contains(minutes)
        }
        return (headline, hasShortStation ? t("Complete a 2-minute station before sleep") : t("Complete a station before sleep"))
    }
}

// MARK: - Bundled Station Micro-Lessons (Real Japanese via LifeLessonDraft)

enum DayJourneyPhraseBook {
    private typealias S = LifeLessonDraft.Sentence
    private typealias W = LifeLessonDraft.Word

    static func lesson(for station: DayStationID, now: Date, calendar: Calendar = .current) -> LifeLesson {
        let samples = SampleLifeContent.lessons(now: now, calendar: calendar)
        if station == .shopping, let s = samples.first(where: { $0.topic == .shopping }) { return s }
        if station == .lunch, let s = samples.first(where: { $0.topic == .food }) { return s }
        let dayEnd = calendar.startOfDay(for: calendar.date(byAdding: .day, value: 1, to: now) ?? now)
        let provider = NSLocalizedString("Bundled phrases", comment: "")
        func build(_ id: String, topic: LifeTopic, scene: LifeScene, ja: String, rd: String, vi: String, en: String,
                   chip: (String, String), s1: S, w1: W, w2: W, rec: LifeLessonDraft.Recall, ch: LifeLessonDraft.Choice, lvl: String, mins: Int) -> LifeLesson {
            LifeLessonDraft(id: id, topic: topic, provenance: .sample, titleJapanese: ja, titleReading: rd, titleVi: vi, titleEn: en,
                            providerName: provider, chips: [LifeChip(symbol: chip.0, text: chip.1)], scene: scene,
                            sentences: [s1], words: [w1, w2], recall: rec, choice: ch, level: lvl, minutes: mins)
                .build(now: now, expiresAt: dayEnd)
        }
        switch station {
        case .wake:
            return build("dayjourney:wake", topic: .culture, scene: .culture, ja: "おはようございます・朝のひとこと", rd: "おはようございます",
                         vi: "Chào buổi sáng theo mùa", en: "Seasonal morning greeting", chip: ("sunrise.fill", "冬・寒い朝"),
                         s1: S(id: "w1", japanese: "おはようございます。今朝は冷えますね。", reading: "おはようございます。けさはひえますね。",
                               vi: "Chào buổi sáng. Sáng nay lạnh quá nhỉ.", en: "Good morning. It's chilly this morning.",
                               explanationVi: "冷える (ひえる) diễn tả cái lạnh sáng mùa đông.", explanationEn: "冷える expresses crisp chill."),
                         w1: W(id: "dj:w:1", japanese: "今朝", reading: "けさ", vi: "sáng nay", en: "this morning", example: "今朝は冷えますね。"),
                         w2: W(id: "dj:w:2", japanese: "冷える", reading: "ひえる", vi: "lạnh buốt", en: "to get chilly", example: "今朝は冷えますね。"),
                         rec: .init(promptJapanese: "＿＿は冷えますね。", cueVi: "Gõ từ nghĩa là “sáng nay”.", cueEn: "Type “this morning”.",
                                    accepted: ["今朝", "けさ"], explanationVi: "Đáp án: 今朝 (けさ).", explanationEn: "Answer: 今朝."),
                         ch: .init(promptJapanese: "今朝", promptVi: "“今朝” đọc là gì?", promptEn: "Read “今朝”?",
                                   options: ["こんあさ", "けさ", "いまちょう"], correct: 1, explanationVi: "今朝 = けさ.", explanationEn: "今朝 is けさ."), lvl: "N5", mins: 2)
        case .commute:
            return build("dayjourney:commute", topic: .transit, scene: .transit, ja: "次は新宿・まもなく到着", rd: "つぎはしんじゅく",
                         vi: "Thông báo tàu Yamanote", en: "Yamanote train announcement", chip: ("tram.fill", "山手線"),
                         s1: S(id: "c1", japanese: "次は新宿。まもなく一番線に電車が参ります。", reading: "つぎはしんじゅく。まもなくいちばんせんにでんしゃがまいります。",
                               vi: "Ga tiếp theo là Shinjuku. Tàu sắp vào đường ray số 1.", en: "Next: Shinjuku. Train arriving at Track 1.",
                               explanationVi: "まもなく = sắp sửa; 参ります là khiêm nhường ngữ của 来ます.", explanationEn: "まもなく = shortly; 参ります = humble 来ます."),
                         w1: W(id: "dj:c:1", japanese: "まもなく", reading: "まもなく", vi: "sắp sửa", en: "shortly", example: "まもなく電車が参ります。"),
                         w2: W(id: "dj:c:2", japanese: "お出口", reading: "おでぐち", vi: "cửa ra (lịch sự)", en: "exit", example: "お出口は左側です。"),
                         rec: .init(promptJapanese: "＿＿電車が参ります。", cueVi: "Gõ từ nghĩa là “sắp sửa”.", cueEn: "Type “shortly”.",
                                    accepted: ["まもなく", "間もなく"], explanationVi: "Đáp án: まもなく.", explanationEn: "Answer: まもなく."),
                         ch: .init(promptJapanese: "参ります", promptVi: "“参ります” đọc là gì?", promptEn: "Read “参ります”?",
                                   options: ["まいります", "さんります", "きます"], correct: 0, explanationVi: "参ります = まいります.", explanationEn: "参ります is まいります."), lvl: "N4", mins: 3)
        case .workAM, .workPM, .lunch, .shopping:
            return build("dayjourney:work", topic: .culture, scene: .culture, ja: "ご確認いただけますか", rd: "ごかくにんいただけますか",
                         vi: "Kính ngữ nơi làm việc", en: "Workplace keigo", chip: ("briefcase.fill", "敬語"),
                         s1: S(id: "k1", japanese: "お疲れ様です。資料をご確認いただけますか。", reading: "おつかれさまです。しりょうをごかくにんいただけますか。",
                               vi: "Nhờ anh/chị xem giúp tài liệu được không ạ?", en: "Could you please review the document?",
                               explanationVi: "ご確認いただけますか lịch sự và mềm mại hơn 確認してください.", explanationEn: "Polite business request."),
                         w1: W(id: "dj:k:1", japanese: "確認", reading: "かくにん", vi: "xác nhận", en: "confirmation", example: "資料をご確認いただけますか。"),
                         w2: W(id: "dj:k:2", japanese: "承知", reading: "しょうち", vi: "đã rõ", en: "understood", example: "承知いたしました。"),
                         rec: .init(promptJapanese: "＿＿いたしました。", cueVi: "Gõ từ nghĩa là “đã rõ”.", cueEn: "Type “understood”.",
                                    accepted: ["承知", "しょうち"], explanationVi: "Đáp án: 承知.", explanationEn: "Answer: 承知."),
                         ch: .init(promptJapanese: "後ほど", promptVi: "“後ほど” đọc là gì?", promptEn: "Read “後ほど”?",
                                   options: ["あとほど", "のちほど", "ごほど"], correct: 1, explanationVi: "後ほど = のちほど.", explanationEn: "後ほど is のちほど."), lvl: "N3", mins: 2)
        case .evening:
            return build("dayjourney:evening", topic: .culture, scene: .culture, ja: "ただいま・夕ごはんの時間", rd: "ただいま・ゆうごはん",
                         vi: "Về nhà & bữa tối", en: "Coming home & dinner", chip: ("house.fill", "帰宅"),
                         s1: S(id: "e1", japanese: "ただいま帰りました。温かいスープがおいしいですね。", reading: "ただいまかえりました。あたたかいスープがおいしいですね。",
                               vi: "Mình về rồi đây. Món súp nóng ngon quá.", en: "I'm home. The warm soup is delicious.",
                               explanationVi: "Người ở nhà đáp おかえりなさい.", explanationEn: "The reply at home is おかえりなさい."),
                         w1: W(id: "dj:e:1", japanese: "帰宅", reading: "きたく", vi: "về nhà", en: "returning home", example: "七時に帰宅しました。"),
                         w2: W(id: "dj:e:2", japanese: "温かい", reading: "あたたかい", vi: "ấm áp", en: "warm", example: "温かいスープです。"),
                         rec: .init(promptJapanese: "＿＿帰りました。", cueVi: "Gõ lời chào khi về tới nhà.", cueEn: "Type arriving-home greeting.",
                                    accepted: ["ただいま", "只今"], explanationVi: "Đáp án: ただいま.", explanationEn: "Answer: ただいま."),
                         ch: .init(promptJapanese: "帰宅", promptVi: "“帰宅” đọc là gì?", promptEn: "Read “帰宅”?",
                                   options: ["きいえ", "きたく", "かえりたく"], correct: 1, explanationVi: "帰宅 = きたく.", explanationEn: "帰宅 is きたく."), lvl: "N5", mins: 2)
        case .windDown:
            return build("dayjourney:winddown", topic: .culture, scene: .culture, ja: "今日もお疲れ様・おやすみ", rd: "きょうもおつかれさま",
                         vi: "Thư giãn trước khi ngủ", en: "Bedtime reflection", chip: ("moon.stars.fill", "就寝前"),
                         s1: S(id: "n1", japanese: "お風呂に入って、ゆっくり休みましょう。おやすみなさい。", reading: "おふろにはいって、ゆっくりやすみましょう。",
                               vi: "Tắm nước ấm rồi nghỉ ngơi nhé. Chúc ngủ ngon.", en: "Take a warm bath and rest well. Good night.",
                               explanationVi: "お風呂に入る là cách nói tự nhiên cho việc tắm ở Nhật.", explanationEn: "Idiomatic phrase for taking a bath."),
                         w1: W(id: "dj:n:1", japanese: "お風呂", reading: "おふろ", vi: "bồn tắm, tắm", en: "bath", example: "お風呂に入ります。"),
                         w2: W(id: "dj:n:2", japanese: "就寝", reading: "しゅうしん", vi: "đi ngủ", en: "going to bed", example: "就寝前に勉強します。"),
                         rec: .init(promptJapanese: "＿＿に入って休みます。", cueVi: "Gõ từ nghĩa là “bồn tắm” (có お).", cueEn: "Type “bath” (with お).",
                                    accepted: ["お風呂", "おふろ"], explanationVi: "Đáp án: お風呂.", explanationEn: "Answer: お風呂."),
                         ch: .init(promptJapanese: "就寝", promptVi: "“就寝” đọc là gì?", promptEn: "Read “就寝”?",
                                   options: ["しゅうしん", "しゅうね", "じゅうしん"], correct: 0, explanationVi: "就寝 = しゅうしん.", explanationEn: "就寝 is しゅうしん."), lvl: "N4", mins: 2)
        }
    }
}
