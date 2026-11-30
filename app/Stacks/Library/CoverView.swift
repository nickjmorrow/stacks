// A book's cover: the server's image, or one drawn from the title in the Night palette.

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
                .overlay { GeometryReader { g in art(width: g.size.width) } }
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(.white.opacity(0.06), lineWidth: 0.5))
                .accessibilityHidden(true)
        } else {
            art(width: width)
                .frame(width: width, height: width * 1.5)
                .clipShape(RoundedRectangle(cornerRadius: max(3, width / 28)))
                .overlay(RoundedRectangle(cornerRadius: max(3, width / 28)).stroke(.white.opacity(0.06), lineWidth: 0.5))
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder private func art(width: CGFloat) -> some View {
        if let url {
            AsyncImage(url: url) { phase in
                if let image = phase.image {
                    image.resizable().aspectRatio(contentMode: .fill)
                } else {
                    GeneratedCover(book: book, width: width)
                }
            }
            .frame(width: width, height: width * 1.5)
            .clipped()
        } else {
            GeneratedCover(book: book, width: width)
                .frame(width: width, height: width * 1.5)
        }
    }
}

/// Title and author in Literata on a warm cloth color picked from the title, with an amber rule, so books without
/// a cover still read as books on the wall.
struct GeneratedCover: View {
    let book: LibraryBook
    let width: CGFloat

    /// Deep bookcloth tones that sit on the Night background: oxblood, tobacco, moss, ink teal, plum.
    private static let cloths = ["#4a1f1b", "#4a3018", "#2f3a22", "#1d3433", "#3b2234", "#3d2a1c"]

    private var cloth: Color {
        // A stable hash (String.hashValue changes every launch).
        let h = book.name.unicodeScalars.reduce(UInt32(5381)) { ($0 << 5) &+ $0 &+ $1.value }
        return Color(hex: Self.cloths[Int(h % UInt32(Self.cloths.count))])
    }

    var body: some View {
        VStack(alignment: .leading, spacing: width * 0.06) {
            Rectangle().fill(Ink.sun.opacity(0.8)).frame(width: width * 0.28, height: max(1, width * 0.018))
            Text(book.name)
                .font(.custom("Literata", fixedSize: max(8, width * 0.12)).weight(.semibold))
                .foregroundStyle(Color(hex: "#e6d3b3"))
                .lineLimit(5)
                .minimumScaleFactor(0.6)
            Spacer(minLength: 0)
            if let author = book.author {
                Text(author)
                    .font(.custom("Literata", fixedSize: max(7, width * 0.08)))
                    .foregroundStyle(Color(hex: "#e6d3b3").opacity(0.7))
                    .lineLimit(2)
            }
        }
        .padding(width * 0.11)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(cloth)
    }
}
