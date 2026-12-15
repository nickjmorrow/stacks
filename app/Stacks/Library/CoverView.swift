// A book's cover: the server's image, or one drawn from the title on a bookcloth color.

import SharedUI
import StacksKit
import SwiftUI

struct CoverView: View {
    let book: LibraryBook
    let url: URL?
    var width: CGFloat = 60
    /// Fill the offered width at 2:3 instead of a fixed width (the cover wall's grid cells).
    var fill = false

    var body: some View {
        if fill {
            Color.clear
                .aspectRatio(2.0 / 3.0, contentMode: .fit)
                .overlay { GeometryReader { g in art(width: g.size.width).overlay(alignment: .leading) { spine(width: g.size.width) } } }
                .clipShape(RoundedRectangle(cornerRadius: Radius.xs, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Radius.xs, style: .continuous).stroke(.white.opacity(0.06), lineWidth: 0.5))
                .overlay(alignment: .bottomTrailing) { GeometryReader { g in paperMark(width: g.size.width) } }
                .accessibilityHidden(true)
        } else {
            art(width: width)
                .frame(width: width, height: width * 1.5)
                .overlay(alignment: .leading) { spine(width: width) }
                .clipShape(RoundedRectangle(cornerRadius: Radius.xs, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Radius.xs, style: .continuous).stroke(.white.opacity(0.06), lineWidth: 0.5))
                .overlay { paperMark(width: width) }
                .accessibilityHidden(true)
        }
    }

    /// A book only on paper: a small closed-book mark in the cover's corner (nothing to read in the app).
    @ViewBuilder private func paperMark(width: CGFloat) -> some View {
        if book.paperOnly {
            let side = min(max(width * 0.2, 14), 24)
            Image(systemName: "book.closed.fill")
                .font(.drawing(size: side * 0.5, weight: .semibold)) // scales with the cover, like its art
                .foregroundStyle(ThemeColor.dim)
                .frame(width: side, height: side)
                .background(ThemeColor.card, in: Circle())
                .overlay(Circle().stroke(ThemeOverlay.lift, lineWidth: 0.5))
                .padding(max(Space.xxs, width * 0.04))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        }
    }

    /// The fold beside the spine: a thin shaded line a little in from the leading edge, as on a cloth binding.
    private func spine(width: CGFloat) -> some View {
        Rectangle().fill(ThemeOverlay.lift).frame(width: 1).padding(.leading, max(Space.xs, width * 0.06))
    }

    @ViewBuilder private func art(width: CGFloat) -> some View {
        if let url {
            RemoteCover(url: url) { GeneratedCover(book: book, width: width) }
            .frame(width: width, height: width * 1.5)
            .clipped()
        } else {
            GeneratedCover(book: book, width: width)
                .frame(width: width, height: width * 1.5)
        }
    }
}

/// A cover from the server, fetched with this device's key (AsyncImage can't send one) and kept in memory.
private struct RemoteCover<Placeholder: View>: View {
    @Environment(AppModel.self) private var model
    let url: URL
    @ViewBuilder let placeholder: () -> Placeholder
    @State private var image: UIImage?

    private static var cache: NSCache<NSURL, UIImage> {
        CoverCache.shared
    }

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                placeholder()
            }
        }
        .task(id: url) {
            if let hit = Self.cache.object(forKey: url as NSURL) {
                image = hit
                return
            }
            image = nil
            guard let (data, res) = try? await URLSession.shared.data(for: model.api.authorized(url)),
                  (res as? HTTPURLResponse)?.statusCode == 200, let loaded = UIImage(data: data) else { return }
            Self.cache.setObject(loaded, forKey: url as NSURL)
            image = loaded
        }
    }
}

private enum CoverCache {
    nonisolated(unsafe) static let shared: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>()
        cache.countLimit = 400
        return cache
    }()
}

/// Title and author in Literata on a warm cloth color picked from the title, with an amber rule, so books without
/// a cover still read as books on the wall.
struct GeneratedCover: View {
    let book: LibraryBook
    let width: CGFloat

    private var cloth: Color {
        // A stable hash (String.hashValue changes every launch).
        let h = book.name.unicodeScalars.reduce(UInt32(5381)) { ($0 << 5) &+ $0 &+ $1.value }
        let cloths = SharedTheme.stacksCloths
        return SharedTheme.stacks.color(extra: cloths[Int(h % UInt32(cloths.count))])
    }

    var body: some View {
        VStack(alignment: .leading, spacing: width * 0.06) {
            Rectangle().fill(ThemeColor.accent.opacity(0.8)).frame(width: width * 0.28, height: max(1, width * 0.018))
            Text(book.name)
                .font(.custom("Literata", fixedSize: max(8, width * 0.12)).weight(.semibold))
                .foregroundStyle(ThemeExtra("stampInk"))
                .lineLimit(5)
                .minimumScaleFactor(0.6)
            Spacer(minLength: 0)
            if let author = book.author {
                Text(author)
                    .font(.custom("Literata", fixedSize: max(7, width * 0.08)))
                    .foregroundStyle(ThemeExtra("stampInk").opacity(0.7))
                    .lineLimit(2)
            }
        }
        .padding(width * 0.11)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(cloth)
    }
}
