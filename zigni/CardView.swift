//
//  CardView.swift
//  zigni
//

import SwiftUI
import UIKit

private struct PassageHeights: PreferenceKey {
    static let defaultValue: [UUID: CGFloat] = [:]
    static func reduce(value: inout [UUID: CGFloat], nextValue: () -> [UUID: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { _, height in height })
    }
}

struct CardView: View {
    let quote: Quote
    var fontReady = false
    var titleReady = false
    var memory: Passage? = nil
    var onOpen: () -> Void = {}
    @State private var revealed = false

    // Paleta
    private let cardBG      = ReadingTheme.paper
    private let titleColor  = ReadingTheme.bronze
    private let quoteColor  = ReadingTheme.ink
    private let emptyColor  = ReadingTheme.muted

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

    @State private var heights: [UUID: CGFloat] = [:]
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
        let illustrated = QuixoteEngraving.matches(quote.bookTitle)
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

            Rectangle()
                .fill(titleColor.opacity(0.18))
                .frame(height: 0.5)
                .padding(.horizontal, 34)

            if items.count > 1 {
                let pageHeight = visibleID.flatMap { heights[$0] } ?? heights[items[0].id]
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 0) {
                        ForEach(items) { passage in
                            sheet(passage)
                                .containerRelativeFrame(.horizontal)
                                .background {
                                    GeometryReader { geo in
                                        Color.clear.preference(key: PassageHeights.self,
                                                               value: [passage.id: geo.size.height])
                                    }
                                }
                                .frame(maxHeight: .infinity, alignment: .bottomLeading)
                                .contentShape(Rectangle())
                        }
                    }
                    .scrollTargetLayout()
                }
                .background {
                    if illustrated, let pageHeight {
                        engraving(above: pageHeight)
                    }
                }
                .onPreferenceChange(PassageHeights.self) { heights = $0 }
                // Mantener el alto completo para que una cita larga pueda entrar
                // sin recortes. El espacio libre recibe el gesto de giro.
                .overlay(alignment: .top) {
                    GeometryReader { geo in
                        let emptyHeight = max(0, geo.size.height - (pageHeight ?? geo.size.height))
                        Color.clear
                            .frame(height: emptyHeight)
                            .contentShape(Rectangle())
                            .onTapGesture(perform: onOpen)
                            .accessibilityHidden(true)
                            .preference(key: CardPagingTop.self,
                                        value: geo.frame(in: .named("cardFace")).minY + emptyHeight)
                    }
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
            } else if illustrated, let passage = items.first {
                sheet(passage)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                        heights = [passage.id: height]
                    }
                    .frame(maxHeight: .infinity, alignment: .bottomLeading)
                    .background {
                        if let height = heights[passage.id] {
                            engraving(above: height)
                        }
                    }
            } else {
                sheet(items.first)
                    .frame(maxHeight: .infinity, alignment: .bottomLeading)
            }
        }
        .coordinateSpace(name: "cardFace")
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

    private func engraving(above textHeight: CGFloat) -> some View {
        QuixoteEngraving()
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, textHeight + 8)
            .clipped()
            .allowsHitTesting(false)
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
        ReadingTheme.background.ignoresSafeArea()
        CardView(quote: Quote(
            bookTitle: "Don Quijote de la Mancha",
            text: "El que lee mucho y anda mucho, ve mucho y sabe mucho.",
            createdAt: Date()
        ))
        .frame(height: 560)
    }
}
