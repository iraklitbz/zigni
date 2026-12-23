import SwiftUI

struct EmptyLibraryView: View {
    let openSettings: () -> Void
    let create: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawing: CGFloat = 0
    @State private var flight: CGFloat = 0
    @State private var glow: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { area in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 0) {
                        BookEngraving(title: "", rose: EngravingLoader.inkwell, progress: reduceMotion ? 1 : drawing)
                            .frame(height: min(250, max(110, area.size.height * 0.48)))
                            .anchorPreference(key: WelcomeAnchors.self, value: .bounds) { [.inkwell: $0] }

                        Text("Hay frases que\nmerecen quedarse.")
                            .font(.system(.largeTitle, design: .serif))
                            .foregroundStyle(ReadingTheme.coverTitle)
                            .accessibilityAddTraits(.isHeader)
                            .padding(.horizontal, 22)
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: area.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }

            Button(action: create) {
                Color.clear
                    .frame(width: 170, height: 110)
                    .anchorPreference(key: WelcomeAnchors.self, value: .bounds) { [.arrow: $0] }
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Crear primera tarjeta")
            .frame(maxWidth: .infinity, alignment: .trailing)
            // La punta queda alineada con el centro del botón flotante.
            .padding(.trailing, 24 + ZigniIconButton.diameter / 2 - 12)
            .padding(.bottom, 8)

            Button(action: openSettings) {
                Label("Ajustes", systemImage: "gearshape")
                    .font(.system(.callout, design: .serif))
                    .foregroundStyle(ReadingTheme.ink.opacity(0.65))
                    .frame(minHeight: 44)
            }
            .frame(maxWidth: .infinity, minHeight: ZigniIconButton.diameter)
            .overlay(alignment: .trailing) {
                if !reduceMotion {
                    Circle()
                        .trim(from: 0, to: 0.32)
                        .stroke(AngularGradient(colors: [.clear, ReadingTheme.bronze, .clear],
                                                center: .center, startAngle: .zero, endAngle: .degrees(115)),
                                lineWidth: 2)
                        .frame(width: 58, height: 58)
                        .rotationEffect(.degrees(360 * Double(glow)))
                        .opacity(glow > 0 ? 1 : 0)
                        .padding(.trailing, 22)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .padding(.bottom, 14)
        }
        .background {
            Canvas { context, size in
                for row in 0...Int(size.height / 8) {
                    for column in 0...Int(size.width / 16) {
                        let x = CGFloat(column * 16 + (row.isMultiple(of: 2) ? 0 : 8))
                        let y = CGFloat(row * 8)
                        let edge = abs(2 * x / max(1, size.width) - 1)
                        let strength = (row + column).isMultiple(of: 3) ? 0.052 : 0.026
                        let color = ReadingTheme.mosaicColor(row: row, column: column, seed: 7)
                        context.fill(mosaicTile(x: x, y: y),
                                     with: .color(color.opacity(strength * (0.18 + Double(edge * edge)))))
                    }
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
        .overlayPreferenceValue(WelcomeAnchors.self) { anchors in
            GeometryReader { proxy in
                if let well = anchors[.inkwell], let arrow = anchors[.arrow] {
                    WritingQuill(well: proxy[well], arrow: proxy[arrow],
                                 drawing: reduceMotion ? 1 : drawing, flight: reduceMotion ? 1 : flight)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .buttonStyle(.plain)
        .task(id: reduceMotion) {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 2.4)) { drawing = 1 }
            withAnimation(.linear(duration: 3.4).delay(2.5)) { flight = 1 }
            withAnimation(.linear(duration: 2.4).delay(5.0).repeatForever(autoreverses: false)) { glow = 1 }
        }
    }
}

private struct WelcomeAnchors: PreferenceKey {
    enum Part { case inkwell, arrow }
    static let defaultValue: [Part: Anchor<CGRect>] = [:]
    static func reduce(value: inout [Part: Anchor<CGRect>], nextValue: () -> [Part: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct WritingQuill: View, Animatable {
    let well: CGRect
    let arrow: CGRect
    var drawing: CGFloat
    var flight: CGFloat
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(drawing, flight) }
        set { drawing = newValue.first; flight = newValue.second }
    }
    @Environment(\.colorScheme) private var scheme

    private static let stroke: Path = {
        var path = Path()
        path.move(to: CGPoint(x: 5, y: 9))
        path.addCurve(to: CGPoint(x: 92, y: 32),
                      control1: CGPoint(x: 24, y: 48), control2: CGPoint(x: 78, y: 59))
        path.addCurve(to: CGPoint(x: 70, y: 38),
                      control1: CGPoint(x: 106, y: 3), control2: CGPoint(x: 49, y: 11))
        path.addCurve(to: CGPoint(x: 158, y: 106),
                      control1: CGPoint(x: 92, y: 65), control2: CGPoint(x: 158, y: 39))
        path.addQuadCurve(to: CGPoint(x: 142, y: 88), control: CGPoint(x: 151, y: 95))
        return path
    }()

    private static let barb: Path = {
        var path = Path()
        path.move(to: CGPoint(x: 158, y: 106))
        path.addQuadCurve(to: CGPoint(x: 168, y: 84), control: CGPoint(x: 161, y: 94))
        return path
    }()

    private func phase(_ start: CGFloat, _ end: CGFloat) -> CGFloat {
        let t = min(1, max(0, (flight - start) / (end - start)))
        return t * t * (3 - 2 * t)
    }

    private func arc(from a: CGPoint, to b: CGPoint, progress t: CGFloat) -> CGPoint {
        let lift = 4 * t * (1 - t)
        return CGPoint(x: a.x + (b.x - a.x) * t + 60 * lift,
                       y: a.y + (b.y - a.y) * t - 90 * lift)
    }

    var body: some View {
        Canvas { context, _ in
            let scale = min(well.width / 360, well.height / 236)
            // El extremo de la pluma en el lienzo original está en (147, 137).
            let rest = CGPoint(x: well.midX - 33 * scale, y: well.midY + 19 * scale)
            let stroke = Self.stroke.trimmedPath(from: 0, to: phase(0.25, 0.64))
            let barb = Self.barb.trimmedPath(from: 0, to: phase(0.68, 0.74))
            var ink = context
            ink.translateBy(x: arrow.minX, y: arrow.minY)
            for path in [stroke, barb] {
                ink.stroke(path, with: .color(ReadingTheme.bronze),
                           style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
            }

            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: arrow.minX + x, y: arrow.minY + y)
            }
            let nib: CGPoint
            if flight < 0.25 {
                nib = arc(from: rest, to: point(5, 9), progress: phase(0, 0.25))
            } else if flight < 0.64 {
                let p = stroke.currentPoint ?? CGPoint(x: 5, y: 9)
                nib = point(p.x, p.y)
            } else if flight < 0.68 {
                let t = phase(0.64, 0.68)
                nib = point(142 + 16 * t, 88 + 18 * t - 5 * sin(.pi * t))
            } else if flight < 0.74 {
                let p = barb.currentPoint ?? CGPoint(x: 158, y: 106)
                nib = point(p.x, p.y)
            } else {
                nib = arc(from: point(168, 84), to: rest, progress: phase(0.74, 1))
            }

            // Girar alrededor de la punta para mantener la pluma dentro de la pantalla.
            let writing = phase(0, 0.25) - phase(0.74, 1)
            let angle = -0.5 * writing - 0.62 * (phase(0.42, 0.64) - phase(0.74, 0.94))
            let color = ReadingTheme.engravingColor.resolvedColor(with:
                UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light))
            context.withCGContext { cg in
                cg.translateBy(x: nib.x, y: nib.y)
                cg.rotate(by: angle)
                cg.scaleBy(x: scale, y: scale)
                cg.translateBy(x: -147, y: -137)
                cg.setStrokeColor(color.cgColor)
                EngravingLoader.feather.draw(cg, progress: drawing)
            }
        }
    }
}
