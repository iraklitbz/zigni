//
//  CardView.swift
//  zigni
//

import SwiftUI
import UIKit

struct CardView: View {
    let quote: Quote
    var fontReady = false
    var titleReady = false
    var memory: Passage? = nil
    @State private var revealed = false

    // Paleta
    private let cardBG      = Color(red: 0.11, green: 0.094, blue: 0.082)
    private let titleColor  = Color(red: 0.79,  green: 0.66, blue: 0.49)
    private let quoteColor  = Color(red: 0.918, green: 0.890, blue: 0.847)
    private let emptyColor  = Color(red: 0.65,  green: 0.59, blue: 0.52)

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var passageTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(y: 14))
                .combined(with: .scale(scale: 0.985, anchor: .bottomLeading))
                .animation(.spring(duration: 0.4, bounce: 0.08).delay(0.09)),
            removal: .opacity.combined(with: .offset(y: -8))
                .animation(.easeOut(duration: 0.15))
        )
    }

    @State private var page = 0
    @State private var direction = 0
    @State private var progress: CGFloat = 0
    @State private var settling = false
    @GestureState private var touchingCorner = false

    private var pages: [Passage] {
        guard let first = memory ?? quote.coverPassage else { return [] }
        return [first] + quote.passages.filter { $0.id != first.id }
    }

    var body: some View {
        let items = pages
        let current = min(page, max(0, items.count - 1))
        let top = direction < 0 ? max(0, current - 1) : current
        let turn = direction < 0 ? 1 - progress : progress
        GeometryReader { geo in
            ZStack {
                cardBG
                if items.isEmpty {
                    sheet(nil)
                }
                // La hoja revelada conserva su vista al terminar el giro.
                let end = min(items.count, top + (direction == 0 ? 1 : 2))
                ForEach((top..<end).reversed(), id: \.self) { index in
                    let folding = index == top && index + 1 < items.count
                    sheet(items[index])
                        .mask {
                            if !folding {
                                Color.white
                            } else if reduceMotion && direction != 0 {
                                Color.white.opacity(1 - turn)
                            } else {
                                PageFold(progress: turn)
                            }
                        }
                        .accessibilityHidden(index != current)
                        .transition(.identity)
                }
                if top + 1 < items.count && (!reduceMotion || direction == 0) {
                    PageFold(progress: turn, back: true)
                        .fill(LinearGradient(colors: [titleColor.opacity(0.35), titleColor, cardBG],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .shadow(color: .black.opacity(0.55), radius: 5, x: -2, y: -2)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(alignment: .bottomTrailing) {
                if current + 1 < items.count { corner(1, size: geo.size) }
            }
            .overlay(alignment: .topLeading) {
                if current > 0 { corner(-1, size: geo.size) }
            }
        }
        .onChange(of: touchingCorner) { _, touching in
            if !touching, direction != 0, !settling { finish(direction, commit: false) }
        }
        .onChange(of: items.map(\.id)) { _, _ in
            page = 0
            direction = 0
            progress = 0
            settling = false
        }
        .padding(.horizontal, 18)
    }

    private func corner(_ step: Int, size: CGSize) -> some View {
        Color.clear
            .frame(width: 68, height: 68)
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 3)
                    .updating($touchingCorner) { _, state, _ in state = true }
                    .onChanged { value in
                        guard !settling, direction == 0 || direction == step else { return }
                        direction = step
                        progress = fraction(value.translation, step: step, size: size)
                    }
                    .onEnded { value in
                        guard direction == step, !settling else { return }
                        let projected = fraction(value.predictedEndTranslation, step: step, size: size)
                        finish(step, commit: progress > 0.32 || projected > 0.48)
                    }
            )
            .accessibilityElement()
            .accessibilityLabel(step > 0 ? "Cita siguiente" : "Cita anterior")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { finish(step, commit: true) }
    }

    private func fraction(_ delta: CGSize, step: Int, size: CGSize) -> CGFloat {
        let distance = -CGFloat(step) * (delta.width + delta.height)
        return min(1, max(0, distance / max(1, size.width * 1.5)))
    }

    private func finish(_ step: Int, commit: Bool) {
        guard !settling else { return }
        settling = true
        direction = step
        if commit { UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.45) }
        withAnimation(.easeOut(duration: reduceMotion ? 0.16 : 0.32), completionCriteria: .removed) {
            progress = commit ? 1 : 0
        } completion: {
            guard settling, direction == step else { return }
            var reset = Transaction(animation: nil)
            reset.disablesAnimations = true
            withTransaction(reset) {
                if commit { page += step }
                direction = 0
                progress = 0
                settling = false
            }
        }
    }

    private func sheet(_ passage: Passage?) -> some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(cardBG.gradient)
                .overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(titleColor.opacity(0.14)))

            VStack(alignment: .leading, spacing: 0) {

                // ── Título del libro ──────────────────────────────
                Text(quote.bookTitle.isEmpty ? "título del libro" : quote.bookTitle)
                    .font(titleReady
                        ? .custom(CardTypeface.title.name, size: 12, relativeTo: .caption).weight(.medium)
                        : .system(size: 12, weight: .medium))
                    .tracking(2.4)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .textCase(.uppercase)
                    .foregroundStyle(quote.bookTitle.isEmpty ? emptyColor : titleColor)
                    .padding(.top, 38)
                    .padding(.horizontal, 34)

                // Línea separadora sutil
                Rectangle()
                    .fill(titleColor.opacity(0.18))
                    .frame(height: 0.5)
                    .padding(.horizontal, 34)
                    .padding(.top, 14)

                let text = passage?.text ?? ""
                ZStack(alignment: .bottomLeading) {
                    Text(text.isEmpty ? "toca para escribir tu cita…" : text)
                        .font(fontReady
                            ? .custom(CardTypeface.passage.name, size: 28, relativeTo: .title2)
                            : .system(.title3, design: .serif))
                        .foregroundStyle(text.isEmpty ? emptyColor : quoteColor)
                        .lineSpacing(7)
                        .lineLimit(10)
                        .minimumScaleFactor(0.85)
                        .truncationMode(.tail)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        .id(passage?.id)
                        .transition(passageTransition)
                }
                .animation(.easeInOut(duration: 0.2), value: quote.coverPassage?.id)
                .opacity(memory == nil || revealed ? 1 : 0)
                .onAppear {
                    if memory != nil {
                        withAnimation(.easeOut(duration: reduceMotion ? 0.18 : 0.55)) { revealed = true }
                    }
                }
                .padding(.horizontal, 34)
                .padding(.bottom, quote.passageCount > 1 ? 54 : 46)
            }

        }
    }
}

#Preview {
    ZStack {
        Color(red: 0.071, green: 0.059, blue: 0.051).ignoresSafeArea()
        CardView(quote: Quote(
            bookTitle: "El principito",
            text: "Lo esencial es invisible a los ojos. Solo se ve bien con el corazón.",
            createdAt: Date()
        ))
        .frame(height: 560)
    }
}
