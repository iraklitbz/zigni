import SwiftUI

struct EmptyLibraryView: View {
    let openSettings: () -> Void
    let create: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawing: CGFloat = 0
    @State private var guide: CGFloat = 0
    @State private var glow: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { area in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 0) {
                        BookEngraving(title: "", rose: EngravingLoader.quill, progress: reduceMotion ? 1 : drawing)
                            .frame(height: min(250, max(110, area.size.height * 0.48)))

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
                WelcomeArrow()
                    .trim(from: 0, to: reduceMotion ? 1 : guide)
                    .stroke(ReadingTheme.bronze, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                    .frame(width: 170, height: 110)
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
        .buttonStyle(.plain)
        .task(id: reduceMotion) {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 3.2)) { drawing = 1 }
            withAnimation(.easeOut(duration: 1.3).delay(1.7)) { guide = 1 }
            withAnimation(.linear(duration: 2.4).delay(3).repeatForever(autoreverses: false)) { glow = 1 }
        }
    }
}

private struct WelcomeArrow: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 5, y: 9))
        path.addCurve(to: CGPoint(x: 92, y: 32),
                      control1: CGPoint(x: 24, y: 48), control2: CGPoint(x: 78, y: 59))
        path.addCurve(to: CGPoint(x: 70, y: 38),
                      control1: CGPoint(x: 106, y: 3), control2: CGPoint(x: 49, y: 11))
        path.addCurve(to: CGPoint(x: 158, y: 106),
                      control1: CGPoint(x: 92, y: 65), control2: CGPoint(x: 158, y: 39))
        path.addQuadCurve(to: CGPoint(x: 142, y: 88), control: CGPoint(x: 151, y: 95))
        path.move(to: CGPoint(x: 158, y: 106))
        path.addQuadCurve(to: CGPoint(x: 168, y: 84), control: CGPoint(x: 161, y: 94))
        return path
    }
}
