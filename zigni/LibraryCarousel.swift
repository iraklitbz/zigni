import SwiftUI

struct LibraryCarousel<Card: View>: View {
    let cards: [Quote]
    let layout: LibraryLayout
    let indexWidth: CGFloat
    @Binding var currentID: Quote.ID?
    let settingsAvailable: Bool
    let openSettings: () -> Void
    @ViewBuilder let card: (Quote) -> Card

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if cards.isEmpty {
            if settingsAvailable { settingsButton }
        } else {
            ScrollView(.vertical, showsIndicators: false) {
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
                .padding(.top, cards.count == 1 && settingsAvailable ? layout.lastTop : layout.edge)
            }
            .scrollTargetBehavior(SoftCardAlignment(layout: layout, count: cards.count))
            .scrollPosition(id: $currentID, anchor: .center)
        }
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

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        target.rect.origin.y = layout.alignedOffset(
            proposed: target.rect.minY, velocity: context.velocity.dy, count: count,
            end: context.contentSize.height - context.containerSize.height
        )
    }
}
