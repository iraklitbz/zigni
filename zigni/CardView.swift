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
    var onOpen: () -> Void = {}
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

    @State private var visibleID: UUID?
    @State private var pageProgress: CGFloat = 0
    @State private var centered = false
    @State private var scrolling = false

    private var pages: [Passage] {
        guard let first = memory ?? quote.coverPassage else { return [] }
        return [first] + quote.passages.filter { $0.id != first.id }
    }

    var body: some View {
        let items = pages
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
                .padding(.bottom, 14)
                .background {
                    GeometryReader { geo in
                        Color.clear.preference(key: CardHeaderHeight.self, value: geo.size.height)
                    }
                }

            Rectangle()
                .fill(titleColor.opacity(0.18))
                .frame(height: 0.5)
                .padding(.horizontal, 34)

            if items.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 0) {
                        ForEach(items) { passage in
                            sheet(passage)
                                .containerRelativeFrame(.horizontal)
                                .frame(maxHeight: .infinity, alignment: .bottomLeading)
                                .contentShape(Rectangle())
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging)
                .scrollPosition(id: $visibleID, anchor: .center)
                .onScrollGeometryChange(for: CGFloat.self) { geometry in
                    geometry.contentOffset.x / max(1, geometry.containerSize.width)
                } action: { _, progress in
                    pageProgress = progress
                }
                .onScrollPhaseChange { _, phase in scrolling = phase != .idle }
                .overlay(alignment: .bottomLeading) {
                    PassageIndicator(count: items.count, progress: pageProgress,
                                     centered: centered, scrolling: scrolling)
                        .foregroundStyle(titleColor)
                        .padding(.leading, 34)
                        .padding(.bottom, 26)
                        .allowsHitTesting(false)
                }
                .onChange(of: items.map(\.id)) { _, ids in
                    visibleID = ids.first
                }
                .onChange(of: visibleID) { old, new in
                    guard let old, let new, items.contains(where: { $0.id == old }),
                          items.contains(where: { $0.id == new }) else { return }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
            } else {
                sheet(items.first)
                    .frame(maxHeight: .infinity, alignment: .bottomLeading)
            }
        }
        .background(cardBG)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(titleColor.opacity(0.14))
                .allowsHitTesting(false)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            onOpen()
        }
        .onScrollVisibilityChange(threshold: 0.65) { centered = $0 }
        .padding(.horizontal, 18)
    }

    private func sheet(_ passage: Passage?) -> some View {
        let text = passage?.text ?? ""
        return ZStack(alignment: .bottomLeading) {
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
                .frame(maxWidth: .infinity, alignment: .bottomLeading)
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
        .padding(.top, 14)
        .padding(.bottom, quote.passageCount > 1 ? 48 : 22)
    }
}

private struct PassageIndicator: View {
    let count: Int
    let progress: CGFloat
    let centered: Bool
    let scrolling: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bright = false

    var body: some View {
        let slots = min(count, 5)
        let page = min(CGFloat(count - 1), max(0, progress))
        let position = reduceMotion ? page.rounded() : page
        let start = min(CGFloat(count - slots), max(0, position - 2))
        let active = position - start
        let stretch = reduceMotion ? 0 : 6 * abs(sin(position * .pi))

        ZStack(alignment: .leading) {
            ForEach(0..<slots, id: \.self) { slot in
                let distance = CGFloat(slot) - active
                let edge = (slot == 0 && start > 0) || (slot == slots - 1 && start + CGFloat(slots) < CGFloat(count))
                Circle()
                    .frame(width: 4, height: 4)
                    .scaleEffect(edge ? 0.72 : 1)
                    .opacity(0.52 * min(1, abs(distance)))
                    .offset(x: CGFloat(slot) * 12 + (distance > 0 ? 12 : 0))
            }
            Capsule()
                .frame(width: 16 + stretch, height: 4)
                .offset(x: active * 12 - stretch / 2)
        }
        .frame(width: CGFloat(slots) * 12 + 4, height: 4, alignment: .leading)
        .opacity(bright ? 1 : 0.46)
        .task(id: [centered, scrolling]) {
            withAnimation(.easeOut(duration: 0.18)) { bright = centered || scrolling }
            guard centered, !scrolling else { return }
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            withAnimation(.easeInOut(duration: 0.6)) { bright = false }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Cita \(Int(page.rounded()) + 1) de \(count)")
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
