// The library as a dense table: one line per book, so many fit on screen. Sorting is the Sort menu in the filter bar.

import SharedUI
import StacksKit
import SwiftUI

struct BookTable: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        @Bindable var model = model
        Table(model.shown, selection: $model.selected) {
            TableColumn("Title") { book in
                if sizeClass == .compact {
                    VStack(alignment: .leading, spacing: Space.xxs / 2) {
                        Text(book.name).textRole(.body).foregroundStyle(ThemeColor.text).lineLimit(1)
                        Text(byline(book)).textRole(.caption).foregroundStyle(ThemeColor.dim).lineLimit(1)
                    }
                } else {
                    Text(book.name).font(.system(.body, design: .serif)).foregroundStyle(ThemeColor.text).lineLimit(1)
                }
            }
            TableColumn("Author") { book in Text(book.author ?? "").foregroundStyle(ThemeColor.dim).lineLimit(1) }
                .width(min: 120, ideal: 180)
            TableColumn("Year") { book in Text(book.year.map(String.init) ?? "").textRole(.figure).foregroundStyle(ThemeColor.dim) }
                .width(48)
            TableColumn("Status") { book in book.status.chip }
                .width(80)
            TableColumn("Rating") { book in
                if let r = book.rating { Stars(rating: r, style: .caption2) }
            }
            .width(72)
            TableColumn("Tags") { book in
                Text(DisplayFormat.summary(book.tags)).textRole(.caption).foregroundStyle(ThemeColor.dim).lineLimit(1)
            }
            .width(min: 100, ideal: 220)
        }
        .listSurface()
    }
}
