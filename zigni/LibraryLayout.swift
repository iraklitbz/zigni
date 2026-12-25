import CoreGraphics

struct LibraryLayout {
    let height: CGFloat

    var cardHeight: CGFloat { height * 0.84 }
    var edge: CGFloat { (height - cardHeight) / 2 }

    // El último libro y Ajustes caben juntos incluso en pantallas bajas.
    var lastTop: CGFloat { max(0, height - cardHeight - footerHeight) }
    var footerHeight: CGFloat { min(max(92, edge), height - cardHeight) }

    // Prolongar la inercia solo si falta poco para llegar al centro.
    // Nunca retroceder ni crear una parada adicional antes del pie.
    func alignedOffset(proposed: CGFloat, velocity: CGFloat, count: Int, end: CGFloat) -> CGFloat {
        guard count > 1, cardHeight > 0, velocity != 0,
              proposed > 0, proposed < end else { return proposed }
        let index = (proposed / cardHeight).rounded()
        let destination = index >= CGFloat(count - 1) ? end : index * cardHeight
        let gap = destination - proposed
        guard gap * velocity > 0, abs(gap) <= cardHeight * 0.20 else { return proposed }
        return destination
    }
}
