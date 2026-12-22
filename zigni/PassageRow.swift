import SwiftUI
import UIKit

struct PassageRow: View {
    private static let extraHeight: CGFloat = 40

    enum Mode { case reading, expanded, outside, selecting, dragging }

    @Binding var text: String
    let mode: Mode
    let isSelected: Bool
    let isReordering: Bool
    let canReorder: Bool
    let onDrag: (UIGestureRecognizer.State, CGFloat) -> Void
    let autofocus: Bool
    let onTap: (PassageReadingTarget?) -> Void
    let onSelect: () -> Void
    let onFocus: (UITextView?) -> Void
    let onFrame: (CGRect) -> Void
    let onTextChange: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var xOffset: CGFloat = 0
    @State private var width: CGFloat = 0
    private var active: Bool { mode == .expanded }
    private var isDragging: Bool { xOffset != 0 }
    private var motion: Animation {
        reduceMotion ? .easeOut(duration: 0.14) : .spring(duration: 0.26, bounce: 0.08)
    }

    private let bgColor     = Color(red: 0.071, green: 0.059, blue: 0.051)
    private let titleColor  = Color(red: 0.79,  green: 0.66, blue: 0.49)
    private let quoteColor  = Color(red: 0.918, green: 0.890, blue: 0.847)
    private let accentColor = Color(red: 0.48,  green: 0.384, blue: 0.282)

    var body: some View {
        ZStack(alignment: .leading) {
            if isDragging { titleColor.transition(.identity) }

            // Interior deslizante
            ZStack(alignment: .leading) {
                bgColor

                RoundedRectangle(cornerRadius: active ? 18 : 12, style: .continuous)
                    .fill(Color(red: 0.165, green: 0.143, blue: 0.123))
                    .opacity(active ? 1 : 0)

                // Tinte sutil de selección
                if isSelected {
                    accentColor.opacity(0.07)
                }

                if isReordering {
                    titleColor.opacity(0.21)
                }

                // Radio button + texto en HStack
                // El radio button siempre ocupa su espacio (no hay reflow al seleccionar)
                HStack(alignment: .center, spacing: 20) {
                    if active {
                        PassageTextView(text: $text, autofocus: autofocus, onFocus: onFocus)
                            .onGeometryChange(for: CGRect.self) { proxy in
                                proxy.frame(in: .named("passageScroll"))
                            } action: { frame in
                                onFrame(frame)
                            }
                            .onChange(of: text) { _, _ in onTextChange() }
                            .transition(.identity)
                    } else {
                        Text(text.isEmpty ? " " : text)
                            .font(.system(size: 19, weight: .light, design: .serif))
                            .foregroundStyle(quoteColor)
                            .lineSpacing(7)
                            .lineLimit(2)
                            .truncationMode(.tail)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.vertical, 8)
                            .padding(.horizontal, 5)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .transition(.identity)
                    }

                    // Radio button: visible solo cuando seleccionado
                    ZStack {
                        Circle()
                            .stroke(accentColor, lineWidth: 1.5)
                            .frame(width: 18, height: 18)
                        Circle()
                            .fill(accentColor)
                            .frame(width: 9, height: 9)
                    }
                    .opacity(isSelected ? 1 : 0)
                    .scaleEffect(isSelected ? 1 : 0.1, anchor: .center)
                    .animation(.spring(duration: 0.35, bounce: 0.3), value: isSelected)
                    .frame(width: 18)
                }
                .padding(.leading, 34)
                .padding(.trailing, 24)
                .padding(.vertical, 18)
                .frame(minHeight: 80, alignment: .top)
                .padding(.top, active ? 6 : 0)
                .padding(.bottom, active ? Self.extraHeight - 6 : 0)
            }
            .frame(maxWidth: .infinity, minHeight: 80, alignment: .top)
            .clipped()
            .offset(x: xOffset)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .overlay {
            if mode == .reading || mode == .outside || isReordering {
                PassageTouchSurface(
                    canReorder: canReorder && (mode == .reading || isReordering),
                    onTap: { target in if !isDragging && !isReordering { onTap(target) } },
                    onDrag: onDrag
                )
                .accessibilityHidden(true)
            }
        }
        .accessibilityAction(named: mode == .outside ? "Cerrar cita" : "Abrir cita") {
            if mode == .reading || mode == .outside { onTap(nil) }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .gesture(PassageSwipeGesture(enabled: mode == .reading || mode == .selecting) { state, offset in
            switch state {
            case .began, .changed:
                xOffset = offset
            case .ended:
                if isSelected || abs(offset) > width * 0.20 { onSelect() }
                withAnimation(motion) { xOffset = 0 }
            case .cancelled, .failed:
                withAnimation(motion) { xOffset = 0 }
            default: break
            }
        })
        .onChange(of: mode) { _, _ in xOffset = 0 }
        .opacity(mode == .outside ? 0.65 : 1)
    }
}

struct PassageReadingActions: View {
    let text: String
    let isFeatured: Bool
    let onFeature: () -> Void
    let onShare: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false
    @State private var copyID: UUID?
    private let gold = Color(red: 0.79, green: 0.66, blue: 0.49)

    var body: some View {
        HStack(spacing: 2) {
            Button(action: onFeature) {
                Image(systemName: isFeatured ? "star.fill" : "star")
                    .symbolEffect(.bounce, value: !reduceMotion && isFeatured)
                    .foregroundStyle(gold.opacity(isFeatured ? 1 : 0.72))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(isFeatured ? "Quitar de destacados" : "Destacar en portada")

            Button {
                UIPasteboard.general.string = text
                UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.65)
                copyID = UUID()
            } label: {
                Image(systemName: copyID == nil ? "doc.on.doc" : "checkmark")
                    .foregroundStyle(gold.opacity(copyID == nil ? 0.72 : 1))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(copyID == nil ? "Copiar cita" : "Cita copiada")
            .task(id: copyID) {
                guard copyID != nil else { return }
                do { try await Task.sleep(for: .seconds(1.3)) } catch { return }
                copyID = nil
            }

            Button(action: onShare) {
                Image(systemName: "square.and.arrow.up")
                    .foregroundStyle(gold.opacity(0.72))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Compartir cita")
        }
        .buttonStyle(.plain)
        .font(.system(size: 16, weight: .regular))
        .opacity(visible ? 1 : 0)
        .allowsHitTesting(visible)
        .task {
            if !reduceMotion {
                do { try await Task.sleep(for: .milliseconds(110)) } catch { return }
            }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { visible = true }
        }
    }
}
