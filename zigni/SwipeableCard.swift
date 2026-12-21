//
//  SwipeableCard.swift
//  zigni
//
//  Deslizar izquierda  → flip interactivo al dorso (portada + sinopsis de Open Library)
//  Al completar el flip → ContentView expande el dorso a pantalla completa
//  Desde la vista expandida → overscroll abajo → colapsa de vuelta a cara A
//

import SwiftUI
import UIKit

struct CardHeaderHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

struct SwipeableCard<Content: View>: View {
    let cardWidth: CGFloat
    @State private var headerHeight: CGFloat = 0
    let canPage: Bool
    let bookTitle: String
    @Binding var isFlipped: Bool              // ContentView gestiona este estado
    let onFlipComplete: () -> Void
    @ViewBuilder let content: () -> Content

    @State private var dragDegrees: Double = 0
    @State private var gestureDirection: Bool? = nil

    private var totalDegrees: Double {
        (isFlipped ? -180.0 : 0.0) + dragDegrees
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func flip() {
        if !isFlipped {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.55)
        }
        withAnimation(reduceMotion ? .easeOut(duration: 0.18) : .spring(duration: 0.43, bounce: 0.06)) {
            isFlipped.toggle()
            dragDegrees = 0
        } completion: {
            if isFlipped { onFlipComplete() }
        }
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color(red: 0.10, green: 0.086, blue: 0.075))
                .overlay {
                    BookIntro(title: bookTitle, loading: false)
                }
                .padding(.horizontal, 18)
                .modifier(CardFace(angle: totalDegrees + 180, reduceMotion: reduceMotion))
                .accessibilityHidden(true)
            content()
                .modifier(CardFace(angle: totalDegrees, reduceMotion: reduceMotion))
                .allowsHitTesting(!isFlipped)
        }
        .onPreferenceChange(CardHeaderHeight.self) { headerHeight = $0 }
        .accessibilityAction(named: "Ver libro") { flip() }
        .simultaneousGesture(
            DragGesture(minimumDistance: 30)
                .onChanged { v in
                    if gestureDirection == nil {
                        if canPage && v.startLocation.y > headerHeight {
                            gestureDirection = false
                            return
                        }
                        if abs(v.translation.height) > abs(v.translation.width) {
                            gestureDirection = false
                        } else if abs(v.translation.width) > abs(v.translation.height) * 2.0 {
                            gestureDirection = true
                        }
                    }
                    guard gestureDirection == true else { return }
                    let raw = min(180, max(-180, v.translation.width / max(cardWidth, 1) * 180.0))
                    dragDegrees = isFlipped ? max(0, raw) : min(0, raw)
                }
                .onEnded { v in
                    let wasH = gestureDirection == true
                    gestureDirection = nil
                    guard wasH else { return }
                    let progress = abs(dragDegrees) / 180.0
                    let isFling  = isFlipped ? v.velocity.width > 500 : v.velocity.width < -500
                    if progress > 0.35 || isFling {
                        flip()
                    } else {
                        withAnimation(.spring(duration: 0.32, bounce: 0.1)) {
                            dragDegrees = 0
                        }
                    }
                }
        )
    }
}

// Cambia la cara visible al cruzar 90° durante la interpolación.
private struct CardFace: AnimatableModifier {
    var angle: Double
    let reduceMotion: Bool

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func body(content: Content) -> some View {
        let visibility = max(0, 1 - abs(angle) / 180)
        return content
            .rotation3DEffect(.degrees(reduceMotion ? 0 : angle),
                              axis: (x: 0, y: 1, z: 0), perspective: 0.38)
            .opacity(reduceMotion ? visibility : (abs(angle) < 90 ? 1 : 0))
    }
}

private struct BookIntro: View {
    let title: String
    let loading: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "book")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(Color(red: 0.79, green: 0.66, blue: 0.49))
                .symbolEffect(.pulse, options: .repeating, isActive: loading && !reduceMotion)
                .accessibilityHidden(true)
            Text(title)
                .font(.system(.title2, design: .serif))
                .foregroundStyle(Color(red: 0.918, green: 0.890, blue: 0.847))
                .multilineTextAlignment(.center)
                .lineLimit(4)
            Text("OPEN LIBRARY")
                .font(.system(size: 10, design: .monospaced))
                .tracking(2)
                .foregroundStyle(.secondary)
                .accessibilityLabel(loading ? "Buscando en Open Library" : "Open Library")
        }
        .padding(34)
    }
}

// MARK: - Vista expandida a pantalla completa

struct ExpandedCardBack: View {
    let bookTitle: String
    let onDismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bookInfo: BookInfo? = nil
    @State private var isLoading = true
    @State private var failed = false
    @State private var attempt = 0
    @State private var hasDismissed = false

    private let cardBG     = Color(red: 0.10,  green: 0.086, blue: 0.075)
    private let titleColor = Color(red: 0.79,  green: 0.66, blue: 0.49)
    private let quoteColor = Color(red: 0.918, green: 0.890, blue: 0.847)

    var body: some View {
        ZStack {
            cardBG.ignoresSafeArea()

            if isLoading {
                BookIntro(title: bookTitle, loading: true)
                    .transition(.opacity)
            } else if let info = bookInfo {
                expandedContent(info)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 12)))
            } else {
                VStack(spacing: 16) {
                    Text(bookTitle).font(.system(.title2, design: .serif))
                    Text(failed ? "No se pudo consultar Open Library" :
                            (bookTitle.isEmpty ? "Añade un título para buscar el libro" : "Sin resultados en Open Library"))
                        .foregroundStyle(.secondary)
                    if failed {
                        Button("Reintentar") { attempt += 1 }
                    }
                }
                .multilineTextAlignment(.center)
                .padding(32)
            }
        }
        .overlay(alignment: .topTrailing) {
            Button(action: onDismiss) {
                Image(systemName: "xmark").frame(width: 44, height: 44)
                    .background(.thinMaterial, in: Circle())
            }
            .accessibilityLabel("Cerrar")
            .padding(.top, 60)
            .padding(.trailing, 20)
        }
        // Swipe derecha siempre disponible, sin importar el estado del contenido
        .contentShape(Rectangle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 30)
                .onEnded { v in
                    guard !hasDismissed else { return }
                    let isHorizontal = abs(v.translation.width) > abs(v.translation.height) * 1.5
                    let isRightSwipe = v.translation.width > 60 || v.velocity.width > 450
                    guard isHorizontal && isRightSwipe else { return }
                    hasDismissed = true
                    onDismiss()
                }
        )
        .task(id: attempt) {
            isLoading = true
            failed = false
            do {
                bookInfo = try await BookService.shared.fetch(title: bookTitle)
            } catch {
                failed = true
            }
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: reduceMotion ? 0.16 : 0.32)) { isLoading = false }
        }
    }

    @ViewBuilder
    private func expandedContent(_ info: BookInfo) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {

                if let url = info.coverURL {
                    HStack {
                        Spacer()
                        AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.24))) { phase in
                            switch phase {
                            case .success(let img):
                                img
                                    .resizable()
                                    .scaledToFit()
                                    .transition(.opacity)
                            case .failure:
                                Image(systemName: "book.closed").font(.largeTitle)
                            default:
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(titleColor.opacity(0.12))
                            }
                        }
                        .frame(width: 130, height: 190)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .shadow(color: .black.opacity(0.5), radius: 16, x: 0, y: 8)
                        Spacer()
                    }
                    .padding(.top, 88)
                } else {
                    Spacer().frame(height: 88)
                }

                Text(bookTitle)
                    .font(.system(.title, design: .serif))
                    .padding(.horizontal, 34)
                    .padding(.top, 26)

                if !info.authors.isEmpty {
                    Text(info.authors)
                        .font(.system(size: 10, weight: .regular, design: .monospaced))
                        .tracking(2.5)
                        .textCase(.uppercase)
                        .foregroundStyle(titleColor)
                        .padding(.top, 26)
                        .padding(.horizontal, 34)
                }

                Rectangle()
                    .fill(titleColor.opacity(0.18))
                    .frame(height: 0.5)
                    .padding(.horizontal, 34)
                    .padding(.top, 14)

                if !info.description.isEmpty {
                    Text(info.description)
                        .font(.system(.body, design: .serif))
                        .foregroundStyle(quoteColor.opacity(0.88))
                        .lineSpacing(6)
                        .padding(.top, 20)
                        .padding(.horizontal, 34)
                }
                if info.detailsUnavailable {
                    Button("Reintentar carga de la sinopsis") { attempt += 1 }
                        .padding(.horizontal, 34)
                        .padding(.top, 20)
                } else if info.description.isEmpty {
                    Text("Open Library no tiene sinopsis para esta obra.")
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 34)
                        .padding(.top, 20)
                }
                Link("Ver en Open Library ↗", destination: info.workURL)
                    .foregroundStyle(quoteColor)
                    .padding(.horizontal, 34)
                    .padding(.vertical, 32)
                    .padding(.bottom, 64)
            }
        }
        // Siempre permite bounce para que el overscroll sea detectado
        .scrollBounceBehavior(.always)
        // Detecta overscroll al final para contenido largo Y corto.
        // Para contenido corto, hay un "overscroll natural en reposo" = containerSize - contentSize
        // que hay que restar para medir solo el desplazamiento real del usuario.
        .onScrollGeometryChange(for: CGFloat.self) { geo in
            let rawOverscroll   = geo.contentOffset.y + geo.containerSize.height - geo.contentSize.height
            let naturalAtRest   = max(0, geo.containerSize.height - geo.contentSize.height)
            return rawOverscroll - naturalAtRest
        } action: { _, overscroll in
            guard !hasDismissed, overscroll > 60 else { return }
            hasDismissed = true
            onDismiss()
        }
    }
}
