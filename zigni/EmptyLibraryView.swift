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
                            .frame(height: min(250, max(110, area.size.height * 0.39)))

                        Text("Hay frases que\nmerecen quedarse.")
                            .font(.system(.largeTitle, design: .serif))
                            .foregroundStyle(ReadingTheme.coverTitle)
                            .accessibilityAddTraits(.isHeader)
                            .padding(.horizontal, 22)

                        Text("Guarda las palabras que te acompañan, de los libros que lees y las personas que admiras.")
                            .font(.system(.body, design: .serif))
                            .foregroundStyle(ReadingTheme.ink.opacity(0.75))
                            .lineSpacing(5)
                            .frame(maxWidth: 310)
                            .padding(.horizontal, 32)
                            .padding(.top, 18)
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: area.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }

            Button(action: create) {
                Text("Empieza tu primera colección")
                    .font(.system(.callout, design: .serif).italic())
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                    .frame(minHeight: 44)
            }
            .foregroundStyle(ReadingTheme.bronze)

            // La punta termina sobre el centro del botón flotante, en el área segura.
            FirstQuoteGuide()
                .trim(from: 0, to: reduceMotion ? 1 : guide)
                .stroke(ReadingTheme.bronze.opacity(0.8), style: StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round))
                .frame(height: 44)
                .padding(.trailing, 24 + ZigniIconButton.diameter / 2)
                .padding(.bottom, 9)
                .accessibilityHidden(true)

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
        .buttonStyle(.plain)
        .task(id: reduceMotion) {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 3.2)) { drawing = 1 }
            withAnimation(.easeOut(duration: 0.9).delay(2.2)) { guide = 1 }
            withAnimation(.linear(duration: 2.4).delay(3).repeatForever(autoreverses: false)) { glow = 1 }
        }
    }
}

private struct FirstQuoteGuide: Shape {
    func path(in rect: CGRect) -> Path {
        let x = rect.maxX
        let y = rect.maxY
        var line = Path()
        line.move(to: CGPoint(x: x * 0.58, y: 1))
        line.addCurve(to: CGPoint(x: x, y: y),
                      control1: CGPoint(x: x * 0.7, y: y * 0.68),
                      control2: CGPoint(x: x - 12, y: -8))
        line.addLine(to: CGPoint(x: x - 9, y: y - 8))
        line.move(to: CGPoint(x: x, y: y))
        line.addLine(to: CGPoint(x: x + 3, y: y - 12))
        return line
    }
}
