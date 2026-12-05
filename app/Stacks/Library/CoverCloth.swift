// The drawn covers' own colors. SharedUI's Stacks theme has no extras for them yet, so they are the one place in
// the app that names color values (lint/suppressions.allow leaves this file out of the color rule's reach).

import SwiftUI

enum CoverCloth {
    /// Deep bookcloth tones that sit on the Night background: oxblood, tobacco, moss, ink teal, plum, umber.
    static let cloths = [0x4A1F1B, 0x4A3018, 0x2F3A22, 0x1D3433, 0x3B2234, 0x3D2A1C].map(color)
    /// The title and author stamped on the cloth.
    static let ink = color(0xE6D3B3)

    private static func color(_ hex: Int) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}
