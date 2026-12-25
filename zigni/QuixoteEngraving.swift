import SwiftUI

/// Grabados editoriales sobre un lienzo de 360 × 236.
struct BookEngraving: View, Animatable {
    let title: String
    let rose: RoseStudy?
    var progress: CGFloat
    var seed: UInt8 = 0
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }
    @Environment(\.colorScheme) private var scheme

    static func isRose(_ title: String) -> Bool {
        title.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare("El nombre de la rosa") == .orderedSame
    }

    static func matches(_ title: String) -> Bool {
        if RoseStudy.testingAstra && ["don quijote", "don quijote de la mancha"].contains(title.lowercased()) { return false }
        return isRose(title) || title.range(of: #"\bquijote\b"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 360, size.height / 236)
            guard scale > 0.39 else { return }
            let ink = ReadingTheme.engravingColor.resolvedColor(with: UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light))
            // El fondo comparte coordenadas y máscara con los trazos del grabado.
            var backdrop = context
            backdrop.translateBy(x: (size.width - 360 * scale) / 2, y: (size.height - 236 * scale) / 2)
            backdrop.scaleBy(x: scale, y: scale)
            for i in 0...29 {
                for j in 0...22 {
                    let x = CGFloat(j * 16 + (i.isMultiple(of: 2) ? 0 : 8))
                    let y = CGFloat(i * 8)
                    let radius = hypot((x - 180) / 210, (y - 128) / 145)
                    guard radius < 1 else { continue }
                    let fade = min(1, (1 - radius) * 3) * (0.35 + radius)
                    let alpha = (i + j).isMultiple(of: 3) ? 0.045 : 0.022
                    let tint = ReadingTheme.mosaicColor(row: i, column: j, seed: seed)
                    backdrop.fill(mosaicTile(x: x, y: y), with: .color(tint.opacity(alpha * Double(fade * progress))))
                }
            }
            context.withCGContext { cg in
                cg.translateBy(x: (size.width - 360 * scale) / 2, y: (size.height - 236 * scale) / 2)
                cg.scaleBy(x: scale, y: scale)
                cg.setStrokeColor(ink.cgColor)
                cg.setFillColor(ink.cgColor)
                if rose != nil || Self.isRose(title) {
                    (rose ?? RoseStudy.bundled)?.draw(cg, progress: progress)
                } else {
                    Self.draw(cg, progress: progress)
                }
            }
        }
        .mask {
            LinearGradient(colors: [.clear, .black, .black, .black, .clear],
                           startPoint: .leading, endPoint: .trailing)
                .mask(LinearGradient(stops: [.init(color: .black, location: 0.7),
                                             .init(color: .clear, location: 1)],
                                     startPoint: .top, endPoint: .bottom))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    static func draw(_ c: CGContext, progress: CGFloat) {
        guard progress > 0 else { return }
        func phase(_ start: CGFloat, _ duration: CGFloat) -> CGFloat {
            (progress - start) / duration
        }
        c.setLineCap(.round)
        c.setLineJoin(.round)
        func line(_ x: CGFloat, _ y: CGFloat, _ u: CGFloat, _ v: CGFloat) {
            c.move(to: CGPoint(x: x, y: y))
            c.addLine(to: CGPoint(x: u, y: v))
        }

        // Sol grabado y tres vencejos.
        c.saveGState()
        c.translateBy(x: -13, y: -7)
        c.setAlpha(0.19)
        c.setLineWidth(0.7)
        c.addEllipse(in: CGRect(x: 76, y: 58, width: 58, height: 58))
        c.strokeEngraving(phase(0, 0.18))
        for y in stride(from: CGFloat(-24), through: 28, by: 2.8) {
            let w = sqrt(841 - y * y)
            line(105 - w, 87 + y, 105 + w, 87 + y)
        }
        c.strokeEngraving(phase(0.08, 0.4))
        c.restoreGState()
        c.setLineWidth(0.7)
        c.setAlpha(0.44)
        for (x, y, w): (CGFloat, CGFloat, CGFloat) in [(123, 66, 6), (136, 56, 4), (151, 60, 3)] {
            c.move(to: CGPoint(x: x - w, y: y - 2))
            c.addQuadCurve(to: CGPoint(x: x, y: y + 1), control: CGPoint(x: x - 2, y: y - 2))
            c.addQuadCurve(to: CGPoint(x: x + w, y: y - 3), control: CGPoint(x: x + 1, y: y - 2))
        }
        c.strokeEngraving(phase(0.19, 0.12))

        func mill(x: CGFloat, base: CGFloat, scale: CGFloat, alpha: CGFloat) {
            c.saveGState()
            defer { c.restoreGState() }
            c.translateBy(x: x, y: base)
            c.scaleBy(x: scale, y: scale)
            c.setAlpha(alpha)
            c.setLineWidth(1)
            line(-24, 0, -21, -71)
            line(24, 0, 21, -71)
            line(-24, -71, 0, -88)
            c.addLine(to: CGPoint(x: 24, y: -71))
            c.addQuadCurve(to: CGPoint(x: -24, y: -71), control: CGPoint(x: 0, y: -67))
            c.strokeEngraving(phase(0.16, 0.34))
            c.addRect(CGRect(x: -11, y: -58, width: 4, height: 7))
            c.addRect(CGRect(x: 9, y: -56, width: 4, height: 7))
            c.move(to: CGPoint(x: -9, y: 0))
            c.addLine(to: CGPoint(x: -9, y: -15))
            c.addQuadCurve(to: CGPoint(x: 0, y: -15), control: CGPoint(x: -4, y: -21))
            c.addLine(to: .zero)
            c.strokeEngraving(phase(0.16, 0.34))
            c.setLineWidth(0.55)
            for i in 1...8 {
                let t = CGFloat(i)
                line(22 - t, -68, 25 - t * 1.65, -2 - t.truncatingRemainder(dividingBy: 3))
                line(-20 + 2 * t, -72, 0, -87)
            }
            c.strokeEngraving(phase(0.16, 0.34))
            // Cuatro aspas de celosía, todas unidas al mismo eje.
            c.translateBy(x: 0, y: -77)
            c.rotate(by: -.pi / 5.3)
            if progress > 0.42 { c.fillEllipse(in: CGRect(x: -2.6, y: -2.6, width: 5.2, height: 5.2)) }
            for blade in 0..<4 {
                c.setLineWidth(1.45)
                line(0, 0, 70, 0)
                c.strokeEngraving(phase(0.42 + CGFloat(blade) * 0.09, 0.16))
                c.setLineWidth(0.72)
                line(18, 0, 18, -8)
                c.addLine(to: CGPoint(x: 68, y: -12))
                c.addLine(to: CGPoint(x: 68, y: 0))
                line(18, -4, 68, -6)
                for i in 1..<10 {
                    let t = CGFloat(i)
                    line(18 + 5*t, 0, 18 + 5*t, -8 - 0.4*t)
                }
                c.strokeEngraving(phase(0.42 + CGFloat(blade) * 0.09, 0.16))
                c.rotate(by: .pi / 2)
            }
        }

        mill(x: 106, base: 160, scale: 0.36, alpha: 0.32)
        mill(x: 224, base: 174, scale: 1, alpha: 0.43)
        // Surcos de distinto espaciado para separar planos.
        for i in 0..<15 {
            let t = CGFloat(i)
            c.setAlpha(i == 0 ? 0.38 : 0.22 - t * 0.01)
            c.setLineWidth(i == 0 ? 1 : 0.65)
            c.move(to: CGPoint(x: 0, y: 172 + t * 4))
            c.addCurve(to: CGPoint(x: 169 - t * 4, y: 181 + t * 1.25),
                       control1: CGPoint(x: 72, y: 155 + t * 2),
                       control2: CGPoint(x: 114, y: 154 + t * 2))
            c.move(to: CGPoint(x: 0, y: 225 + t * 3))
            c.addCurve(to: CGPoint(x: 360, y: 183 + t * 4),
                       control1: CGPoint(x: 148, y: 184 + t * 4),
                       control2: CGPoint(x: 190, y: 158 + t * 2))
            c.strokeEngraving(phase(0.68 + t * 0.012, 0.15))
        }
    }
}
