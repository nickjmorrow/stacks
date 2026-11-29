// The widget's look: the "engraved plate" home-screen theme its widgets share (tokens and frame).
// The app itself uses Night (Palette.night).

import SwiftUI

enum Plate {
    static let ink = Color(hex: "#33290F")
    static let brass = Color(hex: "#C9A85C")
    static let bone = Color(hex: "#E8DCC0")
    static let muted = Color(hex: "#8D8A80")
    static let ember = Color(hex: "#CF6F45")
}

/// The shared frame: a brass hairline rounded rectangle inset 7pt, with a dot on each side 23pt from top and bottom.
struct PlateFrame: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Plate.brass, lineWidth: 0.6)
                    .frame(width: w - 14, height: h - 14)
                    .position(x: w / 2, y: h / 2)
                    .opacity(0.55)
                let dots = [CGPoint(x: 7, y: 23), CGPoint(x: w - 7, y: 23), CGPoint(x: 7, y: h - 23), CGPoint(x: w - 7, y: h - 23)]
                ForEach(dots.indices, id: \.self) { i in
                    PlateDot(radius: 1.3).position(dots[i])
                }
            }
        }
    }
}

struct PlateDot: View {
    var radius: CGFloat
    var color: Color = Plate.brass
    var body: some View {
        Circle().fill(color).frame(width: radius * 2, height: radius * 2)
    }
}

/// A vertical section divider: a brass hairline with a dot at each end.
struct PlateDivider: View {
    var height: CGFloat
    var body: some View {
        ZStack {
            Rectangle().fill(Plate.brass.opacity(0.6)).frame(width: 0.6, height: height)
            VStack { PlateDot(radius: 1.3); Spacer(minLength: 0); PlateDot(radius: 1.3) }
                .frame(height: height + 2.6)
        }
        .frame(width: 2.6, height: height + 2.6)
    }
}
