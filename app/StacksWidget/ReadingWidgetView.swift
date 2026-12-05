import SharedUI
import StacksKit
import SwiftUI
import UIKit
import WidgetKit

/// The medium Reading widget in the engraved-plate theme: the latest book's cover, a divider, the streak with its
/// ember flame, today's minutes, and the week as seven nodes on a brass line. Geometry follows the 338x158pt mockup;
/// on a taller or wider widget the content stays centered vertically and the week line stretches to the right.
struct ReadingWidgetView: View {
    let entry: ReadingEntry

    private var summary: WidgetSummary { entry.summary ?? .empty }
    private let calendar = Calendar.current

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let oy = (h - 158) / 2
            ZStack(alignment: .topLeading) {
                PlateFrame()
                cover.position(x: 24 + 34, y: oy + 79)
                PlateDivider(height: 114).position(x: 106, y: oy + 79)
                habit(width: w, oy: oy)
                week(width: w, oy: oy)
            }
            .frame(width: w, height: h)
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
                .foregroundStyle(ThemeExtra("plateMuted"))
                .multilineTextAlignment(.center)
                .padding(8)
                .frame(width: WidgetCover.size.width, height: WidgetCover.size.height)
                .modifier(CoverPlate())
        }
    }

    // MARK: - habit

    private func habit(width w: CGFloat, oy: CGFloat) -> some View {
        let streak = ReadingHabit.streak(summary.days, goalMinutes: summary.goalMinutes, now: entry.date, calendar: calendar)
        let minutes = ReadingHabit.minutesToday(summary.days, now: entry.date, calendar: calendar)
        let streakText = streak == 1 ? "1 day" : "\(streak) days"
        return ZStack(alignment: .topLeading) {
            Flame().position(x: 130, y: oy + 38)
            Text(streakText)
                .font(.drawing(size: 26, weight: .semibold, design: .serif))
                .monospacedDigit()
                .foregroundStyle(ThemeExtra("bone"))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: max(w - 30 - 146, 0), alignment: .leading)
                .onBaseline(x: 146, y: oy + 46)
            Text("\(minutes) of \(summary.goalMinutes) min today")
                .font(.drawing(size: 12, design: .serif).italic())
                .foregroundStyle(ThemeExtra("plateMuted"))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(width: max(w - 30 - 124, 0), alignment: .leading)
                .onBaseline(x: 124, y: oy + 66)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(streakText) streak, \(minutes) of \(summary.goalMinutes) minutes today")
    }

    private func week(width w: CGFloat, oy: CGFloat) -> some View {
        let days = ReadingHabit.week(summary.days, goalMinutes: summary.goalMinutes, now: entry.date, calendar: calendar)
        let start: CGFloat = 132, end = w - 30
        let step = (end - start) / CGFloat(max(days.count - 1, 1))
        return ZStack(alignment: .topLeading) {
            Rectangle().fill(ThemeExtra("brass"))
                .frame(width: end - start, height: 0.8)
                .position(x: (start + end) / 2, y: oy + 104)
            ForEach(Array(days.enumerated()), id: \.offset) { i, day in
                let x = start + CGFloat(i) * step
                WeekNode(day: day).position(x: x, y: oy + 104)
                Text(day.letter)
                    .font(.drawing(size: 8.5))
                    .foregroundStyle(day.isToday ? ThemeExtra("bone") : ThemeExtra("plateMuted"))
                    .fixedSize()
                    .onBaseline(x: x, y: oy + 124, centered: true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Goal met this week: \(days.filter { $0.fill >= 1 }.count) of \(days.count) days")
    }
}

/// A day on the week line: read (goal met) is a filled brass dot, not read or still ahead is a hollow one,
/// today is a bone ring with a bone center.
private struct WeekNode: View {
    let day: HabitDay

    var body: some View {
        if day.isToday {
            ZStack {
                Circle().fill(ThemeExtra("plateInk"))
                Circle().stroke(ThemeExtra("bone"), lineWidth: 1.2)
                PlateDot(radius: 1.5, color: ThemeExtra("bone"))
            }
            .frame(width: 11, height: 11)
        } else if day.fill >= 1 {
            PlateDot(radius: 4.5)
        } else {
            ZStack {
                Circle().fill(ThemeExtra("plateInk"))
                Circle().stroke(ThemeExtra("brass"), lineWidth: 0.8)
            }
            .frame(width: 8, height: 8)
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
            .overlay(RoundedRectangle(cornerRadius: Radius.xxs, style: .continuous).stroke(ThemeExtra("brass"), lineWidth: 1))
            .overlay(CornerBrackets().stroke(ThemeExtra("brass"), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)))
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

private extension View {
    /// Places the view so its last text baseline sits at y, with its leading edge (or its center) at x.
    /// The view is offered no space, so give it a fixed frame or `.fixedSize()` first.
    func onBaseline(x: CGFloat, y: CGFloat, centered: Bool = false) -> some View {
        Color.clear
            .frame(width: 0, height: 0)
            .overlay(alignment: Alignment(horizontal: centered ? .center : .leading, vertical: .lastTextBaseline)) { self }
            .position(x: x, y: y)
    }
}

/// A book's saved cover, or one drawn from its title (as the app does) when no image file was saved.
struct WidgetCover: View {
    static let size = CGSize(width: 68, height: 110)

    let book: WidgetBook
    let container: URL?

    private var image: UIImage? {
        guard book.cover != nil, let container else { return nil }
        return UIImage(contentsOfFile: WidgetFiles.coverURL(bookId: book.bookId, in: container).path)
    }

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().aspectRatio(contentMode: .fill)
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
            Rectangle().fill(ThemeExtra("brass")).frame(width: 16, height: 1)
            Text(book.name)
                .font(.drawing(size: 9, weight: .semibold, design: .serif))
                .foregroundStyle(ThemeExtra("bone"))
                .lineLimit(5)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            if let author = book.author {
                Text(author).font(.drawing(size: 7, design: .serif).italic()).foregroundStyle(ThemeExtra("plateMuted")).lineLimit(2)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(ThemeExtra("plateInk"))
    }
}
