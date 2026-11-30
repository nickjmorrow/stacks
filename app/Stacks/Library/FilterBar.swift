// Status, one menu per tag group, and sort.

import StacksKit
import SwiftUI

struct FilterBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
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
                    .font(.subheadline)
                    .foregroundStyle(Ink.sun)
                    .padding(.leading, 6)
                }
                Spacer(minLength: 16)
                Menu {
                    Picker("Sort", selection: $model.filter.sort) {
                        ForEach(LibraryFilter.Sort.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                } label: {
                    Label(model.filter.sort.label, systemImage: "arrow.up.arrow.down")
                        .font(.subheadline)
                        .foregroundStyle(Ink.dim)
                }
                .menuIndicator(.hidden)
                .menuStyle(.button)
                .buttonStyle(.plain)
                .fixedSize()
            }
            .padding(.horizontal, 28)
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
        HStack(spacing: 5) {
            Text(text).lineLimit(1)
            Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
        }
        .font(.subheadline)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .foregroundStyle(picked.isEmpty ? Ink.text : Ink.bg)
        .background(picked.isEmpty ? Ink.surface : Ink.sun, in: Capsule())
        .overlay(Capsule().stroke(picked.isEmpty ? Ink.line : .clear, lineWidth: 1))
        .contentShape(Capsule())
    }
}
