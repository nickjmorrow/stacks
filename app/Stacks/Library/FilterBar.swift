// Status, one menu per tag group, and sort.

import SharedUI
import StacksKit
import SwiftUI

struct FilterBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Space.s) {
                Menu {
                    ForEach(BookStatus.allCases, id: \.self) { s in
                        Toggle(s.bandTitle, isOn: Binding(
                            get: { model.filter.statuses.contains(s) },
                            set: { on in if on { model.filter.statuses.insert(s) } else { model.filter.statuses.remove(s) } }))
                    }
                } label: {
                    Pill(title: "Status", picked: model.filter.statuses.map(\.bandTitle).sorted())
                }
                .menuIndicator(.hidden)
                .menuStyle(.button)
                .buttonStyle(.plain)
                ForEach(model.groups, id: \.name) { group in
                    Menu {
                        ForEach(group.tags, id: \.self) { tag in
                            Toggle(tag, isOn: Binding(
                                get: { model.filter.tagsByGroup[group.name]?.contains(tag) ?? false },
                                set: { on in
                                    var picked = model.filter.tagsByGroup[group.name] ?? []
                                    if on { picked.insert(tag) } else { picked.remove(tag) }
                                    model.filter.tagsByGroup[group.name] = picked
                                }))
                        }
                    } label: {
                        Pill(title: group.name, picked: (model.filter.tagsByGroup[group.name] ?? []).sorted())
                    }
                    .menuIndicator(.hidden)
                    .menuStyle(.button)
                    .buttonStyle(.plain)
                }
                if model.filter.isActive {
                    Button("Clear") {
                        model.filter.statuses = []
                        model.filter.tagsByGroup = [:]
                        model.filter.search = ""
                    }
                    .buttonStyle(.plain)
                    .textRole(.secondary)
                    .foregroundStyle(ThemeColor.accent)
                    .padding(.leading, Space.s)
                }
                Spacer(minLength: Space.l)
                Menu {
                    Picker("Sort", selection: $model.filter.sort) {
                        ForEach(LibraryFilter.Sort.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                } label: {
                    Label(model.filter.sort.label, systemImage: "arrow.up.arrow.down")
                        .textRole(.secondary)
                        .foregroundStyle(ThemeColor.dim)
                }
                .menuIndicator(.hidden)
                .menuStyle(.button)
                .buttonStyle(.plain)
                .fixedSize()
            }
            .padding(.horizontal, Space.xl)
        }
    }
}

/// A filter menu's button: the group name, or what's picked in it, filled amber while it filters.
struct Pill: View {
    let title: String
    var picked: [String] = []

    private var text: String {
        switch picked.count {
        case 0: title
        case 1: picked[0]
        default: "\(picked[0]) +\(picked.count - 1)"
        }
    }

    var body: some View {
        Group {
            if picked.isEmpty {
                Chip(text, trailingSystemImage: "chevron.down", size: .large).outlined()
            } else {
                Chip(text, trailingSystemImage: "chevron.down", tone: .accent, filled: true, size: .large)
            }
        }
        .contentShape(Capsule())
    }
}
