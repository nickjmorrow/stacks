// The reading screen's controls: the scrubber that moves through the book, the "Back to page N" offer after a
// jump, and the chapter line shown while the controls are hidden.

import ReadiumShared
import SharedUI
import StacksKit
import SwiftUI

/// The book's progress as a bar you can drag (or click) to move through the book. While dragging, a bubble says
/// which page and chapter you'll land on; letting go jumps there.
struct BookScrubber: View {
    /// Where the reader is, 0...1.
    let progression: Double
    let map: BookMap?
    /// While dragging: where the finger is, 0...1.
    @Binding var dragging: Double?
    let onCommit: (Double) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shown: Double { dragging ?? progression }

    var body: some View {
        GeometryReader { geo in
            let width = max(geo.size.width, 1)
            ZStack(alignment: .leading) {
                Capsule().fill(ThemeColor.line).frame(height: Space.xs)
                Capsule().fill(ThemeColor.accent).frame(width: width * shown, height: Space.xs)
                Circle()
                    .fill(ThemeColor.accent)
                    .frame(width: dragging == nil ? Space.m : Space.l + Space.xs, height: dragging == nil ? Space.m : Space.l + Space.xs)
                    .offset(x: width * shown - (dragging == nil ? Space.m : Space.l + Space.xs) / 2)
                    .animate(Motion.press, value: dragging == nil)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in dragging = min(1, max(0, g.location.x / width)) }
                    .onEnded { g in
                        let f = min(1, max(0, g.location.x / width))
                        dragging = nil
                        onCommit(f)
                    }
            )
            .overlay(alignment: .topLeading) {
                if let d = dragging { bubble(d).offset(x: bubbleX(d, width: width), y: -(Target.minimum * 2 + Space.s)) }
            }
        }
        .frame(height: Target.minimum)
        .accessibilityElement()
        .accessibilityLabel("Position in book")
        .accessibilityValue(pageText(map?.page(at: progression)) ?? "\(Int((progression * 100).rounded())) percent")
        .accessibilityAdjustableAction { direction in
            guard let map, map.pageCount > 0 else { return }
            let step = 1 / Double(map.pageCount) * 10
            onCommit(min(1, max(0, progression + (direction == .increment ? step : -step))))
        }
    }

    private func pageText(_ page: Int?) -> String? {
        guard let page, let map else { return nil }
        return "Page \(page) of \(map.pageCount)"
    }

    private static let bubbleWidth: CGFloat = 220

    private func bubbleX(_ f: Double, width: CGFloat) -> CGFloat {
        min(max(0, width * f - Self.bubbleWidth / 2), max(0, width - Self.bubbleWidth))
    }

    private func bubble(_ f: Double) -> some View {
        let page = map?.page(at: f)
        let chapter = page.flatMap { map?.chapterIndex(at: $0) }.map { map!.chapters[$0].title }
        return VStack(spacing: Space.xxs) {
            if let chapter, !chapter.isEmpty { Text(chapter).textRole(.callout, weight: .semibold).lineLimit(1) }
            Text(pageText(page) ?? "\(Int((f * 100).rounded()))%").textRole(.figureSmall).foregroundStyle(ThemeColor.dim)
        }
        .foregroundStyle(ThemeColor.text)
        .padding(.horizontal, Space.m)
        .padding(.vertical, Space.s)
        .frame(width: Self.bubbleWidth)
        .background(ThemeColor.raised, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
        .shadow(color: ThemeOverlay.shadowColor, radius: Space.s, y: Space.xxs)
        .allowsHitTesting(false)
    }
}

/// "Back to page 40" after a jump, and "Return to page 212" once taken.
struct JumpOffer: View {
    let offer: JumpHistory<ReadiumShared.Locator>.Offer
    let onTake: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onTake) {
                Label(JumpHistory.label(offer), systemImage: offer.isBack ? "arrow.uturn.backward" : "arrow.uturn.forward")
                    .textRole(.callout, weight: .semibold)
                    .padding(.leading, Space.l)
                    .padding(.trailing, Space.s)
                    .frame(minHeight: Target.minimum)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Rectangle().fill(ThemeColor.line).frame(width: 1, height: Space.l + Space.xs)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .textRole(.caption, weight: .semibold)
                    .frame(width: Target.minimum, height: Target.minimum)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
        .foregroundStyle(ThemeColor.text)
        .background(ThemeColor.raised, in: Capsule())
        .shadow(color: ThemeOverlay.shadowColor, radius: Space.s, y: Space.xxs)
    }
}

/// The chapter and how much of it is left, for the bar and for the quiet line under the page.
struct ChapterLine: View {
    let map: BookMap?
    let page: Int?

    var body: some View {
        if let line = Self.text(map: map, page: page) {
            Text(line).lineLimit(1)
        }
    }

    static func text(map: BookMap?, page: Int?) -> String? {
        guard let map, let page, let i = map.chapterIndex(at: page) else { return nil }
        let left = map.pagesLeftInChapter(at: page).map(BookMap.pagesLeftLabel)
        let title = map.chapters[i].title
        return [title.isEmpty ? nil : title, left].compactMap { $0 }.joined(separator: " · ")
    }
}
