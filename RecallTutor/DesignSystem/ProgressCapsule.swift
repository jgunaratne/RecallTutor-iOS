import SwiftUI

/// A bar that's filled up to `progress`, from 0 to 1.
struct ProgressCapsule: View {
    let progress: Double
    let fill: Color
    let track: Color

    var body: some View {
        GeometryReader { geometry in
            Capsule().fill(track)
            Capsule()
                .fill(fill)
                .frame(width: geometry.size.width * min(max(progress, 0), 1))
        }
    }
}
