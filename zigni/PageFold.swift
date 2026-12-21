import SwiftUI

/// La diagonal x + y = k separa el papel visible del reverso reflejado.
struct PageFold: Shape {
    var progress: CGFloat
    var back = false

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let span = rect.width + rect.height
        let k = (span - 52) * (1 - min(1, max(0, progress)))
        var path = Path()
        if back {
            path.move(to: CGPoint(x: k - rect.height, y: k - rect.width))
            path.addLine(to: CGPoint(x: k - rect.height, y: rect.height))
            path.addLine(to: CGPoint(x: rect.width, y: k - rect.width))
        } else {
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: k, y: 0))
            path.addLine(to: CGPoint(x: 0, y: k))
        }
        path.closeSubpath()
        return path
    }
}
