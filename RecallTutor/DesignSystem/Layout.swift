import SwiftUI

extension View {
    /// Keeps lines short enough to read on an iPad.
    func readableWidth(_ width: CGFloat = 700) -> some View {
        frame(maxWidth: width).frame(maxWidth: .infinity)
    }

    /// For bars, which have to stay on one line. They still grow, though not as far as
    /// the text they belong to.
    func barTextSize() -> some View {
        dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}
