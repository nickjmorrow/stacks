// A labelled way back: a chevron and where it goes ("Stacks", "Back to book") in a field-colored capsule with a
// hairline. The book page and the reader both use it, so "back" always names its destination.

import SharedUI
import SwiftUI

struct BackPill: View {
    let title: String
    /// The reader's pill: smaller, semibold and in the accent. The book page's is the text color.
    var compact = false
    /// Without it only the chevron shows (when the bar has no room for the words).
    var showsLabel = true
    var hint: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.xs) {
                Image(systemName: "chevron.backward").textRole(compact ? .footnote : .secondary, weight: .semibold)
                if showsLabel {
                    Text(title).textRole(compact ? .footnote : .secondary, weight: compact ? .semibold : .regular)
                        .lineLimit(1).fixedSize()
                }
            }
            .padding(.leading, showsLabel ? Space.s : 0)
            .padding(.trailing, showsLabel ? Space.m : 0)
            .frame(minWidth: Target.minimum - Space.s, minHeight: Target.minimum - (compact ? Space.m : Space.s))
            .background(ThemeColor.field, in: Capsule(style: .circular))
            .overlay { Capsule(style: .circular).strokeBorder(ThemeColor.line, lineWidth: 1) }
            .frame(minWidth: Target.minimum, minHeight: Target.minimum)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .foregroundStyle(compact ? ThemeColor.accent : ThemeColor.text)
        .accessibilityLabel(title)
        .accessibilityHint(hint ?? "")
    }
}
