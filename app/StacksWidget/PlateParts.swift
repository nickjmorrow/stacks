// The widget's engraved-plate pieces that SharedUI's WidgetFrame doesn't draw: brass dots and the section divider.
// The plate, its frame and the element's sign are SharedUI's (WidgetFrame); type is set to the plate (Font.drawing).

import SharedUI
import SwiftUI

struct PlateDot: View {
    var radius: CGFloat
    var color = PlateInk.brass
    var body: some View {
        Circle().fill(color).frame(width: radius * 2, height: radius * 2)
    }
}

/// A vertical section divider: a brass hairline with a dot at each end.
struct PlateDivider: View {
    var height: CGFloat
    var body: some View {
        ZStack {
            Rectangle().fill(PlateInk.brass.opacity(0.6)).frame(width: 0.6, height: height)
            VStack { PlateDot(radius: 1.3); Spacer(minLength: 0); PlateDot(radius: 1.3) }
                .frame(height: height + 2.6)
        }
        .frame(width: 2.6, height: height + 2.6)
    }
}
