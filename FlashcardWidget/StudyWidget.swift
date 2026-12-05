//
//  StudyWidget.swift
//  FlashcardWidget
//
//  Timeline: an entry now, one at every Day Journey stop that is still ahead and one at midnight, so "next station" and the due numbers
//  roll forward without the app. The app also reloads the timeline whenever it writes a new snapshot.
//

import SwiftUI
import WidgetKit

struct StudyProvider: TimelineProvider {
    private let store: StudySnapshotStoring

    init(store: StudySnapshotStoring = StudySnapshotStore()) { self.store = store }

    func placeholder(in context: Context) -> StudyEntry {
        StudyEntry(date: Date(), snapshot: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (StudyEntry) -> Void) {
        completion(StudyEntry(date: Date(), snapshot: store.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StudyEntry>) -> Void) {
        let now = Date()
        guard let snapshot = store.load() else {
            // Nothing written yet: the app reloads this timeline as soon as it writes the first snapshot.
            completion(Timeline(entries: [StudyEntry(date: now, snapshot: nil)], policy: .after(now.addingTimeInterval(6 * 3600))))
            return
        }
        let dates = [now] + snapshot.refreshDates(after: now, calendar: .current)
        completion(Timeline(entries: dates.map { StudyEntry(date: $0, snapshot: snapshot) }, policy: .atEnd))
    }
}

struct StudyWidget: Widget {
    let kind = "StudyWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: StudyProvider()) { entry in
            StudyWidgetView(entry: entry)
        }
        .configurationDisplayName(Text(NSLocalizedString("Cards due", comment: "Widget gallery title")))
        .description(Text(NSLocalizedString("Your due cards, streak and next stop of the day.", comment: "Widget gallery description")))
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}
