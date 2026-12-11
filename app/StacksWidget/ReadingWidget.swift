// The Reading widget: the reading streak, this week, and the book being read, a tap away.
// It only reads what the app wrote into the app-group container (see StacksKit/WidgetSummary.swift).

import SharedUI
import StacksKit
import SwiftUI
import WidgetKit

struct ReadingEntry: TimelineEntry {
    let date: Date
    /// nil until the app has synced once.
    let summary: WidgetSummary?
    /// The app-group container, where the cover images are.
    let container: URL?
}

struct ReadingProvider: TimelineProvider {
    func placeholder(in _: Context) -> ReadingEntry {
        ReadingEntry(date: Date(), summary: Self.sample(now: Date()), container: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (ReadingEntry) -> Void) {
        let entry = Self.entry(at: Date())
        completion(entry.summary == nil ? placeholder(in: context) : entry)
    }

    func getTimeline(in _: Context, completion: @escaping (Timeline<ReadingEntry>) -> Void) {
        let now = Date()
        let midnight = ReadingHabit.nextMidnight(after: now, calendar: .current)
        // Two entries from the same files: the streak and the week move on at midnight without the app running.
        let entries = [Self.entry(at: now), Self.entry(at: midnight)]
        completion(Timeline(entries: entries, policy: .after(midnight)))
    }

    private static func entry(at date: Date) -> ReadingEntry {
        let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id)
        return ReadingEntry(date: date, summary: container.flatMap { WidgetFiles.read(in: $0) }, container: container)
    }

    /// Shown in the widget gallery and before the first sync.
    static func sample(now: Date) -> WidgetSummary {
        let calendar = Calendar.current
        var days: [String: Int] = [:]
        for back in 1...3 {
            days[ReadingHabit.dayKey(calendar.date(byAdding: .day, value: -back, to: now) ?? now, calendar: calendar)] = 420
        }
        days[ReadingHabit.dayKey(now, calendar: calendar)] = 180
        let books = [("The Glass Orchard", "Wren Halloway"), ("Notes on Small Harbours", "Ilse Varga"), ("A Year of Lamps", "Tobin Reyes")]
        var shown = books.enumerated().map { WidgetBook(bookId: "sample-\($0)", name: $1.0, author: $1.1, cover: nil) }
        shown[0].recap = "The ferry has left without them, so Mara and the guide spend the night in the harbour inn. The guide admits she has made this crossing before."
        return WidgetSummary(generatedAt: 0, goalMinutes: 5, days: days, books: shown)
    }
}

struct ReadingWidget: Widget {
    /// The plate this widget sits on and the ring of its mark. Chosen per widget (no two widgets of one element on a
    /// home-screen page), so it can differ from the app icon's air: change it here and nowhere else.
    static let element: PlateElement = .fire

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "StacksReading", provider: ReadingProvider()) { entry in
            // SharedUI's WidgetFrame draws the plate (as the container background), its frame and the element mark.
            FamilyView(entry: entry)
        }
        .contentMarginsDisabled()
        .configurationDisplayName("Reading")
        .description("What you just read, your streak and this week.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

/// Picks the plate's size from the widget's family.
private struct FamilyView: View {
    let entry: ReadingEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        ReadingWidgetView(entry: entry, element: ReadingWidget.element, size: family == .systemLarge ? .large : .medium)
            .themeOnly(.stacks)
    }
}
