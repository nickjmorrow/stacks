// The library's colors under their old names, read from SharedUI's Stacks theme. New code uses ThemeColor.

import SharedUI
import SwiftUI

extension Color {
    /// "#rrggbb"
    init(hex: String) {
        let v = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
        self.init(red: Double((v >> 16) & 0xff) / 255, green: Double((v >> 8) & 0xff) / 255, blue: Double(v & 0xff) / 255)
    }
}

enum Ink {
    private static let shared = SharedTheme.stacks

    static let bg = shared.color(.background)
    static let surface = shared.color(.card)
    static let raised = shared.color(.raised)
    static let line = shared.color(.line)
    static let text = shared.color(.text)
    static let dim = shared.color(.dim)
    static let faint = shared.color(.faint)
    static let sun = shared.color(.accent)
    static let danger = shared.color(.danger)
}
