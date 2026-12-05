// What the reading screen needs from whatever shows the book: Readium's navigator (pages, PDFs,
// fixed-layout books) or Stacks' own continuous scroll for reflowable EPUBs.

import ReadiumShared
import StacksKit
import UIKit

@MainActor
protocol BookReader: UIViewController {
    var onLocation: ((ReadiumShared.Locator) -> Void)? { get set }
    var onTap: (() -> Void)? { get set }
    var onAnnotate: ((ReadiumShared.Locator, String, AnnotationKind, String?) -> Void)? { get set }
    var onAnnotationTapped: ((String) -> Void)? { get set }
    /// Called when the page is panned off center (a zoomed PDF, a zoomed scroll page) or back on.
    var onOffCenter: ((Bool) -> Void)? { get set }
    func apply(settings: ReaderSettings, dark: Bool)
    func show(annotations: [Annotation])
    func go(to locator: ReadiumShared.Locator) async
    func go(to link: ReadiumShared.Link) async
    /// Marks a search match on the page (nil clears it).
    func showSearchHit(_ locator: ReadiumShared.Locator?)
    /// Puts the page back in the middle, keeping the zoom.
    func recenter()
}

/// Watches scroll views (the scroll page, or each of a PDF's pages) for being panned off their horizontal middle,
/// and puts them back.
@MainActor
final class CenterWatcher {
    var onChange: ((Bool) -> Void)?
    private var watched: [(view: Weak<UIScrollView>, observations: [NSKeyValueObservation])] = []
    private var isOff = false

    func isWatching(_ s: UIScrollView) -> Bool { watched.contains { $0.view.value === s } }

    func watch(_ s: UIScrollView) {
        watched.removeAll { $0.view.value == nil }
        guard !isWatching(s) else { return }
        let update: () -> Void = { [weak self] in MainActor.assumeIsolated { self?.update() } }
        watched.append((Weak(s), [
            s.observe(\.contentOffset) { _, _ in update() },
            s.observe(\.contentSize) { _, _ in update() },
        ]))
    }

    private func update() {
        let off = watched.contains { w in
            guard let s = w.view.value, s.window != nil, let slack = Self.slack(s) else { return false }
            return abs(s.contentOffset.x - slack.middle) > 12
        }
        guard off != isOff else { return }
        isOff = off
        onChange?(off)
    }

    /// The horizontal room to pan, and the offset that centers the content; nil when it fits the width.
    private static func slack(_ s: UIScrollView) -> (room: CGFloat, middle: CGFloat)? {
        let inset = s.adjustedContentInset
        let room = s.contentSize.width + inset.left + inset.right - s.bounds.width
        guard room > 1 else { return nil }
        return (room, room / 2 - inset.left)
    }

    func recenter() {
        for w in watched {
            guard let s = w.view.value, let slack = Self.slack(s) else { continue }
            s.setContentOffset(CGPoint(x: slack.middle, y: s.contentOffset.y), animated: true)
        }
    }
}

final class Weak<T: AnyObject> {
    weak var value: T?
    init(_ value: T) { self.value = value }
}

/// Scrolling a reflowable EPUB uses Stacks' own view, because Readium shows one chapter at a time and
/// can't flow them together; everything else is Readium's.
@MainActor
func makeBookReader(publication: Publication, initialLocation: ReadiumShared.Locator?, settings: ReaderSettings, dark: Bool) throws -> any BookReader {
    if usesContinuousScroll(publication, settings) {
        return ScrollReaderController(publication: publication, initialLocation: initialLocation, settings: settings, dark: dark)
    }
    return try ReaderController(publication: publication, initialLocation: initialLocation, settings: settings, dark: dark)
}

func usesContinuousScroll(_ publication: Publication, _ settings: ReaderSettings) -> Bool {
    settings.scroll && publication.conforms(to: .epub) && publication.metadata.layout != .fixed
}
