//
//  JapaneseCalendar.swift
//
//  Dates, numbers and seasons the way Japanese says them. Pure functions with no clock or locale inside, so what the Today
//  "date" lesson teaches can be checked line by line. The readings are written in hiragana.
//

import Foundation

enum JapaneseNumbers {
    private static let digits = ["れい", "いち", "に", "さん", "よん", "ご", "ろく", "なな", "はち", "きゅう"]
    private static let tens = ["", "じゅう", "にじゅう", "さんじゅう", "よんじゅう", "ごじゅう", "ろくじゅう", "ななじゅう", "はちじゅう", "きゅうじゅう"]
    private static let hundreds = ["", "ひゃく", "にひゃく", "さんびゃく", "よんひゃく", "ごひゃく", "ろっぴゃく", "ななひゃく", "はっぴゃく", "きゅうひゃく"]
    private static let thousands = ["", "せん", "にせん", "さんぜん", "よんせん", "ごせん", "ろくせん", "ななせん", "はっせん", "きゅうせん"]

    /// 0...9999 in hiragana. Anything else comes back as plain digits rather than a wrong reading.
    static func reading(_ n: Int) -> String {
        guard (0...9999).contains(n) else { return String(n) }
        if n == 0 { return digits[0] }
        let th = n / 1000, h = (n / 100) % 10, t = (n / 10) % 10, o = n % 10
        return thousands[th] + hundreds[h] + tens[t] + (o == 0 ? "" : digits[o])
    }
}

enum JapaneseCalendar {
    struct Phrase: Equatable {
        let japanese: String
        let reading: String
        let vi: String
        let en: String
    }

    private static let months = ["いちがつ", "にがつ", "さんがつ", "しがつ", "ごがつ", "ろくがつ", "しちがつ", "はちがつ", "くがつ", "じゅうがつ", "じゅういちがつ", "じゅうにがつ"]

    /// Reading of "n月". `nil` outside 1...12.
    static func monthReading(_ month: Int) -> String? { (1...12).contains(month) ? months[month - 1] : nil }

    private static let irregularDays: [Int: String] = [
        1: "ついたち", 2: "ふつか", 3: "みっか", 4: "よっか", 5: "いつか", 6: "むいか", 7: "なのか", 8: "ようか", 9: "ここのか", 10: "とおか",
        14: "じゅうよっか", 20: "はつか", 24: "にじゅうよっか"
    ]

    /// Reading of "n日" as a date: ついたち, ふつか … はつか … にじゅうよっか; every other day is the number plus にち.
    static func dayReading(_ day: Int) -> String? {
        guard (1...31).contains(day) else { return nil }
        if let irregular = irregularDays[day] { return irregular }
        // 17, 19, 27 and 29 take the older readings of 7 and 9 (しち, く) before にち; the others are the number plus にち.
        let tens = day / 10, ones = day % 10
        if tens > 0, ones == 7 || ones == 9 {
            let tensReading = tens == 1 ? "じゅう" : JapaneseNumbers.reading(tens * 10)
            return tensReading + (ones == 7 ? "しち" : "く") + "にち"
        }
        return JapaneseNumbers.reading(day) + "にち"
    }

    /// `weekday` follows `Calendar`: 1 = Sunday … 7 = Saturday.
    static func weekday(_ weekday: Int) -> Phrase? {
        let table: [Phrase] = [
            Phrase(japanese: "日曜日", reading: "にちようび", vi: "Chủ nhật", en: "Sunday"),
            Phrase(japanese: "月曜日", reading: "げつようび", vi: "Thứ hai", en: "Monday"),
            Phrase(japanese: "火曜日", reading: "かようび", vi: "Thứ ba", en: "Tuesday"),
            Phrase(japanese: "水曜日", reading: "すいようび", vi: "Thứ tư", en: "Wednesday"),
            Phrase(japanese: "木曜日", reading: "もくようび", vi: "Thứ năm", en: "Thursday"),
            Phrase(japanese: "金曜日", reading: "きんようび", vi: "Thứ sáu", en: "Friday"),
            Phrase(japanese: "土曜日", reading: "どようび", vi: "Thứ bảy", en: "Saturday")
        ]
        return (1...7).contains(weekday) ? table[weekday - 1] : nil
    }

    /// Reiwa started on 1 May 2019; its first year is written 元年. Earlier years are not taught here.
    static func reiwa(gregorianYear: Int) -> (text: String, reading: String)? {
        guard gregorianYear >= 2019 else { return nil }
        let n = gregorianYear - 2018
        if n == 1 { return ("令和元年", "れいわがんねん") }
        return ("令和\(n)年", "れいわ" + JapaneseNumbers.reading(n) + "ねん")
    }

    /// Greeting by hour of the learner's day.
    static func greeting(hour: Int) -> Phrase {
        switch hour {
        case 4..<11: return Phrase(japanese: "おはようございます", reading: "おはようございます", vi: "Chào buổi sáng", en: "Good morning")
        case 11..<18: return Phrase(japanese: "こんにちは", reading: "こんにちは", vi: "Xin chào (ban ngày)", en: "Hello (daytime)")
        default: return Phrase(japanese: "こんばんは", reading: "こんばんは", vi: "Chào buổi tối", en: "Good evening")
        }
    }

    enum Season: String { case spring, summer, autumn, winter }

    /// Meteorological seasons (March–May, June–August, September–November, December–February), the way a weather report counts them.
    static func season(month: Int) -> (season: Season, phrase: Phrase) {
        switch month {
        case 3...5: return (.spring, Phrase(japanese: "春", reading: "はる", vi: "mùa xuân", en: "spring"))
        case 6...8: return (.summer, Phrase(japanese: "夏", reading: "なつ", vi: "mùa hè", en: "summer"))
        case 9...11: return (.autumn, Phrase(japanese: "秋", reading: "あき", vi: "mùa thu", en: "autumn"))
        default: return (.winter, Phrase(japanese: "冬", reading: "ふゆ", vi: "mùa đông", en: "winter"))
        }
    }

    /// The name for the Gregorian civil day shown to the learner, in Japanese.
    static func holidayName(on date: Date, calendar: Calendar) -> String? {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let day = gregorian.startOfDay(for: date)
        let year = gregorian.component(.year, from: day)
        if let key = historicalHoliday(in: year, on: day, calendar: gregorian) { return japaneseText(key) }
        let holidays = nationalHolidays(in: year, calendar: gregorian)
        if let key = holidays[day] { return japaneseText(key) }

        func offset(_ date: Date, _ days: Int) -> Date {
            gregorian.date(byAdding: .day, value: days, to: date).map { gregorian.startOfDay(for: $0) } ?? date
        }
        // Article 3(2) skips national holidays, including the three consecutive days in Golden Week.
        let substituteLaw = gregorian.date(from: DateComponents(year: 1973, month: 4, day: 12))!
        var previous = offset(day, -1)
        while holidays[previous] != nil {
            if previous >= substituteLaw && gregorian.component(.weekday, from: previous) == 1 {
                return japaneseText("Substitute Holiday")
            }
            if year < 2007 { break } // The original rule only covered the next day.
            previous = offset(previous, -1)
        }
        // Article 3(3) considers only the named holidays on either side, never derived holidays.
        if year >= 1986 && holidays[offset(day, -1)] != nil && holidays[offset(day, 1)] != nil {
            return japaneseText("Citizens' Holiday")
        }
        return nil
    }

    static func japaneseText(_ key: String) -> String {
        let bundle = Bundle.main.path(forResource: "ja", ofType: "lproj").flatMap(Bundle.init(path:))
        return NSLocalizedString(key, bundle: bundle ?? .main, comment: "Japanese wording shown alongside localized copy")
    }

    /// One-off holidays enacted separately from the recurring Holiday Act rules.
    private static func historicalHoliday(in year: Int, on date: Date, calendar: Calendar) -> String? {
        let components = calendar.dateComponents([.month, .day], from: date)
        switch (year, components.month, components.day) {
        case (1959, 4, 10), (1993, 6, 9): return "Imperial Wedding Ceremony"
        case (1989, 2, 24): return "State Funeral of Emperor Shōwa"
        case (1990, 11, 12): return "Ceremony of Enthronement at the Seiden"
        default: return nil
        }
    }

    private static func nationalHolidays(in year: Int, calendar: Calendar) -> [Date: String] {
        guard year >= 1948 else { return [:] }
        var holidays: [Date: String] = [:]
        func add(_ month: Int, _ day: Int, _ name: String) {
            if let date = calendar.date(from: DateComponents(year: year, month: month, day: day)) {
                holidays[calendar.startOfDay(for: date)] = name
            }
        }
        func monday(_ month: Int, _ ordinal: Int, _ name: String) {
            let date = calendar.date(from: DateComponents(year: year, month: month, day: 1))!
            let weekday = calendar.component(.weekday, from: date)
            add(month, 1 + (9 - weekday) % 7 + 7 * (ordinal - 1), name)
        }

        // Holiday Act (Cabinet Office), including the statutory 2020/2021 Olympic moves.
        if year > 1948 {
            add(1, 1, "New Year's Day")
            if year >= 2000 { monday(1, 2, "Coming of Age Day") } else { add(1, 15, "Coming of Age Day") }
            if year >= 1967 { add(2, 11, "National Foundation Day") }
            if year >= 2020 { add(2, 23, "Emperor's Birthday") }
            if let spring = equinox(in: year, spring: true) { add(3, spring, "Vernal Equinox Day") }
            add(4, 29, year >= 2007 ? "Shōwa Day" : year >= 1989 ? "Greenery Day" : "Emperor's Birthday")
            add(5, 3, "Constitution Memorial Day")
            if year >= 2007 { add(5, 4, "Greenery Day") }
            add(5, 5, "Children's Day")
        }
        if year == 2020 || year == 2021 {
            add(7, year == 2020 ? 23 : 22, "Marine Day")
            add(7, year == 2020 ? 24 : 23, "Sports Day")
            add(8, year == 2020 ? 10 : 8, "Mountain Day")
        } else {
            if year >= 2003 { monday(7, 3, "Marine Day") } else if year >= 1996 { add(7, 20, "Marine Day") }
            if year >= 2016 { add(8, 11, "Mountain Day") }
            if year >= 2000 {
                monday(10, 2, year >= 2020 ? "Sports Day" : "Health and Sports Day")
            } else if year >= 1966 {
                add(10, 10, "Health and Sports Day")
            }
        }
        if year >= 2003 { monday(9, 3, "Respect for the Aged Day") } else if year >= 1966 { add(9, 15, "Respect for the Aged Day") }
        if let autumn = equinox(in: year, spring: false) { add(9, autumn, "Autumnal Equinox Day") }
        add(11, 3, "Culture Day")
        add(11, 23, "Labor Thanksgiving Day")
        if (1989...2018).contains(year) { add(12, 23, "Emperor's Birthday") }
        if year == 2019 {
            add(5, 1, "Enthronement Day")
            add(10, 22, "Enthronement Ceremony Day")
        }
        return holidays
    }

    /// Standard Japanese equinox approximation (1948–2150). The Gazette publishes the authoritative date.
    private static func equinox(in year: Int, spring: Bool) -> Int? {
        let base: Double
        let leapDays: Int
        switch year {
        case 1948...1979:
            base = spring ? 20.8357 : 23.2588
            leapDays = (year - 1983) / 4
        case 1980...2099:
            base = spring ? 20.8431 : 23.2488
            leapDays = (year - 1980) / 4
        case 2100...2150:
            base = spring ? 21.8510 : 24.2488
            leapDays = (year - 1980) / 4
        default:
            return nil
        }
        return Int(base + 0.242194 * Double(year - 1980) - Double(leapDays))
    }

}
