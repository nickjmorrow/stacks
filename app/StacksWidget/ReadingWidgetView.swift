import SharedUI
import StacksKit
import SwiftUI
import UIKit
import WidgetKit

/// The Reading widget on SharedUI's plate (`WidgetFrame`, with no eyebrow: the content has the whole plate): the latest book's cover, a divider,
/// then the streak with its ember flame and today's minutes over the week as seven nodes on a brass line.
/// With a "Just read" recap of the latest session (written on the server), the medium size shows it in place of the
/// streak and the week (one line of streak and minutes stays at the foot); the large size shows it under the usual layout.
struct ReadingWidgetView: View {
    let entry: ReadingEntry
    let element: PlateElement
    var size: WidgetPlateSize = .medium

    private var summary: WidgetSummary { entry.summary ?? .empty }
    private var recap: String? { summary.books.first?.recap.flatMap { $0.isEmpty ? nil : $0 } }
    private let calendar = Calendar.current

    var body: some View {
        WidgetFrame(element: element, size: size) {
            if size == .large { large } else { medium }
        }
        .widgetURL(URL(string: "stacks://library"))
    }

    /// The cover fills the plate's height at its leading edge; the streak (or the recap) at its top, the week at its foot.
    @ViewBuilder private var medium: some View {
        if let recap {
            top {
                justRead(recap, size: 10.5, lines: 8)
                Spacer(minLength: 4)
                habitLine
            }
        } else {
            top { habit; Spacer(minLength: 4); week(heading: "This week") }
        }
    }

    /// The medium layout with its streak, then underneath: the whole recap and where the reader left off, with the other
    /// books when they fit; with no recap, where the reader left off and the other books being read with their progress.
    private var large: some View {
        VStack(alignment: .leading, spacing: 14) {
            top { habit; Spacer(minLength: 4); week(heading: "This week") }
            // The rest of the plate's height is offered to ViewThatFits, which keeps the first version that fits.
            Group {
                if let recap {
                    ViewThatFits(in: .vertical) {
                        VStack(alignment: .leading, spacing: 14) { recapBlock(recap); alsoReading(limit: 2) }
                        VStack(alignment: .leading, spacing: 14) { recapBlock(recap); alsoReading(limit: 1) }
                        VStack(alignment: .leading, spacing: 12) { recapBlock(recap, size: 14); alsoReading(limit: 1) }
                        recapBlock(recap)
                    }
                } else {
                    ViewThatFits(in: .vertical) {
                        ForEach([4, 3, 2, 1], id: \.self) { n in
                            VStack(alignment: .leading, spacing: 14) { firstPlace; alsoReading(limit: n) }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    @ViewBuilder private var firstPlace: some View {
        if let place = summary.books.first?.place { leftOff(place) }
    }

    private func recapBlock(_ recap: String, size: CGFloat = 15) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            justRead(recap, size: size, lines: 12)
            if let place = summary.books.first?.place { leftOff(place) }
        }
    }

    /// "Left off in <chapter> · 42%" (or "Left off at 42%" when the position names no chapter).
    private func leftOff(_ place: WidgetPlace) -> some View {
        let text = place.chapter.map { "Left off in \($0) · \(place.percent)%" } ?? "Left off at \(place.percent)%"
        return HStack(spacing: 6) {
            PlateDot(radius: 2)
            Text(text)
                .font(.drawing(size: 12, design: .serif).italic())
                .foregroundStyle(PlateInk.muted)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    private func top(@ViewBuilder _ column: () -> some View) -> some View {
        HStack(alignment: .top, spacing: 12) {
            cover
            PlateDivider(height: WidgetCover.size.height - 6)
            VStack(alignment: .leading, spacing: 0, content: column)
                .frame(maxHeight: WidgetCover.size.height)
        }
        .frame(height: WidgetCover.size.height, alignment: .top)
    }

    // MARK: - just read

    private func justRead(_ text: String, size: CGFloat, lines: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            WidgetEyebrow("Just read")
            Text(text)
                .font(.drawing(size: size, design: .serif))
                .foregroundStyle(PlateInk.bone)
                .lineSpacing(1)
                .lineLimit(lines)
                .truncationMode(.tail)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    /// The other books being read (after the first), each with its author and how far through it the reader is.
    @ViewBuilder private func alsoReading(limit: Int) -> some View {
        let others = Array(summary.books.dropFirst().prefix(limit))
        if !others.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                WidgetEyebrow("Also reading")
                ForEach(others, id: \.bookId) { book in
                    Link(destination: DeepLink.url(book: book.bookId)) { OtherBook(book: book) }
                }
            }
        }
    }

    // MARK: - book

    @ViewBuilder private var cover: some View {
        if let book = summary.books.first {
            Link(destination: DeepLink.url(book: book.bookId)) {
                WidgetCover(book: book, container: entry.container)
            }
            .accessibilityLabel(book.name)
        } else {
            Text("Pick a book in Stacks")
                .font(.drawing(size: 11, design: .serif).italic())
                .foregroundStyle(PlateInk.muted)
                .multilineTextAlignment(.center)
                .padding(8)
                .frame(width: WidgetCover.size.width, height: WidgetCover.size.height)
                .modifier(CoverPlate())
        }
    }

    // MARK: - habit

    private var streak: Int {
        ReadingHabit.streak(summary.days, goalMinutes: summary.goalMinutes, now: entry.date, calendar: calendar)
    }

    private var streakText: String { streak == 1 ? "1 day" : "\(streak) days" }

    private var minutesToday: Int { ReadingHabit.minutesToday(summary.days, now: entry.date, calendar: calendar) }

    /// "6 of 10 minutes" until the goal is met, then just "12 minutes": for VoiceOver.
    private var todaySpoken: String {
        minutesToday >= summary.goalMinutes ? "\(minutesToday) minutes" : "\(minutesToday) of \(summary.goalMinutes) minutes"
    }

    /// "6 of 10 min" until the goal is met, then just "12 min".
    private var todayText: String {
        minutesToday >= summary.goalMinutes ? "\(minutesToday) min" : "\(minutesToday) of \(summary.goalMinutes) min"
    }

    /// The streak and today's minutes in one line, under a recap.
    private var habitLine: some View {
        let text = streak >= 2 ? "\(streak)-day streak · \(todayText)" : "\(todayText) today"
        return HStack(spacing: 5) {
            Flame().scaleEffect(0.7).frame(width: 14, height: 14)
            Text(text)
                .font(.drawing(size: 10.5, design: .serif).italic())
                .foregroundStyle(PlateInk.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(streak >= 2 ? "\(streak)-day streak, \(todaySpoken) today" : "\(todaySpoken) today")
    }

    /// The streak from 2 days up; below that, today's minutes take its place (no "0 days").
    private var habit: some View {
        let today = todayText
        let hasStreak = streak >= 2
        return VStack(alignment: .leading, spacing: 3) {
            WidgetEyebrow(hasStreak ? "Streak" : "Today")
            HStack(spacing: 6) {
                Flame()
                Text(hasStreak ? streakText : today)
                    .font(.drawing(size: 22, weight: .semibold, design: .serif))
                    .monospacedDigit()
                    .foregroundStyle(PlateInk.bone)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            if hasStreak {
                Text("\(today) today")
                    .font(.drawing(size: 12, design: .serif).italic())
                    .foregroundStyle(PlateInk.muted)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(hasStreak ? "\(streakText) streak, \(todaySpoken) today" : "\(todaySpoken) today")
    }

    private func week(heading: String) -> some View {
        let days = ReadingHabit.week(summary.days, goalMinutes: summary.goalMinutes, now: entry.date, calendar: calendar)
        return VStack(alignment: .leading, spacing: 5) {
            WidgetEyebrow(heading)
            GeometryReader { geo in
                let inset: CGFloat = 5.5, width = geo.size.width
                let step = (width - 2 * inset) / CGFloat(max(days.count - 1, 1))
                ZStack(alignment: .topLeading) {
                    // The line runs between the nodes, not under them, so hollow nodes need no fill (on a tinted home
                    // screen the plate's ground is gone).
                    Path { path in
                        for i in 0..<max(days.count - 1, 0) {
                            let x = inset + CGFloat(i) * step
                            path.move(to: CGPoint(x: x + WeekNode.gap, y: 6))
                            path.addLine(to: CGPoint(x: x + step - WeekNode.gap, y: 6))
                        }
                    }
                    .stroke(PlateInk.brass, lineWidth: 0.8)
                    ForEach(Array(days.enumerated()), id: \.offset) { i, day in
                        let x = inset + CGFloat(i) * step
                        WeekNode(day: day).position(x: x, y: 6)
                        Text(day.letter)
                            .font(.drawing(size: 8.5))
                            .foregroundStyle(day.isToday ? PlateInk.bone : PlateInk.muted)
                            .fixedSize()
                            .position(x: x, y: 21)
                    }
                }
            }
            .frame(height: 27)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Goal met this week: \(days.filter { $0.fill >= 1 }.count) of \(days.count) days")
    }
}

/// A book in "Also reading": its name, then its author and percent over a thin brass progress line.
private struct OtherBook: View {
    let book: WidgetBook

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(book.name).font(.drawing(size: 13, weight: .semibold, design: .serif)).foregroundStyle(PlateInk.bone).lineLimit(1)
                Spacer(minLength: 4)
                if let place = book.place {
                    Text("\(place.percent)%").font(.drawing(size: 11)).monospacedDigit().foregroundStyle(PlateInk.muted)
                }
            }
            if let author = book.author {
                Text(author).font(.drawing(size: 11, design: .serif).italic()).foregroundStyle(PlateInk.muted).lineLimit(1)
            }
            if let place = book.place {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(PlateInk.brass.opacity(0.25))
                        Capsule().fill(PlateInk.brass).frame(width: geo.size.width * CGFloat(place.percent) / 100)
                    }
                }
                .frame(height: 2)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A day on the week line: read (goal met) is a filled brass dot, not read or still ahead is a hollow one,
/// today is a bone ring with a bone center.
private struct WeekNode: View {
    /// How far from a node's center the line stops: just past the widest node (today's 11 pt ring).
    static let gap: CGFloat = 6.5

    let day: HabitDay

    var body: some View {
        if day.isToday {
            ZStack {
                Circle().stroke(PlateInk.bone, lineWidth: 1.2)
                PlateDot(radius: 1.5, color: PlateInk.bone)
            }
            .frame(width: 11, height: 11)
        } else if day.fill >= 1 {
            PlateDot(radius: 4.5)
        } else {
            Circle().stroke(PlateInk.brass, lineWidth: 0.8).frame(width: 8, height: 8)
        }
    }
}

/// The streak's ember flame inside a dashed ember halo (r 9).
private struct Flame: View {
    var body: some View {
        ZStack {
            Circle()
                .stroke(ThemeExtra("ember"), style: StrokeStyle(lineWidth: 0.6, dash: [1.5, 2.5]))
                .frame(width: 18, height: 18)
            FlameShape().fill(ThemeExtra("ember")).frame(width: 20, height: 20)
        }
        .frame(width: 20, height: 20)
        .widgetAccentable()
    }
}

/// From the mockup: a lens 16pt tall, fuller toward the bottom, centered in its rect.
private struct FlameShape: Shape {
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: c.x + x, y: c.y + y) }
        var path = Path()
        path.move(to: p(0, 8))
        path.addCurve(to: p(0, -8), control1: p(-5, 3), control2: p(-4, -3))
        path.addCurve(to: p(0, 8), control1: p(4, -3), control2: p(5, 3))
        path.closeSubpath()
        return path
    }
}

/// The cover's 1pt brass outline and its brass L-shaped corner brackets.
private struct CoverPlate: ViewModifier {
    func body(content: Content) -> some View {
        content
            .overlay(RoundedRectangle(cornerRadius: Radius.xxs, style: .continuous).stroke(PlateInk.brass, lineWidth: 1))
            .overlay(CornerBrackets().stroke(PlateInk.brass, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)))
    }
}

private struct CornerBrackets: Shape {
    var arm: CGFloat = 8
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY + arm)); p.addLine(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.minX + arm, y: r.minY))
        p.move(to: CGPoint(x: r.maxX - arm, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY + arm))
        p.move(to: CGPoint(x: r.minX, y: r.maxY - arm)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX + arm, y: r.maxY))
        p.move(to: CGPoint(x: r.maxX - arm, y: r.maxY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - arm))
        return p
    }
}

/// A book's saved cover, or one drawn from its title (as the app does) when no image file was saved.
struct WidgetCover: View {
    /// The full height inside the medium plate (158 less its 17 pt top and 18 pt bottom insets), at a book's 0.62.
    static let size = CGSize(width: 76, height: 123)

    let book: WidgetBook
    let container: URL?

    private var image: UIImage? {
        guard book.cover != nil, let container else { return nil }
        return UIImage(contentsOfFile: WidgetFiles.coverURL(bookId: book.bookId, in: container).path)
    }

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().widgetAccentedRenderingMode(.accentedDesaturated).scaledToFill()
            } else {
                generated
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipShape(RoundedRectangle(cornerRadius: Radius.xxs, style: .continuous))
        .modifier(CoverPlate())
    }

    private var generated: some View {
        VStack(alignment: .leading, spacing: 4) {
            Rectangle().fill(PlateInk.brass).frame(width: 16, height: 1)
            Text(book.name)
                .font(.drawing(size: 9, weight: .semibold, design: .serif))
                .foregroundStyle(PlateInk.bone)
                .lineLimit(5)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            if let author = book.author {
                Text(author).font(.drawing(size: 7, design: .serif).italic()).foregroundStyle(PlateInk.muted).lineLimit(2)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
