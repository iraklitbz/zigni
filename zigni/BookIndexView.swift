import SwiftUI

struct BookIndexView: View {
    let index: BookIndex
    @Binding var currentID: UUID?
    @GestureState private var touched: Int?
    @State private var lastSection: Int?
    private let tint = Color(red: 0.79, green: 0.66, blue: 0.49)

    var body: some View {
        GeometryReader { geo in
            let height = max(1, geo.size.height)
            let step = height / CGFloat(BookIndex.letters.count)
            let active = touched ?? index.section(for: currentID)

            VStack(spacing: 0) {
                ForEach(BookIndex.letters.indices, id: \.self) { slot in
                    let selected = active == slot
                    let available = index.firstCard(in: slot) != nil
                    Text(BookIndex.letters[slot])
                        .font(.system(size: min(11, step * 0.82), weight: selected ? .bold : .medium, design: .rounded))
                        .foregroundStyle(selected ? .white : tint.opacity(available ? 0.95 : 0.38))
                        .frame(width: 32, height: step)
                        .background {
                            if selected {
                                Circle().fill(tint.opacity(0.28)).frame(width: min(18, step))
                            }
                        }
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($touched) { value, state, _ in
                        state = index.nearestSection(at: value.location.y / height)
                    }
                    .onChanged { value in
                        guard let section = index.nearestSection(at: value.location.y / height),
                              section != lastSection else { return }
                        lastSection = section
                        currentID = index.firstCard(in: section)
                        UISelectionFeedbackGenerator().selectionChanged()
                    }
                    .onEnded { _ in lastSection = nil }
            )
            .onChange(of: touched) { _, value in
                if value == nil { lastSection = nil }
            }
            .overlay(alignment: .topTrailing) {
                if let touched {
                    Text(BookIndex.letters[touched])
                        .font(.system(size: 24, weight: .medium, design: .serif))
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .background(.ultraThinMaterial, in: Circle())
                        .offset(x: -38, y: (CGFloat(touched) + 0.5) * step - 24)
                        .allowsHitTesting(false)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Índice de libros")
            .accessibilityValue(active.map { BookIndex.letters[$0] } ?? "")
            .accessibilityAdjustableAction { direction in
                guard let active, let position = index.sections.firstIndex(of: active) else { return }
                let next = position + (direction == .increment ? 1 : -1)
                guard index.sections.indices.contains(next) else { return }
                currentID = index.firstCard(in: index.sections[next])
            }
        }
        .frame(width: 32)
    }
}
