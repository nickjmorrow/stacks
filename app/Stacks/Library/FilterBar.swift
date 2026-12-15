// Status, one menu per tag group, and sort: SharedUI's FilterBar, MenuChip and SortMenu.

import SharedUI
import StacksKit
import SwiftUI

struct LibraryFilterBar: View {
    @Environment(AppModel.self) private var model
    /// What the bar says under the chips ("12 books"); nil where the shelves carry their own counts.
    var count: String?

    var body: some View {
        @Bindable var model = model
        FilterBar(count: count, clear: model.filter.isActive ? { model.filter.clear() } : nil) {
            MenuChip("Status", selection: $model.filter.statuses, options: BookStatus.allCases) { $0.bandTitle }
            // Shown once the library has a book on paper.
            if model.books.contains(where: { $0.onPaper || $0.paperOnly }) {
                MenuChip("Paper", selection: $model.filter.copy, options: LibraryFilter.Copy.allCases) { $0.label }
            }
            ForEach(model.groups, id: \.name) { group in
                MenuChip(group.name, selection: Binding(
                    get: { model.filter.tagsByGroup[group.name] ?? [] },
                    set: { model.filter.tagsByGroup[group.name] = $0 }
                ), options: group.tags) { $0 }
            }
        } trailing: {
            SortMenu(selection: $model.filter.sort, options: LibraryFilter.Sort.allCases, ascending: $model.filter.ascending,
                     resting: .recentlyRead) { $0.label }
        }
    }
}
