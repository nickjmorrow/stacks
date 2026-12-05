import SharedUI
import StacksKit
import SwiftUI

func byline(_ b: LibraryBook) -> String {
    DisplayFormat.summary([b.author ?? "", b.year.map(String.init) ?? ""])
}

extension BookStatus {
    /// The status as a chip: filled amber for the books being read.
    var chip: Chip { Chip(label, tone: self == .doing ? .accent : .neutral, filled: self == .doing) }
}

struct Stars: View {
    let rating: Int
    /// The text style the stars are set at; they grow with the reader's text size.
    var style: Font.TextStyle = .footnote

    var body: some View {
        HStack(spacing: Space.xxs / 2) {
            ForEach(1...5, id: \.self) { i in
                Image(systemName: i <= rating ? "star.fill" : "star")
                    .font(.system(style))
                    .foregroundStyle(i <= rating ? ThemeColor.accent : ThemeColor.faint)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(rating) of 5 stars")
    }
}
