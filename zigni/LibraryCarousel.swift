import SwiftUI
import UIKit

struct LibraryCarousel<Card: View>: View {
    let cards: [Quote]
    let layout: LibraryLayout
    let indexWidth: CGFloat
    @Binding var currentID: Quote.ID?
    @Binding var section: Quote.Kind
    let hasSections: Bool
    let hasSearch: Bool
    let settingsAvailable: Bool
    let openSettings: () -> Void
    let openSearch: () -> Void
    @State private var pull: CGFloat = 0
    @State private var dragging = false
    @State private var activated = false
    private var header: CGFloat {
        (hasSearch ? max(120, layout.edge) : layout.edge) + (hasSections ? 54 : 0)
    }
    @ViewBuilder let card: (Quote) -> Card

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if !cards.isEmpty {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    if hasSearch {
                        Button(action: openSearch) {
                            HStack(spacing: 10) {
                                Image(systemName: "magnifyingglass")
                                Text("Buscar").font(.system(.body, design: .serif))
                                Spacer()
                            }
                            .foregroundStyle(ReadingTheme.ink.opacity(0.65 + 0.35 * pull))
                            .padding(.horizontal, 18)
                            .frame(height: 44)
                            .background(ReadingTheme.paper, in: Capsule())
                            .overlay { Capsule().fill(ReadingTheme.bronze.opacity(0.24 * pull)) }
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 18)
                        .padding(.trailing, indexWidth)
                        .padding(.bottom, 10)
                        .frame(height: max(120, layout.edge), alignment: .bottom)
                    }
                    if hasSections {
                        LibrarySectionPicker(section: $section)
                            .padding(.trailing, indexWidth)
                            .padding(.top, hasSearch ? 0 : layout.edge)
                            .padding(.bottom, 10)
                    }
                    cardStack
                }
            }
            .onScrollPhaseChange { _, phase in
                dragging = phase == .interacting
                if phase == .idle { activated = false }
            }
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                max(0, min(1, -(geometry.contentOffset.y + geometry.contentInsets.top) / 68))
            } action: { _, amount in
                guard hasSearch else { return }
                pull = amount
                if dragging && amount >= 1 && !activated {
                    activated = true
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.80)
                    openSearch()
                }
            }
            .scrollTargetBehavior(SoftCardAlignment(layout: layout, count: cards.count, extra: header - layout.edge))
            .scrollPosition(id: $currentID, anchor: .center)
        }
    }

    private var cardStack: some View {
        LazyVStack(spacing: 0) {
            ForEach(cards) { quote in
                VStack(spacing: 0) {
                    card(quote)
                        .frame(height: layout.cardHeight)
                        .padding(.trailing, indexWidth)
                        .scrollTransition(.interactive) { [reduceMotion] content, phase in
                            let distance = abs(phase.value)
                            return content
                                .scaleEffect(reduceMotion ? 1 : 1 - 0.07 * distance)
                                .opacity(1 - 0.42 * distance)
                        }

                    // Un único destino para el último libro y su pie.
                    if quote.id == cards.last?.id && settingsAvailable {
                        settingsButton.frame(minHeight: layout.footerHeight)
                    }
                }
            }
        }
        .scrollTargetLayout()
        .padding(.top, hasSearch || hasSections ? 0 : (cards.count == 1 && settingsAvailable ? layout.lastTop : layout.edge))
    }

    private var settingsButton: some View {
        Button(action: openSettings) {
            HStack(spacing: 7) {
                Image(systemName: "gearshape")
                    .font(.system(size: 15, weight: .light))
                    .accessibilityHidden(true)
                Text("Ajustes").font(.system(.body, design: .serif))
            }
            .foregroundStyle(ReadingTheme.ink.opacity(0.65))
            .frame(minWidth: 112, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }
}

private struct SoftCardAlignment: ScrollTargetBehavior {
    let layout: LibraryLayout
    let count: Int
    let extra: CGFloat

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        guard target.rect.minY > extra else { return }
        target.rect.origin.y = extra + layout.alignedOffset(
            proposed: target.rect.minY - extra, velocity: context.velocity.dy, count: count,
            end: context.contentSize.height - context.containerSize.height - extra
        )
    }
}

private struct LibrarySectionPicker: View {
    @Binding var section: Quote.Kind
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let bronze = ReadingTheme.bronze

    var body: some View {
        HStack(spacing: 0) {
            segment(.book, "Libros")
            segment(.author, "Autores")
        }
        .frame(maxWidth: 244)
        .background {
            GeometryReader { geo in
                Capsule()
                    .fill(bronze.opacity(0.14))
                    .overlay { Capsule().strokeBorder(bronze.opacity(0.32), lineWidth: 0.75) }
                    .frame(width: geo.size.width / 2 - 6)
                    .padding(3)
                    .offset(x: section == .book ? 0 : geo.size.width / 2)
                    .animation(reduceMotion ? nil : .spring(duration: 0.32, bounce: 0.1), value: section)
            }
        }
        .background(ReadingTheme.paper, in: Capsule())
        .overlay { Capsule().strokeBorder(bronze.opacity(0.16), lineWidth: 0.75) }
        .simultaneousGesture(DragGesture(minimumDistance: 16).onEnded { value in
            let delta = value.translation
            guard abs(delta.width) > max(24, abs(delta.height) * 1.5) else { return }
            select(delta.width < 0 ? .author : .book)
        })
    }

    private func segment(_ kind: Quote.Kind, _ label: String) -> some View {
        Button { select(kind) } label: {
            Text(label)
                .font(.system(.body, design: .serif, weight: .medium))
                .foregroundStyle(section == kind ? bronze : ReadingTheme.ink.opacity(0.65))
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(section == kind ? .isSelected : [])
    }

    private func select(_ kind: Quote.Kind) {
        guard section != kind else { return }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.7)
        section = kind
    }
}
