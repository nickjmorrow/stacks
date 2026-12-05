import SharedUI
import SwiftUI
import WidgetKit

@main
struct StacksWidgetBundle: WidgetBundle {
    /// A widget's containerBackground is drawn apart from its view: this makes it Stacks there too.
    init() { SharedTheme.appDefault = .stacks }

    var body: some Widget {
        ReadingWidget()
    }
}
