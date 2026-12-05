// The plate's colors: the home-screen icons' ink, brass, bone and ember. SharedUI's Stacks theme has no plate extras
// yet, so they are named here (lint/suppressions.allow leaves this file out of the color rule's reach).

import SwiftUI

enum Plate {
    static let ink = color(0x33290F)
    static let brass = color(0xC9A85C)
    static let bone = color(0xE8DCC0)
    static let muted = color(0x8D8A80)
    static let ember = color(0xCF6F45)

    private static func color(_ hex: Int) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}
