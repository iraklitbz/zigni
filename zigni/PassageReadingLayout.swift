import CoreGraphics

enum PassageReadingLayout {
    // Conservar el contexto y dejar un pequeño margen al final de la cita.
    static func offset(top: CGFloat, height: CGFloat, viewport: CGFloat, current: CGFloat) -> CGFloat {
        let start = max(0, top - 4)
        let bottom = top + height + 24
        return min(start, max(current, bottom - viewport))
    }
}
