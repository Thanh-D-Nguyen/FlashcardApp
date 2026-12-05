//
//  StudyWidgetViews.swift
//  FlashcardWidget
//
//  The widget's SwiftUI (allowed inside the extension only; the app stays UIKit). Everything shown comes from `StudySnapshot`:
//  due counts, streak, next Day Journey stop, answers saved today. No Realm, no network.
//

import AppIntents
import SwiftUI
import WidgetKit

private func widgetString(_ key: String, locale: Locale, _ arguments: CVarArg...) -> String {
    let language = locale.language.languageCode?.identifier
    let bundle = language.flatMap { Bundle.main.path(forResource: $0, ofType: "lproj") }
        .flatMap(Bundle.init(path:)) ?? .main
    return String(format: NSLocalizedString(key, bundle: bundle, comment: ""), locale: locale, arguments: arguments)
}

struct StudyEntry: TimelineEntry {
    let date: Date
    /// `nil` until the app has written one (the app was never opened, or the data could not be read).
    let snapshot: StudySnapshot?

    func display(calendar: Calendar = .current) -> StudySnapshot.Display? { snapshot?.display(at: date, calendar: calendar) }
}

struct StudyWidgetView: View {
    let entry: StudyEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        content
            .widgetURL(StudyDeepLink.reviewDue.url)
            .containerBackground(for: .widget) { Color(uiColor: .secondarySystemBackground) }
            // The widget speaks the language the app shows, which can differ from the device language.
            .environment(\.locale, entry.snapshot.map { Locale(identifier: $0.language) } ?? .autoupdatingCurrent)
    }

    @ViewBuilder private var content: some View {
        if let display = entry.display() {
            switch family {
            case .systemMedium: MediumView(display: display)
            case .accessoryCircular: CircularView(display: display)
            case .accessoryRectangular: RectangularView(display: display)
            default: SmallView(display: display)
            }
        } else {
            EmptyStateView(family: family)
        }
    }
}

// MARK: - Home Screen

private struct SmallView: View {
    let display: StudySnapshot.Display

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Image(systemName: "rectangle.stack.fill").foregroundStyle(Color.accentColor)
                Spacer()
                StreakBadge(days: display.streakDays)
            }
            Spacer(minLength: 0)
            DueFigure(display: display, size: 46)
            NextStationLine(station: display.nextStation)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

private struct MediumView: View {
    @Environment(\.locale) private var locale
    let display: StudySnapshot.Display

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                StreakBadge(days: display.streakDays)
                Spacer(minLength: 0)
                DueFigure(display: display, size: 46)
                NextStationLine(station: display.nextStation)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 6) {
                BreakdownRow(title: "Due today", value: display.dueToday)
                BreakdownRow(title: "Answered today", value: display.reviewedToday)
                if let tomorrow = display.dueTomorrow {
                    BreakdownRow(title: "Newly due tomorrow", value: tomorrow)
                }
                if display.stationsTotal > 0 {
                    GoalProgress(done: display.stationsDone, total: display.stationsTotal)
                }
                Spacer(minLength: 0)
                Button(intent: StartReviewIntent()) {
                    Label(widgetString("Start review", locale: locale), systemImage: "play.fill")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(Color.accentColor, in: Capsule())
                        .foregroundStyle(Color(uiColor: .systemBackground))
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
}

private struct DueFigure: View {
    @Environment(\.locale) private var locale
    let display: StudySnapshot.Display
    let size: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(display.dueToday, format: .number)
                .font(.system(size: size, weight: .bold, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text(widgetString(display.dueToday == 0 ? "All caught up" : "cards due", locale: locale))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct StreakBadge: View {
    @Environment(\.locale) private var locale
    let days: Int

    var body: some View {
        if days > 0 {
            Label(widgetString("%lld-day streak", locale: locale, days), systemImage: "flame.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.orange)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }
}

private struct NextStationLine: View {
    let station: StudySnapshot.Station?

    var body: some View {
        if let station {
            HStack(spacing: 4) {
                Text(station.startTimeText).monospacedDigit().foregroundStyle(Color.accentColor)
                Text(station.name).lineLimit(1)
            }
            .font(.caption2.weight(.medium))
            .padding(.top, 4)
            .accessibilityElement(children: .combine)
        }
    }
}

private struct BreakdownRow: View {
    @Environment(\.locale) private var locale
    let title: String
    let value: Int

    var body: some View {
        HStack {
            Text(widgetString(title, locale: locale)).foregroundStyle(.secondary)
            Spacer(minLength: 4)
            Text(value, format: .number).fontWeight(.semibold).monospacedDigit()
        }
        .font(.caption)
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}

private struct GoalProgress: View {
    @Environment(\.locale) private var locale
    let done: Int
    let total: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            ProgressView(value: Double(done), total: Double(max(total, 1)))
                .tint(Color.accentColor)
            Text(widgetString("%lld/%lld stops today", locale: locale, done, total))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Lock Screen

private struct CircularView: View {
    @Environment(\.locale) private var locale
    let display: StudySnapshot.Display

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Text(display.dueToday, format: .number)
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text(widgetString("due", locale: locale)).font(.caption2)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(widgetString("%lld cards due", locale: locale, display.dueToday)))
    }
}

private struct RectangularView: View {
    @Environment(\.locale) private var locale
    let display: StudySnapshot.Display

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label {
                Text(widgetString(display.dueToday == 0 ? "All caught up" : "%lld cards due", locale: locale, display.dueToday))
            } icon: {
                Image(systemName: "rectangle.stack.fill")
            }
            .font(.headline)
            .lineLimit(1)
            if display.streakDays > 0 {
                Label(widgetString("%lld-day streak", locale: locale, display.streakDays), systemImage: "flame.fill").font(.caption)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - No data yet

private struct EmptyStateView: View {
    @Environment(\.locale) private var locale
    let family: WidgetFamily

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "rectangle.stack")
            }
        case .accessoryRectangular:
            Label(widgetString("Open the app to see your cards", locale: locale), systemImage: "rectangle.stack").font(.caption).lineLimit(2)
        default:
            VStack(spacing: 8) {
                Image(systemName: "rectangle.stack.fill").font(.title).foregroundStyle(Color.accentColor)
                Text(widgetString("Open the app to see your cards", locale: locale))
                    .font(.footnote.weight(.medium))
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
