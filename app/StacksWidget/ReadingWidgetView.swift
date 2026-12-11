import SharedUI
import StacksKit
import SwiftUI
import UIKit
import WidgetKit

/// The medium Reading widget on SharedUI's plate (`WidgetFrame`, the mark in a column): the latest book's cover, a
/// divider, then the streak with its ember flame and today's minutes over the week as seven nodes on a brass line.
struct ReadingWidgetView: View {
    let entry: ReadingEntry
    let element: PlateElement

    private var summary: WidgetSummary { entry.summary ?? .empty }
    private let calendar = Calendar.current

    var body: some View {
        WidgetFrame(element: element, icon: Image("Plate"), size: .medium) {
            // The cover fills the plate's height beside the mark; the streak sits at its top, the week at its foot.
            HStack(alignment: .top, spacing: 12) {
                cover
                PlateDivider(height: WidgetCover.size.height - 6)
                VStack(alignment: .leading, spacing: 0) {
                    habit
                    Spacer(minLength: 4)
                    week
                }
                .frame(maxHeight: WidgetCover.size.height)
            }
        }
        .widgetURL(URL(string: "stacks://library"))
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

    private var habit: some View {
        let streak = ReadingHabit.streak(summary.days, goalMinutes: summary.goalMinutes, now: entry.date, calendar: calendar)
        let minutes = ReadingHabit.minutesToday(summary.days, now: entry.date, calendar: calendar)
        let streakText = streak == 1 ? "1 day" : "\(streak) days"
        return VStack(alignment: .leading, spacing: 3) {
            WidgetEyebrow("Streak")
            HStack(spacing: 6) {
                Flame()
                Text(streakText)
                    .font(.drawing(size: 22, weight: .semibold, design: .serif))
                    .monospacedDigit()
                    .foregroundStyle(PlateInk.bone)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Text("\(minutes) of \(summary.goalMinutes) min today")
                .font(.drawing(size: 12, design: .serif).italic())
                .foregroundStyle(PlateInk.muted)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(streakText) streak, \(minutes) of \(summary.goalMinutes) minutes today")
    }

    private var week: some View {
        let days = ReadingHabit.week(summary.days, goalMinutes: summary.goalMinutes, now: entry.date, calendar: calendar)
        return VStack(alignment: .leading, spacing: 5) {
            WidgetEyebrow("This week")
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
    /// The full height inside the medium plate (158 less its 12 pt top and 18 pt bottom insets), at a book's 0.62.
    static let size = CGSize(width: 78, height: 126)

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
