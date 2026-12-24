import SwiftUI

extension View {
    /// A band of light that keeps moving across, to show that something is on its way.
    func shimmer(_ color: Color, delay: TimeInterval = 0) -> some View {
        overlay(ShimmerBand(color: color, delay: delay))
    }
}

private struct ShimmerBand: View {
    let color: Color
    let delay: TimeInterval
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    /// From just off the leading edge to just off the trailing one.
    @State private var position: CGFloat = -1

    var body: some View {
        GeometryReader { geometry in
            LinearGradient(colors: [.clear, color, .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: geometry.size.width * 0.6)
                .offset(x: position * geometry.size.width)
        }
        .onAppear {
            guard !reducesMotion else { return }
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: false).delay(delay)) {
                position = 1.2
            }
        }
    }
}
